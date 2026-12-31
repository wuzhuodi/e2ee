#!/usr/bin/env bash
# 配置 Nginx 反向代理 + Let's Encrypt Full (Strict) HTTPS 证书
# 用法：sudo bash setup_nginx.sh <你的域名>
set -euo pipefail

DOMAIN="${1:-}"
if [ -z "$DOMAIN" ]; then
    echo "用法: sudo bash $0 <你的域名>"
    exit 1
fi

if [[ ! "$DOMAIN" =~ ^[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?)+$ ]]; then
    echo "错误: 非法域名 '$DOMAIN'" >&2
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "=== 1. 若尚无证书，先使用临时 HTTP 站点通过 ACME 验证申请 Let's Encrypt 证书 ==="
if [ ! -f "/etc/letsencrypt/live/${DOMAIN}/fullchain.pem" ]; then
    sudo tee /etc/nginx/sites-available/chat > /dev/null <<EOF
server {
    listen 80;
    listen [::]:80;
    server_name ${DOMAIN};
    location /.well-known/acme-challenge/ {
        root /var/www/html;
    }
    location / {
        return 444;
    }
}
EOF
    sudo ln -sf /etc/nginx/sites-available/chat /etc/nginx/sites-enabled/chat
    sudo rm -f /etc/nginx/sites-enabled/default
    sudo nginx -t
    sudo systemctl reload nginx
    sudo certbot certonly --webroot -w /var/www/html -d "$DOMAIN"
fi

echo "=== 2. 写入完整 HTTPS + WSS Nginx 配置（默认清除客户端伪造的 CF-Connecting-IP）==="
sed "s|<你的域名>|${DOMAIN}|g" "$SCRIPT_DIR/nginx-chat.conf" \
    | sudo tee /etc/nginx/sites-available/chat > /dev/null

sudo ln -sf /etc/nginx/sites-available/chat /etc/nginx/sites-enabled/chat
sudo rm -f /etc/nginx/sites-enabled/default

echo "=== 3. 检查并重载 Nginx ==="
sudo nginx -t
sudo systemctl reload nginx
echo "=== 完成！请确认 Cloudflare SSL/TLS 模式已设为 Full (strict) ==="
