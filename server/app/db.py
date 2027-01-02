"""数据库连接、表结构迁移、多一次性预钥池与管理事务操作（SQLite 单文件）。"""
import base64
import json
import os
import re
import sqlite3
import uuid
from contextlib import closing, contextmanager
from datetime import datetime, timezone
from pathlib import Path

_SAFE_SQLITE_IDENT_RE = re.compile(r"^[A-Za-z0-9_]+$")

BASE_DIR = Path(__file__).resolve().parent.parent
DATA_DIR = BASE_DIR / "data"
DB_PATH = DATA_DIR / "chat.db"
ATTACHMENTS_DIR = DATA_DIR / "attachments"

# 未投递密文与加密附件的保留天数，超期自动清理。
PENDING_RETENTION_DAYS = 7
ATTACHMENT_RETENTION_DAYS = 7

# 单用户服务端一次性预钥池容量上限与低水位提醒阈值。
MAX_OPK_POOL_PER_USER = 128
LOW_PREKEY_THRESHOLD = 20

# 服务器只存：账号、会话令牌哈希、公钥包与一次性预钥池、未投递密文。
# 不存：明文、私钥、聊天历史。
SCHEMA = """
CREATE TABLE IF NOT EXISTS users (
    id            INTEGER PRIMARY KEY AUTOINCREMENT,
    username      TEXT NOT NULL UNIQUE,
    password_hash TEXT NOT NULL,
    created_at    TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE TABLE IF NOT EXISTS sessions (
    token_hash   TEXT PRIMARY KEY,
    user_id      INTEGER NOT NULL REFERENCES users(id),
    expires_at   TEXT NOT NULL,
    session_id   TEXT NOT NULL DEFAULT '',
    created_at   TEXT NOT NULL DEFAULT (datetime('now')),
    last_seen_at TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE TABLE IF NOT EXISTS key_bundles (
    user_id            INTEGER PRIMARY KEY REFERENCES users(id),
    registration_id    INTEGER NOT NULL,
    device_id          INTEGER NOT NULL DEFAULT 1,
    identity_pub       BLOB NOT NULL,
    signed_prekey_id   INTEGER NOT NULL,
    signed_prekey_pub  BLOB NOT NULL,
    signed_prekey_sig  BLOB NOT NULL,
    prekey_id          INTEGER NOT NULL,
    prekey_pub         BLOB NOT NULL,
    kyber_prekey_id    INTEGER NOT NULL,
    kyber_prekey_pub   BLOB NOT NULL,
    kyber_prekey_sig   BLOB NOT NULL,
    capabilities_json  TEXT NOT NULL DEFAULT '{}',
    updated_at         TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE TABLE IF NOT EXISTS one_time_prekeys (
    user_id    INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    prekey_id  INTEGER NOT NULL,
    prekey_pub BLOB NOT NULL,
    created_at TEXT NOT NULL DEFAULT (datetime('now')),
    PRIMARY KEY (user_id, prekey_id)
);

CREATE TABLE IF NOT EXISTS one_time_kyber_prekeys (
    user_id          INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    kyber_prekey_id  INTEGER NOT NULL,
    kyber_prekey_pub BLOB NOT NULL,
    kyber_prekey_sig BLOB NOT NULL,
    created_at       TEXT NOT NULL DEFAULT (datetime('now')),
    PRIMARY KEY (user_id, kyber_prekey_id)
);

CREATE TABLE IF NOT EXISTS pending_messages (
    id           INTEGER PRIMARY KEY AUTOINCREMENT,
    msg_id       TEXT NOT NULL,
    to_user_id   INTEGER NOT NULL,
    from_user_id INTEGER NOT NULL,
    ciphertext   BLOB NOT NULL,
    group_id     TEXT,
    created_at   TEXT NOT NULL DEFAULT (datetime('now')),
    UNIQUE (msg_id, to_user_id)
);

CREATE TABLE IF NOT EXISTS attachments (
    id          TEXT PRIMARY KEY,
    uploader_id INTEGER NOT NULL REFERENCES users(id),
    size        INTEGER NOT NULL,
    created_at  TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE TABLE IF NOT EXISTS groups (
    id         TEXT PRIMARY KEY,
    name       TEXT NOT NULL,
    created_by INTEGER NOT NULL REFERENCES users(id),
    created_at TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE TABLE IF NOT EXISTS group_members (
    group_id  TEXT NOT NULL REFERENCES groups(id) ON DELETE CASCADE,
    user_id   INTEGER NOT NULL REFERENCES users(id),
    joined_at TEXT NOT NULL DEFAULT (datetime('now')),
    PRIMARY KEY (group_id, user_id)
);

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

CREATE TABLE IF NOT EXISTS user_contacts (
    user_a     INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    user_b     INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    created_at TEXT NOT NULL DEFAULT (datetime('now')),
    PRIMARY KEY (user_a, user_b)
);

CREATE TABLE IF NOT EXISTS user_message_edges (
    sender_id    INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    recipient_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    created_at   TEXT NOT NULL DEFAULT (datetime('now')),
    PRIMARY KEY (sender_id, recipient_id)
);

CREATE INDEX IF NOT EXISTS idx_pending_to_user ON pending_messages (to_user_id, id);
CREATE INDEX IF NOT EXISTS idx_sessions_expires ON sessions (expires_at);
CREATE INDEX IF NOT EXISTS idx_attachments_created ON attachments (created_at);
CREATE INDEX IF NOT EXISTS idx_attachments_uploader ON attachments (uploader_id);
CREATE INDEX IF NOT EXISTS idx_group_members_user ON group_members (user_id);
CREATE INDEX IF NOT EXISTS idx_user_message_edges_recipient ON user_message_edges (recipient_id);
"""


@contextmanager
def get_conn(*, immediate: bool = False) -> sqlite3.Connection:
    """返回一个已开启外键约束、WAL 与超时设置、提交后自动关闭的连接。
    设置 immediate=True 时显式使用 BEGIN IMMEDIATE 事务，防止并发读后写 TOCTOU 竞态。
    """
    DATA_DIR.mkdir(parents=True, exist_ok=True)
    if immediate:
        conn = sqlite3.connect(DB_PATH, timeout=8.0, isolation_level=None)
    else:
        conn = sqlite3.connect(DB_PATH, timeout=8.0)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")
    conn.execute("PRAGMA busy_timeout = 8000")
    try:
        if immediate:
            conn.execute("BEGIN IMMEDIATE")
        yield conn
        if immediate:
            conn.execute("COMMIT")
        else:
            conn.commit()
    except BaseException:
        if immediate and conn.in_transaction:
            try:
                conn.execute("ROLLBACK")
            except Exception:
                pass
        raise
    finally:
        conn.close()


SETTING_SHOW_USERS = "show_users"
SETTING_SHOW_ONLINE = "show_online"
SETTING_FORCE_SCREEN_SECURITY = "force_screen_security"
SETTING_FORCE_PREVENT_SCREENSHOT = "force_prevent_screenshot"
SETTING_FORCE_PREVENT_SCREEN_RECORDING = "force_prevent_screen_recording"


def _pending_has_single_col_msg_id_unique(conn: sqlite3.Connection) -> bool:
    """检测旧版 pending_messages 是否仍使用单列 UNIQUE(msg_id) 约束。"""
    idx_rows = conn.execute("PRAGMA index_list(pending_messages)").fetchall()
    for idx in idx_rows:
        if not idx["unique"]:
            continue
        idx_name = str(idx["name"] or "")
        if not _SAFE_SQLITE_IDENT_RE.match(idx_name):
            continue
        cols = [
            r["name"]
            for r in conn.execute(f"PRAGMA index_info('{idx_name}')").fetchall()
        ]
        if cols == ["msg_id"]:
            return True
    return False


def init_db() -> None:
    ATTACHMENTS_DIR.mkdir(parents=True, exist_ok=True)
    with get_conn() as conn:
        conn.execute("PRAGMA journal_mode = WAL")
        conn.executescript(SCHEMA)

        # 1. 兼容旧库：补全 pending_messages.group_id 列并升级为 UNIQUE(msg_id, to_user_id)
        pm_cols = {
            r["name"]
            for r in conn.execute("PRAGMA table_info(pending_messages)").fetchall()
        }
        if "group_id" not in pm_cols:
            conn.execute("ALTER TABLE pending_messages ADD COLUMN group_id TEXT")

        if _pending_has_single_col_msg_id_unique(conn):
            conn.commit()
            with get_conn(immediate=True) as mig_conn:
                if _pending_has_single_col_msg_id_unique(mig_conn):
                    mig_conn.execute(
                        """
                        CREATE TABLE pending_messages_v2 (
                            id           INTEGER PRIMARY KEY AUTOINCREMENT,
                            msg_id       TEXT NOT NULL,
                            to_user_id   INTEGER NOT NULL,
                            from_user_id INTEGER NOT NULL,
                            ciphertext   BLOB NOT NULL,
                            group_id     TEXT,
                            created_at   TEXT NOT NULL DEFAULT (datetime('now')),
                            UNIQUE (msg_id, to_user_id)
                        )
                        """
                    )
                    mig_conn.execute(
                        """
                        INSERT OR IGNORE INTO pending_messages_v2
                            (id, msg_id, to_user_id, from_user_id, ciphertext, group_id, created_at)
                        SELECT id, msg_id, to_user_id, from_user_id, ciphertext, group_id, created_at
                        FROM pending_messages
                        """
                    )
                    mig_conn.execute("DROP TABLE pending_messages")
                    mig_conn.execute("ALTER TABLE pending_messages_v2 RENAME TO pending_messages")
                    mig_conn.execute(
                        "CREATE INDEX IF NOT EXISTS idx_pending_to_user "
                        "ON pending_messages (to_user_id, id)"
                    )

        conn.execute(
            "CREATE INDEX IF NOT EXISTS idx_pending_to_user_group "
            "ON pending_messages (to_user_id, group_id)"
        )

        # 2. 兼容旧库：补全 key_bundles.capabilities_json 与 updated_at 列
        kb_cols = {
            r["name"]
            for r in conn.execute("PRAGMA table_info(key_bundles)").fetchall()
        }
        if "capabilities_json" not in kb_cols:
            conn.execute(
                "ALTER TABLE key_bundles ADD COLUMN capabilities_json TEXT NOT NULL DEFAULT '{}'"
            )
        if "updated_at" not in kb_cols:
            conn.execute(
                "ALTER TABLE key_bundles ADD COLUMN updated_at TEXT NOT NULL DEFAULT ''"
            )

        # 2.5 兼容旧库：补全 sessions.session_id / created_at / last_seen_at 列
        sess_cols = {
            r["name"]
            for r in conn.execute("PRAGMA table_info(sessions)").fetchall()
        }
        if "session_id" not in sess_cols:
            conn.execute(
                "ALTER TABLE sessions ADD COLUMN session_id TEXT NOT NULL DEFAULT ''"
            )
            conn.execute(
                "UPDATE sessions SET session_id = substr(token_hash, 1, 16) WHERE session_id = ''"
            )
        if "created_at" not in sess_cols:
            conn.execute(
                "ALTER TABLE sessions ADD COLUMN created_at TEXT NOT NULL DEFAULT ''"
            )
        if "last_seen_at" not in sess_cols:
            conn.execute(
                "ALTER TABLE sessions ADD COLUMN last_seen_at TEXT NOT NULL DEFAULT ''"
            )

        # 2.6 兼容旧库：补全 attachments.target_user_id / target_group_id 精确作用域列
        att_cols = {
            r["name"]
            for r in conn.execute("PRAGMA table_info(attachments)").fetchall()
        }
        if "target_user_id" not in att_cols:
            conn.execute("ALTER TABLE attachments ADD COLUMN target_user_id INTEGER")
        if "target_group_id" not in att_cols:
            conn.execute("ALTER TABLE attachments ADD COLUMN target_group_id TEXT")

        # 2.7 兼容旧库：补全 users 单用户独立强制防截屏 / 防录屏列
        user_cols = {
            r["name"]
            for r in conn.execute("PRAGMA table_info(users)").fetchall()
        }
        if "force_prevent_screenshot" not in user_cols:
            conn.execute(
                "ALTER TABLE users ADD COLUMN force_prevent_screenshot INTEGER NOT NULL DEFAULT 0"
            )
        if "force_prevent_screen_recording" not in user_cols:
            conn.execute(
                "ALTER TABLE users ADD COLUMN force_prevent_screen_recording INTEGER NOT NULL DEFAULT 0"
            )

        # 3. 初始化服务器管理员独立功能开关（含旧键 force_screen_security 平滑迁移到独立两项）
        conn.execute(
            "INSERT OR IGNORE INTO server_settings (key, value) VALUES (?, '1')",
            (SETTING_SHOW_USERS,),
        )
        conn.execute(
            "INSERT OR IGNORE INTO server_settings (key, value) VALUES (?, '1')",
            (SETTING_SHOW_ONLINE,),
        )
        legacy_force_row = conn.execute(
            "SELECT value FROM server_settings WHERE key = ?",
            (SETTING_FORCE_SCREEN_SECURITY,),
        ).fetchone()
        legacy_force_val = (
            "1" if (legacy_force_row is not None and legacy_force_row["value"] == "1") else "0"
        )
        conn.execute(
            "INSERT OR IGNORE INTO server_settings (key, value) VALUES (?, ?)",
            (SETTING_FORCE_PREVENT_SCREENSHOT, legacy_force_val),
        )
        conn.execute(
            "INSERT OR IGNORE INTO server_settings (key, value) VALUES (?, ?)",
            (SETTING_FORCE_PREVENT_SCREEN_RECORDING, legacy_force_val),
        )
        conn.execute(
            "INSERT OR IGNORE INTO server_settings (key, value) VALUES (?, ?)",
            (SETTING_FORCE_SCREEN_SECURITY, legacy_force_val),
        )


def _count_prekeys_conn(conn: sqlite3.Connection, user_id: int) -> dict[str, int]:
    ec_cnt = conn.execute(
        "SELECT COUNT(*) FROM one_time_prekeys WHERE user_id = ?",
        (user_id,),
    ).fetchone()[0]
    pq_cnt = conn.execute(
        "SELECT COUNT(*) FROM one_time_kyber_prekeys WHERE user_id = ?",
        (user_id,),
    ).fetchone()[0]
    return {
        "opk_remaining": int(ec_cnt),
        "kyber_opk_remaining": int(pq_cnt),
    }


def get_prekey_counts(user_id: int) -> dict[str, int]:
    with get_conn() as conn:
        return _count_prekeys_conn(conn, user_id)


def upsert_key_bundle_and_opks(
    *,
    user_id: int,
    registration_id: int,
    device_id: int,
    identity_pub: bytes,
    signed_prekey_id: int,
    signed_prekey_pub: bytes,
    signed_prekey_sig: bytes,
    fallback_prekey_id: int,
    fallback_prekey_pub: bytes,
    last_resort_kyber_id: int,
    last_resort_kyber_pub: bytes,
    last_resort_kyber_sig: bytes,
    one_time_prekeys: list[tuple[int, bytes]],
    one_time_kyber_prekeys: list[tuple[int, bytes, bytes]],
    capabilities: dict[str, bool] | None = None,
) -> dict[str, int]:
    """更新用户主公钥包（含 Last-Resort Kyber 与能力声明）并批量入库一次性预钥池。"""
    cap_json = json.dumps(capabilities or {}, ensure_ascii=False)
    with get_conn(immediate=True) as conn:
        existing = conn.execute(
            "SELECT identity_pub FROM key_bundles WHERE user_id = ?",
            (user_id,),
        ).fetchone()
        if existing is not None and bytes(existing["identity_pub"]) != identity_pub:
            # 用户重置了身份钥：清空旧身份关联的一次性预钥池，防止返回签名失效的旧预钥
            conn.execute("DELETE FROM one_time_prekeys WHERE user_id = ?", (user_id,))
            conn.execute(
                "DELETE FROM one_time_kyber_prekeys WHERE user_id = ?",
                (user_id,),
            )

        conn.execute(
            """
            INSERT INTO key_bundles (
                user_id, registration_id, device_id, identity_pub,
                signed_prekey_id, signed_prekey_pub, signed_prekey_sig,
                prekey_id, prekey_pub,
                kyber_prekey_id, kyber_prekey_pub, kyber_prekey_sig,
                capabilities_json, updated_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, datetime('now'))
            ON CONFLICT(user_id) DO UPDATE SET
                registration_id = excluded.registration_id,
                device_id = excluded.device_id,
                identity_pub = excluded.identity_pub,
                signed_prekey_id = excluded.signed_prekey_id,
                signed_prekey_pub = excluded.signed_prekey_pub,
                signed_prekey_sig = excluded.signed_prekey_sig,
                prekey_id = excluded.prekey_id,
                prekey_pub = excluded.prekey_pub,
                kyber_prekey_id = excluded.kyber_prekey_id,
                kyber_prekey_pub = excluded.kyber_prekey_pub,
                kyber_prekey_sig = excluded.kyber_prekey_sig,
                capabilities_json = excluded.capabilities_json,
                updated_at = datetime('now')
            """,
            (
                user_id,
                registration_id,
                device_id,
                identity_pub,
                signed_prekey_id,
                signed_prekey_pub,
                signed_prekey_sig,
                fallback_prekey_id,
                fallback_prekey_pub,
                last_resort_kyber_id,
                last_resort_kyber_pub,
                last_resort_kyber_sig,
                cap_json,
            ),
        )

        if one_time_prekeys:
            conn.executemany(
                """
                INSERT OR IGNORE INTO one_time_prekeys (user_id, prekey_id, prekey_pub)
                VALUES (?, ?, ?)
                """,
                [(user_id, pid, pub) for pid, pub in one_time_prekeys],
            )
        elif fallback_prekey_id > 0 and fallback_prekey_pub:
            # 兼容 v1.2.0 旧客户端仅上传单个 prekey_id 的行为
            conn.execute(
                """
                INSERT OR IGNORE INTO one_time_prekeys (user_id, prekey_id, prekey_pub)
                VALUES (?, ?, ?)
                """,
                (user_id, fallback_prekey_id, fallback_prekey_pub),
            )

        if one_time_kyber_prekeys:
            conn.executemany(
                """
                INSERT OR IGNORE INTO one_time_kyber_prekeys
                    (user_id, kyber_prekey_id, kyber_prekey_pub, kyber_prekey_sig)
                VALUES (?, ?, ?, ?)
                """,
                [
                    (user_id, kid, kpub, ksig)
                    for kid, kpub, ksig in one_time_kyber_prekeys
                ],
            )

        # 裁剪超出池上限的最旧一次性预钥，防止恶意无限堆积
        conn.execute(
            """
            DELETE FROM one_time_prekeys
            WHERE user_id = ? AND prekey_id NOT IN (
                SELECT prekey_id FROM one_time_prekeys
                WHERE user_id = ?
                ORDER BY rowid DESC
                LIMIT ?
            )
            """,
            (user_id, user_id, MAX_OPK_POOL_PER_USER),
        )
        conn.execute(
            """
            DELETE FROM one_time_kyber_prekeys
            WHERE user_id = ? AND kyber_prekey_id NOT IN (
                SELECT kyber_prekey_id FROM one_time_kyber_prekeys
                WHERE user_id = ?
                ORDER BY rowid DESC
                LIMIT ?
            )
            """,
            (user_id, user_id, MAX_OPK_POOL_PER_USER),
        )
        return _count_prekeys_conn(conn, user_id)


def consume_user_key_bundle(
    username: str,
    *,
    allow_null_opk: bool = False,
) -> tuple[dict, int, dict[str, int]] | None:
    """在 BEGIN IMMEDIATE 写事务中原子弹出一个一次性 EC 预钥与一个一次性 Kyber 预钥。

    - 若一次性 Kyber 预钥池为空，自动回退使用 key_bundles 中的 Last-Resort Kyber 预钥；
    - 若一次性 EC 预钥池为空：
      * 新客户端（`allow_null_opk=True`，`?v=2`）返回 `prekey_id=None, prekey_pub=None`；
      * 旧客户端（`allow_null_opk=False`，`v1.2.0`）回退返回 `key_bundles.prekey_id/pub` 避免非空类型转换崩溃。
    """
    DATA_DIR.mkdir(parents=True, exist_ok=True)
    conn = sqlite3.connect(DB_PATH, timeout=8.0, isolation_level=None)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")
    conn.execute("PRAGMA busy_timeout = 8000")
    try:
        conn.execute("BEGIN IMMEDIATE")
        row = conn.execute(
            """
            SELECT kb.*
            FROM key_bundles kb JOIN users u ON u.id = kb.user_id
            WHERE u.username = ?
            """,
            (username,),
        ).fetchone()
        if row is None:
            conn.execute("ROLLBACK")
            return None

        target_uid = int(row["user_id"])

        ec_row = conn.execute(
            """
            SELECT prekey_id, prekey_pub
            FROM one_time_prekeys
            WHERE user_id = ?
            ORDER BY rowid ASC
            LIMIT 1
            """,
            (target_uid,),
        ).fetchone()
        if ec_row is not None:
            conn.execute(
                "DELETE FROM one_time_prekeys WHERE user_id = ? AND prekey_id = ?",
                (target_uid, ec_row["prekey_id"]),
            )
            out_prekey_id: int | None = int(ec_row["prekey_id"])
            out_prekey_pub: str | None = base64.b64encode(ec_row["prekey_pub"]).decode()
        elif allow_null_opk or int(row["prekey_id"]) <= 0 or len(row["prekey_pub"]) == 0:
            out_prekey_id = None
            out_prekey_pub = None
        else:
            out_prekey_id = int(row["prekey_id"])
            out_prekey_pub = base64.b64encode(row["prekey_pub"]).decode()

        pq_row = conn.execute(
            """
            SELECT kyber_prekey_id, kyber_prekey_pub, kyber_prekey_sig
            FROM one_time_kyber_prekeys
            WHERE user_id = ?
            ORDER BY rowid ASC
            LIMIT 1
            """,
            (target_uid,),
        ).fetchone()
        if pq_row is not None:
            conn.execute(
                "DELETE FROM one_time_kyber_prekeys WHERE user_id = ? AND kyber_prekey_id = ?",
                (target_uid, pq_row["kyber_prekey_id"]),
            )
            out_kyber_id = int(pq_row["kyber_prekey_id"])
            out_kyber_pub = base64.b64encode(pq_row["kyber_prekey_pub"]).decode()
            out_kyber_sig = base64.b64encode(pq_row["kyber_prekey_sig"]).decode()
        else:
            out_kyber_id = int(row["kyber_prekey_id"])
            out_kyber_pub = base64.b64encode(row["kyber_prekey_pub"]).decode()
            out_kyber_sig = base64.b64encode(row["kyber_prekey_sig"]).decode()

        counts = _count_prekeys_conn(conn, target_uid)
        conn.execute("COMMIT")

        try:
            capabilities = json.loads(row["capabilities_json"] or "{}")
            if not isinstance(capabilities, dict):
                capabilities = {}
        except Exception:
            capabilities = {}

        bundle = {
            "username": username,
            "registration_id": int(row["registration_id"]),
            "device_id": int(row["device_id"]),
            "identity_pub": base64.b64encode(row["identity_pub"]).decode(),
            "signed_prekey_id": int(row["signed_prekey_id"]),
            "signed_prekey_pub": base64.b64encode(row["signed_prekey_pub"]).decode(),
            "signed_prekey_sig": base64.b64encode(row["signed_prekey_sig"]).decode(),
            "prekey_id": out_prekey_id,
            "prekey_pub": out_prekey_pub,
            "kyber_prekey_id": out_kyber_id,
            "kyber_prekey_pub": out_kyber_pub,
            "kyber_prekey_sig": out_kyber_sig,
            "capabilities": capabilities,
        }
        return bundle, target_uid, counts
    except Exception:
        try:
            conn.execute("ROLLBACK")
        except Exception:
            pass
        raise
    finally:
        conn.close()


def get_user_attachment_usage_bytes(user_id: int) -> int:
    """统计指定用户当前未过期加密附件的总占用字节数。"""
    with get_conn() as conn:
        row = conn.execute(
            """
            SELECT COALESCE(SUM(size), 0) AS total
            FROM attachments
            WHERE uploader_id = ?
              AND created_at >= datetime('now', ?)
            """,
            (user_id, f"-{ATTACHMENT_RETENTION_DAYS} days"),
        ).fetchone()
        return int(row["total"]) if row is not None else 0


def _read_features_from_conn(conn: sqlite3.Connection) -> dict[str, bool]:
    rows = conn.execute(
        "SELECT key, value FROM server_settings WHERE key IN (?, ?, ?, ?, ?)",
        (
            SETTING_SHOW_USERS,
            SETTING_SHOW_ONLINE,
            SETTING_FORCE_SCREEN_SECURITY,
            SETTING_FORCE_PREVENT_SCREENSHOT,
            SETTING_FORCE_PREVENT_SCREEN_RECORDING,
        ),
    ).fetchall()
    mapping = {r["key"]: r["value"] for r in rows}
    legacy_force = mapping.get(SETTING_FORCE_SCREEN_SECURITY, "0") == "1"
    force_ss = (
        mapping[SETTING_FORCE_PREVENT_SCREENSHOT] == "1"
        if SETTING_FORCE_PREVENT_SCREENSHOT in mapping
        else legacy_force
    )
    force_sr = (
        mapping[SETTING_FORCE_PREVENT_SCREEN_RECORDING] == "1"
        if SETTING_FORCE_PREVENT_SCREEN_RECORDING in mapping
        else legacy_force
    )
    return {
        "show_users": mapping.get(SETTING_SHOW_USERS, "1") == "1",
        "show_online": mapping.get(SETTING_SHOW_ONLINE, "1") == "1",
        "force_prevent_screenshot": force_ss,
        "force_prevent_screen_recording": force_sr,
        "force_screen_security": force_ss and force_sr,
    }


def get_server_features(conn: sqlite3.Connection | None = None) -> dict[str, bool]:
    """读取管理员配置的全局独立功能开关。"""
    if conn is not None:
        return _read_features_from_conn(conn)
    with get_conn() as c:
        return _read_features_from_conn(c)


def get_effective_server_features_for_user(
    user_id: int,
    conn: sqlite3.Connection | None = None,
) -> dict[str, bool]:
    """计算指定用户的最终生效功能开关（全局强制开关与单用户强制开关按逻辑或叠加）。"""
    def _query(c: sqlite3.Connection) -> dict[str, bool]:
        base = _read_features_from_conn(c)
        row = c.execute(
            "SELECT force_prevent_screenshot, force_prevent_screen_recording FROM users WHERE id = ?",
            (user_id,),
        ).fetchone()
        user_ss = bool(row["force_prevent_screenshot"]) if row is not None else False
        user_sr = bool(row["force_prevent_screen_recording"]) if row is not None else False
        eff_ss = base["force_prevent_screenshot"] or user_ss
        eff_sr = base["force_prevent_screen_recording"] or user_sr
        return {
            "show_users": base["show_users"],
            "show_online": base["show_online"],
            "force_prevent_screenshot": eff_ss,
            "force_prevent_screen_recording": eff_sr,
            "force_screen_security": eff_ss and eff_sr,
        }

    if conn is not None:
        return _query(conn)
    with get_conn() as c:
        return _query(c)


def get_users_screen_security_map(
    user_ids: list[int],
    conn: sqlite3.Connection | None = None,
) -> dict[int, tuple[bool, bool]]:
    """批量查询一组用户的单用户强制防截屏/防录屏标志。"""
    if not user_ids:
        return {}

    def _query(c: sqlite3.Connection) -> dict[int, tuple[bool, bool]]:
        placeholders = ",".join("?" for _ in user_ids)
        rows = c.execute(
            f"SELECT id, force_prevent_screenshot, force_prevent_screen_recording FROM users WHERE id IN ({placeholders})",
            tuple(user_ids),
        ).fetchall()
        return {
            int(r["id"]): (
                bool(r["force_prevent_screenshot"]),
                bool(r["force_prevent_screen_recording"]),
            )
            for r in rows
        }

    if conn is not None:
        return _query(conn)
    with get_conn() as c:
        return _query(c)


def set_user_screen_security(
    username: str,
    *,
    force_prevent_screenshot: bool | None = None,
    force_prevent_screen_recording: bool | None = None,
) -> dict:
    """设置单个用户的独立强制禁止截屏/录屏策略，并入队即时推送事件。"""
    target = username.strip()
    if not target:
        raise ValueError("用户名不能为空")
    with get_conn() as conn:
        row = conn.execute(
            "SELECT id, force_prevent_screenshot, force_prevent_screen_recording FROM users WHERE username = ?",
            (target,),
        ).fetchone()
        if row is None:
            raise ValueError(f"用户 {target} 不存在")
        uid = int(row["id"])
        next_ss = (
            bool(force_prevent_screenshot)
            if force_prevent_screenshot is not None
            else bool(row["force_prevent_screenshot"])
        )
        next_sr = (
            bool(force_prevent_screen_recording)
            if force_prevent_screen_recording is not None
            else bool(row["force_prevent_screen_recording"])
        )
        conn.execute(
            """
            UPDATE users
            SET force_prevent_screenshot = ?, force_prevent_screen_recording = ?
            WHERE id = ?
            """,
            (1 if next_ss else 0, 1 if next_sr else 0, uid),
        )
        enqueue_admin_event(
            "user_config_updated",
            {"user_id": uid, "username": target},
            conn=conn,
        )
        effective = get_effective_server_features_for_user(uid, conn=conn)
    return {
        "user_id": uid,
        "username": target,
        "force_prevent_screenshot": next_ss,
        "force_prevent_screen_recording": next_sr,
        "effective": effective,
    }


def set_server_features(
    *,
    show_users: bool | None = None,
    show_online: bool | None = None,
    force_prevent_screenshot: bool | None = None,
    force_prevent_screen_recording: bool | None = None,
    force_screen_security: bool | None = None,
) -> dict[str, bool]:
    """独立更新服务器功能开关（未传入的项保持原值不变；force_screen_security 作为兼容快捷项同时设置两项）。"""
    if force_screen_security is not None:
        if force_prevent_screenshot is None:
            force_prevent_screenshot = force_screen_security
        if force_prevent_screen_recording is None:
            force_prevent_screen_recording = force_screen_security

    with get_conn() as conn:
        updates: list[tuple[str, str]] = []
        if show_users is not None:
            updates.append((SETTING_SHOW_USERS, "1" if show_users else "0"))
        if show_online is not None:
            updates.append((SETTING_SHOW_ONLINE, "1" if show_online else "0"))
        if force_prevent_screenshot is not None:
            updates.append(
                (SETTING_FORCE_PREVENT_SCREENSHOT, "1" if force_prevent_screenshot else "0")
            )
        if force_prevent_screen_recording is not None:
            updates.append(
                (
                    SETTING_FORCE_PREVENT_SCREEN_RECORDING,
                    "1" if force_prevent_screen_recording else "0",
                )
            )
        for k, v in updates:
            conn.execute(
                """
                INSERT INTO server_settings (key, value) VALUES (?, ?)
                ON CONFLICT(key) DO UPDATE SET value = excluded.value
                """,
                (k, v),
            )
        res = _read_features_from_conn(conn)
        # 同步兼容聚合键
        conn.execute(
            """
            INSERT INTO server_settings (key, value) VALUES (?, ?)
            ON CONFLICT(key) DO UPDATE SET value = excluded.value
            """,
            (
                SETTING_FORCE_SCREEN_SECURITY,
                "1" if res["force_screen_security"] else "0",
            ),
        )
        return res


def cleanup_pending_messages() -> int:
    """删除超过保留期的未投递密文，返回删除条数。"""
    with get_conn() as conn:
        cur = conn.execute(
            """
            DELETE FROM pending_messages
            WHERE created_at < datetime('now', ?)
            """,
            (f"-{PENDING_RETENTION_DAYS} days",),
        )
        return cur.rowcount


def cleanup_expired_attachments() -> int:
    """删除超过保留期的加密附件（数据库记录 + 磁盘密文文件），返回删除条数。"""
    with get_conn() as conn:
        rows = conn.execute(
            """
            SELECT id FROM attachments
            WHERE created_at < datetime('now', ?)
            """,
            (f"-{ATTACHMENT_RETENTION_DAYS} days",),
        ).fetchall()
        if not rows:
            return 0
        ids = [r["id"] for r in rows]
        conn.executemany("DELETE FROM attachments WHERE id = ?", [(i,) for i in ids])

    for att_id in ids:
        try:
            (ATTACHMENTS_DIR / f"{att_id}.bin").unlink(missing_ok=True)
        except OSError:
            pass
    return len(ids)


def cleanup_expired_sessions() -> int:
    """清理已过期的登录会话令牌，返回清理条数。"""
    now_iso = datetime.now(timezone.utc).isoformat()
    with get_conn() as conn:
        cur = conn.execute(
            "DELETE FROM sessions WHERE expires_at < ?",
            (now_iso,),
        )
        return cur.rowcount


def clear_online_presence() -> None:
    """服务进程启动时清空上次遗留的在线状态记录。"""
    with get_conn() as conn:
        conn.execute("DELETE FROM online_presence")


def set_user_online_db(user_id: int, online: bool) -> None:
    """同步单个用户的实时 WebSocket 在线状态到 SQLite，供 SSH 管理端跨进程查询。"""
    with get_conn() as conn:
        if online:
            conn.execute(
                """
                INSERT INTO online_presence (user_id, connected_at)
                VALUES (?, datetime('now'))
                ON CONFLICT(user_id) DO UPDATE SET connected_at = excluded.connected_at
                """,
                (user_id,),
            )
        else:
            conn.execute("DELETE FROM online_presence WHERE user_id = ?", (user_id,))


def enqueue_admin_event(
    event_type: str,
    payload: dict,
    conn: sqlite3.Connection | None = None,
) -> None:
    """写入管理事件队列，由运行中的服务端轮询消费并即时断开连接或广播变更。"""
    raw = json.dumps(payload, ensure_ascii=False)
    if conn is not None:
        conn.execute(
            "INSERT INTO admin_events (event_type, payload) VALUES (?, ?)",
            (event_type, raw),
        )
        return
    with get_conn() as c:
        c.execute(
            "INSERT INTO admin_events (event_type, payload) VALUES (?, ?)",
            (event_type, raw),
        )


def pop_admin_events(limit: int = 100) -> list[dict]:
    """原子读取并移除待处理的管理事件。"""
    with get_conn() as conn:
        rows = conn.execute(
            "SELECT id, event_type, payload FROM admin_events ORDER BY id LIMIT ?",
            (limit,),
        ).fetchall()
        if not rows:
            return []
        ids = [r["id"] for r in rows]
        placeholders = ",".join("?" for _ in ids)
        conn.execute(f"DELETE FROM admin_events WHERE id IN ({placeholders})", tuple(ids))

    events: list[dict] = []
    for r in rows:
        try:
            data = json.loads(r["payload"])
        except Exception:
            data = {}
        events.append({"type": r["event_type"], "payload": data})
    return events


def delete_user_cascade(username: str) -> dict:
    """彻底删除用户账号及其会话、公钥、预钥池、离线队列、上传附件与群成员关系，并投递即时下线事件。"""
    target_name = username.strip()
    if not target_name:
        raise ValueError("用户名不能为空")

    affected_groups: list[dict] = []
    att_ids: list[str] = []
    with get_conn(immediate=True) as conn:
        row = conn.execute(
            "SELECT id, username FROM users WHERE username = ?",
            (target_name,),
        ).fetchone()
        if row is None:
            raise ValueError(f"用户 {target_name} 不存在")
        uid = int(row["id"])

        att_id_set: set[str] = {
            r["id"]
            for r in conn.execute(
                "SELECT id FROM attachments WHERE uploader_id = ?",
                (uid,),
            ).fetchall()
        }
        conn.execute("DELETE FROM attachments WHERE uploader_id = ?", (uid,))
        # M-7: 同步清理其他用户发往该用户的私聊附件（兼容旧库缺失 target_user_id 列）
        try:
            att_id_set.update(
                r["id"]
                for r in conn.execute(
                    "SELECT id FROM attachments WHERE target_user_id = ?",
                    (uid,),
                ).fetchall()
            )
            conn.execute("DELETE FROM attachments WHERE target_user_id = ?", (uid,))
        except sqlite3.OperationalError:
            pass
        att_ids = list(att_id_set)
        conn.execute(
            "DELETE FROM user_message_edges WHERE sender_id = ? OR recipient_id = ?",
            (uid, uid),
        )
        conn.execute(
            "DELETE FROM pending_messages WHERE to_user_id = ? OR from_user_id = ?",
            (uid, uid),
        )
        conn.execute("DELETE FROM sessions WHERE user_id = ?", (uid,))
        conn.execute("DELETE FROM one_time_prekeys WHERE user_id = ?", (uid,))
        conn.execute("DELETE FROM one_time_kyber_prekeys WHERE user_id = ?", (uid,))
        conn.execute("DELETE FROM key_bundles WHERE user_id = ?", (uid,))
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

        for gid in gids:
            remain = [
                int(r["user_id"])
                for r in conn.execute(
                    """
                    SELECT user_id FROM group_members
                    WHERE group_id = ?
                    ORDER BY joined_at, user_id
                    """,
                    (gid,),
                ).fetchall()
            ]
            if not remain:
                grp_att_ids = [
                    r["id"]
                    for r in conn.execute(
                        "SELECT id FROM attachments WHERE target_group_id = ?",
                        (gid,),
                    ).fetchall()
                ]
                att_ids.extend(grp_att_ids)
                conn.execute(
                    "DELETE FROM attachments WHERE target_group_id = ?",
                    (gid,),
                )
                conn.execute(
                    "DELETE FROM pending_messages WHERE group_id = ?",
                    (gid,),
                )
                conn.execute("DELETE FROM groups WHERE id = ?", (gid,))
            else:
                conn.execute(
                    "UPDATE groups SET created_by = ? WHERE id = ? AND created_by = ?",
                    (remain[0], gid, uid),
                )
                affected_groups.append({"group_id": gid, "member_ids": remain})

        conn.execute("DELETE FROM users WHERE id = ?", (uid,))
        enqueue_admin_event(
            "user_deleted",
            {
                "user_id": uid,
                "username": target_name,
                "affected_groups": affected_groups,
            },
            conn=conn,
        )

    for att_id in att_ids:
        try:
            (ATTACHMENTS_DIR / f"{att_id}.bin").unlink(missing_ok=True)
        except OSError:
            pass

    return {
        "user_id": uid,
        "username": target_name,
        "removed_attachments": len(att_ids),
        "updated_groups": len(affected_groups),
    }


def kick_user_sessions(username: str, *, revoke_tokens: bool = True) -> dict:
    """强制将指定用户踢下线（可选同时吊销所有登录令牌）。"""
    target_name = username.strip()
    with get_conn(immediate=True) as conn:
        row = conn.execute(
            "SELECT id, username FROM users WHERE username = ?",
            (target_name,),
        ).fetchone()
        if row is None:
            raise ValueError(f"用户 {target_name} 不存在")
        uid = int(row["id"])
        revoked = 0
        if revoke_tokens:
            cur = conn.execute("DELETE FROM sessions WHERE user_id = ?", (uid,))
            revoked = cur.rowcount
        enqueue_admin_event(
            "kick_user",
            {"user_id": uid, "username": target_name},
            conn=conn,
        )
    return {"user_id": uid, "username": target_name, "revoked_sessions": revoked}


def dissolve_group_by_id(group_id: str) -> dict:
    """管理员强制解散群聊，清理该群未投递密文与群附件并通知在线成员移除会话。"""
    gid = group_id.strip()
    att_ids: list[str] = []
    with get_conn(immediate=True) as conn:
        g = conn.execute(
            "SELECT id, name FROM groups WHERE id = ?",
            (gid,),
        ).fetchone()
        if g is None:
            raise ValueError("群组不存在")
        member_ids = [
            int(r["user_id"])
            for r in conn.execute(
                "SELECT user_id FROM group_members WHERE group_id = ?",
                (gid,),
            ).fetchall()
        ]
        att_ids = [
            r["id"]
            for r in conn.execute(
                "SELECT id FROM attachments WHERE target_group_id = ?",
                (gid,),
            ).fetchall()
        ]
        conn.execute("DELETE FROM attachments WHERE target_group_id = ?", (gid,))
        cur_pm = conn.execute(
            "DELETE FROM pending_messages WHERE group_id = ?",
            (gid,),
        )
        conn.execute("DELETE FROM group_members WHERE group_id = ?", (gid,))
        conn.execute("DELETE FROM groups WHERE id = ?", (gid,))
        enqueue_admin_event(
            "group_dissolved",
            {"group_id": gid, "member_ids": member_ids},
            conn=conn,
        )
    for att_id in att_ids:
        try:
            (ATTACHMENTS_DIR / f"{att_id}.bin").unlink(missing_ok=True)
        except OSError:
            pass
    return {
        "group_id": gid,
        "name": g["name"],
        "notified_members": len(member_ids),
        "cleared_pending": cur_pm.rowcount,
        "removed_attachments": len(att_ids),
    }


def backup_database(dest_path: Path) -> int:
    """使用 SQLite 在线备份 API 先写入同目录临时文件并收紧权限，成功后原子替换目标文件，防止失败时破坏旧备份。"""
    dest_path.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = dest_path.with_name(f".{dest_path.name}.{uuid.uuid4().hex[:10]}.tmp")
    try:
        with closing(sqlite3.connect(DB_PATH, timeout=10.0)) as src:
            with closing(sqlite3.connect(tmp_path)) as dst:
                src.backup(dst)
        try:
            os.chmod(tmp_path, 0o640)
        except OSError:
            pass
        os.replace(tmp_path, dest_path)
        return dest_path.stat().st_size
    except BaseException:
        try:
            tmp_path.unlink(missing_ok=True)
        except OSError:
            pass
        raise


def get_user_identity_only(username: str) -> dict | None:
    """只读查询目标用户的身份公钥与能力声明，绝不消耗任何一次性预钥（OPK）。"""
    with get_conn() as conn:
        row = conn.execute(
            """
            SELECT kb.identity_pub, kb.capabilities_json, kb.updated_at
            FROM key_bundles kb JOIN users u ON u.id = kb.user_id
            WHERE u.username = ?
            """,
            (username,),
        ).fetchone()
    if row is None:
        return None
    try:
        capabilities = json.loads(row["capabilities_json"] or "{}")
        if not isinstance(capabilities, dict):
            capabilities = {}
    except Exception:
        capabilities = {}
    return {
        "username": username,
        "identity_pub": base64.b64encode(row["identity_pub"]).decode(),
        "capabilities": capabilities,
        "updated_at": row["updated_at"] or "",
    }


def record_message_edge(
    sender_id: int,
    recipient_id: int,
    *,
    conn: sqlite3.Connection | None = None,
) -> bool:
    """记录单向消息发送边，仅当双方均向对方发过消息（双向往来）时才建立确认联系人 user_contacts。

    防止攻击者在 show_users=false 时仅靠单方面发送垃圾密文即可窥探目标在线状态或访问遗留附件。
    返回是否形成了双向确认联系人关系。
    """
    if sender_id == recipient_id:
        return False

    def _op(c: sqlite3.Connection) -> bool:
        c.execute(
            "INSERT OR IGNORE INTO user_message_edges (sender_id, recipient_id) VALUES (?, ?)",
            (sender_id, recipient_id),
        )
        reverse_exists = c.execute(
            "SELECT 1 FROM user_message_edges WHERE sender_id = ? AND recipient_id = ?",
            (recipient_id, sender_id),
        ).fetchone()
        if reverse_exists is not None:
            record_user_contact(sender_id, recipient_id, conn=c)
            return True
        return False

    if conn is not None:
        return _op(conn)
    with get_conn(immediate=True) as c:
        return _op(c)


def record_user_contact(
    user_id_1: int,
    user_id_2: int,
    *,
    conn: sqlite3.Connection | None = None,
) -> None:
    """记录两用户已存在通信关系（有序无向边，用于附件下载授权与隐私在线状态边界）。"""
    if user_id_1 == user_id_2:
        return
    a, b = (user_id_1, user_id_2) if user_id_1 < user_id_2 else (user_id_2, user_id_1)
    if conn is not None:
        conn.execute(
            "INSERT OR IGNORE INTO user_contacts (user_a, user_b) VALUES (?, ?)",
            (a, b),
        )
        return
    with get_conn() as c:
        c.execute(
            "INSERT OR IGNORE INTO user_contacts (user_a, user_b) VALUES (?, ?)",
            (a, b),
        )


def get_known_contact_ids(
    user_id: int,
    *,
    conn: sqlite3.Connection | None = None,
) -> set[int]:
    """返回与 user_id 存在直接通信关系或共处同一群组的所有用户 ID 集合。"""
    def _query(c: sqlite3.Connection) -> set[int]:
        ids: set[int] = set()
        for r in c.execute(
            """
            SELECT CASE WHEN user_a = ? THEN user_b ELSE user_a END AS other_id
            FROM user_contacts
            WHERE user_a = ? OR user_b = ?
            """,
            (user_id, user_id, user_id),
        ).fetchall():
            ids.add(int(r["other_id"]))
        for r in c.execute(
            """
            SELECT DISTINCT gm2.user_id
            FROM group_members gm1
            JOIN group_members gm2 ON gm1.group_id = gm2.group_id
            WHERE gm1.user_id = ? AND gm2.user_id != ?
            """,
            (user_id, user_id),
        ).fetchall():
            ids.add(int(r["user_id"]))
        return ids

    if conn is not None:
        return _query(conn)
    with get_conn() as c:
        return _query(c)


def can_user_access_attachment(user_id: int, attachment_id: str) -> tuple[bool, bool]:
    """检查附件是否存在以及 user_id 是否有权下载。返回 (exists, allowed)。
    若附件上传时绑定了精确作用域（target_user_id / target_group_id），仅允许对应接收方或群成员访问；
    否则兼容旧客户端，回退校验通信关系或同群关系。
    """
    with get_conn() as conn:
        row = conn.execute(
            """
            SELECT uploader_id, target_user_id, target_group_id
            FROM attachments
            WHERE id = ? AND created_at >= datetime('now', ?)
            """,
            (attachment_id, f"-{ATTACHMENT_RETENTION_DAYS} days"),
        ).fetchone()
        if row is None:
            return False, False
        uploader_id = int(row["uploader_id"])
        if uploader_id == user_id:
            return True, True
        target_uid = row["target_user_id"]
        target_gid = row["target_group_id"]
        if target_uid is not None:
            return True, (int(target_uid) == user_id)
        if target_gid:
            in_grp = conn.execute(
                "SELECT 1 FROM group_members WHERE group_id = ? AND user_id = ?",
                (target_gid, user_id),
            ).fetchone()
            return True, (in_grp is not None)

        a, b = (user_id, uploader_id) if user_id < uploader_id else (uploader_id, user_id)
        has_contact = conn.execute(
            "SELECT 1 FROM user_contacts WHERE user_a = ? AND user_b = ?",
            (a, b),
        ).fetchone()
        if has_contact is not None:
            return True, True
        shared_group = conn.execute(
            """
            SELECT 1
            FROM group_members gm1
            JOIN group_members gm2 ON gm1.group_id = gm2.group_id
            WHERE gm1.user_id = ? AND gm2.user_id = ?
            LIMIT 1
            """,
            (user_id, uploader_id),
        ).fetchone()
        return True, (shared_group is not None)


def touch_session_last_seen(token_hash: str) -> None:
    """更新会话最后活跃时间。"""
    now_iso = datetime.now(timezone.utc).isoformat()
    with get_conn() as conn:
        conn.execute(
            "UPDATE sessions SET last_seen_at = ? WHERE token_hash = ?",
            (now_iso, token_hash),
        )


def list_user_sessions(user_id: int, current_token_hash: str) -> list[dict]:
    """列出当前用户未过期的会话设备列表。"""
    now_iso = datetime.now(timezone.utc).isoformat()
    with get_conn() as conn:
        rows = conn.execute(
            """
            SELECT session_id, token_hash, created_at, last_seen_at, expires_at
            FROM sessions
            WHERE user_id = ? AND expires_at > ?
            ORDER BY last_seen_at DESC, created_at DESC
            """,
            (user_id, now_iso),
        ).fetchall()
    return [
        {
            "session_id": r["session_id"] or r["token_hash"][:16],
            "created_at": r["created_at"] or "",
            "last_seen_at": r["last_seen_at"] or "",
            "expires_at": r["expires_at"],
            "is_current": r["token_hash"] == current_token_hash,
        }
        for r in rows
    ]


def revoke_user_session(user_id: int, session_id: str) -> str | None:
    """吊销属于 user_id 的单个会话，成功返回被吊销会话的 token_hash，不存在返回 None。"""
    with get_conn() as conn:
        row = conn.execute(
            """
            SELECT token_hash FROM sessions
            WHERE user_id = ? AND (session_id = ? OR substr(token_hash, 1, 16) = ?)
            """,
            (user_id, session_id, session_id),
        ).fetchone()
        if row is None:
            return None
        token_hash = str(row["token_hash"])
        conn.execute("DELETE FROM sessions WHERE token_hash = ?", (token_hash,))
        return token_hash
