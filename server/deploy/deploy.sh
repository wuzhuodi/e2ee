#!/usr/bin/env bash
# E2EE Chat 服务器一键部署脚本
# 用法：在服务器上以 root 运行： sudo bash server/deploy/deploy.sh [你的域名]
# 会在 /opt/chat 部署应用，创建 chat 用户，配置 systemd 服务。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SERVER_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
APP_DIR="/opt/chat"
VENV="$APP_DIR/venv"
DOMAIN="${1:-}"   # 第一个参数传域名（可选，仅用于提示）

echo "==> 更新系统并安装依赖"
apt-get update -y
apt-get install -y python3 python3-venv python3-pip

echo "==> 创建非 root 用户 chat"
if ! id -u chat >/dev/null 2>&1; then
    useradd --system --create-home --shell /usr/sbin/nologin chat
fi

echo "==> 创建应用目录并干净替换应用代码（保留 data/ 数据目录）"
mkdir -p "$APP_DIR" "$APP_DIR/data" "$APP_DIR/data/attachments"
rm -rf "$APP_DIR/app"
cp -r "$SERVER_DIR/app" "$APP_DIR/app"
cp "$SERVER_DIR/manage.py" "$SERVER_DIR/requirements.txt" "$APP_DIR/"

echo "==> 创建 Python 虚拟环境并安装依赖"
python3 -m venv "$VENV"
"$VENV/bin/pip" install --upgrade pip
"$VENV/bin/pip" install -r "$APP_DIR/requirements.txt"

echo "==> 统一修正目录归属与权限（代码对服务进程只读 root:chat，仅 data/ 可写 chat:chat）"
chown -R root:chat "$APP_DIR"
chmod -R g+rX,o-rwx "$APP_DIR"
chown -R chat:chat "$APP_DIR/data"
chmod 750 "$APP_DIR/data" "$APP_DIR/data/attachments"

echo "==> 安装 systemd 服务"
cp "$SCRIPT_DIR/chat.service" /etc/systemd/system/chat.service
chown root:root /etc/systemd/system/chat.service
chmod 644 /etc/systemd/system/chat.service
systemctl daemon-reload
systemctl enable chat

if systemctl is-active --quiet chat; then
    echo "==> 检测到 chat 服务正在运行，自动重启以加载最新代码"
    systemctl restart chat
fi

echo "==> 完成！接下来手动做："
echo "  1. 创建账号：cd $APP_DIR && sudo -u chat $VENV/bin/python manage.py create_user 用户名"
echo "  2. 启动服务：sudo systemctl start chat"
echo "  3. 查看状态：sudo systemctl status chat"
echo "  4. 配置 Nginx + HTTPS（见 README，或运行 sudo bash server/deploy/setup_nginx.sh <域名>）"
if [ -n "$DOMAIN" ]; then
    echo "  5. 你的域名是 $DOMAIN，记得解析 A 记录到本机公网 IP"
fi
