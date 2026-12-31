#!/usr/bin/env bash
# 查看现有用户（以 chat 服务用户调用 manage.py，避免 root 直接打开或创建 chat.db 污染权限）
set -euo pipefail

cd /opt/chat
sudo -u chat venv/bin/python manage.py list_users
