#!/usr/bin/env bash
# 重置用户（测试/初始化专用）：按外键顺序清空旧数据并重建账号。
# 用法：sudo bash reset_users.sh [域名] [用户名1 用户名2 ...]
set -euo pipefail

DOMAIN="${1:-chat.example.com}"
shift || true
USERS=("$@")
if [ ${#USERS[@]} -eq 0 ]; then
    USERS=("alice" "bob")
fi

umask 077
TMP_DIR="$(mktemp -d /root/e2ee_reset.XXXXXX)"
OUT_FILE="$TMP_DIR/accounts.txt"
trap 'rm -rf "$TMP_DIR"' EXIT

cd /opt/chat
E2EE_RESET_DOMAIN="$DOMAIN" E2EE_RESET_OUT="$OUT_FILE" E2EE_RESET_USERS="${USERS[*]}" \
sudo -u chat env E2EE_RESET_DOMAIN="$DOMAIN" E2EE_RESET_USERS="${USERS[*]}" venv/bin/python - <<'PYEOF' > "$OUT_FILE"
import os, secrets, sqlite3, string, sys
sys.path.insert(0, '/opt/chat')
from app.db import DB_PATH, init_db
from app.security import hash_password

init_db()
ALPHABET = string.ascii_letters + string.digits
USERS = [u for u in os.environ.get('E2EE_RESET_USERS', '').split() if u]
DOMAIN = os.environ.get('E2EE_RESET_DOMAIN', 'chat.example.com')

def gen_password(n=16):
    return ''.join(secrets.choice(ALPHABET) for _ in range(n))

conn = sqlite3.connect(DB_PATH)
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
