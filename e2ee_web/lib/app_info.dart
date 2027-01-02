/// 应用对外显示的名称、版本与仓库信息（界面、关于页、更新检查、通知等统一引用）。
/// 正式/预发布构建时可通过 `--dart-define=APP_VERSION=<tag>` 自动同步版本号，避免与发布标签漂移。
const bool kLocalPreview = bool.fromEnvironment('LOCAL_PREVIEW');
const String kAppName = 'Qivern Web';
const String kAppVersion = String.fromEnvironment(
  'APP_VERSION',
  defaultValue: '2.1.0',
);
const String kGitHubRepo = 'wuzhuodi/qivern';
