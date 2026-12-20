"""数据库连接与表结构（SQLite 单文件）。"""
import sqlite3
from contextlib import contextmanager
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent.parent
DATA_DIR = BASE_DIR / "data"
DB_PATH = DATA_DIR / "chat.db"

# 未投递密文的保留天数，超期自动清理（方案第 5.2 节兜底规则）。
PENDING_RETENTION_DAYS = 7

# 服务器只存：账号、会话令牌哈希、公钥包、未投递密文。
# 不存：明文、私钥、聊天历史。
SCHEMA = """
CREATE TABLE IF NOT EXISTS users (
    id            INTEGER PRIMARY KEY AUTOINCREMENT,
    username      TEXT NOT NULL UNIQUE,
    password_hash TEXT NOT NULL,
    created_at    TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE TABLE IF NOT EXISTS sessions (
    token_hash TEXT PRIMARY KEY,
    user_id    INTEGER NOT NULL REFERENCES users(id),
    expires_at TEXT NOT NULL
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
    kyber_prekey_sig   BLOB NOT NULL
);

CREATE TABLE IF NOT EXISTS pending_messages (
    id           INTEGER PRIMARY KEY AUTOINCREMENT,
    msg_id       TEXT NOT NULL UNIQUE,
    to_user_id   INTEGER NOT NULL,
    from_user_id INTEGER NOT NULL,
    ciphertext   BLOB NOT NULL,
    created_at   TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE INDEX IF NOT EXISTS idx_pending_to_user ON pending_messages (to_user_id, id);
CREATE INDEX IF NOT EXISTS idx_sessions_expires ON sessions (expires_at);
"""


@contextmanager
def get_conn() -> sqlite3.Connection:
    """返回一个已开启外键约束、WAL 与超时设置、提交后自动关闭的连接。"""
    DATA_DIR.mkdir(parents=True, exist_ok=True)
    conn = sqlite3.connect(DB_PATH, timeout=5.0)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")
    conn.execute("PRAGMA busy_timeout = 5000")
    try:
        yield conn
        conn.commit()
    finally:
        conn.close()


def init_db() -> None:
    with get_conn() as conn:
        conn.execute("PRAGMA journal_mode = WAL")
        conn.executescript(SCHEMA)


def cleanup_pending_messages() -> int:
    """删除超过保留期的未投递密文，返回删除条数。"""
    with get_conn() as conn:
        cur = conn.execute(
            """
            DELETE FROM pending_messages
            WHERE created_at < datetime('now', ?)
            """,
            (f'-{PENDING_RETENTION_DAYS} days',),
        )
        return cur.rowcount
