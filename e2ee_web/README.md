# E2EE Web 本地预览

此目录是独立的 Flutter Web 包，包含自己的源码、依赖锁、测试和静态资源。构建时无需修改或编译其他客户端，无需启动项目的 Python 聊天服务。原生客户端的修复不会自动同步到此副本，协议升级时需要单独回归测试。

## 预览

在本目录使用 Flutter 3.50.2、Python 3.12。第一次构建需要获取依赖及 libsignal 的 WebAssembly 文件。使用标准 dart2js 构建，保留 libsignal 提供的 WASM 模块。

~~~powershell
flutter pub get
flutter build web --no-web-resources-cdn --no-wasm-dry-run --dart-define=LOCAL_PREVIEW=true
python tool/serve.py
~~~

Windows 用户也可用 `.\tool\build.ps1` 代替上面两条 Flutter 命令。它会先清理生成的资源目录上的只读标记，避免覆盖构建时无法写入。带上 `-Check` 参数可单独构建下方的浏览器自检页面。

打开 [本地预览](http://127.0.0.1:8790/)。如已构建，重新预览只需运行最后一条命令。预览服务只监听 IPv4 回环地址，仅提供静态文件和本机已安装的 Noto Sans SC 字体（如有）。用 Ctrl+C 停止前台预览进程。

- **登录** 需要已有账号，自行填写可信服务器的完整 HTTPS 地址，如 `https://chat.example.com`。支持端口和路径前缀，前缀后应能访问 `/api/` 和 `/ws`。首次使用不预设服务器，登录后保留最近使用的地址。自动登录默认关闭。切换到新设备登录可能使同一账号的旧连接下线，请用测试账号。
- 网页直连所选服务器，令牌通过 WSS 首帧传递。不要把本地预览地址填入服务器栏。客户端拒绝自动跟随 API 重定向，请填写最终地址。
- 聊天记录保存在当前站点的 IndexedDB。更换浏览器、站点、端口或清除站点数据可能失去本地历史记录和身份密钥。请避免在共享电脑使用真实账号。为避免密钥状态冲突，同一浏览器来源仅允许一个活动标签页。

## 允许跨域登录

只有网页和聊天服务不同源时才需要配置。构建或启动预览不会更改服务端、反向代理或官网。服务器管理员可单独在测试机上运行 [demo_cors.py](tool/demo_cors.py)，只为 HTTPS 下的 `/api/` 开放来源 `http://127.0.0.1:8790`。用 `localhost` 或不同端口打开页面无法匹配。

脚本适用于使用项目 Nginx 模板的 Linux 系统，要求 `/etc/nginx/sites-enabled/chat` 链接到 `/etc/nginx/sites-available/chat`，具备 Python 3.8+、systemd、curl 和有效的 HTTPS 证书。将脚本单独复制到测试机，以下域名替换为聊天服务的真实域名。

~~~sh
sudo python3 demo_cors.py chat.example.com
~~~

脚本先校验站点和域名，在 `/var/backups/chat-cors-*/chat` 中备份原配置，然后检查并平滑重载 Nginx。启用时会从服务器本机验证各类预检和未登录请求，失败时回滚。它不修改聊天服务、账号、限流或 WebSocket 配置。如网关还单独校验 WebSocket 的 Origin，需要在网关允许同一来源。

测试结束后，在同一台服务器执行以下命令移除预览规则。

~~~sh
sudo python3 demo_cors.py chat.example.com --remove
~~~

请在测试期间确保本机该端口只提供可信代码。生产环境应使用专用 HTTPS 站点的精确来源（协议、主机和端口，不含路径），避免通配符。浏览器可能将证书、网络和跨域错误统一显示为连接失败。

## 浏览器限制

- 需要支持 WebAssembly、Web Crypto、IndexedDB、Web Locks 的现代浏览器。静态资源需要通过 HTTPS 或本机预览地址加载，不能直接双击 HTML。构建目录为 `build/web`，保留 `pkg/`、`canvaskit/`、`assets/`，WASM 的 MIME 类型应为 `application/wasm`。
- 预览提供页面隔离响应头。libsignal 9.0.2 的 flutter_rust_bridge 加载器在初始化时需要 JS 动态求值，预览页的 CSP 中允许 `'unsafe-eval'`。不要在此来源混放不可信内容或引入第三方脚本。此版本仅供本地评估。
- 页面关闭或被浏览器冻结时不保证在线、重连或收到通知。主密码与 PIN 可用，原生硬件生物识别、系统防截屏、防录屏和托盘常驻不可用。要求系统级屏幕保护的账号应使用原生客户端。
- 切换到后台时会显示隐私遮罩。每次解锁前都需要联网核对服务端屏幕保护策略。
- 浏览器通过下载保存文件，视频播放取决于浏览器编解码支持。附件上限为 50 MB，在内存处理大文件、图片压缩或密码派生时可能短时卡顿。

## 独立验证

~~~powershell
dart analyze
flutter test --no-pub test/server_selection_test.dart
flutter build web --no-web-resources-cdn --no-wasm-dry-run --target tool/check.dart --output build/check
python tool/serve.py --check --port 8791
~~~

打开 [浏览器自检](http://127.0.0.1:8791/)，等待 PASS 或 FAIL。自检用模拟 HTTP 响应检查选服，用两个测试身份实际运行 Signal 双向加解密，并验证附件 v1/v2、主密码、PIN、IndexedDB 分页、重新打开和清除。自检使用单独端口和独立构建产物，结束后清理测试账号数据。
