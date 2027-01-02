# Qivern 服务器管理端（e2ee_admin）

`e2ee_admin` 是配套 `Qivern` 服务端的独立 Windows 桌面远程管理工具，通过加密 SSH 直连 Linux 服务器（Debian / Ubuntu），无需暴露任何公网管理端口。

## 主要功能

- **账号管理**：查看全部用户、实时在线状态与活跃会话数；支持创建账号（可随机生成 14 位强密码）、重置密码、强制踢下线与彻底删除账号。
- **功能开关设置**：独立控制「显示服务器内人员」与「显示在线状态」两项开关，修改后约 2 秒内自动推送至在线客户端，无需重启 `chat` 服务。
- **群聊与存储**：查看与解散群聊、统计数据库与加密附件占用、一键清理过期会话与待投递缓存。
- **服务运维与日志**：查看系统资源与 `chat` / `nginx` 服务状态、启停或重启服务、查看 `journalctl` 实时日志，以及通过 SFTP 一键在线备份并下载 `chat.db`。
- **关于与版本更新**：在连接页与主面板「关于」中支持检查 GitHub 最新正式版更新（自动排除草稿版本，支持启动自动检查开关与手动检查）。

## 安全说明

- 使用 `dartssh2` 建立加密 SSH 连接，支持**密码认证**与 **SSH 私钥文件**认证（支持 TOFU 主机指纹首次确认与变更告警）。
- 勾选「记住密码」后，凭据仅保存在本机 **Windows 凭据管理器**中，不写入明文配置文件。
- 以 `root` 连接时，数据库写入操作会自动降权到 `/opt/chat/data` 所属系统用户（如 `chat`）执行，避免破坏 WAL 文件权限。

## 本地运行与构建

```powershell
cd e2ee_admin
flutter pub get
flutter test
flutter build windows --release
```

编译产物位于 `build/windows/x64/runner/Release/QivernAdmin.exe`；推送 `v*` 标签后，GitHub Actions 也会自动打包为 `qivern-admin-windows.zip` 上传至 Draft Release。
