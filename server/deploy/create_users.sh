#!/usr/bin/env bash
# 安全批量创建用户（通过 stdin 传递随机密码，不暴露于进程命令行参数）。
set -euo pipefail

cd /opt/chat
for user in "$@"; do
    pwd="$(python3 -c 'import secrets, string; a=string.ascii_letters+string.digits; print("".join(secrets.choice(a) for _ in range(16)))')"
    printf '%s\n' "$pwd" | sudo -u chat venv/bin/python manage.py create_user "$user" --password-stdin
    echo "已创建用户: $user  初始密码: $pwd"
done
