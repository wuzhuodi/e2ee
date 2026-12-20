# E2EE Chat

基于 Signal 协议（X3DH + Double Ratchet + Kyber 后量子）的端到端加密 1 对 1 聊天应用，支持文字与图片收发，适合 3~4 人的私密通信场景。

## 能做什么

- **端到端加密聊天**：支持 1 对 1 实时收发文字与图片，对方离线时服务器暂存密文，送达确认（ACK）后删除（最长兜底保留 7 天）。
- **图片收发与保存**：手机端支持相册/拍照，Windows 支持选本地图片；发送前自动压缩并纠正方向（最长边 ≤ 1600px、≤ 750 KB，小 GIF 保留动图），支持全屏缩放预览与保存。
- **跨平台**：一套 Flutter 代码支持 Android、iOS、Windows。
- **零明文服务端**：服务器只存账号哈希、令牌哈希、公钥包和未投递密文，不存明文、私钥和聊天记录。
- **本地加密与安全核对**：聊天记录加密落盘（移动端 SQLCipher，桌面端 AES-256-GCM-SIV），支持 60 位安全码核对，防中间人攻击；支持断线自动重连、心跳保活与历史消息分页加载。

## 架构与目录

```
[Flutter App] ── HTTPS/WSS ──> Cloudflare ──> Nginx ──> FastAPI + SQLite
```

- `e2ee_app/`：Flutter 客户端（Android / iOS / Windows）
- `server/`：FastAPI 服务端（登录/登出、公钥包、WebSocket 转发、离线暂存与清理）
- `server/deploy/`：Nginx、systemd 与部署脚本
- `e2ee_client/`：命令行客户端与端到端测试
- `e2ee_prototype/`：早期加密验证原型
- `.github/workflows/release.yml`：GitHub Actions 三平台自动构建与发布

## 快速使用

1. **登录**：安装对应平台客户端，服务器地址填 `https://wuzhuodi.dpdns.org`。
2. **账号**：无公开注册，由管理员在服务器用 `server/manage.py create_user` 创建。
3. **服务端部署**：见 [`server/deploy/README.md`](server/deploy/README.md)。
4. **iOS 侧载**：见 [`.github/docs/ios-side-load.md`](.github/docs/ios-side-load.md)（免费证书 7 天需重签）。

## 构建与发布

**自动发布（推荐）**：打 tag 并推送，GitHub Actions 自动并行构建三平台产物并上传到 Draft Release：

```bash
git tag v0.2.5
git push origin v0.2.5
```

产物包含 `app-release.apk`（Android）、`e2ee_app-unsigned.ipa`（iOS 未签名）、`e2ee_app-windows.zip`（Windows）。

**本地构建**：

```bash
cd e2ee_app
flutter build apk --release                 # Android
flutter build windows --release             # Windows
flutter build ios --release --no-codesign   # iOS（需 macOS）
```

## 已知限制

- 仅支持 1 对 1 聊天，无群聊、无多设备同步、无云端历史、无音视频通话。
- 服务器仍可见通信元数据（收发双方、时间、密文大小）。
- iOS 无后台推送，侧载免费证书 7 天过期。
- 个人学习项目，未经专业安全审计。
