#!/bin/bash
set -e

DOMAIN="wuzhuodi.dpdns.org"

echo "=== 1. 生成自签名证书（Cloudflare Full 模式不校验源站证书）==="
sudo mkdir -p /etc/nginx/ssl
if [ ! -f /etc/nginx/ssl/chat.crt ]; then
    sudo openssl req -x509 -nodes -days 3650 \
        -newkey rsa:2048 \
        -keyout /etc/nginx/ssl/chat.key \
        -out /etc/nginx/ssl/chat.crt \
        -subj "/CN=${DOMAIN}" \
        -addext "subjectAltName=DNS:${DOMAIN}"
    echo "自签名证书已生成"
else
    echo "证书已存在，跳过"
fi

echo "=== 2. 写 Nginx 配置 ==="
sudo tee /etc/nginx/sites-available/chat > /dev/null <<'EOF'
# HTTP -> HTTPS
server {
    listen 80;
    listen [::]:80;
    server_name wuzhuodi.dpdns.org;

    location /.well-known/acme-challenge/ {
        root /var/www/html;
    }
    location / {
        return 301 https://$host$request_uri;
    }
}

# HTTPS + WebSocket 反代到 FastAPI
server {
    listen 443 ssl;
    listen [::]:443 ssl;
    http2 on;
    server_name wuzhuodi.dpdns.org;

    ssl_certificate     /etc/nginx/ssl/chat.crt;
    ssl_certificate_key /etc/nginx/ssl/chat.key;
    ssl_protocols TLSv1.2 TLSv1.3;

    # REST API
    location /api/ {
        client_max_body_size 55m;
        proxy_pass http://127.0.0.1:8000;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }

    # WebSocket
    location /ws {
        proxy_pass http://127.0.0.1:8000;
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection "upgrade";
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_read_timeout 86400;
        proxy_send_timeout 86400;
    }
}
EOF

echo "=== 3. 启用站点 ==="
sudo ln -sf /etc/nginx/sites-available/chat /etc/nginx/sites-enabled/chat
# 移除默认站点避免干扰
sudo rm -f /etc/nginx/sites-enabled/default

echo "=== 4. 测试配置并重载 ==="
sudo nginx -t
sudo systemctl reload nginx

echo "=== 5. 状态 ==="
sudo ss -tlnp | grep -E ':80|:443|:8000'
