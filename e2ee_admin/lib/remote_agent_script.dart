/// 通过 SSH stdin 投递到远程服务器 `/opt/chat/venv/bin/python - <base64_req>` 执行的自包含管理脚本。
///
/// 设计要点：
/// 1. 参数通过 Base64 JSON 传递，彻底杜绝任何 Shell 注入或特殊字符转义问题；
/// 2. 外层 Shell 自动检测 `/opt/chat/data` 所属系统用户（如 `chat`）并降权运行数据库写入，
///    防止以 `root` 写入 WAL 日志导致 `chat.service` 出现只读权限故障；
/// 3. 自动补齐 `server_settings`、`online_presence`、`admin_events` 表，兼容尚未升级代码的旧版服务端。
const String kRemotePythonAgent = r'''
import base64
import json
import os
import platform
import shutil
import sqlite3
import subprocess
import sys
import time
import unicodedata
import uuid
from contextlib import closing, contextmanager
from datetime import datetime, timezone
from pathlib import Path

EXTRA_SCHEMA = """
CREATE TABLE IF NOT EXISTS server_settings (
    key   TEXT PRIMARY KEY,
    value TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS online_presence (
    user_id      INTEGER PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    connected_at TEXT NOT NULL DEFAULT (datetime('now'))
);
CREATE TABLE IF NOT EXISTS admin_events (
    id         INTEGER PRIMARY KEY AUTOINCREMENT,
    event_type TEXT NOT NULL,
    payload    TEXT NOT NULL,
    created_at TEXT NOT NULL DEFAULT (datetime('now'))
);
"""


def respond(ok: bool, data=None, error: str | None = None) -> None:
    out = {"ok": ok}
    if data is not None:
        out["data"] = data
    if error is not None:
        out["error"] = error
    sys.stdout.write(json.dumps(out, ensure_ascii=False))
    sys.stdout.flush()


def _validate_username(raw_username: str) -> str:
    """统一校验用户名：1~64 字符，禁止任何空白符与控制字符（含 C0、DEL 与 C1）。"""
    username = raw_username.strip()
    if (
        not username
        or len(username) > 64
        or any(
            c.isspace()
            or ord(c) < 32
            or 127 <= ord(c) <= 159
            or unicodedata.category(c).startswith("C")
            for c in username
        )
    ):
        raise ValueError("用户名格式无效（需为 1~64 位且不能包含空白或控制字符）")
    return username


def _normalize_service_unit(unit: str) -> str:
    cleaned = unit.strip()
    if cleaned and not cleaned.endswith(".service"):
        return f"{cleaned}.service"
    return cleaned


def open_db(db_path: Path, *, read_only: bool = False) -> sqlite3.Connection:
    if read_only and db_path.is_file():
        conn = sqlite3.connect(
            f"{db_path.resolve().as_uri()}?mode=ro",
            uri=True,
            timeout=8.0,
        )
        conn.row_factory = sqlite3.Row
        conn.execute("PRAGMA busy_timeout = 8000")
        return conn
    db_path.parent.mkdir(parents=True, exist_ok=True)
    conn = sqlite3.connect(str(db_path), timeout=8.0)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")
    conn.execute("PRAGMA busy_timeout = 8000")
    conn.execute("PRAGMA journal_mode = WAL")
    conn.executescript(EXTRA_SCHEMA.strip())
    cols = {
        r["name"]
        for r in conn.execute("PRAGMA table_info(pending_messages)").fetchall()
    }
    if cols and "group_id" not in cols:
        conn.execute("ALTER TABLE pending_messages ADD COLUMN group_id TEXT")
    user_cols = {
        r["name"]
        for r in conn.execute("PRAGMA table_info(users)").fetchall()
    }
    if user_cols and "force_prevent_screenshot" not in user_cols:
        conn.execute(
            "ALTER TABLE users ADD COLUMN force_prevent_screenshot INTEGER NOT NULL DEFAULT 0"
        )
    if user_cols and "force_prevent_screen_recording" not in user_cols:
        conn.execute(
            "ALTER TABLE users ADD COLUMN force_prevent_screen_recording INTEGER NOT NULL DEFAULT 0"
        )
    conn.execute(
        "INSERT OR IGNORE INTO server_settings (key, value) VALUES ('show_users', '1')"
    )
    conn.execute(
        "INSERT OR IGNORE INTO server_settings (key, value) VALUES ('show_online', '1')"
    )
    conn.execute(
        "INSERT OR IGNORE INTO server_settings (key, value) VALUES ('force_screen_security', '0')"
    )
    legacy_row = conn.execute(
        "SELECT value FROM server_settings WHERE key = 'force_screen_security'"
    ).fetchone()
    legacy_val = "1" if (legacy_row is not None and legacy_row["value"] == "1") else "0"
    conn.execute(
        "INSERT OR IGNORE INTO server_settings (key, value) VALUES ('force_prevent_screenshot', ?)",
        (legacy_val,),
    )
    conn.execute(
        "INSERT OR IGNORE INTO server_settings (key, value) VALUES ('force_prevent_screen_recording', ?)",
        (legacy_val,),
    )
    conn.commit()
    return conn


@contextmanager
def db_tx(db_path: Path, *, immediate: bool = False):
    """写操作统一支持 BEGIN IMMEDIATE 事务锁，与服务端 FastAPI 并发时正确等待 busy_timeout 并杜绝 TOCTOU。"""
    conn = open_db(db_path)
    try:
        if immediate:
            conn.isolation_level = None
            conn.execute("BEGIN IMMEDIATE")
        yield conn
        if immediate:
            if conn.in_transaction:
                conn.execute("COMMIT")
        else:
            conn.commit()
    except BaseException:
        try:
            if immediate:
                if conn.in_transaction:
                    conn.execute("ROLLBACK")
            else:
                conn.rollback()
        except Exception:
            pass
        raise
    finally:
        conn.close()


def _detect_live_features_supported(app_dir: Path) -> bool:
    """优先通过模块反射检测服务端是否支持实时管理事件，避免依赖内部私有函数名文本扫描。"""
    app_str = str(app_dir)
    if app_str not in sys.path:
        sys.path.insert(0, app_str)
    try:
        import importlib
        db_mod = importlib.import_module("app.db")
        msg_mod = importlib.import_module("app.messaging")
        return callable(getattr(db_mod, "pop_admin_events", None)) and callable(
            getattr(msg_mod, "broadcast_server_config", None)
        )
    except Exception:
        return False


def enqueue_event(conn: sqlite3.Connection, ev_type: str, payload: dict) -> None:
    conn.execute(
        "INSERT INTO admin_events (event_type, payload) VALUES (?, ?)",
        (ev_type, json.dumps(payload, ensure_ascii=False)),
    )


def read_features(conn: sqlite3.Connection) -> dict:
    rows = conn.execute(
        "SELECT key, value FROM server_settings WHERE key IN ('show_users', 'show_online', 'force_screen_security', 'force_prevent_screenshot', 'force_prevent_screen_recording')"
    ).fetchall()
    m = {r["key"]: r["value"] for r in rows}
    legacy = m.get("force_screen_security", "0") == "1"
    force_ss = m.get("force_prevent_screenshot", "1" if legacy else "0") == "1"
    force_sr = m.get("force_prevent_screen_recording", "1" if legacy else "0") == "1"
    return {
        "show_users": m.get("show_users", "1") == "1",
        "show_online": m.get("show_online", "1") == "1",
        "force_prevent_screenshot": force_ss,
        "force_prevent_screen_recording": force_sr,
        "force_screen_security": force_ss and force_sr,
    }


def read_os_pretty_name() -> str:
    os_rel = Path("/etc/os-release")
    if os_rel.is_file():
        for line in os_rel.read_text(encoding="utf-8", errors="ignore").splitlines():
            if line.startswith("PRETTY_NAME="):
                return line.split("=", 1)[1].strip().strip('"')
    return platform.platform()


def read_uptime_and_mem() -> tuple[str, str, int, int]:
    uptime_text = "-"
    try:
        secs = float(Path("/proc/uptime").read_text().split()[0])
        days = int(secs // 86400)
        hours = int((secs % 86400) // 3600)
        mins = int((secs % 3600) // 60)
        if days > 0:
            uptime_text = f"{days} 天 {hours} 小时 {mins} 分钟"
        elif hours > 0:
            uptime_text = f"{hours} 小时 {mins} 分钟"
        else:
            uptime_text = f"{mins} 分钟"
    except Exception:
        pass

    load_avg = "-"
    try:
        parts = Path("/proc/loadavg").read_text().split()[:3]
        load_avg = " / ".join(parts)
    except Exception:
        pass

    mem_total = 0
    mem_avail = 0
    try:
        for line in Path("/proc/meminfo").read_text().splitlines():
            if line.startswith("MemTotal:"):
                mem_total = int(line.split()[1]) * 1024
            elif line.startswith("MemAvailable:"):
                mem_avail = int(line.split()[1]) * 1024
    except Exception:
        pass
    mem_used = max(0, mem_total - mem_avail) if mem_total else 0
    return uptime_text, load_avg, mem_used, mem_total


def check_unit(unit: str) -> tuple[bool, str, str]:
    normalized = _normalize_service_unit(unit)
    try:
        p = subprocess.run(
            [
                "systemctl",
                "show",
                normalized,
                "--property=ActiveState,SubState,ActiveEnterTimestamp",
            ],
            capture_output=True,
            text=True,
            timeout=4,
        )
        props = {}
        for line in p.stdout.splitlines():
            if "=" in line:
                k, v = line.split("=", 1)
                props[k.strip()] = v.strip()
        state = props.get("ActiveState", "unknown")
        sub = props.get("SubState", "")
        since = props.get("ActiveEnterTimestamp", "")
        active = state == "active"
        status = f"{state} ({sub})" if sub else state
        return active, status, since
    except Exception:
        return False, "unknown", ""


def _open_snapshot_db(db_path: Path) -> sqlite3.Connection:
    """只读打开快照连接（避免每 10 秒轮询争抢写锁），仅当旧库缺表/缺列时自动降级补齐结构。"""
    if db_path.is_file():
        conn = open_db(db_path, read_only=True)
        try:
            tables = {
                r["name"]
                for r in conn.execute(
                    "SELECT name FROM sqlite_master WHERE type = 'table'"
                ).fetchall()
            }
            user_cols = {
                r["name"]
                for r in conn.execute("PRAGMA table_info(users)").fetchall()
            }
            if (
                {"server_settings", "online_presence", "admin_events"}.issubset(tables)
                and "force_prevent_screenshot" in user_cols
                and "force_prevent_screen_recording" in user_cols
            ):
                return conn
        except sqlite3.OperationalError:
            pass
        conn.close()
    return open_db(db_path, read_only=False)


def collect_snapshot(app_dir: Path, service_name: str) -> dict:
    db_path = app_dir / "data" / "chat.db"
    att_dir = app_dir / "data" / "attachments"
    now_iso = datetime.now(timezone.utc).isoformat()

    live_supported = _detect_live_features_supported(app_dir)

    with closing(_open_snapshot_db(db_path)) as conn:
        features = read_features(conn)
        user_rows = conn.execute(
            """
            SELECT
                u.id,
                u.username,
                u.created_at,
                u.force_prevent_screenshot,
                u.force_prevent_screen_recording,
                op.connected_at AS online_since,
                (SELECT COUNT(*) FROM sessions s WHERE s.user_id = u.id AND s.expires_at >= ?) AS active_sessions,
                (SELECT COUNT(*) FROM pending_messages pm WHERE pm.to_user_id = u.id) AS pending_count,
                EXISTS(SELECT 1 FROM key_bundles kb WHERE kb.user_id = u.id) AS has_keys
            FROM users u
            LEFT JOIN online_presence op ON op.user_id = u.id
            ORDER BY u.id
            """,
            (now_iso,),
        ).fetchall()
        users = [
            {
                "id": int(r["id"]),
                "username": r["username"],
                "created_at": r["created_at"],
                "online": bool(r["online_since"]),
                "online_since": r["online_since"],
                "active_sessions": int(r["active_sessions"]),
                "pending_count": int(r["pending_count"]),
                "has_keys": bool(r["has_keys"]),
                "force_prevent_screenshot": bool(r["force_prevent_screenshot"]),
                "force_prevent_screen_recording": bool(r["force_prevent_screen_recording"]),
            }
            for r in user_rows
        ]

        grp_rows = conn.execute(
            """
            SELECT g.id, g.name, g.created_at, u.username AS created_by
            FROM groups g
            JOIN users u ON u.id = g.created_by
            ORDER BY g.created_at DESC
            """
        ).fetchall()
        groups = []
        for g in grp_rows:
            members = [
                m["username"]
                for m in conn.execute(
                    """
                    SELECT u.username
                    FROM group_members gm JOIN users u ON u.id = gm.user_id
                    WHERE gm.group_id = ?
                    ORDER BY gm.joined_at, u.username
                    """,
                    (g["id"],),
                ).fetchall()
            ]
            pm_cnt = conn.execute(
                "SELECT COUNT(*) FROM pending_messages WHERE group_id = ?",
                (g["id"],),
            ).fetchone()[0]
            groups.append(
                {
                    "id": g["id"],
                    "name": g["name"],
                    "created_by": g["created_by"],
                    "created_at": g["created_at"],
                    "members": members,
                    "pending_count": int(pm_cnt),
                }
            )

        pm_stat = conn.execute(
            "SELECT COUNT(*) AS cnt, COALESCE(SUM(LENGTH(ciphertext)), 0) AS bytes FROM pending_messages"
        ).fetchone()
        att_stat = conn.execute(
            "SELECT COUNT(*) AS cnt, COALESCE(SUM(size), 0) AS bytes FROM attachments"
        ).fetchone()
        sess_total = conn.execute("SELECT COUNT(*) FROM sessions").fetchone()[0]
        sess_expired = conn.execute(
            "SELECT COUNT(*) FROM sessions WHERE expires_at < ?",
            (now_iso,),
        ).fetchone()[0]

    db_bytes = 0
    for suffix in ("", "-wal", "-shm"):
        p = Path(f"{db_path}{suffix}")
        if p.is_file():
            db_bytes += p.stat().st_size

    disk_att_files = 0
    disk_att_bytes = 0
    if att_dir.is_dir():
        for f in att_dir.glob("*.bin"):
            if f.is_file():
                disk_att_files += 1
                disk_att_bytes += f.stat().st_size

    uptime_text, load_avg, mem_used, mem_total = read_uptime_and_mem()
    try:
        du = shutil.disk_usage(str(app_dir))
        disk_used, disk_total = int(du.used), int(du.total)
    except Exception:
        disk_used, disk_total = 0, 0

    chat_active, chat_status, chat_since = check_unit(service_name)
    nginx_active, nginx_status, _ = check_unit("nginx")

    return {
        "overview": {
            "hostname": platform.node() or "-",
            "os_pretty_name": read_os_pretty_name(),
            "uptime_text": uptime_text,
            "load_avg": load_avg,
            "mem_used": mem_used,
            "mem_total": mem_total,
            "disk_used": disk_used,
            "disk_total": disk_total,
            "chat_active": chat_active,
            "chat_status": chat_status,
            "chat_since": chat_since,
            "nginx_active": nginx_active,
            "nginx_status": nginx_status,
            "live_features_supported": live_supported,
        },
        "features": features,
        "users": users,
        "groups": groups,
        "storage": {
            "db_path": str(db_path),
            "db_bytes": db_bytes,
            "session_count": int(sess_total),
            "expired_session_count": int(sess_expired),
            "pending_count": int(pm_stat["cnt"]),
            "pending_bytes": int(pm_stat["bytes"]),
            "attachment_count": int(att_stat["cnt"]),
            "attachment_db_bytes": int(att_stat["bytes"]),
            "attachment_disk_files": disk_att_files,
            "attachment_disk_bytes": disk_att_bytes,
        },
    }


def main() -> None:
    embedded_b64 = "__E2EE_REQ_B64__"
    raw_b64 = embedded_b64 if embedded_b64 != "__" + "E2EE_REQ_B64__" else (sys.argv[1] if len(sys.argv) >= 2 else "")
    if not raw_b64:
        respond(False, error="缺少管理请求参数")
        return
    try:
        req = json.loads(base64.b64decode(raw_b64).decode("utf-8"))
    except Exception:
        respond(False, error="管理请求参数解码失败")
        return

    app_dir = Path(str(req.get("app_dir") or "/opt/chat")).resolve()
    service_name = str(req.get("service_name") or "chat").strip() or "chat"
    action = str(req.get("action") or "")

    if not (app_dir / "app").is_dir():
        respond(False, error=f"未在 {app_dir} 找到服务端程序目录，请检查部署路径")
        return

    sys.path.insert(0, str(app_dir))
    db_path = app_dir / "data" / "chat.db"
    att_dir = app_dir / "data" / "attachments"

    try:
        if action == "snapshot":
            respond(True, data=collect_snapshot(app_dir, service_name))
            return

        if action == "create_user":
            raw_username = str(req.get("username") or "")
            password = str(req.get("password") or "")
            try:
                username = _validate_username(raw_username)
            except ValueError as exc:
                respond(False, error=str(exc))
                return
            if len(password) < 8:
                respond(False, error="密码长度至少需要 8 位")
                return
            from app.security import hash_password
            # L-1: 在获取 SQLite BEGIN IMMEDIATE 排他写锁前计算 Argon2id 哈希，避免阻塞线上业务写入
            pw_hash = hash_password(password)
            with db_tx(db_path, immediate=True) as conn:
                try:
                    conn.execute(
                        "INSERT INTO users (username, password_hash) VALUES (?, ?)",
                        (username, pw_hash),
                    )
                except sqlite3.IntegrityError:
                    respond(False, error=f"用户 {username} 已存在")
                    return
            respond(True, data=collect_snapshot(app_dir, service_name))
            return

        if action == "reset_password":
            from app.security import hash_password

            username = str(req.get("username") or "").strip()
            password = str(req.get("password") or "")
            revoke = req.get("revoke_sessions") is not False
            if len(password) < 8:
                respond(False, error="新密码长度至少需要 8 位")
                return
            # L-1: 在获取 SQLite BEGIN IMMEDIATE 排他写锁前计算 Argon2id 哈希
            pw_hash = hash_password(password)
            with db_tx(db_path, immediate=True) as conn:
                row = conn.execute(
                    "SELECT id FROM users WHERE username = ?",
                    (username,),
                ).fetchone()
                if row is None:
                    respond(False, error=f"用户 {username} 不存在")
                    return
                uid = int(row["id"])
                conn.execute(
                    "UPDATE users SET password_hash = ? WHERE id = ?",
                    (pw_hash, uid),
                )
                if revoke:
                    conn.execute("DELETE FROM sessions WHERE user_id = ?", (uid,))
                    enqueue_event(conn, "kick_user", {"user_id": uid, "username": username})
            respond(True, data=collect_snapshot(app_dir, service_name))
            return

        if action == "kick_user":
            username = str(req.get("username") or "").strip()
            revoke = req.get("revoke_tokens") is not False
            with db_tx(db_path, immediate=True) as conn:
                row = conn.execute(
                    "SELECT id FROM users WHERE username = ?",
                    (username,),
                ).fetchone()
                if row is None:
                    respond(False, error=f"用户 {username} 不存在")
                    return
                uid = int(row["id"])
                if revoke:
                    conn.execute("DELETE FROM sessions WHERE user_id = ?", (uid,))
                enqueue_event(conn, "kick_user", {"user_id": uid, "username": username})
            respond(True, data=collect_snapshot(app_dir, service_name))
            return

        if action == "delete_user":
            username = str(req.get("username") or "").strip()
            att_ids = []
            with db_tx(db_path, immediate=True) as conn:
                row = conn.execute(
                    "SELECT id FROM users WHERE username = ?",
                    (username,),
                ).fetchone()
                if row is None:
                    respond(False, error=f"用户 {username} 不存在")
                    return
                uid = int(row["id"])
                try:
                    att_ids = [
                        r["id"]
                        for r in conn.execute(
                            "SELECT id FROM attachments WHERE uploader_id = ? OR target_user_id = ?",
                            (uid, uid),
                        ).fetchall()
                    ]
                    conn.execute(
                        "DELETE FROM attachments WHERE uploader_id = ? OR target_user_id = ?",
                        (uid, uid),
                    )
                except sqlite3.OperationalError as exc:
                    if "no such column" not in str(exc).lower():
                        raise
                    att_ids = [
                        r["id"]
                        for r in conn.execute(
                            "SELECT id FROM attachments WHERE uploader_id = ?",
                            (uid,),
                        ).fetchall()
                    ]
                    conn.execute("DELETE FROM attachments WHERE uploader_id = ?", (uid,))
                conn.execute(
                    "DELETE FROM pending_messages WHERE to_user_id = ? OR from_user_id = ?",
                    (uid, uid),
                )
                conn.execute("DELETE FROM sessions WHERE user_id = ?", (uid,))
                conn.execute("DELETE FROM key_bundles WHERE user_id = ?", (uid,))
                for extra_tbl in ("one_time_prekeys", "one_time_kyber_prekeys"):
                    try:
                        conn.execute(f"DELETE FROM {extra_tbl} WHERE user_id = ?", (uid,))
                    except sqlite3.OperationalError as exc:
                        if "no such table" not in str(exc).lower():
                            raise
                try:
                    conn.execute(
                        "DELETE FROM user_contacts WHERE user_a = ? OR user_b = ?",
                        (uid, uid),
                    )
                except sqlite3.OperationalError as exc:
                    if "no such table" not in str(exc).lower():
                        raise
                try:
                    conn.execute(
                        "DELETE FROM user_message_edges WHERE sender_id = ? OR recipient_id = ?",
                        (uid, uid),
                    )
                except sqlite3.OperationalError as exc:
                    if "no such table" not in str(exc).lower():
                        raise
                conn.execute("DELETE FROM online_presence WHERE user_id = ?", (uid,))

                gids = {
                    r["group_id"]
                    for r in conn.execute(
                        "SELECT group_id FROM group_members WHERE user_id = ?",
                        (uid,),
                    ).fetchall()
                }
                gids.update(
                    r["id"]
                    for r in conn.execute(
                        "SELECT id FROM groups WHERE created_by = ?",
                        (uid,),
                    ).fetchall()
                )
                conn.execute("DELETE FROM group_members WHERE user_id = ?", (uid,))
                affected_groups = []
                for gid in gids:
                    remain = [
                        int(r["user_id"])
                        for r in conn.execute(
                            "SELECT user_id FROM group_members WHERE group_id = ? ORDER BY joined_at, user_id",
                            (gid,),
                        ).fetchall()
                    ]
                    if not remain:
                        try:
                            att_ids.extend(
                                r["id"]
                                for r in conn.execute(
                                    "SELECT id FROM attachments WHERE target_group_id = ?",
                                    (gid,),
                                ).fetchall()
                            )
                            conn.execute(
                                "DELETE FROM attachments WHERE target_group_id = ?",
                                (gid,),
                            )
                        except sqlite3.OperationalError as exc:
                            if "no such column" not in str(exc).lower():
                                raise
                        conn.execute("DELETE FROM pending_messages WHERE group_id = ?", (gid,))
                        conn.execute("DELETE FROM groups WHERE id = ?", (gid,))
                    else:
                        conn.execute(
                            "UPDATE groups SET created_by = ? WHERE id = ? AND created_by = ?",
                            (remain[0], gid, uid),
                        )
                        affected_groups.append({"group_id": gid, "member_ids": remain})

                conn.execute("DELETE FROM users WHERE id = ?", (uid,))
                enqueue_event(
                    conn,
                    "user_deleted",
                    {
                        "user_id": uid,
                        "username": username,
                        "affected_groups": affected_groups,
                    },
                )

            for aid in att_ids:
                try:
                    (att_dir / f"{aid}.bin").unlink(missing_ok=True)
                except OSError:
                    pass
            respond(True, data=collect_snapshot(app_dir, service_name))
            return

        if action == "set_features":
            show_users = req.get("show_users")
            show_online = req.get("show_online")
            force_screen = req.get("force_screen_security")
            force_ss = req.get("force_prevent_screenshot")
            force_sr = req.get("force_prevent_screen_recording")
            with db_tx(db_path, immediate=True) as conn:
                if isinstance(show_users, bool):
                    conn.execute(
                        """
                        INSERT INTO server_settings (key, value) VALUES ('show_users', ?)
                        ON CONFLICT(key) DO UPDATE SET value = excluded.value
                        """,
                        ("1" if show_users else "0",),
                    )
                if isinstance(show_online, bool):
                    conn.execute(
                        """
                        INSERT INTO server_settings (key, value) VALUES ('show_online', ?)
                        ON CONFLICT(key) DO UPDATE SET value = excluded.value
                        """,
                        ("1" if show_online else "0",),
                    )
                if isinstance(force_screen, bool):
                    if not isinstance(force_ss, bool):
                        force_ss = force_screen
                    if not isinstance(force_sr, bool):
                        force_sr = force_screen
                if isinstance(force_ss, bool):
                    conn.execute(
                        """
                        INSERT INTO server_settings (key, value) VALUES ('force_prevent_screenshot', ?)
                        ON CONFLICT(key) DO UPDATE SET value = excluded.value
                        """,
                        ("1" if force_ss else "0",),
                    )
                if isinstance(force_sr, bool):
                    conn.execute(
                        """
                        INSERT INTO server_settings (key, value) VALUES ('force_prevent_screen_recording', ?)
                        ON CONFLICT(key) DO UPDATE SET value = excluded.value
                        """,
                        ("1" if force_sr else "0",),
                    )
                cur = read_features(conn)
                conn.execute(
                    """
                    INSERT INTO server_settings (key, value) VALUES ('force_screen_security', ?)
                    ON CONFLICT(key) DO UPDATE SET value = excluded.value
                    """,
                    ("1" if (cur["force_prevent_screenshot"] and cur["force_prevent_screen_recording"]) else "0",),
                )
            respond(True, data=collect_snapshot(app_dir, service_name))
            return

        if action == "set_user_security":
            username = str(req.get("username") or "").strip()
            force_ss = req.get("force_prevent_screenshot")
            force_sr = req.get("force_prevent_screen_recording")
            with db_tx(db_path, immediate=True) as conn:
                row = conn.execute(
                    "SELECT id, force_prevent_screenshot, force_prevent_screen_recording FROM users WHERE username = ?",
                    (username,),
                ).fetchone()
                if row is None:
                    respond(False, error=f"用户 {username} 不存在")
                    return
                uid = int(row["id"])
                next_ss = force_ss if isinstance(force_ss, bool) else bool(row["force_prevent_screenshot"])
                next_sr = force_sr if isinstance(force_sr, bool) else bool(row["force_prevent_screen_recording"])
                conn.execute(
                    "UPDATE users SET force_prevent_screenshot = ?, force_prevent_screen_recording = ? WHERE id = ?",
                    (1 if next_ss else 0, 1 if next_sr else 0, uid),
                )
                enqueue_event(conn, "user_config_updated", {"user_id": uid, "username": username})
            respond(True, data=collect_snapshot(app_dir, service_name))
            return

        if action == "dissolve_group":
            gid = str(req.get("group_id") or "").strip()
            grp_att_ids = []
            with db_tx(db_path, immediate=True) as conn:
                g = conn.execute("SELECT id FROM groups WHERE id = ?", (gid,)).fetchone()
                if g is None:
                    respond(False, error="该群组不存在或已被解散")
                    return
                member_ids = [
                    int(r["user_id"])
                    for r in conn.execute(
                        "SELECT user_id FROM group_members WHERE group_id = ?",
                        (gid,),
                    ).fetchall()
                ]
                try:
                    grp_att_ids = [
                        r["id"]
                        for r in conn.execute(
                            "SELECT id FROM attachments WHERE target_group_id = ?",
                            (gid,),
                        ).fetchall()
                    ]
                    conn.execute(
                        "DELETE FROM attachments WHERE target_group_id = ?",
                        (gid,),
                    )
                except sqlite3.OperationalError as exc:
                    if "no such column" not in str(exc).lower():
                        raise
                conn.execute("DELETE FROM pending_messages WHERE group_id = ?", (gid,))
                conn.execute("DELETE FROM group_members WHERE group_id = ?", (gid,))
                conn.execute("DELETE FROM groups WHERE id = ?", (gid,))
                enqueue_event(
                    conn,
                    "group_dissolved",
                    {"group_id": gid, "member_ids": member_ids},
                )
            for aid in grp_att_ids:
                try:
                    (att_dir / f"{aid}.bin").unlink(missing_ok=True)
                except OSError:
                    pass
            respond(True, data=collect_snapshot(app_dir, service_name))
            return

        if action == "cleanup_storage":
            clear_all_pending = req.get("clear_all_pending") is True
            clear_all_attachments = req.get("clear_all_attachments") is True
            now_iso = datetime.now(timezone.utc).isoformat()
            removed_att_ids = []
            with db_tx(db_path, immediate=True) as conn:
                removed_sess = conn.execute(
                    "DELETE FROM sessions WHERE expires_at < ?",
                    (now_iso,),
                ).rowcount
                if clear_all_pending:
                    removed_pm = conn.execute("DELETE FROM pending_messages").rowcount
                else:
                    removed_pm = conn.execute(
                        "DELETE FROM pending_messages WHERE created_at < datetime('now', '-7 days')"
                    ).rowcount

                if clear_all_attachments:
                    rows = conn.execute("SELECT id FROM attachments").fetchall()
                else:
                    rows = conn.execute(
                        "SELECT id FROM attachments WHERE created_at < datetime('now', '-7 days')"
                    ).fetchall()
                removed_att_ids = [r["id"] for r in rows]
                if removed_att_ids:
                    conn.executemany(
                        "DELETE FROM attachments WHERE id = ?",
                        [(i,) for i in removed_att_ids],
                    )
                valid_ids = {
                    r["id"] for r in conn.execute("SELECT id FROM attachments").fetchall()
                }

            for aid in removed_att_ids:
                try:
                    (att_dir / f"{aid}.bin").unlink(missing_ok=True)
                except OSError:
                    pass

            orphan_files = 0
            if att_dir.is_dir():
                now_ts = time.time()
                grace_seconds = 600.0
                for pattern in ("*.bin", "*.tmp"):
                    for f in att_dir.glob(pattern):
                        if pattern == "*.bin" and f.stem in valid_ids:
                            continue
                        try:
                            if now_ts - f.stat().st_mtime < grace_seconds:
                                continue
                            f.unlink(missing_ok=True)
                            orphan_files += 1
                        except OSError:
                            pass

            snap = collect_snapshot(app_dir, service_name)
            snap["cleanup_summary"] = {
                "removed_sessions": int(removed_sess),
                "removed_pending": int(removed_pm),
                "removed_attachments": len(removed_att_ids),
                "removed_orphan_files": orphan_files,
                "removed_orphans": orphan_files,
            }
            respond(True, data=snap)
            return

        if action == "prepare_backup":
            bak_dir = app_dir / "data" / ".backups"
            bak_dir.mkdir(parents=True, exist_ok=True)
            try:
                # M-12: 允许 chat 组内非 root 管理员写入临时备份与锁文件，同时隔离其他用户
                os.chmod(str(bak_dir), 0o770)
            except OSError:
                pass
            # 多个管理端可能同时请求快照，串行执行清理与创建（显式以 0o660 权限建锁文件供 chat 组共用）。
            import fcntl
            lock_path = bak_dir / ".prepare.lock"
            lock_fd = os.open(
                str(lock_path),
                os.O_CREAT | os.O_APPEND | os.O_WRONLY,
                0o660,
            )
            try:
                if hasattr(os, "fchmod"):
                    try:
                        os.fchmod(lock_fd, 0o660)
                    except OSError:
                        pass
            except Exception:
                os.close(lock_fd)
                raise
            with os.fdopen(lock_fd, "a") as backup_lock:
                fcntl.flock(backup_lock, fcntl.LOCK_EX)
                # 清扫 1 小时前残留的历史临时快照
                now_ts = time.time()
                snapshots = []
                for old in bak_dir.glob("chat_backup_*.db"):
                    try:
                        snapshots.append((old.stat().st_mtime, old))
                    except FileNotFoundError:
                        continue
                for index, (modified, old) in enumerate(sorted(snapshots, reverse=True)):
                    try:
                        if index >= 4 or now_ts - modified > 3600.0:
                            old.unlink(missing_ok=True)
                    except OSError:
                        pass
                tmp_file = bak_dir / f"chat_backup_{uuid.uuid4().hex}.db"
                try:
                    # 先以 0o640 原子建文件，杜绝备份期间出现短暂 0o644 全局可读窗口
                    fd = os.open(
                        str(tmp_file),
                        os.O_CREAT | os.O_EXCL | os.O_WRONLY,
                        0o640,
                    )
                    try:
                        if hasattr(os, "fchmod"):
                            try:
                                os.fchmod(fd, 0o640)
                            except OSError:
                                pass
                    finally:
                        os.close(fd)
                    # 只读模式打开源库（使用 Path.as_uri 正确编码路径字符），避免争抢写锁及非 root 只读用户失败
                    with closing(
                        sqlite3.connect(
                            f"{db_path.resolve().as_uri()}?mode=ro",
                            uri=True,
                            timeout=10.0,
                        )
                    ) as src:
                        with closing(sqlite3.connect(str(tmp_file))) as dst:
                            src.backup(dst)
                    try:
                        os.chmod(str(tmp_file), 0o640)
                    except OSError:
                        pass
                except BaseException:
                    try:
                        tmp_file.unlink(missing_ok=True)
                    except OSError:
                        pass
                    raise
            respond(
                True,
                data={
                    "remote_path": str(tmp_file),
                    "size": tmp_file.stat().st_size,
                },
            )
            return

        respond(False, error=f"未知管理操作: {action}")
    except Exception as exc:
        respond(False, error=f"服务端执行异常: {exc}")


if __name__ == "__main__":
    main()
''';
