#!/usr/bin/env bash
# 配置 Nginx 反向代理 + Let's Encrypt Full (Strict) HTTPS 证书
# 用法：sudo bash setup_nginx.sh <你的域名>
set -euo pipefail

DOMAIN="${1:-}"
if [ -z "$DOMAIN" ]; then
    echo "用法: sudo bash $0 <你的域名>"
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "=== 1. 写入 Nginx 配置（默认清除客户端伪造的 CF-Connecting-IP）==="
sed "s/<你的域名>/${DOMAIN}/g" "$SCRIPT_DIR/nginx-chat.conf" \
    | sudo tee /etc/nginx/sites-available/chat > /dev/null

sudo ln -sf /etc/nginx/sites-available/chat /etc/nginx/sites-enabled/chat
sudo rm -f /etc/nginx/sites-enabled/default

echo "=== 2. 申请或校验 Let's Encrypt 证书（配合 Cloudflare Full Strict）==="
if [ ! -f "/etc/letsencrypt/live/${DOMAIN}/fullchain.pem" ]; then
    sudo certbot --nginx -d "$DOMAIN"
fi

echo "=== 3. 检查并重载 Nginx ==="
sudo nginx -t
sudo systemctl reload nginx
echo "=== 完成！请确认 Cloudflare SSL/TLS 模式已设为 Full (strict) ==="
