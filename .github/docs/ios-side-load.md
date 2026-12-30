# iOS 构建与侧载指南

本项目 iOS 端通过 **GitHub Actions 的 macOS 运行器**构建未签名 IPA，再用 **AltStore / Sideloadly** + 免费 Apple ID 重新签名侧载（Windows 上无需 Mac）。

## 一、构建流程（GitHub Actions）

### 1. 推送代码到 GitHub

```bash
# 在项目根目录（包含 server/ e2ee_app/ .github/ 等）
git init
git add .
git commit -m "init e2e chat"
git branch -M main
git remote add origin https://github.com/wuzhuodi/e2ee.git
git push -u origin main
```

### 2. 触发 iOS 构建

两种方式：
- **手动触发**：GitHub 仓库 → `Actions` → 左侧 `Build All (Release)` → `Run workflow` 按钮（可选择仅构建 `ios`）。
- **打 tag 触发**：在 `dev` 分支推送预发布标签（如 `v1.4.0-rc.3`），或在合并 `main` 后打正式标签。

### 3. 下载 IPA

构建完成后（约 10~15 分钟），到 `Actions` → 该次运行 → 底部 `Artifacts` → 下载 `ios-unsigned-ipa`（解压得到 `e2ee_app-unsigned.ipa`），或直接在对应 GitHub Release 下载。

> 说明：这产出的 IPA 是**未签名**的（`--no-codesign`），无法直接安装，需用下面的工具以免费 Apple ID 重签名。

## 二、侧载（Windows，免费 Apple ID）

### 方式 A：Sideloadly（推荐，操作简单）

1. 下载安装 [Sideloadly](https://sideloadly.io/)（Windows 版）。
2. 把 iPhone 用数据线连到电脑，并**信任此电脑**。
3. 打开 Sideloadly：
   - 把 `e2ee_app-unsigned.ipa` 拖进 Sideloadly。
   - 输入你的 **免费 Apple ID**（会用于自动注册签名证书）。
   - 点击 `Start`，等待签名 + 安装完成。
4. 安装后用 Apple ID 登录 iPhone 的「设置 → 通用 → VPN 与设备管理」，信任你的开发者证书即可打开 app。

### 方式 B：AltStore

1. 安装 [AltStore](https://altstore.io/)（Windows 版，需要配合 AltServer）。
2. 用 AltStore 的「My Apps」导入 IPA 安装。

## 三、免费 Apple ID 的限制（重要）

| 项目 | 说明 |
|---|---|
| 证书有效期 | 免费证书 **7 天过期**，需每 7 天重新签名安装 |
| 应用数量 | 每个免费 Apple ID 最多侧载 **3 个应用** |
| 设备数 | 单个账号注册设备数量有限 |
| 后台推送 | 无 APNs，app 退到后台**无法实时收消息**，需打开 app 同步 |
| 过期后果 | 到期后 app 闪退无法打开，需重新侧载 |

> 注意：Sideloadly 支持「自动重签」功能，可以减轻 7 天重签的麻烦（具体以工具当前版本为准）。

## 四、客户端配置

安装后打开 app，登录页填写你自行部署的服务器地址（例如）：

```
https://chat.example.com
```

（生产走 HTTPS + Cloudflare，iOS 的 ATS 会放行 HTTPS。）

## 五、第一版已知限制（iOS 端）

- 无后台实时推送（方案第 8.2 节说明）。
- 免费证书 7 天过期。
- 换机/卸载丢聊天记录和私钥（无历史同步）。
