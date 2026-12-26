# E2EE App 客户端（e2ee_app）

基于 Flutter 的跨平台端到端加密聊天客户端（支持 Android、iOS、Windows），采用 Signal 协议（X3DH + Double Ratchet + Kyber 后量子）实现端到端加密通信。

## 主要特性

- 支持 1 对 1 单聊与群组聊天，可收发文字、图片、视频与任意文件（上限 50 MB）。
- 本地聊天记录与私钥使用 Argon2id + AES-256-GCM-SIV 信封加密，按「服务器 + 用户名」独立隔离密钥与数据库。
- 支持主密码、PIN 码与移动端生物验证解锁，支持后台模糊遮罩与隐私保护本地通知。
- 支持服务器成员目录与实时在线状态显示（两项功能由服务器管理员分开控制）。
- 支持在「设置 -> 关于」中检查 GitHub 最新正式版更新（自动排除草稿版本，支持启动自动检查开关与手动检查）。
- 每个账号在每个客户端首次登录成功后展示分步欢迎引导页，一站式配置本地主密码、快捷解锁、应用锁、通知、托盘与更新检查。

## 本地构建

```bash
cd e2ee_app
flutter pub get
flutter test

flutter build apk --release                 # Android
flutter build windows --release             # Windows
flutter build ios --release --no-codesign   # iOS（需 macOS）
```

详细功能说明、服务端部署与免责声明见根目录 [README.md](../README.md)。
