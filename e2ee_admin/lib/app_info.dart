/// 管理端应用名称、版本号、版权与 GitHub 仓库常量。
/// 正式/预发布构建时可通过 `--dart-define=APP_VERSION=<tag>` 自动同步版本号，避免与发布标签漂移。
const String kAdminAppName = 'E2EE Server Admin';
const String kAdminAppVersion = String.fromEnvironment(
  'APP_VERSION',
  defaultValue: '1.4.0-rc.3',
);
const String kCopyrightOwner = 'Wu Zhuodi';
const String kGitHubRepo = 'wuzhuodi/e2ee';
