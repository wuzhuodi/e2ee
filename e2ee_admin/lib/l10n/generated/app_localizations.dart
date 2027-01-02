import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('zh'),
  ];

  /// No description provided for @commonCancel.
  ///
  /// In zh, this message translates to:
  /// **'取消'**
  String get commonCancel;

  /// No description provided for @commonClose.
  ///
  /// In zh, this message translates to:
  /// **'关闭'**
  String get commonClose;

  /// No description provided for @commonDone.
  ///
  /// In zh, this message translates to:
  /// **'完成'**
  String get commonDone;

  /// No description provided for @commonCopy.
  ///
  /// In zh, this message translates to:
  /// **'复制'**
  String get commonCopy;

  /// No description provided for @commonBrowse.
  ///
  /// In zh, this message translates to:
  /// **'浏览…'**
  String get commonBrowse;

  /// No description provided for @commonAbout.
  ///
  /// In zh, this message translates to:
  /// **'关于'**
  String get commonAbout;

  /// No description provided for @commonLater.
  ///
  /// In zh, this message translates to:
  /// **'稍后'**
  String get commonLater;

  /// No description provided for @commonShowContent.
  ///
  /// In zh, this message translates to:
  /// **'显示内容'**
  String get commonShowContent;

  /// No description provided for @commonHideContent.
  ///
  /// In zh, this message translates to:
  /// **'隐藏内容'**
  String get commonHideContent;

  /// No description provided for @commonShowPassword.
  ///
  /// In zh, this message translates to:
  /// **'显示密码'**
  String get commonShowPassword;

  /// No description provided for @commonHidePassword.
  ///
  /// In zh, this message translates to:
  /// **'隐藏密码'**
  String get commonHidePassword;

  /// No description provided for @commonEnabled.
  ///
  /// In zh, this message translates to:
  /// **'已开启'**
  String get commonEnabled;

  /// No description provided for @commonDisabled.
  ///
  /// In zh, this message translates to:
  /// **'已关闭'**
  String get commonDisabled;

  /// No description provided for @commonForcedOn.
  ///
  /// In zh, this message translates to:
  /// **'已强制开启'**
  String get commonForcedOn;

  /// No description provided for @commonNotForced.
  ///
  /// In zh, this message translates to:
  /// **'未强制'**
  String get commonNotForced;

  /// No description provided for @commonOnline.
  ///
  /// In zh, this message translates to:
  /// **'在线'**
  String get commonOnline;

  /// No description provided for @commonOffline.
  ///
  /// In zh, this message translates to:
  /// **'离线'**
  String get commonOffline;

  /// No description provided for @langTitle.
  ///
  /// In zh, this message translates to:
  /// **'选择语言'**
  String get langTitle;

  /// No description provided for @langSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'您可以随时在顶部栏切换语言'**
  String get langSubtitle;

  /// No description provided for @langContinue.
  ///
  /// In zh, this message translates to:
  /// **'继续'**
  String get langContinue;

  /// No description provided for @langNameZh.
  ///
  /// In zh, this message translates to:
  /// **'简体中文'**
  String get langNameZh;

  /// No description provided for @langNameEn.
  ///
  /// In zh, this message translates to:
  /// **'English'**
  String get langNameEn;

  /// No description provided for @langSwitchTooltip.
  ///
  /// In zh, this message translates to:
  /// **'切换语言'**
  String get langSwitchTooltip;

  /// No description provided for @langShortZh.
  ///
  /// In zh, this message translates to:
  /// **'中文'**
  String get langShortZh;

  /// No description provided for @langShortEn.
  ///
  /// In zh, this message translates to:
  /// **'EN'**
  String get langShortEn;

  /// No description provided for @errOperationFailed.
  ///
  /// In zh, this message translates to:
  /// **'操作失败，请检查网络连接或服务器配置'**
  String get errOperationFailed;

  /// No description provided for @errTimeout.
  ///
  /// In zh, this message translates to:
  /// **'连接或命令执行超时，请检查服务器 IP、SSH 端口及网络代理设置'**
  String get errTimeout;

  /// No description provided for @errSshAuthFailed.
  ///
  /// In zh, this message translates to:
  /// **'SSH 认证失败，请检查用户名、密码或私钥是否正确'**
  String get errSshAuthFailed;

  /// No description provided for @errSshAuthAborted.
  ///
  /// In zh, this message translates to:
  /// **'已取消连接（主机指纹未确认或认证中止）'**
  String get errSshAuthAborted;

  /// No description provided for @errSshHostKeyFailed.
  ///
  /// In zh, this message translates to:
  /// **'服务器 SSH 主机密钥校验未通过，连接已中止'**
  String get errSshHostKeyFailed;

  /// No description provided for @errSshChannelOpenFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法打开远程 SSH 会话通道，请稍后重试'**
  String get errSshChannelOpenFailed;

  /// No description provided for @errSocketRefused.
  ///
  /// In zh, this message translates to:
  /// **'连接被拒绝，请确认服务器 SSH 服务已启动且端口号正确'**
  String get errSocketRefused;

  /// No description provided for @errSocketTimedOut.
  ///
  /// In zh, this message translates to:
  /// **'连接服务器超时，请检查防火墙或本地代理（如 TUN 模式）是否拦截了 SSH 端口'**
  String get errSocketTimedOut;

  /// No description provided for @errSocketHostLookup.
  ///
  /// In zh, this message translates to:
  /// **'无法解析服务器域名或地址，请检查输入是否正确'**
  String get errSocketHostLookup;

  /// No description provided for @errSocketGeneric.
  ///
  /// In zh, this message translates to:
  /// **'网络连接异常，无法通过 SSH 连接到服务器'**
  String get errSocketGeneric;

  /// No description provided for @errFileSystem.
  ///
  /// In zh, this message translates to:
  /// **'本地文件读写失败，请检查文件路径和访问权限'**
  String get errFileSystem;

  /// No description provided for @errInvalidFormat.
  ///
  /// In zh, this message translates to:
  /// **'密钥或返回数据格式无效，请检查私钥内容或服务端目录'**
  String get errInvalidFormat;

  /// No description provided for @errReadSecretFailed.
  ///
  /// In zh, this message translates to:
  /// **'从系统凭据管理器读取已保存的 SSH 凭据失败：{detail}'**
  String errReadSecretFailed(String detail);

  /// No description provided for @errWriteSecretFailed.
  ///
  /// In zh, this message translates to:
  /// **'保存 SSH 凭据到系统凭据管理器失败：{detail}'**
  String errWriteSecretFailed(String detail);

  /// No description provided for @errDeleteSecretFailed.
  ///
  /// In zh, this message translates to:
  /// **'从系统凭据管理器清除 SSH 凭据失败，请手动检查凭据管理器：{detail}'**
  String errDeleteSecretFailed(String detail);

  /// No description provided for @errLoadKnownHostsFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法读取系统安全存储中的 SSH 主机指纹列表：{detail}'**
  String errLoadKnownHostsFailed(String detail);

  /// No description provided for @errMigrateKnownHostsFailed.
  ///
  /// In zh, this message translates to:
  /// **'迁移 SSH 主机指纹至系统安全存储失败：{detail}'**
  String errMigrateKnownHostsFailed(String detail);

  /// No description provided for @errKnownHostsNotObject.
  ///
  /// In zh, this message translates to:
  /// **'known_hosts 根节点不是 JSON 对象'**
  String get errKnownHostsNotObject;

  /// No description provided for @errKnownHostsCorrupted.
  ///
  /// In zh, this message translates to:
  /// **'系统安全存储中的 SSH 主机指纹数据已损坏，已拒绝自动降级信任，请排查凭据管理器：{detail}'**
  String errKnownHostsCorrupted(String detail);

  /// No description provided for @errSaveKnownHostsFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法将 SSH 主机指纹安全保存到系统凭据管理器，已拒绝明文回退，请检查系统凭据管理器服务状态：{detail}'**
  String errSaveKnownHostsFailed(String detail);

  /// No description provided for @sshInvalidAppDir.
  ///
  /// In zh, this message translates to:
  /// **'服务端部署目录必须为规范绝对路径（不可含 . / ..、// 或末尾斜杠）'**
  String get sshInvalidAppDir;

  /// No description provided for @sshInvalidServiceName.
  ///
  /// In zh, this message translates to:
  /// **'systemd 服务名格式不合法或包含不支持的字符'**
  String get sshInvalidServiceName;

  /// No description provided for @sshSelectPrivateKey.
  ///
  /// In zh, this message translates to:
  /// **'请选择本地 SSH 私钥文件'**
  String get sshSelectPrivateKey;

  /// No description provided for @sshPrivateKeyNotFound.
  ///
  /// In zh, this message translates to:
  /// **'指定的 SSH 私钥文件不存在'**
  String get sshPrivateKeyNotFound;

  /// No description provided for @sshEnterPassword.
  ///
  /// In zh, this message translates to:
  /// **'请输入 SSH 登录密码'**
  String get sshEnterPassword;

  /// No description provided for @sshKnownHostEntryCorrupted.
  ///
  /// In zh, this message translates to:
  /// **'本地已知主机指纹记录已损坏，为防止中间人攻击已拒绝连接，请核实后重置主机指纹'**
  String get sshKnownHostEntryCorrupted;

  /// No description provided for @sshDisconnected.
  ///
  /// In zh, this message translates to:
  /// **'SSH 连接已断开'**
  String get sshDisconnected;

  /// No description provided for @sshInitialLogsFailed.
  ///
  /// In zh, this message translates to:
  /// **'初始读取服务日志失败：{detail}'**
  String sshInitialLogsFailed(String detail);

  /// No description provided for @sshNotConnected.
  ///
  /// In zh, this message translates to:
  /// **'当前未连接到服务器，请先建立 SSH 连接'**
  String get sshNotConnected;

  /// No description provided for @sshNoProfileSelected.
  ///
  /// In zh, this message translates to:
  /// **'尚未选择服务器配置'**
  String get sshNoProfileSelected;

  /// No description provided for @sshVenvNotFound.
  ///
  /// In zh, this message translates to:
  /// **'未找到服务端 Python 虚拟环境，请确认部署路径是否正确'**
  String get sshVenvNotFound;

  /// No description provided for @sshRemoteExecFailed.
  ///
  /// In zh, this message translates to:
  /// **'远程执行失败：{detail}'**
  String sshRemoteExecFailed(String detail);

  /// No description provided for @sshRemoteNoOutput.
  ///
  /// In zh, this message translates to:
  /// **'远程服务器未返回结果（退出码 {exitCode}）'**
  String sshRemoteNoOutput(String exitCode);

  /// No description provided for @sshRemoteInvalidResponse.
  ///
  /// In zh, this message translates to:
  /// **'远程管理脚本返回格式异常'**
  String get sshRemoteInvalidResponse;

  /// No description provided for @sshServerRejectedRequest.
  ///
  /// In zh, this message translates to:
  /// **'服务端拒绝了该管理请求'**
  String get sshServerRejectedRequest;

  /// No description provided for @sshUnsupportedServiceAction.
  ///
  /// In zh, this message translates to:
  /// **'不支持的服务控制动作'**
  String get sshUnsupportedServiceAction;

  /// No description provided for @sshSudoPasswordRequired.
  ///
  /// In zh, this message translates to:
  /// **'当前 SSH 账号无免密 sudo 权限，请使用 root 账号或配置免密 systemctl 权限'**
  String get sshSudoPasswordRequired;

  /// No description provided for @sshServiceOpFailed.
  ///
  /// In zh, this message translates to:
  /// **'服务操作失败'**
  String get sshServiceOpFailed;

  /// No description provided for @sshServiceOpFailedDetail.
  ///
  /// In zh, this message translates to:
  /// **'服务操作失败：{detail}'**
  String sshServiceOpFailedDetail(String detail);

  /// No description provided for @sshReadLogsFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法读取日志：{detail}'**
  String sshReadLogsFailed(String detail);

  /// No description provided for @sshNoLogsOutput.
  ///
  /// In zh, this message translates to:
  /// **'（暂无服务日志输出）'**
  String get sshNoLogsOutput;

  /// No description provided for @sshBackupPermissionDenied.
  ///
  /// In zh, this message translates to:
  /// **'当前非 root SSH 账号无权向服务端 data/.backups 目录写入备份，请使用 root 或赋予该账号 chat 组写权限'**
  String get sshBackupPermissionDenied;

  /// No description provided for @sshBackupInvalidPath.
  ///
  /// In zh, this message translates to:
  /// **'生成远程数据库快照失败（路径校验未通过）'**
  String get sshBackupInvalidPath;

  /// No description provided for @sshRemoteInvalidUsername.
  ///
  /// In zh, this message translates to:
  /// **'用户名格式无效（需为 1~64 位且不能包含空白或控制字符）'**
  String get sshRemoteInvalidUsername;

  /// No description provided for @sshRemoteMissingParams.
  ///
  /// In zh, this message translates to:
  /// **'缺少管理请求参数'**
  String get sshRemoteMissingParams;

  /// No description provided for @sshRemoteDecodeFailed.
  ///
  /// In zh, this message translates to:
  /// **'管理请求参数解码失败'**
  String get sshRemoteDecodeFailed;

  /// No description provided for @sshRemoteAppDirNotFound.
  ///
  /// In zh, this message translates to:
  /// **'未在 {appDir} 找到服务端程序目录，请检查部署路径'**
  String sshRemoteAppDirNotFound(String appDir);

  /// No description provided for @sshRemotePasswordTooShort.
  ///
  /// In zh, this message translates to:
  /// **'密码长度至少需要 8 位'**
  String get sshRemotePasswordTooShort;

  /// No description provided for @sshRemoteNewPasswordTooShort.
  ///
  /// In zh, this message translates to:
  /// **'新密码长度至少需要 8 位'**
  String get sshRemoteNewPasswordTooShort;

  /// No description provided for @sshRemoteUserExists.
  ///
  /// In zh, this message translates to:
  /// **'用户 {username} 已存在'**
  String sshRemoteUserExists(String username);

  /// No description provided for @sshRemoteUserNotFound.
  ///
  /// In zh, this message translates to:
  /// **'用户 {username} 不存在'**
  String sshRemoteUserNotFound(String username);

  /// No description provided for @sshRemoteGroupNotFound.
  ///
  /// In zh, this message translates to:
  /// **'该群组不存在或已被解散'**
  String get sshRemoteGroupNotFound;

  /// No description provided for @sshRemoteUnknownAction.
  ///
  /// In zh, this message translates to:
  /// **'未知管理操作: {action}'**
  String sshRemoteUnknownAction(String action);

  /// No description provided for @sshRemoteServerError.
  ///
  /// In zh, this message translates to:
  /// **'服务端执行异常: {detail}'**
  String sshRemoteServerError(String detail);

  /// No description provided for @sshRemoteUptimeDays.
  ///
  /// In zh, this message translates to:
  /// **'{days} 天 {hours} 小时 {mins} 分钟'**
  String sshRemoteUptimeDays(String days, String hours, String mins);

  /// No description provided for @sshRemoteUptimeHours.
  ///
  /// In zh, this message translates to:
  /// **'{hours} 小时 {mins} 分钟'**
  String sshRemoteUptimeHours(String hours, String mins);

  /// No description provided for @sshRemoteUptimeMins.
  ///
  /// In zh, this message translates to:
  /// **'{mins} 分钟'**
  String sshRemoteUptimeMins(String mins);

  /// No description provided for @updateGitHubUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'GitHub 服务暂时不可用，请稍后再试'**
  String get updateGitHubUnavailable;

  /// No description provided for @updateFetchFailed.
  ///
  /// In zh, this message translates to:
  /// **'获取版本更新信息失败，请稍后重试'**
  String get updateFetchFailed;

  /// No description provided for @updateFormatError.
  ///
  /// In zh, this message translates to:
  /// **'版本信息格式异常，请稍后重试'**
  String get updateFormatError;

  /// No description provided for @updateTimeout.
  ///
  /// In zh, this message translates to:
  /// **'连接 GitHub 检查更新超时，请稍后重试'**
  String get updateTimeout;

  /// No description provided for @updateTlsFailed.
  ///
  /// In zh, this message translates to:
  /// **'连接 GitHub 安全校验失败，请检查网络环境'**
  String get updateTlsFailed;

  /// No description provided for @updateNetworkFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法连接 GitHub 检查更新，请检查网络连接'**
  String get updateNetworkFailed;

  /// No description provided for @updateParseFailed.
  ///
  /// In zh, this message translates to:
  /// **'解析版本更新信息失败，请稍后重试'**
  String get updateParseFailed;

  /// No description provided for @updateCheckFailed.
  ///
  /// In zh, this message translates to:
  /// **'检查更新失败，请稍后重试'**
  String get updateCheckFailed;

  /// No description provided for @updateRateLimited.
  ///
  /// In zh, this message translates to:
  /// **'检查更新过于频繁，请稍后再试'**
  String get updateRateLimited;

  /// No description provided for @updateNewVersionTitle.
  ///
  /// In zh, this message translates to:
  /// **'发现新版本 v{version}'**
  String updateNewVersionTitle(String version);

  /// No description provided for @updateVersionCompare.
  ///
  /// In zh, this message translates to:
  /// **'当前版本：v{current}  ->  最新正式版：v{latest}'**
  String updateVersionCompare(String current, String latest);

  /// No description provided for @updateVersionCompareWithDate.
  ///
  /// In zh, this message translates to:
  /// **'当前版本：v{current}  ->  最新正式版：v{latest}（{date}）'**
  String updateVersionCompareWithDate(
    String current,
    String latest,
    String date,
  );

  /// No description provided for @updateDefaultReleaseNotes.
  ///
  /// In zh, this message translates to:
  /// **'请前往 GitHub Release 页面查看详情并下载 qivern-admin-windows.zip。'**
  String get updateDefaultReleaseNotes;

  /// No description provided for @updateLinkCopied.
  ///
  /// In zh, this message translates to:
  /// **'已复制下载页面链接到剪贴板'**
  String get updateLinkCopied;

  /// No description provided for @updateCopyLink.
  ///
  /// In zh, this message translates to:
  /// **'复制链接'**
  String get updateCopyLink;

  /// No description provided for @updateGoDownload.
  ///
  /// In zh, this message translates to:
  /// **'前往下载'**
  String get updateGoDownload;

  /// No description provided for @updateUntrustedUrlBlocked.
  ///
  /// In zh, this message translates to:
  /// **'已拦截不受信任的更新下载链接'**
  String get updateUntrustedUrlBlocked;

  /// No description provided for @updateBrowserFallbackCopied.
  ///
  /// In zh, this message translates to:
  /// **'无法直接打开浏览器，已将下载链接复制到剪贴板'**
  String get updateBrowserFallbackCopied;

  /// No description provided for @updateOnlyLatestHint.
  ///
  /// In zh, this message translates to:
  /// **'仅检查 GitHub 最新正式版（Latest），排除草稿版本'**
  String get updateOnlyLatestHint;

  /// No description provided for @updateAutoCheckEnabled.
  ///
  /// In zh, this message translates to:
  /// **'已开启每次启动自动检查更新'**
  String get updateAutoCheckEnabled;

  /// No description provided for @updateAutoCheckDisabled.
  ///
  /// In zh, this message translates to:
  /// **'已关闭启动自动检查更新'**
  String get updateAutoCheckDisabled;

  /// No description provided for @updateCheckingStatus.
  ///
  /// In zh, this message translates to:
  /// **'正在连接 GitHub 检查最新正式版…'**
  String get updateCheckingStatus;

  /// No description provided for @updateFoundSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'发现新版本 v{version}，点击查看详情'**
  String updateFoundSubtitle(String version);

  /// No description provided for @updateUpToDate.
  ///
  /// In zh, this message translates to:
  /// **'当前已是最新版本（v{version}）'**
  String updateUpToDate(String version);

  /// No description provided for @updateSectionAppInfo.
  ///
  /// In zh, this message translates to:
  /// **'应用信息'**
  String get updateSectionAppInfo;

  /// No description provided for @updateAppNameLabel.
  ///
  /// In zh, this message translates to:
  /// **'应用名称'**
  String get updateAppNameLabel;

  /// No description provided for @updateVersionLabel.
  ///
  /// In zh, this message translates to:
  /// **'版本号'**
  String get updateVersionLabel;

  /// No description provided for @updateCopyrightLabel.
  ///
  /// In zh, this message translates to:
  /// **'版权所有'**
  String get updateCopyrightLabel;

  /// No description provided for @updateSectionUpdates.
  ///
  /// In zh, this message translates to:
  /// **'版本更新'**
  String get updateSectionUpdates;

  /// No description provided for @updateAutoCheckTitle.
  ///
  /// In zh, this message translates to:
  /// **'每次启动应用自动检查更新'**
  String get updateAutoCheckTitle;

  /// No description provided for @updateAutoCheckSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'每次打开应用时自动检查 GitHub 最新正式版，有新版本时弹窗提醒'**
  String get updateAutoCheckSubtitle;

  /// No description provided for @updateCheckAction.
  ///
  /// In zh, this message translates to:
  /// **'检查更新'**
  String get updateCheckAction;

  /// No description provided for @connectPrivateKeyFilterLabel.
  ///
  /// In zh, this message translates to:
  /// **'SSH 私钥文件'**
  String get connectPrivateKeyFilterLabel;

  /// No description provided for @connectHostKeyChangedTitle.
  ///
  /// In zh, this message translates to:
  /// **'警告：服务器 SSH 指纹已变化'**
  String get connectHostKeyChangedTitle;

  /// No description provided for @connectHostKeyConfirmTitle.
  ///
  /// In zh, this message translates to:
  /// **'确认服务器 SSH 主机指纹'**
  String get connectHostKeyConfirmTitle;

  /// No description provided for @connectHostKeyChangedBody.
  ///
  /// In zh, this message translates to:
  /// **'服务器 {host}:{port} 返回的主机密钥与上次记录不一致！除非你确认重装过服务器系统或更换过 SSH 密钥，否则可能存在中间人攻击风险。'**
  String connectHostKeyChangedBody(String host, int port);

  /// No description provided for @connectHostKeyFirstBody.
  ///
  /// In zh, this message translates to:
  /// **'首次连接到 {host}:{port}，请核对该服务器的 SSH 主机密钥指纹：'**
  String connectHostKeyFirstBody(String host, int port);

  /// No description provided for @connectHostKeyType.
  ///
  /// In zh, this message translates to:
  /// **'密钥类型：{keyType}'**
  String connectHostKeyType(String keyType);

  /// No description provided for @connectHostKeyVerifyMd5Hint.
  ///
  /// In zh, this message translates to:
  /// **'核对提示：可在服务器执行 ssh-keygen -E md5 -lf /etc/ssh/ssh_host_*.pub 核对该 MD5 指纹。'**
  String get connectHostKeyVerifyMd5Hint;

  /// No description provided for @connectHostKeyVerifySha256Hint.
  ///
  /// In zh, this message translates to:
  /// **'核对提示：可在服务器执行 ssh-keygen -lf /etc/ssh/ssh_host_*.pub 核对该 SHA256 指纹。'**
  String get connectHostKeyVerifySha256Hint;

  /// No description provided for @connectHostKeyPreviousLabel.
  ///
  /// In zh, this message translates to:
  /// **'此前保存的算法与指纹：'**
  String get connectHostKeyPreviousLabel;

  /// No description provided for @connectHostKeyDisconnect.
  ///
  /// In zh, this message translates to:
  /// **'断开并取消'**
  String get connectHostKeyDisconnect;

  /// No description provided for @connectHostKeyUpdateContinue.
  ///
  /// In zh, this message translates to:
  /// **'确认更新指纹并继续'**
  String get connectHostKeyUpdateContinue;

  /// No description provided for @connectHostKeyTrustConnect.
  ///
  /// In zh, this message translates to:
  /// **'信任并连接'**
  String get connectHostKeyTrustConnect;

  /// No description provided for @connectErrHostEmpty.
  ///
  /// In zh, this message translates to:
  /// **'请输入服务器 IP 或域名'**
  String get connectErrHostEmpty;

  /// No description provided for @connectErrPortRange.
  ///
  /// In zh, this message translates to:
  /// **'SSH 端口需在 1 ~ 65535 之间'**
  String get connectErrPortRange;

  /// No description provided for @connectErrUsernameEmpty.
  ///
  /// In zh, this message translates to:
  /// **'请输入 SSH 登录用户名（如 root）'**
  String get connectErrUsernameEmpty;

  /// No description provided for @connectErrAppDirInvalid.
  ///
  /// In zh, this message translates to:
  /// **'服务端部署目录需为绝对路径（默认 /opt/chat）'**
  String get connectErrAppDirInvalid;

  /// No description provided for @connectErrServiceEmpty.
  ///
  /// In zh, this message translates to:
  /// **'请输入 systemd 服务名称（默认 chat）'**
  String get connectErrServiceEmpty;

  /// No description provided for @connectSidebarBrand.
  ///
  /// In zh, this message translates to:
  /// **'Qivern 服务器管理'**
  String get connectSidebarBrand;

  /// No description provided for @connectNewServer.
  ///
  /// In zh, this message translates to:
  /// **'新建服务器连接'**
  String get connectNewServer;

  /// No description provided for @connectEmptyProfiles.
  ///
  /// In zh, this message translates to:
  /// **'暂无已保存的服务器\n连接成功后将自动保存在此处'**
  String get connectEmptyProfiles;

  /// No description provided for @connectRemoveProfileTooltip.
  ///
  /// In zh, this message translates to:
  /// **'移除保存的配置'**
  String get connectRemoveProfileTooltip;

  /// No description provided for @connectAboutSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'v{version} · 检查更新'**
  String connectAboutSubtitle(String version);

  /// No description provided for @connectSidebarFooter.
  ///
  /// In zh, this message translates to:
  /// **'通过加密 SSH 通道直连管理，无需暴露公网后台端口'**
  String get connectSidebarFooter;

  /// No description provided for @connectFormTitle.
  ///
  /// In zh, this message translates to:
  /// **'SSH 远程连接配置'**
  String get connectFormTitle;

  /// No description provided for @connectFormSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'连接部署了 Qivern 聊天服务端的 Linux 服务器（Debian / Ubuntu）'**
  String get connectFormSubtitle;

  /// No description provided for @connectRemarkLabel.
  ///
  /// In zh, this message translates to:
  /// **'备注名称（可选）'**
  String get connectRemarkLabel;

  /// No description provided for @connectRemarkHint.
  ///
  /// In zh, this message translates to:
  /// **'例如：主服务器'**
  String get connectRemarkHint;

  /// No description provided for @connectHostLabel.
  ///
  /// In zh, this message translates to:
  /// **'服务器 IP 或域名'**
  String get connectHostLabel;

  /// No description provided for @connectHostHint.
  ///
  /// In zh, this message translates to:
  /// **'例如：203.0.113.10 或 chat.example.com'**
  String get connectHostHint;

  /// No description provided for @connectPortLabel.
  ///
  /// In zh, this message translates to:
  /// **'SSH 端口'**
  String get connectPortLabel;

  /// No description provided for @connectUsernameLabel.
  ///
  /// In zh, this message translates to:
  /// **'SSH 用户名'**
  String get connectUsernameLabel;

  /// No description provided for @connectAuthPassword.
  ///
  /// In zh, this message translates to:
  /// **'密码认证'**
  String get connectAuthPassword;

  /// No description provided for @connectAuthPrivateKey.
  ///
  /// In zh, this message translates to:
  /// **'SSH 私钥文件'**
  String get connectAuthPrivateKey;

  /// No description provided for @connectPrivateKeyPathLabel.
  ///
  /// In zh, this message translates to:
  /// **'私钥文件路径（OpenSSH / PEM）'**
  String get connectPrivateKeyPathLabel;

  /// No description provided for @connectPasswordLabel.
  ///
  /// In zh, this message translates to:
  /// **'SSH 登录密码'**
  String get connectPasswordLabel;

  /// No description provided for @connectPassphraseLabel.
  ///
  /// In zh, this message translates to:
  /// **'私钥口令 Passphrase（无口令可留空）'**
  String get connectPassphraseLabel;

  /// No description provided for @connectRememberSecret.
  ///
  /// In zh, this message translates to:
  /// **'在 Windows 凭据管理器中安全记住密码'**
  String get connectRememberSecret;

  /// No description provided for @connectPathSettings.
  ///
  /// In zh, this message translates to:
  /// **'路径设置'**
  String get connectPathSettings;

  /// No description provided for @connectAppDirLabel.
  ///
  /// In zh, this message translates to:
  /// **'服务端部署目录'**
  String get connectAppDirLabel;

  /// No description provided for @connectServiceNameLabel.
  ///
  /// In zh, this message translates to:
  /// **'systemd 服务名'**
  String get connectServiceNameLabel;

  /// No description provided for @connectConnectingBtn.
  ///
  /// In zh, this message translates to:
  /// **'正在连接并加载数据…'**
  String get connectConnectingBtn;

  /// No description provided for @connectConnectBtn.
  ///
  /// In zh, this message translates to:
  /// **'连接服务器'**
  String get connectConnectBtn;

  /// No description provided for @usersErrUsernameEmpty.
  ///
  /// In zh, this message translates to:
  /// **'请输入用户名'**
  String get usersErrUsernameEmpty;

  /// No description provided for @usersErrPasswordTooShort.
  ///
  /// In zh, this message translates to:
  /// **'密码长度至少需要 8 位'**
  String get usersErrPasswordTooShort;

  /// No description provided for @usersCreateFailed.
  ///
  /// In zh, this message translates to:
  /// **'创建账号失败'**
  String get usersCreateFailed;

  /// No description provided for @usersCreateTitle.
  ///
  /// In zh, this message translates to:
  /// **'创建服务器新账号'**
  String get usersCreateTitle;

  /// No description provided for @usersUsernameLabel.
  ///
  /// In zh, this message translates to:
  /// **'用户名'**
  String get usersUsernameLabel;

  /// No description provided for @usersUsernameHint.
  ///
  /// In zh, this message translates to:
  /// **'例如：alice'**
  String get usersUsernameHint;

  /// No description provided for @usersPasswordLabel.
  ///
  /// In zh, this message translates to:
  /// **'登录密码（至少 8 位）'**
  String get usersPasswordLabel;

  /// No description provided for @usersGenPasswordTooltip.
  ///
  /// In zh, this message translates to:
  /// **'随机生成 14 位强密码'**
  String get usersGenPasswordTooltip;

  /// No description provided for @usersCreateConfirm.
  ///
  /// In zh, this message translates to:
  /// **'创建账号'**
  String get usersCreateConfirm;

  /// No description provided for @usersCreateSuccessTitle.
  ///
  /// In zh, this message translates to:
  /// **'账号创建成功'**
  String get usersCreateSuccessTitle;

  /// No description provided for @usersCredentialsText.
  ///
  /// In zh, this message translates to:
  /// **'用户名：{username}\n密码：{password}'**
  String usersCredentialsText(String username, String password);

  /// No description provided for @usersCredentialsCopied.
  ///
  /// In zh, this message translates to:
  /// **'已复制新账号凭据到剪贴板'**
  String get usersCredentialsCopied;

  /// No description provided for @usersCopyCredentials.
  ///
  /// In zh, this message translates to:
  /// **'复制账号密码'**
  String get usersCopyCredentials;

  /// No description provided for @usersErrNewPasswordTooShort.
  ///
  /// In zh, this message translates to:
  /// **'新密码长度至少需要 8 位'**
  String get usersErrNewPasswordTooShort;

  /// No description provided for @usersResetPasswordFailed.
  ///
  /// In zh, this message translates to:
  /// **'重置密码失败'**
  String get usersResetPasswordFailed;

  /// No description provided for @usersResetPasswordTitle.
  ///
  /// In zh, this message translates to:
  /// **'重置密码：{username}'**
  String usersResetPasswordTitle(String username);

  /// No description provided for @usersNewPasswordLabel.
  ///
  /// In zh, this message translates to:
  /// **'新登录密码（至少 8 位）'**
  String get usersNewPasswordLabel;

  /// No description provided for @usersRevokeOnReset.
  ///
  /// In zh, this message translates to:
  /// **'同时吊销该账号现有登录令牌并强制踢下线'**
  String get usersRevokeOnReset;

  /// No description provided for @usersResetConfirm.
  ///
  /// In zh, this message translates to:
  /// **'确认重置'**
  String get usersResetConfirm;

  /// No description provided for @usersResetSuccess.
  ///
  /// In zh, this message translates to:
  /// **'已重置 {username} 的密码'**
  String usersResetSuccess(String username);

  /// No description provided for @usersCopyNewPassword.
  ///
  /// In zh, this message translates to:
  /// **'复制新密码'**
  String get usersCopyNewPassword;

  /// No description provided for @usersKickTitle.
  ///
  /// In zh, this message translates to:
  /// **'强制下线：{username}'**
  String usersKickTitle(String username);

  /// No description provided for @usersKickBody.
  ///
  /// In zh, this message translates to:
  /// **'将立即向服务端投递断开连接指令，终止「{username}」当前的在线连接。'**
  String usersKickBody(String username);

  /// No description provided for @usersKickRevokeTokens.
  ///
  /// In zh, this message translates to:
  /// **'同时吊销全部有效登录令牌（共 {count} 个，需重新输入密码登录）'**
  String usersKickRevokeTokens(int count);

  /// No description provided for @usersKickConfirm.
  ///
  /// In zh, this message translates to:
  /// **'确认踢下线'**
  String get usersKickConfirm;

  /// No description provided for @usersKickSuccess.
  ///
  /// In zh, this message translates to:
  /// **'已向 {username} 发送强制下线指令'**
  String usersKickSuccess(String username);

  /// No description provided for @usersKickFailed.
  ///
  /// In zh, this message translates to:
  /// **'强制下线失败'**
  String get usersKickFailed;

  /// No description provided for @usersDeleteTitle.
  ///
  /// In zh, this message translates to:
  /// **'删除账号：{username}'**
  String usersDeleteTitle(String username);

  /// No description provided for @usersDeleteBody.
  ///
  /// In zh, this message translates to:
  /// **'确认彻底删除用户「{username}」吗？\n\n此操作不可撤销，服务端将自动：\n• 吊销该账号全部会话并断开在线连接\n• 清理该账号的公钥包、未投递离线密文与上传的加密附件\n• 将其从所有已加入的群聊中移除'**
  String usersDeleteBody(String username);

  /// No description provided for @usersDeleteConfirm.
  ///
  /// In zh, this message translates to:
  /// **'确认彻底删除'**
  String get usersDeleteConfirm;

  /// No description provided for @usersDeleteSuccess.
  ///
  /// In zh, this message translates to:
  /// **'账号 {username} 已删除'**
  String usersDeleteSuccess(String username);

  /// No description provided for @usersDeleteFailed.
  ///
  /// In zh, this message translates to:
  /// **'删除账号失败'**
  String get usersDeleteFailed;

  /// No description provided for @usersScreenSecFailed.
  ///
  /// In zh, this message translates to:
  /// **'更新用户屏幕保护策略失败'**
  String get usersScreenSecFailed;

  /// No description provided for @usersScreenSecTitle.
  ///
  /// In zh, this message translates to:
  /// **'单用户屏幕保护：{username}'**
  String usersScreenSecTitle(String username);

  /// No description provided for @usersScreenSecDesc.
  ///
  /// In zh, this message translates to:
  /// **'仅对该账号生效，与服务器全局强制开关按逻辑或叠加（任一开启即生效）；保存后约 2 秒内自动推送至该用户在线客户端。'**
  String get usersScreenSecDesc;

  /// No description provided for @usersForceScreenshotTitle.
  ///
  /// In zh, this message translates to:
  /// **'单独强制禁止截屏'**
  String get usersForceScreenshotTitle;

  /// No description provided for @usersForceScreenshotGlobalHint.
  ///
  /// In zh, this message translates to:
  /// **'当前服务器已全局强制禁止截屏（此项关闭后仍受全局策略约束）'**
  String get usersForceScreenshotGlobalHint;

  /// No description provided for @usersForceScreenshotUserHint.
  ///
  /// In zh, this message translates to:
  /// **'开启后该用户无法在客户端设置中自行关闭禁止截屏'**
  String get usersForceScreenshotUserHint;

  /// No description provided for @usersForceRecordingTitle.
  ///
  /// In zh, this message translates to:
  /// **'单独强制禁止录屏'**
  String get usersForceRecordingTitle;

  /// No description provided for @usersForceRecordingGlobalHint.
  ///
  /// In zh, this message translates to:
  /// **'当前服务器已全局强制禁止录屏（此项关闭后仍受全局策略约束）'**
  String get usersForceRecordingGlobalHint;

  /// No description provided for @usersForceRecordingUserHint.
  ///
  /// In zh, this message translates to:
  /// **'开启后该用户无法在客户端设置中自行关闭禁止录屏'**
  String get usersForceRecordingUserHint;

  /// No description provided for @usersSaveAndPush.
  ///
  /// In zh, this message translates to:
  /// **'保存并推送'**
  String get usersSaveAndPush;

  /// No description provided for @usersScreenSecUpdated.
  ///
  /// In zh, this message translates to:
  /// **'已更新 {username} 的单独屏幕保护策略，在线客户端将在约 2 秒内同步生效'**
  String usersScreenSecUpdated(String username);

  /// No description provided for @usersLegacyServerNotice.
  ///
  /// In zh, this message translates to:
  /// **'提示：检测到远程服务器上的 {appDir} 仍为旧版服务端代码，账号增删改密仍可正常写入数据库，但实时在线状态与免重启开关推送需将最新 server/ 目录更新至服务器后生效。'**
  String usersLegacyServerNotice(String appDir);

  /// No description provided for @usersStatTotal.
  ///
  /// In zh, this message translates to:
  /// **'总注册账号'**
  String get usersStatTotal;

  /// No description provided for @usersStatOnline.
  ///
  /// In zh, this message translates to:
  /// **'当前实时在线'**
  String get usersStatOnline;

  /// No description provided for @usersStatOnlineLiveSub.
  ///
  /// In zh, this message translates to:
  /// **'WebSocket 活跃连接'**
  String get usersStatOnlineLiveSub;

  /// No description provided for @usersStatOnlineLegacySub.
  ///
  /// In zh, this message translates to:
  /// **'需升级服务端以精确统计'**
  String get usersStatOnlineLegacySub;

  /// No description provided for @usersStatSessions.
  ///
  /// In zh, this message translates to:
  /// **'有效登录会话'**
  String get usersStatSessions;

  /// No description provided for @usersStatSessionsSub.
  ///
  /// In zh, this message translates to:
  /// **'30 天有效期内令牌'**
  String get usersStatSessionsSub;

  /// No description provided for @usersStatKeys.
  ///
  /// In zh, this message translates to:
  /// **'已上传公钥账号'**
  String get usersStatKeys;

  /// No description provided for @usersStatKeysSub.
  ///
  /// In zh, this message translates to:
  /// **'首次登录客户端后自动上传'**
  String get usersStatKeysSub;

  /// No description provided for @usersSearchHint.
  ///
  /// In zh, this message translates to:
  /// **'搜索用户名…'**
  String get usersSearchHint;

  /// No description provided for @usersCreateBtn.
  ///
  /// In zh, this message translates to:
  /// **'创建新账号'**
  String get usersCreateBtn;

  /// No description provided for @usersEmptyList.
  ///
  /// In zh, this message translates to:
  /// **'服务器暂无账号，请点击右上角创建'**
  String get usersEmptyList;

  /// No description provided for @usersNoSearchMatch.
  ///
  /// In zh, this message translates to:
  /// **'无匹配的用户名'**
  String get usersNoSearchMatch;

  /// No description provided for @usersMetaCreated.
  ///
  /// In zh, this message translates to:
  /// **'ID: {id} · 创建于 {createdAt}'**
  String usersMetaCreated(int id, String createdAt);

  /// No description provided for @usersMetaCreatedOnline.
  ///
  /// In zh, this message translates to:
  /// **'ID: {id} · 创建于 {createdAt} · 上线于 {onlineSince}'**
  String usersMetaCreatedOnline(int id, String createdAt, String onlineSince);

  /// No description provided for @usersKeysReady.
  ///
  /// In zh, this message translates to:
  /// **'公钥已就绪'**
  String get usersKeysReady;

  /// No description provided for @usersKeysNotInit.
  ///
  /// In zh, this message translates to:
  /// **'未初始化公钥'**
  String get usersKeysNotInit;

  /// No description provided for @usersSessionPendingChip.
  ///
  /// In zh, this message translates to:
  /// **'会话 {sessions} · 待收离线 {pending}'**
  String usersSessionPendingChip(int sessions, int pending);

  /// No description provided for @usersChipForceScreenshot.
  ///
  /// In zh, this message translates to:
  /// **'强制禁截屏'**
  String get usersChipForceScreenshot;

  /// No description provided for @usersChipForceRecording.
  ///
  /// In zh, this message translates to:
  /// **'强制禁录屏'**
  String get usersChipForceRecording;

  /// No description provided for @usersActionScreenSec.
  ///
  /// In zh, this message translates to:
  /// **'屏幕保护'**
  String get usersActionScreenSec;

  /// No description provided for @usersActionResetPwd.
  ///
  /// In zh, this message translates to:
  /// **'重置密码'**
  String get usersActionResetPwd;

  /// No description provided for @usersActionKick.
  ///
  /// In zh, this message translates to:
  /// **'踢下线'**
  String get usersActionKick;

  /// No description provided for @usersActionDeleteTooltip.
  ///
  /// In zh, this message translates to:
  /// **'删除该账号'**
  String get usersActionDeleteTooltip;

  /// No description provided for @policyUpdated.
  ///
  /// In zh, this message translates to:
  /// **'服务器功能开关已更新，在线客户端将在约 2 秒内自动同步生效'**
  String get policyUpdated;

  /// No description provided for @policyUpdateFailed.
  ///
  /// In zh, this message translates to:
  /// **'更新功能开关失败'**
  String get policyUpdateFailed;

  /// No description provided for @policyTitle.
  ///
  /// In zh, this message translates to:
  /// **'客户端人员与在线状态策略'**
  String get policyTitle;

  /// No description provided for @policySubtitle.
  ///
  /// In zh, this message translates to:
  /// **'两项功能完全独立设置，修改后运行中的服务端会在约 2 秒内通过 WebSocket 自动同步给所有在线客户端，无需重启服务。'**
  String get policySubtitle;

  /// No description provided for @policyShowUsersTitle.
  ///
  /// In zh, this message translates to:
  /// **'显示服务器内人员列表 (show_users)'**
  String get policyShowUsersTitle;

  /// No description provided for @policyShowUsersDesc.
  ///
  /// In zh, this message translates to:
  /// **'开启：客户端主页显示「服务器成员」入口，新建单聊、创建群聊及群内邀请时可直接点选成员。\n关闭：服务端禁用 /api/users 接口（返回 403），用户只能通过手动输入对方准确用户名发起会话。'**
  String get policyShowUsersDesc;

  /// No description provided for @policyShowOnlineTitle.
  ///
  /// In zh, this message translates to:
  /// **'显示在线状态 (show_online)'**
  String get policyShowOnlineTitle;

  /// No description provided for @policyShowOnlineDesc.
  ///
  /// In zh, this message translates to:
  /// **'开启：客户端在单聊头像、聊天页顶部、群成员列表中实时展示在线/离线状态（即使关闭上方成员列表，已知联系人与同群成员仍可正常看到在线状态）。\n关闭：服务端停止推送一切 presence 上下线帧，所有客户端界面隐藏在线圆点与在线人数统计。'**
  String get policyShowOnlineDesc;

  /// No description provided for @policyForceScreenshotTitle.
  ///
  /// In zh, this message translates to:
  /// **'强制禁止截屏 (force_prevent_screenshot)'**
  String get policyForceScreenshotTitle;

  /// No description provided for @policyForceScreenshotDesc.
  ///
  /// In zh, this message translates to:
  /// **'开启：强制本服务器下的所有客户端（Android / iOS / Windows）开启禁止截屏保护，用户无法在设置中手动关闭，除非更换其他服务器。\n关闭：由各客户端用户在「设置 → 安全 → 屏幕隐私保护」中自行决定是否允许截屏。'**
  String get policyForceScreenshotDesc;

  /// No description provided for @policyForceRecordingTitle.
  ///
  /// In zh, this message translates to:
  /// **'强制禁止录屏 (force_prevent_screen_recording)'**
  String get policyForceRecordingTitle;

  /// No description provided for @policyForceRecordingDesc.
  ///
  /// In zh, this message translates to:
  /// **'开启：强制本服务器下的所有客户端（Android / iOS / Windows）开启禁止录屏保护，用户无法在设置中手动关闭，除非更换其他服务器。\n关闭：由各客户端用户在「设置 → 安全 → 屏幕隐私保护」中自行决定是否允许录屏。'**
  String get policyForceRecordingDesc;

  /// No description provided for @policyMatrixBothOn.
  ///
  /// In zh, this message translates to:
  /// **'当前策略：客户端可查看服务器完整成员目录并直接发起聊天，同时在成员列表、单聊与群聊中实时展示在线/离线状态。'**
  String get policyMatrixBothOn;

  /// No description provided for @policyMatrixUsersOnly.
  ///
  /// In zh, this message translates to:
  /// **'当前策略：客户端可查看服务器成员目录并快捷选人发起单聊/群聊，但隐藏一切在线圆点、在线人数与上下线状态。'**
  String get policyMatrixUsersOnly;

  /// No description provided for @policyMatrixOnlineOnly.
  ///
  /// In zh, this message translates to:
  /// **'当前策略：客户端隐藏「服务器成员」入口且禁止拉取全服用户名单（防枚举），但对用户已知的单聊联系人与同群成员仍实时显示在线状态。'**
  String get policyMatrixOnlineOnly;

  /// No description provided for @policyMatrixBothOff.
  ///
  /// In zh, this message translates to:
  /// **'当前策略：最高隐私模式——既不公开服务器成员列表，也不向任何客户端展示在线/离线状态。'**
  String get policyMatrixBothOff;

  /// No description provided for @groupsDissolveTitle.
  ///
  /// In zh, this message translates to:
  /// **'解散群聊：{name}'**
  String groupsDissolveTitle(String name);

  /// No description provided for @groupsDissolveBody.
  ///
  /// In zh, this message translates to:
  /// **'确认强制解散群聊「{name}」（共 {count} 位成员）吗？\n解散后将清空该群尚未投递的离线密文，并通知在线成员移除该群聊。'**
  String groupsDissolveBody(String name, int count);

  /// No description provided for @groupsDissolveConfirm.
  ///
  /// In zh, this message translates to:
  /// **'确认解散'**
  String get groupsDissolveConfirm;

  /// No description provided for @groupsDissolveSuccess.
  ///
  /// In zh, this message translates to:
  /// **'已解散群聊「{name}」'**
  String groupsDissolveSuccess(String name);

  /// No description provided for @groupsDissolveFailed.
  ///
  /// In zh, this message translates to:
  /// **'解散群聊失败'**
  String get groupsDissolveFailed;

  /// No description provided for @groupsCleanupTitle.
  ///
  /// In zh, this message translates to:
  /// **'高级暂存队列清理'**
  String get groupsCleanupTitle;

  /// No description provided for @groupsCleanupDesc.
  ///
  /// In zh, this message translates to:
  /// **'除了清理超过 7 天的过期记录外，你还可以强制清空尚未送达的暂存数据：'**
  String get groupsCleanupDesc;

  /// No description provided for @groupsCleanupAllPending.
  ///
  /// In zh, this message translates to:
  /// **'清空全部未送达的离线消息密文'**
  String get groupsCleanupAllPending;

  /// No description provided for @groupsCleanupAllAttachments.
  ///
  /// In zh, this message translates to:
  /// **'清空全部暂存的加密视频与文件附件'**
  String get groupsCleanupAllAttachments;

  /// No description provided for @groupsCleanupExecute.
  ///
  /// In zh, this message translates to:
  /// **'执行清理'**
  String get groupsCleanupExecute;

  /// No description provided for @groupsCleanupSummary.
  ///
  /// In zh, this message translates to:
  /// **'清理完成：过期会话 {sessions} 条，离线密文 {pending} 条，加密附件 {attachments} 个，残留附件文件 {orphans} 个'**
  String groupsCleanupSummary(
    String sessions,
    String pending,
    String attachments,
    String orphans,
  );

  /// No description provided for @groupsCleanupFailed.
  ///
  /// In zh, this message translates to:
  /// **'清理失败'**
  String get groupsCleanupFailed;

  /// No description provided for @groupsStatDbSize.
  ///
  /// In zh, this message translates to:
  /// **'SQLite 数据库体积'**
  String get groupsStatDbSize;

  /// No description provided for @groupsStatPending.
  ///
  /// In zh, this message translates to:
  /// **'待投递离线密文'**
  String get groupsStatPending;

  /// No description provided for @groupsStatPendingValue.
  ///
  /// In zh, this message translates to:
  /// **'{count} 条'**
  String groupsStatPendingValue(int count);

  /// No description provided for @groupsStatPendingSub.
  ///
  /// In zh, this message translates to:
  /// **'占用 {size}（送达 ACK 后自动删除）'**
  String groupsStatPendingSub(String size);

  /// No description provided for @groupsStatAttachments.
  ///
  /// In zh, this message translates to:
  /// **'加密附件暂存'**
  String get groupsStatAttachments;

  /// No description provided for @groupsStatAttachmentsValue.
  ///
  /// In zh, this message translates to:
  /// **'{count} 个文件'**
  String groupsStatAttachmentsValue(int count);

  /// No description provided for @groupsStatAttachmentsSub.
  ///
  /// In zh, this message translates to:
  /// **'磁盘占用 {size}（最长保留 7 天）'**
  String groupsStatAttachmentsSub(String size);

  /// No description provided for @groupsStatSessions.
  ///
  /// In zh, this message translates to:
  /// **'登录令牌表记录'**
  String get groupsStatSessions;

  /// No description provided for @groupsStatSessionsValue.
  ///
  /// In zh, this message translates to:
  /// **'{count} 条'**
  String groupsStatSessionsValue(int count);

  /// No description provided for @groupsStatSessionsSub.
  ///
  /// In zh, this message translates to:
  /// **'其中已过期 {expired} 条'**
  String groupsStatSessionsSub(int expired);

  /// No description provided for @groupsBtnQuickCleanup.
  ///
  /// In zh, this message translates to:
  /// **'一键清理过期缓存与孤立文件'**
  String get groupsBtnQuickCleanup;

  /// No description provided for @groupsBtnDeepCleanup.
  ///
  /// In zh, this message translates to:
  /// **'高级暂存队列清理…'**
  String get groupsBtnDeepCleanup;

  /// No description provided for @groupsListHeader.
  ///
  /// In zh, this message translates to:
  /// **'服务器群聊列表（共 {count} 个）'**
  String groupsListHeader(int count);

  /// No description provided for @groupsEmpty.
  ///
  /// In zh, this message translates to:
  /// **'当前服务器暂无任何群组'**
  String get groupsEmpty;

  /// No description provided for @groupsMemberCount.
  ///
  /// In zh, this message translates to:
  /// **'({count} 人)'**
  String groupsMemberCount(int count);

  /// No description provided for @groupsMetaLine.
  ///
  /// In zh, this message translates to:
  /// **'群 ID: {id} · 创建者: {creator} · 创建于 {createdAt} · 待投递群密文: {pending} 条'**
  String groupsMetaLine(
    String id,
    String creator,
    String createdAt,
    int pending,
  );

  /// No description provided for @groupsDissolveBtn.
  ///
  /// In zh, this message translates to:
  /// **'解散群聊'**
  String get groupsDissolveBtn;

  /// No description provided for @dashServiceActionRestart.
  ///
  /// In zh, this message translates to:
  /// **'重启'**
  String get dashServiceActionRestart;

  /// No description provided for @dashServiceActionStart.
  ///
  /// In zh, this message translates to:
  /// **'启动'**
  String get dashServiceActionStart;

  /// No description provided for @dashServiceActionStop.
  ///
  /// In zh, this message translates to:
  /// **'停止'**
  String get dashServiceActionStop;

  /// No description provided for @dashConfirmServiceTitle.
  ///
  /// In zh, this message translates to:
  /// **'确认{action}服务 ({target})？'**
  String dashConfirmServiceTitle(String action, String target);

  /// No description provided for @dashConfirmStopBody.
  ///
  /// In zh, this message translates to:
  /// **'停止服务后所有聊天客户端将断开连接且无法收发消息，直到再次启动服务。'**
  String get dashConfirmStopBody;

  /// No description provided for @dashConfirmRestartBody.
  ///
  /// In zh, this message translates to:
  /// **'重启服务将短暂断开当前在线的 WebSocket 连接（客户端会在数秒内自动重连）。'**
  String get dashConfirmRestartBody;

  /// No description provided for @dashConfirmServiceBtn.
  ///
  /// In zh, this message translates to:
  /// **'确认{action}'**
  String dashConfirmServiceBtn(String action);

  /// No description provided for @dashServiceSuccess.
  ///
  /// In zh, this message translates to:
  /// **'已成功{action}服务：{target}'**
  String dashServiceSuccess(String action, String target);

  /// No description provided for @dashServiceFailed.
  ///
  /// In zh, this message translates to:
  /// **'{action}服务失败'**
  String dashServiceFailed(String action);

  /// No description provided for @dashStatHostOs.
  ///
  /// In zh, this message translates to:
  /// **'主机与系统'**
  String get dashStatHostOs;

  /// No description provided for @dashStatUptimeLoad.
  ///
  /// In zh, this message translates to:
  /// **'系统运行时长与负载'**
  String get dashStatUptimeLoad;

  /// No description provided for @dashStatLoadAvg.
  ///
  /// In zh, this message translates to:
  /// **'Load Average: {load}'**
  String dashStatLoadAvg(String load);

  /// No description provided for @dashStatMemory.
  ///
  /// In zh, this message translates to:
  /// **'内存占用 ({percent}%)'**
  String dashStatMemory(String percent);

  /// No description provided for @dashStatMemorySub.
  ///
  /// In zh, this message translates to:
  /// **'总内存 {total}'**
  String dashStatMemorySub(String total);

  /// No description provided for @dashStatDisk.
  ///
  /// In zh, this message translates to:
  /// **'磁盘占用 ({percent}%)'**
  String dashStatDisk(String percent);

  /// No description provided for @dashStatDiskSub.
  ///
  /// In zh, this message translates to:
  /// **'总空间 {total}'**
  String dashStatDiskSub(String total);

  /// No description provided for @dashSystemdTitle.
  ///
  /// In zh, this message translates to:
  /// **'systemd 服务状态与控制'**
  String get dashSystemdTitle;

  /// No description provided for @dashChatServiceLine.
  ///
  /// In zh, this message translates to:
  /// **'聊天后端服务 ({unit})：{status}'**
  String dashChatServiceLine(String unit, String status);

  /// No description provided for @dashServiceSince.
  ///
  /// In zh, this message translates to:
  /// **'启动时间：{since}'**
  String dashServiceSince(String since);

  /// No description provided for @dashNginxServiceLine.
  ///
  /// In zh, this message translates to:
  /// **'反向代理服务 (nginx.service)：{status}'**
  String dashNginxServiceLine(String status);

  /// No description provided for @dashRestartNginx.
  ///
  /// In zh, this message translates to:
  /// **'重启 Nginx'**
  String get dashRestartNginx;

  /// No description provided for @dashChatRunning.
  ///
  /// In zh, this message translates to:
  /// **'聊天服务运行中'**
  String get dashChatRunning;

  /// No description provided for @dashChatStopped.
  ///
  /// In zh, this message translates to:
  /// **'聊天服务未运行'**
  String get dashChatStopped;

  /// No description provided for @dashAutoRefresh.
  ///
  /// In zh, this message translates to:
  /// **'自动刷新'**
  String get dashAutoRefresh;

  /// No description provided for @dashRefreshAllTooltip.
  ///
  /// In zh, this message translates to:
  /// **'立即刷新全部数据'**
  String get dashRefreshAllTooltip;

  /// No description provided for @dashRefreshFailed.
  ///
  /// In zh, this message translates to:
  /// **'刷新失败'**
  String get dashRefreshFailed;

  /// No description provided for @dashDisconnect.
  ///
  /// In zh, this message translates to:
  /// **'断开连接'**
  String get dashDisconnect;

  /// No description provided for @dashNavUsers.
  ///
  /// In zh, this message translates to:
  /// **'账号管理'**
  String get dashNavUsers;

  /// No description provided for @dashNavFeatures.
  ///
  /// In zh, this message translates to:
  /// **'功能开关设置'**
  String get dashNavFeatures;

  /// No description provided for @dashNavGroupsStorage.
  ///
  /// In zh, this message translates to:
  /// **'群聊与存储'**
  String get dashNavGroupsStorage;

  /// No description provided for @dashNavOpsLogs.
  ///
  /// In zh, this message translates to:
  /// **'服务运维与日志'**
  String get dashNavOpsLogs;

  /// No description provided for @backupFileFilterLabel.
  ///
  /// In zh, this message translates to:
  /// **'SQLite 数据库备份'**
  String get backupFileFilterLabel;

  /// No description provided for @backupDownloadSuccess.
  ///
  /// In zh, this message translates to:
  /// **'数据库备份下载成功（{size}）：{path}'**
  String backupDownloadSuccess(String size, String path);

  /// No description provided for @backupDownloadFailed.
  ///
  /// In zh, this message translates to:
  /// **'备份下载数据库失败'**
  String get backupDownloadFailed;

  /// No description provided for @backupCardTitle.
  ///
  /// In zh, this message translates to:
  /// **'数据库在线备份下载'**
  String get backupCardTitle;

  /// No description provided for @backupCardDesc.
  ///
  /// In zh, this message translates to:
  /// **'通过 SQLite Online Backup API 在不中断聊天服务的情况下生成一致性快照，并经 SFTP 加密下载到本机（服务端不存储明文聊天记录，仅包含账号、公钥包、群关系与未投递密文）。'**
  String get backupCardDesc;

  /// No description provided for @backupDownloadBtn.
  ///
  /// In zh, this message translates to:
  /// **'一键备份并下载 chat.db'**
  String get backupDownloadBtn;

  /// No description provided for @logsHeader.
  ///
  /// In zh, this message translates to:
  /// **'服务运行日志 (journalctl -u {service})'**
  String logsHeader(String service);

  /// No description provided for @logsLinesLabel.
  ///
  /// In zh, this message translates to:
  /// **'{count} 行'**
  String logsLinesLabel(int count);

  /// No description provided for @logsRefreshBtn.
  ///
  /// In zh, this message translates to:
  /// **'刷新日志'**
  String get logsRefreshBtn;

  /// No description provided for @logsCopied.
  ///
  /// In zh, this message translates to:
  /// **'已复制全部日志到剪贴板'**
  String get logsCopied;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
