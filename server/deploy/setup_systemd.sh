#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# 停止旧服务（优先交由 systemd 托管，避免宽泛 pkill -f 误杀无关进程）
sudo systemctl stop chat 2>/dev/null || true

# 复制 systemd 服务文件
sudo cp "$SCRIPT_DIR/chat.service" /etc/systemd/system/chat.service
sudo chown root:root /etc/systemd/system/chat.service
sudo chmod 644 /etc/systemd/system/chat.service

# 确保 chat 用户存在，代码目录对服务进程只读（root:chat），仅 /opt/chat/data 可写
if ! id -u chat >/dev/null 2>&1; then
    sudo useradd --system --create-home --shell /usr/sbin/nologin chat
fi
sudo mkdir -p /opt/chat/data/attachments
sudo chown -R root:chat /opt/chat
sudo chmod -R g+rX,o-rwx /opt/chat
sudo chown -R chat:chat /opt/chat/data
sudo chmod 750 /opt/chat/data /opt/chat/data/attachments

# 加载并启动
sudo systemctl daemon-reload
sudo systemctl enable chat
sudo systemctl restart chat
sleep 2

echo "=== 服务状态 ==="
sudo systemctl status chat --no-pager | head -n 12
echo ""
echo "=== 健康检查（未认证请求 GET /api/me 应返回 401）==="
HTTP_CODE="$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:8000/api/me || true)"
echo "GET /api/me -> HTTP ${HTTP_CODE}"
if [ "$HTTP_CODE" != "401" ]; then
    echo "警告: 健康检查预期 HTTP 401，实际返回 ${HTTP_CODE}" >&2
    exit 1
fi
