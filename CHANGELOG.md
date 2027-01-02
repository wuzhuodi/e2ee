# 更新日志

## v2.0.0

### 品牌升级与视觉焕新
- **全新品牌名称 `Qivern`**：全项目应用名称与对外展示统一更名为 **Qivern**（聊天客户端 `Qivern`、Web 客户端 `Qivern Web`、Windows 远程管理端 `Qivern Server Admin`、服务端与项目文档同步更新；Windows 可执行文件分别命名为 `Qivern.exe` 与 `QivernAdmin.exe`）。
- **全新明暗双版图标与 iOS 18+ 自定义明暗图标支持**：
  - iOS（`AppIcon.appiconset`）升级为 Xcode 16 / iOS 18+ 通用单尺寸 1024×1024 图标集，同时提供浅色版（`Qivern_Bright`）、深色版（`Qivern_Dark`）及着色版（Tinted）三套外观，自动适配 iOS 系统浅色/深色/着色主屏幕自定义图标；
  - Android（常规 `mipmap` 及 API 26+ 自适应图标 `adaptive-icon`）、Windows（多分辨率 `.ico` 聊天端与管理端）、Web（`favicon.png` / `apple-touch-icon.png` / PWA icons）统一采用深色版 Qivern 图标；
  - 客户端登录页、Windows 管理端与项目主页同步接入全新 Qivern 品牌图标，支持跟随浅色/深色主题自动切换。
- **发布产物统一命名**：四端发布产物统一为 `qivern-arm64-v8a-release.apk`、`qivern-armeabi-v7a-release.apk`、`qivern-unsigned.ipa`、`qivern-windows.zip`、`qivern-admin-windows.zip` 与 `qivern-web.zip`。

### 升级与兼容性说明
- 保留既有应用包名（`io.github.wuzhuodi.e2ee`）、本地加密存储命名空间与服务端通信协议兼容，老版本升级至 `v2.0.0` 可无缝保留本地聊天记录、身份密钥与服务器数据。

---

## v1.5.1

### 问题修复与体验优化
- 原生客户端与 Web 端登录页服务器地址支持省略 `https://` 前缀（例如直接填写 `chat.example.com` 或 `chat.example.com:8443` 自动补全 `https://`），显式填写 `https://` / `http://` 时保留原有安全策略（原生端仅允许本机/局域网私有 IP 明文 HTTP，Web 端强制 HTTPS）。
- 修复原生客户端与 Web 端解锁初始化、锁屏、退出及 WebSocket 并发重连、踢人、强制升级间的状态竞态，防止过期异步任务重新挂载数据库或回写附件缓存。
- 修复宽窄屏切换叠加锁屏时的通知与未读数异常、页面卸载后继续回调、欢迎向导交接失败清理与历史消息加载失败无法重试的问题。
- 主密码验证改为按用户串行处理，修复并发验证覆盖退避计数的问题。
- 修复视频保存与临时预览文件清理之间的竞态，并补齐桌面预览失败时的清理。
- Web 附件下载改为流式接收并强制校验 50 MB 上限，选图前增加大小检查；修复 IndexedDB 边界分页与事务错误处理。
- Windows 远程管理端备份增加数量限制并串行执行快照清理与创建。

### 工程化
- CI 补入 `e2ee_web` 静态分析与单元测试，PR 触发范围扩展至 `main` 与 `dev`；修正 `docs/index.html` 发布包数量说明并补充回归用例。

---

## v1.5.0

### 功能新增
- **独立浏览器客户端（`e2ee_web/`）**：
  - 新增基于 Flutter Web 与 Signal 协议（libsignal WASM）的独立 Web 聊天客户端，支持 1 对 1 单聊、加密群聊及图片、视频、文件加密收发（上限 50 MB）。
  - 聊天记录采用浏览器 IndexedDB 本地加密存储（AES-256-GCM-SIV + HMAC-SHA256 联系人盲索引），零明文跨 JS 桥；支持主密码与 PIN 码解锁、切换标签页隐私遮罩、最近登录服务器历史与严格 HTTPS 服务器地址校验。
  - 遵循服务端强制屏幕保护策略（开启强制防截屏或强制防录屏时禁止在浏览器端解锁），不提供虚假的系统级防录屏承诺，并移除网页端水印功能。
  - 配套本地构建脚本 `e2ee_web/tool/build.ps1`、本地静态预览服务 `tool/serve.py`、浏览器端加解密自检页 `tool/check.dart` 及可选跨域辅助脚本 `tool/demo_cors.py`。
- **桌面端 / 宽屏响应式两列布局（`e2ee_app/` 与 `e2ee_web/`）**：
  - 窗口宽度达到 840px 及以上时自动切换为两列布局（左侧自适应会话列表 + 右侧内联聊天面板），支持当前会话高亮与快捷关闭会话；缩窄至 840px 以下自动回退为单列导航。
  - 支持窄屏点进会话后拉宽窗口自动合并回宽屏两列布局，并保持当前会话打开与活跃通知状态连续；若在窄屏手动返回会话列表后再拉宽，则保持右侧空态。
  - 会话列表顶部新增当前服务器地址展示栏与圆角「搜索会话」实时过滤框（支持一键清空，锁定时自动重置）。
  - 聊天页消息气泡最大宽度改为基于聊天面板实际宽度自适应计算（上限 560px），优化宽屏阅读体验。
- **登录页视觉升级（`e2ee_app/`）**：
  - 升级为与 Web 端统一的柔和渐变背景与居中悬浮圆角卡片布局，新增品牌标识头、圆角前缀图标输入框及最近登录服务器快捷选择，保留公网明文 HTTP 风险警告与自动登录选项。

### 清理与工程化
- 删除已废弃的早期命令行原型 `e2ee_client/` 与加密验证原型 `e2ee_prototype/`。
- 删除已停用的 `codemagic.yaml`（iOS 构建已统一由 `.github/workflows/release.yml` 维护）。
- 精简 `.gitignore` 顶部遗留的无关目录规则，并同步更新 `README.md` 与 `e2ee_web/README.md`。
- 新增 `e2ee_app/test/responsive_layout_test.dart`，覆盖宽屏双列、会话搜索、窄屏单列跳转及窄屏拉宽自动切换回两列布局。

### 升级说明
- 本次升级未改变服务端核心通信协议，兼容 `v1.4.x` 服务端；如需部署独立 Web 端并跨域访问聊天服务，请参考 `e2ee_web/README.md` 配置反向代理与 CORS。
- 聊天记录仍仅保存在各客户端设备（或浏览器）本地，不同设备与浏览器之间不自动同步；清除浏览器站点数据会删除 Web 端本地聊天记录与本地密钥。

### 构建产物说明（正式 / 预发布标签触发 CI 时）
- `app-arm64-v8a-release.apk`：Android 64 位安装包（绝大多数现代 Android 手机首选）。
- `app-armeabi-v7a-release.apk`：Android 32 位兼容安装包（仅限较老的 32 位 Android 设备）。
- `e2ee_app-unsigned.ipa`：iOS 未签名安装包（需自行侧载签名）。
- `e2ee_app-windows.zip`：Windows 聊天客户端压缩包。
- `e2ee_admin-windows.zip`：Windows 远程服务器管理端压缩包。
- `e2ee_web.zip`：Web 浏览器客户端静态构建压缩包。
- `SHA256SUMS.txt`：全部发布产物的 SHA-256 校验值清单。
