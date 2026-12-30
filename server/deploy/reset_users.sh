#!/usr/bin/env bash
# 重置用户（测试/初始化专用）：按外键顺序清空旧数据、同步清理磁盘附件并重建账号。
# 用法：sudo bash reset_users.sh [域名] [用户名1 用户名2 ...]
set -euo pipefail

DOMAIN="${1:-chat.example.com}"
shift || true
USERS=("$@")
if [ ${#USERS[@]} -eq 0 ]; then
    USERS=("alice" "bob")
fi

USERS_JSON="$(python3 -c 'import json, sys; print(json.dumps(sys.argv[1:]))' "${USERS[@]}")"

umask 077
TMP_DIR="$(mktemp -d /root/e2ee_reset.XXXXXX)"
OUT_FILE="$TMP_DIR/accounts.txt"
CHAT_WAS_ACTIVE=0
cleanup() {
    rm -rf "$TMP_DIR"
    if [ "$CHAT_WAS_ACTIVE" -eq 1 ]; then
        systemctl start chat || true
    fi
}
trap cleanup EXIT

if command -v systemctl >/dev/null 2>&1 && systemctl is-active --quiet chat; then
    CHAT_WAS_ACTIVE=1
    echo "==> 暂停 chat 服务以切断旧 WebSocket 内存连接..."
    systemctl stop chat
fi

cd /opt/chat
sudo -u chat env E2EE_RESET_DOMAIN="$DOMAIN" E2EE_RESET_USERS_JSON="$USERS_JSON" venv/bin/python - <<'PYEOF' > "$OUT_FILE"
import json, os, secrets, sqlite3, string, sys, unicodedata
sys.path.insert(0, '/opt/chat')
from app.db import ATTACHMENTS_DIR, DB_PATH, init_db
from app.security import hash_password

ALPHABET = string.ascii_letters + string.digits
RAW_USERS = json.loads(os.environ.get('E2EE_RESET_USERS_JSON', '[]'))
USERS = [
    u.strip()
    for u in RAW_USERS
    if isinstance(u, str) and u.strip()
]
DOMAIN = os.environ.get('E2EE_RESET_DOMAIN', 'chat.example.com')

if not USERS:
    raise SystemExit('用户名列表不能为空，已中止（未修改数据库）')
seen_users: set[str] = set()
for name in USERS:
    if len(name) > 64 or any(
        c.isspace()
        or ord(c) < 32
        or 127 <= ord(c) <= 159
        or unicodedata.category(c).startswith('C')
        for c in name
    ):
        raise SystemExit(f'非法用户名: {name!r}，已中止（未修改数据库）')
    if name in seen_users:
        raise SystemExit(f'存在重复用户名: {name!r}，已中止（未修改数据库）')
    seen_users.add(name)

init_db()

def gen_password(n=16):
    return ''.join(secrets.choice(ALPHABET) for _ in range(n))

conn = sqlite3.connect(DB_PATH, timeout=8.0)
conn.execute('PRAGMA busy_timeout = 8000')
conn.execute('PRAGMA foreign_keys = ON')

# 严格按子表到父表顺序清空，避免外键约束冲突
for tbl in (
    'one_time_prekeys',
    'one_time_kyber_prekeys',
    'online_presence',
    'admin_events',
    'user_contacts',
    'group_members',
    'groups',
    'attachments',
    'pending_messages',
    'key_bundles',
    'sessions',
    'users',
):
    conn.execute(f'DELETE FROM {tbl}')
conn.commit()

# 同步清理磁盘残留加密附件文件
if ATTACHMENTS_DIR.is_dir():
    for pattern in ('*.bin', '*.tmp'):
        for f in ATTACHMENTS_DIR.glob(pattern):
            try:
                f.unlink(missing_ok=True)
            except OSError:
                pass

results = []
for name in USERS:
    pwd = gen_password()
    conn.execute(
        'INSERT INTO users (username, password_hash) VALUES (?, ?)',
        (name, hash_password(pwd)),
    )
    results.append((name, pwd))
conn.commit()
conn.close()

print(f'服务器: https://{DOMAIN}')
for name, pwd in results:
    print(f'用户名: {name}\t密码: {pwd}')
PYEOF

echo "=== 用户已重建（以下信息退出后自动销毁，请立即妥善保存）==="
cat "$OUT_FILE"
