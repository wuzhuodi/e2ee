# 服务器部署指南

本目录是服务端部署所需的所有文件。源码在上一级 `app/`、`manage.py`、`requirements.txt`。

## 文件清单

| 文件 | 用途 |
|---|---|
| `chat.service` | systemd 服务文件（开机自启 + 崩溃重启） |
| `nginx-chat.conf` | Nginx 反向代理配置（HTTPS + WebSocket + 附件流式传输） |
| `deploy.sh` | 一键部署/热更新脚本（服务运行中时自动重启生效） |
| `setup_systemd.sh` | 单独安装并重启 `chat.service` 的运维脚本 |
| `setup_nginx.sh` | 一键配置 Nginx 反向代理与 Let's Encrypt HTTPS 证书 |
| `create_users.sh` | 安全批量创建测试/正式账号（通过 stdin 传入随机密码） |
| `list_users.sh` | 以 `chat` 服务用户身份查看现有账号列表 |
| `reset_users.sh` | 测试/初始化专用：按外键顺序清空旧数据、清理磁盘附件并重建账号 |

## 前置条件

- Ubuntu 22.04 / 24.04 LTS 服务器，可 SSH 登录
- 一个域名，A 记录已指向服务器公网 IP
- 开放端口 22 / 80 / 443

## 快速部署（推荐）

1. 把 `server/` 目录整体上传到服务器（scp / git 均可）：

   ```bash
   # 例如在本地（Windows）用 scp：
   scp -r server/ root@你的服务器IP:/tmp/chat-server
   ```

2. SSH 登录服务器，进入目录，运行部署脚本：

   ```bash
   ssh root@你的服务器IP
   cd /tmp/chat-server/server
   sudo bash deploy/deploy.sh 你的域名
   ```

3. 创建第一个账号：

   ```bash
   cd /opt/chat
   sudo -u chat venv/bin/python manage.py create_user alice
   # 按提示输入并确认密码（至少 8 位）
   ```

4. 启动服务：

   ```bash
   sudo systemctl start chat
   sudo systemctl status chat    # 看到 active (running) 即成功
   ```

5. 验证（本机 curl）：

   ```bash
   curl -X POST http://127.0.0.1:8000/api/login \
     -H "Content-Type: application/json" \
     -d '{"username":"alice","password":"你的密码"}'
   # 返回 {"token":"...","expires_in_days":30} 即成功
   ```

## 配置 Nginx + HTTPS

1. 安装 Nginx 和 Certbot：

   ```bash
   sudo apt-get install -y nginx certbot python3-certbot-nginx
   ```

2. 复制配置文件并替换域名：

   ```bash
   sudo sed 's/<你的域名>/实际域名/g' deploy/nginx-chat.conf \
     | sudo tee /etc/nginx/sites-available/chat > /dev/null
   sudo ln -s /etc/nginx/sites-available/chat /etc/nginx/sites-enabled/chat
   sudo nginx -t          # 语法检查
   ```

3. 申请证书（certbot 会自动改配置 + 配置续期）：

   ```bash
   sudo certbot --nginx -d 你的域名
   ```

4. 重载 Nginx：

   ```bash
   sudo systemctl reload nginx
   ```

5. 验证 HTTPS + WebSocket：

   ```bash
   curl https://你的域名/api/me    # 应返回 401（缺少令牌，说明通了）
   ```

## 防火墙（ufw）

```bash
sudo ufw allow 22/tcp
sudo ufw allow 80/tcp
sudo ufw allow 443/tcp
sudo ufw enable
sudo ufw status
```

## 客户端配置

部署完成后，客户端（Flutter app）里服务器地址填：

```
https://你的域名
```

（注意：现在走 HTTPS，`ws://` 会自动推导成 `wss://`，因为客户端代码里是 `base.replaceFirst('http','ws')`。）

## 账号与功能开关管理

### 方式一：使用 Windows 远程服务器管理端（推荐）

直接运行 `QivernAdmin.exe`（Release 产物 `qivern-admin-windows.zip`），填写服务器 IP、SSH 端口与账号（密码或私钥）即可图形化管理：
- **账号管理**：查看全部用户及实时在线状态、创建账号（支持随机强密码生成）、重置密码、强制踢下线、彻底删除账号。
- **功能开关设置**：分开控制「显示服务器内人员」与「显示在线状态」两项开关，修改后约 2 秒自动推送给在线客户端。
- **群聊与存储**：查看/强制解散群聊、统计数据库与加密附件体积、一键清理过期缓存。
- **服务运维**：查看系统资源与 `chat` / `nginx` 服务状态、重启服务、查看 `journalctl` 日志、一键在线备份并下载 `chat.db`。

### 方式二：服务器命令行 `manage.py`

管理员也可在服务器上通过 `manage.py` 执行管理操作（修改开关、踢人或删号无需重启 `chat` 服务即可在约 2 秒内自动生效）：

```bash
cd /opt/chat

# 1. 账号管理：创建、查看、改密、踢下线、删除
sudo -u chat venv/bin/python manage.py create_user bob
sudo -u chat venv/bin/python manage.py list_users
sudo -u chat venv/bin/python manage.py reset_password bob
sudo -u chat venv/bin/python manage.py kick_user bob
sudo -u chat venv/bin/python manage.py delete_user bob

# 2. 查看或分开设置服务器功能与强制屏幕保护开关
sudo -u chat venv/bin/python manage.py config
sudo -u chat venv/bin/python manage.py config --show-users on|off
sudo -u chat venv/bin/python manage.py config --show-online on|off
sudo -u chat venv/bin/python manage.py config --force-prevent-screenshot on|off
sudo -u chat venv/bin/python manage.py config --force-prevent-screen-recording on|off
sudo -u chat venv/bin/python manage.py user_security bob --force-prevent-screenshot on|off --force-prevent-screen-recording on|off

# 3. 群聊、存储统计、清理与在线备份
sudo -u chat venv/bin/python manage.py list_groups
sudo -u chat venv/bin/python manage.py dissolve_group <群组ID>
sudo -u chat venv/bin/python manage.py storage
sudo -u chat venv/bin/python manage.py cleanup
sudo -u chat venv/bin/python manage.py backup /tmp/chat-$(date +%F).db
```

## 每日备份（WAL 模式下请使用 SQLite 在线备份 API）

```bash
# 数据库只有账号、公钥、离线密文（无明文），WAL 模式下切勿直接 cp chat.db，请使用在线一致性备份命令：
sudo -u chat /opt/chat/venv/bin/python /opt/chat/manage.py backup /tmp/chat-$(date +%F).db
# 建议用 cron 每天执行，或 scp 到本地
```

## 安全检查清单

- [ ] SSH 禁用密码登录、禁止 root 远程登录（`/etc/ssh/sshd_config`）
- [ ] 防火墙只开 22 / 80 / 443
- [ ] 应用以 chat 用户运行（systemd 已配置）
- [ ] HTTPS 证书有效，HTTP 自动跳转 HTTPS
- [ ] 登录接口有限流（代码内已实现）；若自定义 `TRUSTED_PROXY_CIDRS`，请确保边缘反代强制覆盖 `X-Real-IP` 为真实连接 IP，防止客户端伪造 `X-Forwarded-For`
- [ ] 日志不记录消息内容和密码（uvicorn 默认不打印 body）
- [ ] 服务器上无任何明文聊天记录（数据库只存密文）

## 已知注意事项

1. **单 worker**：`chat.service` 里 `--host 127.0.0.1 --port 8000` 未加 `--workers`，因为 WebSocket 在线状态（`ConnectionManager`）是单进程内存的。多 worker 会破坏离线转发和在线判定。3~4 人规模单 worker 完全够用；将来要横向扩展需引入 Redis 之类的共享状态。
2. **限流也是内存的**：同样受单进程约束，符合当前规模。
3. **`requirements.txt` 已固定版本范围**，部署时 `pip install -r requirements.txt` 即可。
