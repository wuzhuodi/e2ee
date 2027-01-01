# 贡献指南（Contributing）

感谢你对 **E2EE App** 的关注与支持。欢迎通过 Issue、Discussion 或 Pull Request 参与改进。在开始之前，请先阅读本项目的 [行为准则](CODE_OF_CONDUCT.md) 与 [安全政策](SECURITY.md)。

> 如果你发现的是**安全漏洞**（加密缺陷、鉴权绕过、信息泄露等），请**不要**在公开 Issue 或 PR 中披露，请按照 [SECURITY.md](SECURITY.md) 通过私密通道提交。

## 分支与开发规范

- **`dev` 分支**：日常功能开发、问题修复与测试验证的主集成分支。**提交 Pull Request 请默认指向 `dev` 分支**。
- **`main` 分支**：仅保留已验收的稳定发布代码，不接受未经测试的直接功能合入。
- 建议从 `dev` 切出语义清晰的特性或修复分支，例如 `feat/xxx` 或 `fix/xxx`。

## 项目结构

- `server/`：FastAPI + SQLite 零明文服务端与部署脚本（`server/deploy/`）
- `e2ee_app/`：Flutter 跨平台聊天客户端（Android / iOS / Windows）
- `e2ee_admin/`：Windows 远程 SSH 服务器管理端
- `e2ee_web/`：独立 Flutter Web 浏览器客户端（如当前分支包含）
- `docs/`：项目静态主页（GitHub Pages）

## 本地开发与验证

提交 PR 前，请针对改动涉及的模块运行对应的测试与静态分析：

```bash
# 服务端测试（Python 3.12）
cd server
pip install -r requirements.txt -r requirements-dev.txt
pytest tests/ -v

# 主聊天客户端（Flutter 3.50.2）
cd ../e2ee_app
flutter pub get
flutter analyze --no-fatal-infos
flutter test

# Windows 远程管理端
cd ../e2ee_admin
flutter pub get
flutter analyze
flutter test
```

若改动涉及 `e2ee_web/`（当目录存在时），请同时执行：

```bash
cd e2ee_web
flutter pub get
flutter analyze
flutter test --no-pub
```

## 安全与代码提交要求

1. **严禁提交敏感信息**：不要在代码、测试、配置或截图里包含真实服务器 IP、私有域名、账号密码、令牌、私钥、证书或数据库文件，示例配置请统一使用 `chat.example.com` 等占位符。
2. **保持零明文边界**：涉及消息、附件、密钥或本地存储的改动，必须明确说明对端到端加密与服务端零明文假设的影响，并补充对应单元测试。
3. **提交信息规范**：推荐使用 Conventional Commits 风格，例如 `feat(app): ...`、`fix(server): ...`、`docs: ...`、`ci: ...`。
4. **保持改动聚焦**：每个 PR 尽量聚焦单一问题或功能，并认真填写 Pull Request 模板中的测试与自查清单。

## 许可证

向本仓库提交贡献即表示你同意你的代码遵循本项目相同的 [GNU GPLv3](LICENSE) 开源许可证发布。
