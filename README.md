# E2EE Chat

基于 Signal 协议（X3DH + Double Ratchet + Kyber 后量子）的端到端加密聊天应用，支持 1 对 1 与小规模群组聊天，可收发文字、图片、视频与文件。

## 能做什么

- **端到端加密单聊与群聊**：支持 1 对 1 与群组实时收发消息；对方离线时服务器仅暂存密文，送达确认（ACK）后删除（最长兜底保留 7 天）。
- **图片、视频与文件**：
  - 图片发送前自动压缩纠偏（最长边 ≤ 1600px、≤ 750 KB，小 GIF 保留动图），支持全屏缩放预览与保存。
  - 视频与任意文件（上限 50 MB）先在客户端用随机 256 位密钥（AES-256-GCM-SIV）加密上传，再经 Signal 通道分发密钥与指针；服务端不接触文件名、密钥与明文。移动端支持内置全屏播放视频与系统目录选择器自选文件保存位置。
- **跨平台**：一套 Flutter 代码支持 Android、iOS、Windows。
- **零明文服务端**：服务器只存账号哈希、令牌哈希、公钥包和未投递密文，不存明文、私钥和聊天记录。
- **本地安全与通知**：
  - 本地聊天记录与 Signal 私钥采用 **Argon2id + AES-256-GCM-SIV 信封加密**（HKDF 子密钥分离），支持本地主密码、PIN 码（5 次失败自动回退主密码）与生物验证（指纹/面容/Windows Hello）解锁、自动锁定、独立清除本地数据，以及移动端防截屏/后台模糊遮罩。
  - 支持 60 位安全码核对防中间人攻击；支持三端新消息本地通知、断线心跳重连、切回前台半开探活自动重连与历史消息分页加载。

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
git tag v1.0.0
git push origin v1.0.0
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

- 暂不支持多设备同步、云端历史同步与音视频通话。
- 服务器仍可见通信元数据（收发双方、群成员列表、时间、密文大小）。
- iOS 无后台推送，侧载免费证书 7 天过期。
- 个人学习项目，未经专业安全审计。
