"""管理员脚本：账号管理、功能开关、群组与存储维护、在线数据库备份及管理端 stdin JSON 接口。

用法:
    # 1. 账号管理
    python manage.py create_user <用户名> [--password 密码 | --password-stdin]
    python manage.py list_users
    python manage.py reset_password <用户名> [--password 新密码 | --password-stdin] [--keep-sessions]
    python manage.py kick_user <用户名> [--keep-tokens]
    python manage.py delete_user <用户名> [--yes]

    # 2. 功能与强制屏幕保护开关（独立控制，无需重启服务即时生效）
    python manage.py config
    python manage.py config --show-users on|off
    python manage.py config --show-online on|off
    python manage.py config --force-prevent-screenshot on|off
    python manage.py config --force-prevent-screen-recording on|off
    python manage.py config --force-screen-security on|off
    python manage.py user_security <用户名> [--force-prevent-screenshot on|off] [--force-prevent-screen-recording on|off]

    # 3. 群组与存储管理
    python manage.py list_groups
    python manage.py dissolve_group <群组ID> [--yes]
    python manage.py storage
    python manage.py cleanup [--all-pending] [--all-attachments]

    # 4. 在线安全备份数据库
    python manage.py backup <输出文件路径>

    # 5. 管理端程序化 JSON 接口（从 stdin 读取单行 JSON，杜绝命令行泄露敏感参数）
    python manage.py admin-json
"""
import argparse
import getpass
import json
import os
import platform
import shutil
import sqlite3
import subprocess
import sys
import unicodedata
import uuid
from datetime import datetime, timezone
from pathlib import Path

from app.db import (
    ATTACHMENTS_DIR,
    DATA_DIR,
    DB_PATH,
    backup_database,
    cleanup_expired_attachments,
    cleanup_expired_sessions,
    cleanup_pending_messages,
    delete_user_cascade,
    dissolve_group_by_id,
    enqueue_admin_event,
    get_conn,
    get_effective_server_features_for_user,
    get_server_features,
    init_db,
    kick_user_sessions,
    set_server_features,
    set_user_screen_security,
)
from app.security import hash_password

MIN_PASSWORD_LEN = 8


def _parse_toggle(val: str) -> bool:
    v = val.strip().lower()
    if v in ("on", "true", "1", "yes", "enable", "enabled"):
        return True
    if v in ("off", "false", "0", "no", "disable", "disabled"):
        return False
    raise argparse.ArgumentTypeError(f"无效开关值 '{val}'，请使用 on 或 off")


def _format_bytes(num_bytes: int) -> str:
    if num_bytes < 1024:
        return f"{num_bytes} B"
    if num_bytes < 1024 * 1024:
        return f"{num_bytes / 1024:.1f} KB"
    return f"{num_bytes / (1024 * 1024):.2f} MB"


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


def create_user(username: str, password: str | None) -> None:
    init_db()
    try:
        username = _validate_username(username)
    except ValueError as exc:
        print(f"{exc}，已取消。")
        sys.exit(1)
    if password is None:
        password = getpass.getpass(f"为 {username} 设置密码: ")
        confirm = getpass.getpass("再次输入确认: ")
        if password != confirm:
            print("两次输入不一致，已取消。")
            sys.exit(1)
    if len(password) < MIN_PASSWORD_LEN:
        print(f"密码至少 {MIN_PASSWORD_LEN} 位，已取消。")
        sys.exit(1)
    with get_conn() as conn:
        try:
            conn.execute(
                "INSERT INTO users (username, password_hash) VALUES (?, ?)",
                (username, hash_password(password)),
            )
        except sqlite3.IntegrityError:
            print(f"用户 {username} 已存在。")
            sys.exit(1)
    print(f"用户 {username} 创建成功。")


def list_users() -> None:
    init_db()
    now_iso = datetime.now(timezone.utc).isoformat()
    with get_conn() as conn:
        rows = conn.execute(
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
    if not rows:
        print("当前暂无任何用户。")
        return
    print(f"共 {len(rows)} 位用户：")
    for r in rows:
        status = f"在线(自 {r['online_since']})" if r["online_since"] else "离线"
        keys = "已上传公钥" if r["has_keys"] else "未初始化公钥"
        flags: list[str] = []
        if r["force_prevent_screenshot"]:
            flags.append("禁截屏")
        if r["force_prevent_screen_recording"]:
            flags.append("禁录屏")
        sec_str = f" | 单独强制:{'+'.join(flags)}" if flags else ""
        print(
            f"  [{r['id']}] {r['username']} | {status} | 有效会话:{r['active_sessions']} | "
            f"待收离线:{r['pending_count']} | {keys}{sec_str} | 创建于 {r['created_at']}"
        )


def reset_user_password(
    username: str,
    password: str | None,
    *,
    revoke_sessions: bool = True,
) -> None:
    init_db()
    target = username.strip()
    if password is None:
        password = getpass.getpass(f"为 {target} 设置新密码: ")
        confirm = getpass.getpass("再次输入确认: ")
        if password != confirm:
            print("两次输入不一致，已取消。")
            sys.exit(1)
    if len(password) < MIN_PASSWORD_LEN:
        print(f"新密码至少 {MIN_PASSWORD_LEN} 位，已取消。")
        sys.exit(1)

    with get_conn() as conn:
        row = conn.execute(
            "SELECT id FROM users WHERE username = ?",
            (target,),
        ).fetchone()
        if row is None:
            print(f"用户 {target} 不存在。")
            sys.exit(1)
        uid = int(row["id"])
        conn.execute(
            "UPDATE users SET password_hash = ? WHERE id = ?",
            (hash_password(password), uid),
        )
        if revoke_sessions:
            conn.execute("DELETE FROM sessions WHERE user_id = ?", (uid,))
            enqueue_admin_event(
                "kick_user",
                {"user_id": uid, "username": target},
                conn=conn,
            )

    suffix = "（已吊销旧会话并强制下线）" if revoke_sessions else "（保留现有登录会话）"
    print(f"用户 {target} 密码已重置{suffix}。")


def kick_user(username: str, *, revoke_tokens: bool = True) -> None:
    init_db()
    try:
        res = kick_user_sessions(username, revoke_tokens=revoke_tokens)
    except ValueError as e:
        print(str(e))
        sys.exit(1)
    print(
        f"已向用户 {res['username']} 发送强制下线指令（吊销会话数：{res['revoked_sessions']}）。"
    )


def delete_user(username: str, *, assume_yes: bool = False) -> None:
    init_db()
    target = username.strip()
    if not assume_yes:
        ans = input(f"确认彻底删除用户 '{target}' 及其所有关联数据吗？[y/N]: ").strip().lower()
        if ans not in ("y", "yes"):
            print("已取消。")
            return
    try:
        res = delete_user_cascade(target)
    except ValueError as e:
        print(str(e))
        sys.exit(1)
    print(
        f"已删除用户 {res['username']}（清理附件 {res['removed_attachments']} 个，更新关联群组 {res['updated_groups']} 个）。"
    )


def manage_config(
    show_users: bool | None,
    show_online: bool | None,
    force_screen_security: bool | None = None,
    force_prevent_screenshot: bool | None = None,
    force_prevent_screen_recording: bool | None = None,
) -> None:
    init_db()
    if (
        show_users is None
        and show_online is None
        and force_screen_security is None
        and force_prevent_screenshot is None
        and force_prevent_screen_recording is None
    ):
        features = get_server_features()
        print("当前服务器功能设置：")
    else:
        features = set_server_features(
            show_users=show_users,
            show_online=show_online,
            force_screen_security=force_screen_security,
            force_prevent_screenshot=force_prevent_screenshot,
            force_prevent_screen_recording=force_prevent_screen_recording,
        )
        print("服务器功能设置已更新（运行中的服务端将自动同步生效）：")

    users_label = "开启 (on)" if features["show_users"] else "关闭 (off)"
    online_label = "开启 (on)" if features["show_online"] else "关闭 (off)"
    ss_label = "开启 (on)" if features["force_prevent_screenshot"] else "关闭 (off)"
    sr_label = "开启 (on)" if features["force_prevent_screen_recording"] else "关闭 (off)"
    print(f"  - 显示服务器内人员 (show_users)                    : {users_label}")
    print(f"  - 显示在线状态     (show_online)                   : {online_label}")
    print(f"  - 强制禁止截屏     (force_prevent_screenshot)      : {ss_label}")
    print(f"  - 强制禁止录屏     (force_prevent_screen_recording): {sr_label}")


def manage_user_security(
    username: str,
    force_prevent_screenshot: bool | None = None,
    force_prevent_screen_recording: bool | None = None,
) -> None:
    init_db()
    target = username.strip()
    if force_prevent_screenshot is None and force_prevent_screen_recording is None:
        with get_conn() as conn:
            row = conn.execute(
                "SELECT id, force_prevent_screenshot, force_prevent_screen_recording FROM users WHERE username = ?",
                (target,),
            ).fetchone()
            if row is None:
                print(f"用户 {target} 不存在。")
                sys.exit(1)
            eff = get_effective_server_features_for_user(int(row["id"]), conn=conn)
            u_ss = bool(row["force_prevent_screenshot"])
            u_sr = bool(row["force_prevent_screen_recording"])
        print(f"用户 {target} 当前屏幕保护策略：")
    else:
        try:
            res = set_user_screen_security(
                target,
                force_prevent_screenshot=force_prevent_screenshot,
                force_prevent_screen_recording=force_prevent_screen_recording,
            )
        except ValueError as e:
            print(str(e))
            sys.exit(1)
        u_ss = res["force_prevent_screenshot"]
        u_sr = res["force_prevent_screen_recording"]
        eff = res["effective"]
        print(f"用户 {target} 的单独屏幕保护策略已更新（在线客户端约 2 秒内自动同步生效）：")

    print(
        f"  - 单用户强制禁止截屏 : {'开启 (on)' if u_ss else '关闭 (off)'} "
        f"（叠加全局后实际生效：{'开启' if eff['force_prevent_screenshot'] else '关闭'}）"
    )
    print(
        f"  - 单用户强制禁止录屏 : {'开启 (on)' if u_sr else '关闭 (off)'} "
        f"（叠加全局后实际生效：{'开启' if eff['force_prevent_screen_recording'] else '关闭'}）"
    )


def list_groups() -> None:
    init_db()
    with get_conn() as conn:
        groups = conn.execute(
            """
            SELECT g.id, g.name, g.created_at, u.username AS creator
            FROM groups g
            JOIN users u ON u.id = g.created_by
            ORDER BY g.created_at DESC
            """
        ).fetchall()
        if not groups:
            print("当前暂无任何群组。")
            return
        print(f"共 {len(groups)} 个群组：")
        for g in groups:
            members = [
                r["username"]
                for r in conn.execute(
                    """
                    SELECT u.username
                    FROM group_members gm JOIN users u ON u.id = gm.user_id
                    WHERE gm.group_id = ?
                    ORDER BY gm.joined_at, u.username
                    """,
                    (g["id"],),
                ).fetchall()
            ]
            pending_cnt = conn.execute(
                "SELECT COUNT(*) FROM pending_messages WHERE group_id = ?",
                (g["id"],),
            ).fetchone()[0]
            print(
                f"  [{g['id']}] {g['name']} | 创建者:{g['creator']} | "
                f"成员({len(members)}): {', '.join(members)} | 待投递密文:{pending_cnt} | 创建于 {g['created_at']}"
            )


def dissolve_group(group_id: str, *, assume_yes: bool = False) -> None:
    init_db()
    gid = group_id.strip()
    if not assume_yes:
        ans = input(f"确认强制解散群组 '{gid}' 吗？[y/N]: ").strip().lower()
        if ans not in ("y", "yes"):
            print("已取消。")
            return
    try:
        res = dissolve_group_by_id(gid)
    except ValueError as e:
        print(str(e))
        sys.exit(1)
    print(
        f"已解散群组「{res['name']}」({res['group_id']})，清理离线密文 {res['cleared_pending']} 条。"
    )


def show_storage() -> None:
    init_db()
    with get_conn() as conn:
        pm_row = conn.execute(
            "SELECT COUNT(*) AS cnt, COALESCE(SUM(LENGTH(ciphertext)), 0) AS bytes FROM pending_messages"
        ).fetchone()
        att_row = conn.execute(
            "SELECT COUNT(*) AS cnt, COALESCE(SUM(size), 0) AS bytes FROM attachments"
        ).fetchone()
        sess_cnt = conn.execute("SELECT COUNT(*) FROM sessions").fetchone()[0]

    db_bytes = 0
    for suffix in ("", "-wal", "-shm"):
        p = Path(f"{DB_PATH}{suffix}")
        if p.is_file():
            db_bytes += p.stat().st_size

    disk_att_bytes = 0
    disk_att_files = 0
    if ATTACHMENTS_DIR.is_dir():
        for f in ATTACHMENTS_DIR.glob("*.bin"):
            if f.is_file():
                disk_att_files += 1
                disk_att_bytes += f.stat().st_size

    print("服务器存储与队列统计：")
    print(f"  - SQLite 数据库文件占用 : {_format_bytes(db_bytes)} ({DB_PATH})")
    print(f"  - 登录会话记录数        : {sess_cnt}")
    print(
        f"  - 待投递离线密文队列    : {pm_row['cnt']} 条 ({_format_bytes(int(pm_row['bytes']))})"
    )
    print(
        f"  - 加密附件暂存记录/文件 : 数据库 {att_row['cnt']} 条 ({_format_bytes(int(att_row['bytes']))}) / "
        f"磁盘 {disk_att_files} 个 ({_format_bytes(disk_att_bytes)})"
    )


def _perform_cleanup_counts(
    *,
    clear_all_pending: bool = False,
    clear_all_attachments: bool = False,
) -> dict[str, int]:
    init_db()
    removed_sess = cleanup_expired_sessions()
    if clear_all_attachments:
        with get_conn() as conn:
            att_rows = conn.execute("SELECT id FROM attachments").fetchall()
            removed_att = conn.execute("DELETE FROM attachments").rowcount
        for r in att_rows:
            try:
                (ATTACHMENTS_DIR / f"{r['id']}.bin").unlink(missing_ok=True)
            except OSError:
                pass
    else:
        removed_att = cleanup_expired_attachments()
    if clear_all_pending:
        with get_conn() as conn:
            removed_pm = conn.execute("DELETE FROM pending_messages").rowcount
    else:
        removed_pm = cleanup_pending_messages()

    orphan_files = 0
    if ATTACHMENTS_DIR.is_dir():
        import time as _time
        now_ts = _time.time()
        grace_seconds = 600.0  # 10 分钟宽限期，防止误删正在流式上传中的临时/新落盘文件
        with get_conn() as conn:
            valid_ids = {
                r["id"] for r in conn.execute("SELECT id FROM attachments").fetchall()
            }
        for pattern in ("*.bin", "*.tmp"):
            for f in ATTACHMENTS_DIR.glob(pattern):
                if pattern == "*.bin" and f.stem in valid_ids:
                    continue
                try:
                    if now_ts - f.stat().st_mtime < grace_seconds:
                        continue
                    f.unlink(missing_ok=True)
                    orphan_files += 1
                except OSError:
                    pass
    return {
        "removed_sessions": int(removed_sess),
        "removed_pending": int(removed_pm),
        "removed_attachments": int(removed_att),
        "removed_orphan_files": int(orphan_files),
    }


def run_cleanup(
    *,
    clear_all_pending: bool = False,
    clear_all_attachments: bool = False,
) -> None:
    counts = _perform_cleanup_counts(
        clear_all_pending=clear_all_pending,
        clear_all_attachments=clear_all_attachments,
    )
    print(
        f"清理完成：过期会话 {counts['removed_sessions']} 条，"
        f"离线密文 {counts['removed_pending']} 条，"
        f"清理附件 {counts['removed_attachments']} 个，"
        f"孤立附件文件 {counts['removed_orphan_files']} 个。"
    )


def run_backup(output_path: str) -> None:
    init_db()
    dest = Path(output_path).expanduser().resolve()
    size = backup_database(dest)
    print(f"数据库备份成功：{dest} ({_format_bytes(size)})")


# ---------- Windows SSH 管理端统一的 stdin JSON 接口（与 db.py 零漂移共享逻辑） ----------

def _read_os_pretty_name() -> str:
    os_rel = Path("/etc/os-release")
    if os_rel.is_file():
        for line in os_rel.read_text(encoding="utf-8", errors="ignore").splitlines():
            if line.startswith("PRETTY_NAME="):
                return line.split("=", 1)[1].strip().strip('"')
    return platform.platform()


def _read_uptime_and_mem() -> tuple[str, str, int, int]:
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


def _check_systemd_unit(unit: str) -> tuple[bool, str, str]:
    try:
        p = subprocess.run(
            [
                "systemctl",
                "show",
                unit,
                "--property=ActiveState,SubState,ActiveEnterTimestamp",
            ],
            capture_output=True,
            text=True,
            timeout=4,
        )
        props: dict[str, str] = {}
        for line in p.stdout.splitlines():
            if "=" in line:
                k, v = line.split("=", 1)
                props[k.strip()] = v.strip()
        state = props.get("ActiveState", "unknown")
        sub = props.get("SubState", "")
        since = props.get("ActiveEnterTimestamp", "")
        return state == "active", (f"{state} ({sub})" if sub else state), since
    except Exception:
        return False, "unknown", ""


def _collect_admin_snapshot(service_name: str) -> dict:
    init_db()
    now_iso = datetime.now(timezone.utc).isoformat()
    with get_conn() as conn:
        features = get_server_features(conn)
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
        p = Path(f"{DB_PATH}{suffix}")
        if p.is_file():
            db_bytes += p.stat().st_size

    disk_files = 0
    disk_bytes = 0
    if ATTACHMENTS_DIR.is_dir():
        for f in ATTACHMENTS_DIR.glob("*.bin"):
            if f.is_file():
                disk_files += 1
                disk_bytes += f.stat().st_size

    disk_used, disk_total = 0, 0
    try:
        du = shutil.disk_usage(str(DATA_DIR if DATA_DIR.exists() else Path("/")))
        disk_total = int(du.total)
        disk_used = int(du.used)
    except Exception:
        pass

    uptime_text, load_avg, mem_used, mem_total = _read_uptime_and_mem()
    unit_name = service_name if service_name.endswith(".service") else f"{service_name}.service"
    chat_active, chat_status, chat_since = _check_systemd_unit(unit_name)
    nginx_active, nginx_status, _ = _check_systemd_unit("nginx.service")

    return {
        "overview": {
            "hostname": platform.node() or "-",
            "os_pretty_name": _read_os_pretty_name(),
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
            "live_features_supported": True,
        },
        "features": features,
        "users": users,
        "groups": groups,
        "storage": {
            "db_path": str(DB_PATH),
            "db_bytes": db_bytes,
            "session_count": int(sess_total),
            "expired_session_count": int(sess_expired),
            "pending_count": int(pm_stat["cnt"]),
            "pending_bytes": int(pm_stat["bytes"]),
            "attachment_count": int(att_stat["cnt"]),
            "attachment_db_bytes": int(att_stat["bytes"]),
            "attachment_disk_files": disk_files,
            "attachment_disk_bytes": disk_bytes,
        },
    }


def _json_respond(ok: bool, data=None, error: str | None = None) -> None:
    out: dict = {"ok": ok}
    if data is not None:
        out["data"] = data
    if error is not None:
        out["error"] = error
    sys.stdout.write(json.dumps(out, ensure_ascii=False))
    sys.stdout.flush()


def handle_admin_json_request(req: dict) -> dict:
    """处理一条来自 stdin 的管理 JSON 请求并返回 data 字典（失败抛 ValueError）。"""
    init_db()
    action = str(req.get("action") or "").strip()
    service_name = str(req.get("service_name") or "chat").strip() or "chat"

    if action == "snapshot":
        return _collect_admin_snapshot(service_name)

    if action == "create_user":
        uname = _validate_username(str(req.get("username") or ""))
        pwd = str(req.get("password") or "")
        if len(pwd) < MIN_PASSWORD_LEN:
            raise ValueError(f"密码长度至少 {MIN_PASSWORD_LEN} 位")
        with get_conn() as conn:
            try:
                conn.execute(
                    "INSERT INTO users (username, password_hash) VALUES (?, ?)",
                    (uname, hash_password(pwd)),
                )
            except sqlite3.IntegrityError:
                raise ValueError(f"用户 {uname} 已存在")
        return {"username": uname}

    if action == "reset_password":
        uname = str(req.get("username") or "").strip()
        pwd = str(req.get("password") or "")
        revoke = req.get("revoke_sessions") is not False
        if not uname:
            raise ValueError("用户名不能为空")
        if len(pwd) < MIN_PASSWORD_LEN:
            raise ValueError(f"新密码长度至少 {MIN_PASSWORD_LEN} 位")
        with get_conn() as conn:
            row = conn.execute(
                "SELECT id FROM users WHERE username = ?",
                (uname,),
            ).fetchone()
            if row is None:
                raise ValueError(f"用户 {uname} 不存在")
            uid = int(row["id"])
            conn.execute(
                "UPDATE users SET password_hash = ? WHERE id = ?",
                (hash_password(pwd), uid),
            )
            revoked = 0
            if revoke:
                revoked = conn.execute(
                    "DELETE FROM sessions WHERE user_id = ?",
                    (uid,),
                ).rowcount
                enqueue_admin_event(
                    "kick_user",
                    {"user_id": uid, "username": uname},
                    conn=conn,
                )
        return {"username": uname, "revoked_sessions": int(revoked)}

    if action == "kick_user":
        uname = str(req.get("username") or "").strip()
        revoke = req.get("revoke_tokens") is not False
        return kick_user_sessions(uname, revoke_tokens=revoke)

    if action == "delete_user":
        uname = str(req.get("username") or "").strip()
        return delete_user_cascade(uname)

    if action == "set_features":
        su = req.get("show_users")
        so = req.get("show_online")
        fs = req.get("force_screen_security")
        fss = req.get("force_prevent_screenshot")
        fsr = req.get("force_prevent_screen_recording")
        return set_server_features(
            show_users=bool(su) if isinstance(su, bool) else None,
            show_online=bool(so) if isinstance(so, bool) else None,
            force_screen_security=bool(fs) if isinstance(fs, bool) else None,
            force_prevent_screenshot=bool(fss) if isinstance(fss, bool) else None,
            force_prevent_screen_recording=bool(fsr) if isinstance(fsr, bool) else None,
        )

    if action == "set_user_security":
        uname = str(req.get("username") or "").strip()
        fss = req.get("force_prevent_screenshot")
        fsr = req.get("force_prevent_screen_recording")
        return set_user_screen_security(
            uname,
            force_prevent_screenshot=bool(fss) if isinstance(fss, bool) else None,
            force_prevent_screen_recording=bool(fsr) if isinstance(fsr, bool) else None,
        )

    if action == "dissolve_group":
        gid = str(req.get("group_id") or "").strip()
        return dissolve_group_by_id(gid)

    if action == "cleanup_storage":
        clear_all = req.get("clear_all_pending") is True
        clear_all_att = req.get("clear_all_attachments") is True
        return _perform_cleanup_counts(
            clear_all_pending=clear_all,
            clear_all_attachments=clear_all_att,
        )

    if action == "prepare_backup":
        backup_dir = DATA_DIR / ".backups"
        backup_dir.mkdir(parents=True, exist_ok=True)
        try:
            os.chmod(backup_dir, 0o750)
        except OSError:
            pass
        out_file = backup_dir / f"chat_backup_{uuid.uuid4().hex}.db"
        size = backup_database(out_file)
        try:
            os.chmod(out_file, 0o640)
        except OSError:
            pass
        # 仅保留最近 5 份临时备份，避免反复备份占满磁盘
        try:
            existing = sorted(
                backup_dir.glob("chat_backup_*.db"),
                key=lambda p: p.stat().st_mtime,
                reverse=True,
            )
            for old_bak in existing[5:]:
                try:
                    old_bak.unlink(missing_ok=True)
                except OSError:
                    pass
        except OSError:
            pass
        return {"remote_path": out_file.as_posix(), "size": int(size)}

    raise ValueError(f"未知管理指令: {action}")


def run_admin_json() -> None:
    raw = sys.stdin.read().strip()
    if not raw:
        _json_respond(False, error="未从标准输入收到 JSON 请求")
        return
    try:
        req = json.loads(raw)
        if not isinstance(req, dict):
            raise ValueError("请求格式必须为 JSON 对象")
        data = handle_admin_json_request(req)
        _json_respond(True, data=data)
    except ValueError as e:
        _json_respond(False, error=str(e))
    except Exception as e:
        _json_respond(False, error=f"服务端执行管理指令失败: {e}")


def main() -> None:
    parser = argparse.ArgumentParser(description="E2EE App 服务端管理员工具")
    subparsers = parser.add_subparsers(dest="command")

    p_create = subparsers.add_parser("create_user", help="创建新用户账号")
    p_create.add_argument("username", help="用户名")
    p_create.add_argument("--password", default=None, help="密码（不提供则交互输入）")
    p_create.add_argument(
        "--password-stdin",
        action="store_true",
        help="从标准输入读取密码（避免密码暴露在进程命令行参数中）",
    )

    subparsers.add_parser("list_users", help="列出服务器上的所有用户与在线状态")

    p_reset = subparsers.add_parser("reset_password", help="修改/重置用户密码")
    p_reset.add_argument("username", help="用户名")
    p_reset.add_argument("--password", default=None, help="新密码（不提供则交互输入）")
    p_reset.add_argument(
        "--password-stdin",
        action="store_true",
        help="从标准输入读取新密码（避免密码暴露在进程命令行参数中）",
    )
    p_reset.add_argument(
        "--keep-sessions",
        action="store_true",
        help="保留该用户现有登录令牌（默认重置密码时吊销所有旧会话并踢下线）",
    )

    p_kick = subparsers.add_parser("kick_user", help="强制将用户踢下线")
    p_kick.add_argument("username", help="用户名")
    p_kick.add_argument(
        "--keep-tokens",
        action="store_true",
        help="仅断开当前在线连接而不吊销登录令牌（默认同时吊销所有令牌）",
    )

    p_del = subparsers.add_parser("delete_user", help="彻底删除用户账号及关联数据")
    p_del.add_argument("username", help="用户名")
    p_del.add_argument("--yes", action="store_true", help="跳过交互确认")

    p_cfg = subparsers.add_parser(
        "config",
        help="查看或独立设置「显示服务器内人员」与「显示在线状态」开关",
    )
    p_cfg.add_argument(
        "--show-users",
        type=_parse_toggle,
        default=None,
        metavar="on|off",
        help="是否允许客户端查看服务器内成员列表（on 或 off）",
    )
    p_cfg.add_argument(
        "--show-online",
        type=_parse_toggle,
        default=None,
        metavar="on|off",
        help="是否允许客户端查看成员在线状态（on 或 off）",
    )
    p_cfg.add_argument(
        "--force-screen-security",
        type=_parse_toggle,
        default=None,
        metavar="on|off",
        help="（兼容项）同时开启或关闭强制禁止截屏与录屏",
    )
    p_cfg.add_argument(
        "--force-prevent-screenshot",
        type=_parse_toggle,
        default=None,
        metavar="on|off",
        help="是否强制客户端开启禁止截屏（on 或 off，开启后用户不可手动关闭，除非更换服务器）",
    )
    p_cfg.add_argument(
        "--force-prevent-screen-recording",
        type=_parse_toggle,
        default=None,
        metavar="on|off",
        help="是否强制客户端开启禁止录屏（on 或 off，开启后用户不可手动关闭，除非更换服务器）",
    )

    p_usec = subparsers.add_parser(
        "user_security",
        help="查看或独立设置单个用户的「强制禁止截屏 / 强制禁止录屏」策略",
    )
    p_usec.add_argument("username", help="用户名")
    p_usec.add_argument(
        "--force-prevent-screenshot",
        type=_parse_toggle,
        default=None,
        metavar="on|off",
        help="是否单独强制该用户禁止截屏（on 或 off）",
    )
    p_usec.add_argument(
        "--force-prevent-screen-recording",
        type=_parse_toggle,
        default=None,
        metavar="on|off",
        help="是否单独强制该用户禁止录屏（on 或 off）",
    )

    subparsers.add_parser("list_groups", help="列出所有群组及成员")

    p_dissolve = subparsers.add_parser("dissolve_group", help="强制解散指定群组")
    p_dissolve.add_argument("group_id", help="群组 ID")
    p_dissolve.add_argument("--yes", action="store_true", help="跳过交互确认")

    subparsers.add_parser("storage", help="查看数据库、离线密文队列与加密附件存储统计")

    p_clean = subparsers.add_parser("cleanup", help="清理过期会话、离线密文与加密附件")
    p_clean.add_argument(
        "--all-pending",
        action="store_true",
        help="同时清空所有尚未投递的离线密文（默认仅清理超过 7 天保留期的密文）",
    )
    p_clean.add_argument(
        "--all-attachments",
        action="store_true",
        help="同时清空所有加密附件暂存（默认仅清理超过 7 天保留期的附件）",
    )

    p_bak = subparsers.add_parser("backup", help="在线安全备份 SQLite 数据库到指定文件")
    p_bak.add_argument("output", help="备份输出文件路径")

    subparsers.add_parser(
        "admin-json",
        help="从 stdin 读取单条管理 JSON 指令并输出 JSON 结果（供 SSH 管理端调用）",
    )

    args = parser.parse_args()
    if args.command == "create_user":
        pwd = sys.stdin.readline().rstrip("\r\n") if args.password_stdin else args.password
        create_user(args.username, pwd)
    elif args.command == "list_users":
        list_users()
    elif args.command == "reset_password":
        pwd = sys.stdin.readline().rstrip("\r\n") if args.password_stdin else args.password
        reset_user_password(
            args.username,
            pwd,
            revoke_sessions=not args.keep_sessions,
        )
    elif args.command == "kick_user":
        kick_user(args.username, revoke_tokens=not args.keep_tokens)
    elif args.command == "delete_user":
        delete_user(args.username, assume_yes=args.yes)
    elif args.command == "config":
        manage_config(
            args.show_users,
            args.show_online,
            args.force_screen_security,
            args.force_prevent_screenshot,
            args.force_prevent_screen_recording,
        )
    elif args.command == "user_security":
        manage_user_security(
            args.username,
            args.force_prevent_screenshot,
            args.force_prevent_screen_recording,
        )
    elif args.command == "list_groups":
        list_groups()
    elif args.command == "dissolve_group":
        dissolve_group(args.group_id, assume_yes=args.yes)
    elif args.command == "storage":
        show_storage()
    elif args.command == "cleanup":
        run_cleanup(
            clear_all_pending=args.all_pending,
            clear_all_attachments=args.all_attachments,
        )
    elif args.command == "backup":
        run_backup(args.output)
    elif args.command == "admin-json":
        run_admin_json()
    else:
        parser.print_help()
        sys.exit(1)


if __name__ == "__main__":
    main()
