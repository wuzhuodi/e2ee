## 变更摘要

<!-- 简要说明本次 PR 解决了什么问题或新增了什么功能 -->

- 关联 Issue：（如有，请填写 `Closes #123`）

## 变更类型

- [ ] 功能新增（feat）
- [ ] 问题修复（fix）
- [ ] 安全加固（security）
- [ ] 文档 / 社区规范（docs）
- [ ] 工程化 / CI / 依赖调整（chore / ci / refactor）

## 涉及模块

- [ ] `server/`（FastAPI 服务端 / 部署脚本）
- [ ] `e2ee_app/`（Android / iOS / Windows 客户端）
- [ ] `e2ee_admin/`（Windows 远程管理端）
- [ ] `e2ee_web/`（Web 浏览器客户端）
- [ ] `.github/` 或项目文档

## 测试与验证

<!-- 请列出已运行的测试命令与实测结果 -->

- [ ] 服务端：`pytest tests/ -v` 通过（若涉及 `server/`）
- [ ] 主应用：`flutter analyze --no-fatal-infos` 与 `flutter test` 通过（若涉及 `e2ee_app/`）
- [ ] 管理端：`flutter analyze` 与 `flutter test` 通过（若涉及 `e2ee_admin/`）
- [ ] Web 端：`flutter analyze` 与 `flutter test --no-pub` 通过（若涉及 `e2ee_web/`）

## 提交前自查

- [ ] 目标分支为 `dev`（非正式发版合并请勿直接提交至 `main`）
- [ ] 未包含真实服务器 IP、私有域名、账号密码、Token、私钥或个人本地文档
- [ ] 若涉及加密协议、存储或鉴权逻辑，已同步评估安全边界并补充测试
