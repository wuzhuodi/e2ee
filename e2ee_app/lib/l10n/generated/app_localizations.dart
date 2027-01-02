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

  /// No description provided for @commonConfirm.
  ///
  /// In zh, this message translates to:
  /// **'确认'**
  String get commonConfirm;

  /// No description provided for @commonOk.
  ///
  /// In zh, this message translates to:
  /// **'确定'**
  String get commonOk;

  /// No description provided for @commonClose.
  ///
  /// In zh, this message translates to:
  /// **'关闭'**
  String get commonClose;

  /// No description provided for @commonSave.
  ///
  /// In zh, this message translates to:
  /// **'保存'**
  String get commonSave;

  /// No description provided for @commonEdit.
  ///
  /// In zh, this message translates to:
  /// **'修改'**
  String get commonEdit;

  /// No description provided for @commonCreate.
  ///
  /// In zh, this message translates to:
  /// **'创建'**
  String get commonCreate;

  /// No description provided for @commonInvite.
  ///
  /// In zh, this message translates to:
  /// **'邀请'**
  String get commonInvite;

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

  /// No description provided for @commonReconnecting.
  ///
  /// In zh, this message translates to:
  /// **'重连中'**
  String get commonReconnecting;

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

  /// No description provided for @commonMeSuffix.
  ///
  /// In zh, this message translates to:
  /// **'{name}（我）'**
  String commonMeSuffix(String name);

  /// No description provided for @commonDeleteConfirm.
  ///
  /// In zh, this message translates to:
  /// **'确认删除'**
  String get commonDeleteConfirm;

  /// No description provided for @commonLater.
  ///
  /// In zh, this message translates to:
  /// **'稍后'**
  String get commonLater;

  /// No description provided for @commonCopyLink.
  ///
  /// In zh, this message translates to:
  /// **'复制链接'**
  String get commonCopyLink;

  /// No description provided for @langTitle.
  ///
  /// In zh, this message translates to:
  /// **'选择语言'**
  String get langTitle;

  /// No description provided for @langSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'您可以随时在「设置」中更改语言'**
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

  /// No description provided for @langSubtitleZh.
  ///
  /// In zh, this message translates to:
  /// **'Simplified Chinese'**
  String get langSubtitleZh;

  /// No description provided for @langSubtitleEn.
  ///
  /// In zh, this message translates to:
  /// **'英语'**
  String get langSubtitleEn;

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

  /// No description provided for @langSwitcherTooltip.
  ///
  /// In zh, this message translates to:
  /// **'切换语言'**
  String get langSwitcherTooltip;

  /// No description provided for @loginHeading.
  ///
  /// In zh, this message translates to:
  /// **'连接到你的聊天服务器'**
  String get loginHeading;

  /// No description provided for @loginSubheading.
  ///
  /// In zh, this message translates to:
  /// **'请使用管理员提供的服务器地址和账号。'**
  String get loginSubheading;

  /// No description provided for @loginServerLabel.
  ///
  /// In zh, this message translates to:
  /// **'服务器地址'**
  String get loginServerLabel;

  /// No description provided for @loginServerHint.
  ///
  /// In zh, this message translates to:
  /// **'chat.example.com'**
  String get loginServerHint;

  /// No description provided for @loginRecentServersTooltip.
  ///
  /// In zh, this message translates to:
  /// **'最近登录的服务器'**
  String get loginRecentServersTooltip;

  /// No description provided for @loginInsecureHttpWarning.
  ///
  /// In zh, this message translates to:
  /// **'当前使用明文 HTTP 连接非本机服务器，登录凭据可能被网络嗅探；公网部署请务必使用 HTTPS。'**
  String get loginInsecureHttpWarning;

  /// No description provided for @loginUsernameLabel.
  ///
  /// In zh, this message translates to:
  /// **'用户名'**
  String get loginUsernameLabel;

  /// No description provided for @loginPasswordLabel.
  ///
  /// In zh, this message translates to:
  /// **'密码'**
  String get loginPasswordLabel;

  /// No description provided for @loginAutoLoginTitle.
  ///
  /// In zh, this message translates to:
  /// **'自动登录'**
  String get loginAutoLoginTitle;

  /// No description provided for @loginAutoLoginEnabledSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'清后台重启后自动恢复会话并进入解锁页'**
  String get loginAutoLoginEnabledSubtitle;

  /// No description provided for @loginAutoLoginDisabledSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'令牌不落盘，清后台或退出后立即退出登录（保留本地加密记录）'**
  String get loginAutoLoginDisabledSubtitle;

  /// No description provided for @loginButton.
  ///
  /// In zh, this message translates to:
  /// **'登录'**
  String get loginButton;

  /// No description provided for @loginErrEmptyServer.
  ///
  /// In zh, this message translates to:
  /// **'请输入服务器地址'**
  String get loginErrEmptyServer;

  /// No description provided for @loginErrEmptyUsername.
  ///
  /// In zh, this message translates to:
  /// **'请输入用户名'**
  String get loginErrEmptyUsername;

  /// No description provided for @loginErrEmptyPassword.
  ///
  /// In zh, this message translates to:
  /// **'请输入密码'**
  String get loginErrEmptyPassword;

  /// No description provided for @loginErrFallback.
  ///
  /// In zh, this message translates to:
  /// **'登录失败，请稍后重试'**
  String get loginErrFallback;

  /// No description provided for @unlockTitle.
  ///
  /// In zh, this message translates to:
  /// **'解锁本地加密数据'**
  String get unlockTitle;

  /// No description provided for @unlockWelcomeTitle.
  ///
  /// In zh, this message translates to:
  /// **'欢迎与初始化设置'**
  String get unlockWelcomeTitle;

  /// No description provided for @unlockSwitchAccount.
  ///
  /// In zh, this message translates to:
  /// **'切换账号'**
  String get unlockSwitchAccount;

  /// No description provided for @unlockSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'本地聊天记录与 Signal 密钥已锁定'**
  String get unlockSubtitle;

  /// No description provided for @unlockWithBiometric.
  ///
  /// In zh, this message translates to:
  /// **'使用生物验证解锁'**
  String get unlockWithBiometric;

  /// No description provided for @unlockPinLabel.
  ///
  /// In zh, this message translates to:
  /// **'输入 PIN 码（6~8 位数字）'**
  String get unlockPinLabel;

  /// No description provided for @unlockPinButton.
  ///
  /// In zh, this message translates to:
  /// **'PIN 码解锁'**
  String get unlockPinButton;

  /// No description provided for @unlockPasswordLabel.
  ///
  /// In zh, this message translates to:
  /// **'输入本地主密码'**
  String get unlockPasswordLabel;

  /// No description provided for @unlockPasswordButton.
  ///
  /// In zh, this message translates to:
  /// **'主密码解锁'**
  String get unlockPasswordButton;

  /// No description provided for @unlockWaitSeconds.
  ///
  /// In zh, this message translates to:
  /// **'请等待 {seconds} 秒后再试'**
  String unlockWaitSeconds(int seconds);

  /// No description provided for @unlockUsePassword.
  ///
  /// In zh, this message translates to:
  /// **'改用主密码解锁'**
  String get unlockUsePassword;

  /// No description provided for @unlockUsePin.
  ///
  /// In zh, this message translates to:
  /// **'改用 PIN 码'**
  String get unlockUsePin;

  /// No description provided for @unlockUseBiometric.
  ///
  /// In zh, this message translates to:
  /// **'改用生物验证'**
  String get unlockUseBiometric;

  /// No description provided for @unlockForgotReset.
  ///
  /// In zh, this message translates to:
  /// **'忘记主密码 / 重置本地数据'**
  String get unlockForgotReset;

  /// No description provided for @unlockErrEmptyPassword.
  ///
  /// In zh, this message translates to:
  /// **'请输入本地主密码'**
  String get unlockErrEmptyPassword;

  /// No description provided for @unlockErrPinLength.
  ///
  /// In zh, this message translates to:
  /// **'请输入 {min}~{max} 位数字 PIN 码'**
  String unlockErrPinLength(int min, int max);

  /// No description provided for @unlockErrFailedFallback.
  ///
  /// In zh, this message translates to:
  /// **'解锁失败，请确认主密码是否正确'**
  String get unlockErrFailedFallback;

  /// No description provided for @unlockErrPinFailedFallback.
  ///
  /// In zh, this message translates to:
  /// **'PIN 码验证失败，请重试'**
  String get unlockErrPinFailedFallback;

  /// No description provided for @unlockErrBioFailedFallback.
  ///
  /// In zh, this message translates to:
  /// **'生物验证未通过，请改用密码解锁'**
  String get unlockErrBioFailedFallback;

  /// No description provided for @unlockErrSwitchFailedFallback.
  ///
  /// In zh, this message translates to:
  /// **'切换账号失败，请重试'**
  String get unlockErrSwitchFailedFallback;

  /// No description provided for @unlockErrReopenFailed.
  ///
  /// In zh, this message translates to:
  /// **'打开会话失败，本地保险库已重新锁定，请再次解锁'**
  String get unlockErrReopenFailed;

  /// No description provided for @unlockErrResetFailedFallback.
  ///
  /// In zh, this message translates to:
  /// **'重置本地数据失败，请重试'**
  String get unlockErrResetFailedFallback;

  /// No description provided for @unlockResetTitle.
  ///
  /// In zh, this message translates to:
  /// **'重置本地加密数据'**
  String get unlockResetTitle;

  /// No description provided for @unlockResetBody.
  ///
  /// In zh, this message translates to:
  /// **'此操作将永久删除账号“{username}”在本机上的：\n• 本地聊天历史数据库（不保留先前群聊与私人聊天名称）\n• 自动退出已加入的所有群聊并清空未送达离线消息\n• 本地保险库主密钥与快捷解锁槽\n• 本机 Signal 身份钥与会话密钥\n\n清除后可重新设置本地主密码并正常使用（对方需重新核对你的安全码）。'**
  String unlockResetBody(String username);

  /// No description provided for @unlockResetConfirmLabel.
  ///
  /// In zh, this message translates to:
  /// **'请输入“{username}”或“RESET”以确认'**
  String unlockResetConfirmLabel(String username);

  /// No description provided for @unlockResetConfirmButton.
  ///
  /// In zh, this message translates to:
  /// **'确认重置'**
  String get unlockResetConfirmButton;

  /// No description provided for @welcomeGreeting.
  ///
  /// In zh, this message translates to:
  /// **'欢迎使用 {appName}'**
  String welcomeGreeting(String appName);

  /// No description provided for @welcomeLoggedInWithServer.
  ///
  /// In zh, this message translates to:
  /// **'已登录账号：{username}（{server}）'**
  String welcomeLoggedInWithServer(String username, String server);

  /// No description provided for @welcomeLoggedInUserOnly.
  ///
  /// In zh, this message translates to:
  /// **'已登录账号：{username}'**
  String welcomeLoggedInUserOnly(String username);

  /// No description provided for @welcomeIntro.
  ///
  /// In zh, this message translates to:
  /// **'首次在此客户端使用该账号，请根据你的习惯完成以下设置（之后随时可在「设置」中调整）。'**
  String get welcomeIntro;

  /// No description provided for @welcomeStep1Master.
  ///
  /// In zh, this message translates to:
  /// **'1. 本地主密码'**
  String get welcomeStep1Master;

  /// No description provided for @welcomeStep2Unlock.
  ///
  /// In zh, this message translates to:
  /// **'2. 解锁与应用锁'**
  String get welcomeStep2Unlock;

  /// No description provided for @welcomeStep3Notif.
  ///
  /// In zh, this message translates to:
  /// **'3. 通知与更新'**
  String get welcomeStep3Notif;

  /// No description provided for @welcomeStep1UnlockShort.
  ///
  /// In zh, this message translates to:
  /// **'1. 解锁与应用锁'**
  String get welcomeStep1UnlockShort;

  /// No description provided for @welcomeStep2NotifShort.
  ///
  /// In zh, this message translates to:
  /// **'2. 通知与更新'**
  String get welcomeStep2NotifShort;

  /// No description provided for @welcomePrevStep.
  ///
  /// In zh, this message translates to:
  /// **'上一步'**
  String get welcomePrevStep;

  /// No description provided for @welcomeNextStep.
  ///
  /// In zh, this message translates to:
  /// **'下一步'**
  String get welcomeNextStep;

  /// No description provided for @welcomeFinishButton.
  ///
  /// In zh, this message translates to:
  /// **'完成设置并进入聊天'**
  String get welcomeFinishButton;

  /// No description provided for @welcomeErrMasterMinLength.
  ///
  /// In zh, this message translates to:
  /// **'本地主密码长度至少 {min} 位'**
  String welcomeErrMasterMinLength(int min);

  /// No description provided for @welcomeErrMasterMismatch.
  ///
  /// In zh, this message translates to:
  /// **'两次输入的本地主密码不一致'**
  String get welcomeErrMasterMismatch;

  /// No description provided for @welcomeErrPinDigits.
  ///
  /// In zh, this message translates to:
  /// **'PIN 码需为 {min}~{max} 位纯数字'**
  String welcomeErrPinDigits(int min, int max);

  /// No description provided for @welcomeErrPinMismatch.
  ///
  /// In zh, this message translates to:
  /// **'两次输入的 PIN 码不一致'**
  String get welcomeErrPinMismatch;

  /// No description provided for @welcomeErrMasterForPin.
  ///
  /// In zh, this message translates to:
  /// **'请输入本地主密码以启用新的 PIN 码'**
  String get welcomeErrMasterForPin;

  /// No description provided for @welcomeErrBioUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'当前设备不支持硬件生物验证，请选择主密码或 PIN 码'**
  String get welcomeErrBioUnsupported;

  /// No description provided for @welcomeErrMasterForBio.
  ///
  /// In zh, this message translates to:
  /// **'请输入本地主密码以绑定生物验证密钥'**
  String get welcomeErrMasterForBio;

  /// No description provided for @welcomeErrSaveFallback.
  ///
  /// In zh, this message translates to:
  /// **'保存设置失败，请重试'**
  String get welcomeErrSaveFallback;

  /// No description provided for @welcomeLegacyMigrationBanner.
  ///
  /// In zh, this message translates to:
  /// **'检测到旧版未受密码保护的本地数据，请设置本地主密码以使用 Argon2id 信封加密无缝升级迁移。'**
  String get welcomeLegacyMigrationBanner;

  /// No description provided for @welcomeMasterPasswordBanner.
  ///
  /// In zh, this message translates to:
  /// **'服务端仅做零明文密文转发。请设置一个本地主密码用于加密本机聊天记录与 Signal 私钥（建议使用 12 位以上密码；忘记主密码将无法解密本机历史）。'**
  String get welcomeMasterPasswordBanner;

  /// No description provided for @welcomeMasterPwdLabel.
  ///
  /// In zh, this message translates to:
  /// **'设置本地主密码（至少 8 位）'**
  String get welcomeMasterPwdLabel;

  /// No description provided for @welcomeMasterConfirmLabel.
  ///
  /// In zh, this message translates to:
  /// **'确认本地主密码'**
  String get welcomeMasterConfirmLabel;

  /// No description provided for @welcomeUnlockMethodHeader.
  ///
  /// In zh, this message translates to:
  /// **'日常解锁方式'**
  String get welcomeUnlockMethodHeader;

  /// No description provided for @welcomeUnlockMasterTitle.
  ///
  /// In zh, this message translates to:
  /// **'本地主密码（推荐，最高安全）'**
  String get welcomeUnlockMasterTitle;

  /// No description provided for @welcomeUnlockMasterSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'每次解锁均输入完整主密码'**
  String get welcomeUnlockMasterSubtitle;

  /// No description provided for @welcomeUnlockPinTitle.
  ///
  /// In zh, this message translates to:
  /// **'PIN 码快捷解锁'**
  String get welcomeUnlockPinTitle;

  /// No description provided for @welcomeUnlockPinSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'6~8 位纯数字，连续输错 5 次自动回退主密码'**
  String get welcomeUnlockPinSubtitle;

  /// No description provided for @welcomePinKeepOrResetLabel.
  ///
  /// In zh, this message translates to:
  /// **'新 PIN 码（留空保留原 PIN，或输入 6~8 位重设）'**
  String get welcomePinKeepOrResetLabel;

  /// No description provided for @welcomePinSetLabel.
  ///
  /// In zh, this message translates to:
  /// **'设置 PIN 码（6~8 位数字）'**
  String get welcomePinSetLabel;

  /// No description provided for @welcomePinConfirmLabel.
  ///
  /// In zh, this message translates to:
  /// **'确认 PIN 码'**
  String get welcomePinConfirmLabel;

  /// No description provided for @welcomeMasterVerifyForPinLabel.
  ///
  /// In zh, this message translates to:
  /// **'验证本地主密码（用于加密绑定 PIN）'**
  String get welcomeMasterVerifyForPinLabel;

  /// No description provided for @welcomeUnlockBioTitle.
  ///
  /// In zh, this message translates to:
  /// **'生物验证（指纹 / 面容）'**
  String get welcomeUnlockBioTitle;

  /// No description provided for @welcomeUnlockBioSupportedSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'使用系统硬件密钥库绑定生物识别快捷解锁'**
  String get welcomeUnlockBioSupportedSubtitle;

  /// No description provided for @welcomeUnlockBioUnsupportedSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'当前设备不支持硬件绑定生物验证（仅支持 Android / iOS）'**
  String get welcomeUnlockBioUnsupportedSubtitle;

  /// No description provided for @welcomeMasterVerifyForBioLabel.
  ///
  /// In zh, this message translates to:
  /// **'验证本地主密码（用于绑定硬件生物密钥）'**
  String get welcomeMasterVerifyForBioLabel;

  /// No description provided for @welcomeAppLockHeader.
  ///
  /// In zh, this message translates to:
  /// **'应用锁策略'**
  String get welcomeAppLockHeader;

  /// No description provided for @welcomeSkipWarmStartTitle.
  ///
  /// In zh, this message translates to:
  /// **'热启动免验证'**
  String get welcomeSkipWarmStartTitle;

  /// No description provided for @welcomeSkipWarmStartOnSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'从后台切回前台无需重复验证（冷启动仍需验证）'**
  String get welcomeSkipWarmStartOnSubtitle;

  /// No description provided for @welcomeSkipWarmStartOffSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'切入后台即自动锁定，每次回到前台均需验证'**
  String get welcomeSkipWarmStartOffSubtitle;

  /// No description provided for @welcomeBgAutoLockTimeoutTitle.
  ///
  /// In zh, this message translates to:
  /// **'后台自动锁定超时时间'**
  String get welcomeBgAutoLockTimeoutTitle;

  /// No description provided for @welcomeTimeoutImmediate.
  ///
  /// In zh, this message translates to:
  /// **'立即锁定'**
  String get welcomeTimeoutImmediate;

  /// No description provided for @welcomeTimeout1Min.
  ///
  /// In zh, this message translates to:
  /// **'1 分钟'**
  String get welcomeTimeout1Min;

  /// No description provided for @welcomeTimeout5Min.
  ///
  /// In zh, this message translates to:
  /// **'5 分钟'**
  String get welcomeTimeout5Min;

  /// No description provided for @welcomeTimeout15Min.
  ///
  /// In zh, this message translates to:
  /// **'15 分钟'**
  String get welcomeTimeout15Min;

  /// No description provided for @welcomeTimeoutNever.
  ///
  /// In zh, this message translates to:
  /// **'从不自动锁定'**
  String get welcomeTimeoutNever;

  /// No description provided for @welcomeNotifHeader.
  ///
  /// In zh, this message translates to:
  /// **'消息通知'**
  String get welcomeNotifHeader;

  /// No description provided for @welcomeNotifTitle.
  ///
  /// In zh, this message translates to:
  /// **'新消息本地通知'**
  String get welcomeNotifTitle;

  /// No description provided for @welcomeNotifSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'在后台或非当前会话收到消息时弹出隐私通知（不显示发送者与内容）'**
  String get welcomeNotifSubtitle;

  /// No description provided for @welcomeWinCloseHeader.
  ///
  /// In zh, this message translates to:
  /// **'关闭窗口时（Windows）'**
  String get welcomeWinCloseHeader;

  /// No description provided for @welcomeWinCloseTrayTitle.
  ///
  /// In zh, this message translates to:
  /// **'最小化到系统托盘（推荐）'**
  String get welcomeWinCloseTrayTitle;

  /// No description provided for @welcomeWinCloseTraySubtitle.
  ///
  /// In zh, this message translates to:
  /// **'后台保持服务器连接，可继续接收新消息通知'**
  String get welcomeWinCloseTraySubtitle;

  /// No description provided for @welcomeWinCloseExitTitle.
  ///
  /// In zh, this message translates to:
  /// **'直接退出应用'**
  String get welcomeWinCloseExitTitle;

  /// No description provided for @welcomeWinCloseExitSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'完全退出进程并断开与服务器的连接'**
  String get welcomeWinCloseExitSubtitle;

  /// No description provided for @welcomeWinCloseExitWarning.
  ///
  /// In zh, this message translates to:
  /// **'注意：直接退出应用将断开服务器连接，退出期间无法收到任何新消息通知。'**
  String get welcomeWinCloseExitWarning;

  /// No description provided for @welcomeUpdateHeader.
  ///
  /// In zh, this message translates to:
  /// **'版本更新'**
  String get welcomeUpdateHeader;

  /// No description provided for @welcomeAutoUpdateTitle.
  ///
  /// In zh, this message translates to:
  /// **'每次启动应用自动检查更新'**
  String get welcomeAutoUpdateTitle;

  /// No description provided for @welcomeAutoUpdateSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'启动后自动检查 GitHub 最新正式版（排除草稿版本），有新版本时提醒'**
  String get welcomeAutoUpdateSubtitle;

  /// No description provided for @homeNewDm.
  ///
  /// In zh, this message translates to:
  /// **'发起单聊'**
  String get homeNewDm;

  /// No description provided for @homeCreateGroup.
  ///
  /// In zh, this message translates to:
  /// **'创建群聊'**
  String get homeCreateGroup;

  /// No description provided for @homeViewServerMembers.
  ///
  /// In zh, this message translates to:
  /// **'查看服务器成员'**
  String get homeViewServerMembers;

  /// No description provided for @homeServerMembersDisabled.
  ///
  /// In zh, this message translates to:
  /// **'服务器管理员已关闭成员列表显示'**
  String get homeServerMembersDisabled;

  /// No description provided for @homeServerMembersOnlineHeader.
  ///
  /// In zh, this message translates to:
  /// **'服务器成员（{online}/{total} 在线）'**
  String homeServerMembersOnlineHeader(int online, int total);

  /// No description provided for @homeServerMembersCountHeader.
  ///
  /// In zh, this message translates to:
  /// **'服务器成员（共 {total} 人）'**
  String homeServerMembersCountHeader(int total);

  /// No description provided for @homeRefreshMembersTooltip.
  ///
  /// In zh, this message translates to:
  /// **'刷新成员列表'**
  String get homeRefreshMembersTooltip;

  /// No description provided for @homeRefreshMembersFailed.
  ///
  /// In zh, this message translates to:
  /// **'刷新成员列表失败'**
  String get homeRefreshMembersFailed;

  /// No description provided for @homeLoadingMembers.
  ///
  /// In zh, this message translates to:
  /// **'正在加载成员列表…'**
  String get homeLoadingMembers;

  /// No description provided for @homeOfflineMembersHint.
  ///
  /// In zh, this message translates to:
  /// **'当前未连接服务器，连接后可查看成员列表'**
  String get homeOfflineMembersHint;

  /// No description provided for @homeNewChatTitle.
  ///
  /// In zh, this message translates to:
  /// **'新聊天'**
  String get homeNewChatTitle;

  /// No description provided for @homePeerUsernameLabel.
  ///
  /// In zh, this message translates to:
  /// **'对方用户名'**
  String get homePeerUsernameLabel;

  /// No description provided for @homeSelectFromMembers.
  ///
  /// In zh, this message translates to:
  /// **'从服务器成员选择：'**
  String get homeSelectFromMembers;

  /// No description provided for @homeErrEmptyPeer.
  ///
  /// In zh, this message translates to:
  /// **'请输入对方用户名'**
  String get homeErrEmptyPeer;

  /// No description provided for @homeCreateGroupTitle.
  ///
  /// In zh, this message translates to:
  /// **'创建加密群聊'**
  String get homeCreateGroupTitle;

  /// No description provided for @homeGroupNameLabel.
  ///
  /// In zh, this message translates to:
  /// **'群名称'**
  String get homeGroupNameLabel;

  /// No description provided for @homeGroupNameHint.
  ///
  /// In zh, this message translates to:
  /// **'例如：测试群'**
  String get homeGroupNameHint;

  /// No description provided for @homeGroupMembersLabel.
  ///
  /// In zh, this message translates to:
  /// **'成员用户名（逗号或空格分隔）'**
  String get homeGroupMembersLabel;

  /// No description provided for @homeGroupMembersHint.
  ///
  /// In zh, this message translates to:
  /// **'例如：2, 3（自动包含自己）'**
  String get homeGroupMembersHint;

  /// No description provided for @homePickServerMembers.
  ///
  /// In zh, this message translates to:
  /// **'点选服务器成员：'**
  String get homePickServerMembers;

  /// No description provided for @homeErrEmptyGroupName.
  ///
  /// In zh, this message translates to:
  /// **'请填写群名称'**
  String get homeErrEmptyGroupName;

  /// No description provided for @homeErrEmptyGroupMembers.
  ///
  /// In zh, this message translates to:
  /// **'请至少填写一位其他成员用户名'**
  String get homeErrEmptyGroupMembers;

  /// No description provided for @homeErrCreateGroupFallback.
  ///
  /// In zh, this message translates to:
  /// **'创建群聊失败，请检查网络或成员用户名'**
  String get homeErrCreateGroupFallback;

  /// No description provided for @homeYesterdayTime.
  ///
  /// In zh, this message translates to:
  /// **'昨天 {time}'**
  String homeYesterdayTime(String time);

  /// No description provided for @homeConnectedSemantic.
  ///
  /// In zh, this message translates to:
  /// **'已连接服务器'**
  String get homeConnectedSemantic;

  /// No description provided for @homeDisconnectedSemantic.
  ///
  /// In zh, this message translates to:
  /// **'未连接服务器'**
  String get homeDisconnectedSemantic;

  /// No description provided for @homeConnectedTooltip.
  ///
  /// In zh, this message translates to:
  /// **'服务器已连接'**
  String get homeConnectedTooltip;

  /// No description provided for @homeDisconnectedTooltip.
  ///
  /// In zh, this message translates to:
  /// **'服务器未连接'**
  String get homeDisconnectedTooltip;

  /// No description provided for @homeServerMembersTooltip.
  ///
  /// In zh, this message translates to:
  /// **'服务器成员'**
  String get homeServerMembersTooltip;

  /// No description provided for @homeLockNowTooltip.
  ///
  /// In zh, this message translates to:
  /// **'立即锁定'**
  String get homeLockNowTooltip;

  /// No description provided for @homeRefreshGroupsAndMembersTooltip.
  ///
  /// In zh, this message translates to:
  /// **'刷新群组与成员'**
  String get homeRefreshGroupsAndMembersTooltip;

  /// No description provided for @homeRefreshGroupsTooltip.
  ///
  /// In zh, this message translates to:
  /// **'刷新群组'**
  String get homeRefreshGroupsTooltip;

  /// No description provided for @homeReconnectTooltip.
  ///
  /// In zh, this message translates to:
  /// **'重新连接'**
  String get homeReconnectTooltip;

  /// No description provided for @homeRefreshFailedFallback.
  ///
  /// In zh, this message translates to:
  /// **'刷新失败，请检查网络后重试'**
  String get homeRefreshFailedFallback;

  /// No description provided for @homeSettingsTooltip.
  ///
  /// In zh, this message translates to:
  /// **'设置'**
  String get homeSettingsTooltip;

  /// No description provided for @homeSearchHint.
  ///
  /// In zh, this message translates to:
  /// **'搜索会话'**
  String get homeSearchHint;

  /// No description provided for @homeClearSearchTooltip.
  ///
  /// In zh, this message translates to:
  /// **'清空搜索'**
  String get homeClearSearchTooltip;

  /// No description provided for @homeUpgradeRequiredFallback.
  ///
  /// In zh, this message translates to:
  /// **'当前服务器已开启强制屏幕保护，请将 Qivern 升级至最新版本后再使用'**
  String get homeUpgradeRequiredFallback;

  /// No description provided for @homeCheckUpdateButton.
  ///
  /// In zh, this message translates to:
  /// **'检查更新'**
  String get homeCheckUpdateButton;

  /// No description provided for @homeAuthExpiredFallback.
  ///
  /// In zh, this message translates to:
  /// **'登录已过期，请重新登录'**
  String get homeAuthExpiredFallback;

  /// No description provided for @homeReloginButton.
  ///
  /// In zh, this message translates to:
  /// **'重新登录'**
  String get homeReloginButton;

  /// No description provided for @homeBannerKicked.
  ///
  /// In zh, this message translates to:
  /// **'该账号已在其他设备登录（点此重新接管）'**
  String get homeBannerKicked;

  /// No description provided for @homeBannerReconnecting.
  ///
  /// In zh, this message translates to:
  /// **'连接已断开，正在重连（点此重试）'**
  String get homeBannerReconnecting;

  /// No description provided for @homeBannerOffline.
  ///
  /// In zh, this message translates to:
  /// **'未连接到服务器（点此重试）'**
  String get homeBannerOffline;

  /// No description provided for @homeNoMatchingChats.
  ///
  /// In zh, this message translates to:
  /// **'没有匹配的会话'**
  String get homeNoMatchingChats;

  /// No description provided for @homeNoChatsWithMembers.
  ///
  /// In zh, this message translates to:
  /// **'暂无会话，可点击右上角成员图标或右下角 + 开始聊天'**
  String get homeNoChatsWithMembers;

  /// No description provided for @homeNoChatsDefault.
  ///
  /// In zh, this message translates to:
  /// **'暂无会话，点右下角 + 开始单聊或群聊'**
  String get homeNoChatsDefault;

  /// No description provided for @homeKeyChangedTooltip.
  ///
  /// In zh, this message translates to:
  /// **'对方安全码已变更，待核对'**
  String get homeKeyChangedTooltip;

  /// No description provided for @homeUnreadSemantic.
  ///
  /// In zh, this message translates to:
  /// **'{count} 条未读消息'**
  String homeUnreadSemantic(int count);

  /// No description provided for @homeNewChatFabTooltip.
  ///
  /// In zh, this message translates to:
  /// **'新建单聊或群聊'**
  String get homeNewChatFabTooltip;

  /// No description provided for @homeSelectChatPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'选择会话或发起聊天'**
  String get homeSelectChatPlaceholder;

  /// No description provided for @chatSendFailedFallback.
  ///
  /// In zh, this message translates to:
  /// **'消息发送失败，请稍后重试'**
  String get chatSendFailedFallback;

  /// No description provided for @chatAttachImageTitle.
  ///
  /// In zh, this message translates to:
  /// **'发送图片'**
  String get chatAttachImageTitle;

  /// No description provided for @chatAttachImageSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'相册 / 拍照 / 本地图片'**
  String get chatAttachImageSubtitle;

  /// No description provided for @chatAttachVideoTitle.
  ///
  /// In zh, this message translates to:
  /// **'发送视频'**
  String get chatAttachVideoTitle;

  /// No description provided for @chatAttachVideoSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'端到端加密传输，上限 50 MB'**
  String get chatAttachVideoSubtitle;

  /// No description provided for @chatAttachFileTitle.
  ///
  /// In zh, this message translates to:
  /// **'发送文件'**
  String get chatAttachFileTitle;

  /// No description provided for @chatAttachFileSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'任意文档/压缩包等，端到端加密，上限 50 MB'**
  String get chatAttachFileSubtitle;

  /// No description provided for @chatPickVideoGallery.
  ///
  /// In zh, this message translates to:
  /// **'从相册选择视频'**
  String get chatPickVideoGallery;

  /// No description provided for @chatPickImageGallery.
  ///
  /// In zh, this message translates to:
  /// **'从相册选择图片'**
  String get chatPickImageGallery;

  /// No description provided for @chatRecordVideo.
  ///
  /// In zh, this message translates to:
  /// **'拍摄视频'**
  String get chatRecordVideo;

  /// No description provided for @chatTakePhoto.
  ///
  /// In zh, this message translates to:
  /// **'拍照'**
  String get chatTakePhoto;

  /// No description provided for @chatPickImageFailedFallback.
  ///
  /// In zh, this message translates to:
  /// **'选择图片失败，请检查相册或相机权限'**
  String get chatPickImageFailedFallback;

  /// No description provided for @chatProcessImageFailedFallback.
  ///
  /// In zh, this message translates to:
  /// **'图片处理失败，请换一张图片重试'**
  String get chatProcessImageFailedFallback;

  /// No description provided for @chatVideoTypeLabel.
  ///
  /// In zh, this message translates to:
  /// **'视频'**
  String get chatVideoTypeLabel;

  /// No description provided for @chatPickVideoFailedFallback.
  ///
  /// In zh, this message translates to:
  /// **'选择视频失败，请检查相册或相机权限'**
  String get chatPickVideoFailedFallback;

  /// No description provided for @chatErrEmptyVideo.
  ///
  /// In zh, this message translates to:
  /// **'视频文件为空'**
  String get chatErrEmptyVideo;

  /// No description provided for @chatErrVideoTooLarge.
  ///
  /// In zh, this message translates to:
  /// **'视频超过 50 MB 上限，请选择更小的视频'**
  String get chatErrVideoTooLarge;

  /// No description provided for @chatReadVideoFailedFallback.
  ///
  /// In zh, this message translates to:
  /// **'读取视频失败，请重新选择'**
  String get chatReadVideoFailedFallback;

  /// No description provided for @chatPickFileFailedFallback.
  ///
  /// In zh, this message translates to:
  /// **'选择文件失败，请重试'**
  String get chatPickFileFailedFallback;

  /// No description provided for @chatErrEmptyFile.
  ///
  /// In zh, this message translates to:
  /// **'文件为空'**
  String get chatErrEmptyFile;

  /// No description provided for @chatErrFileTooLarge.
  ///
  /// In zh, this message translates to:
  /// **'文件超过 50 MB 上限'**
  String get chatErrFileTooLarge;

  /// No description provided for @chatReadFileFailedFallback.
  ///
  /// In zh, this message translates to:
  /// **'读取文件失败，请检查文件是否完整'**
  String get chatReadFileFailedFallback;

  /// No description provided for @chatSafetyNumberChangedTitle.
  ///
  /// In zh, this message translates to:
  /// **'安全码已变更'**
  String get chatSafetyNumberChangedTitle;

  /// No description provided for @chatSafetyNumberChangedBody.
  ///
  /// In zh, this message translates to:
  /// **'用户 \"{peer}\" 的安全码发生了变更。这可能是对方更换了设备，也可能是有人试图冒充（中间人攻击）。'**
  String chatSafetyNumberChangedBody(String peer);

  /// No description provided for @chatSafetyNumberVerifyHint.
  ///
  /// In zh, this message translates to:
  /// **'请通过当面、电话等可信渠道，与对方核对下面的 60 位安全码：'**
  String get chatSafetyNumberVerifyHint;

  /// No description provided for @chatTrustNewKeyButton.
  ///
  /// In zh, this message translates to:
  /// **'已核对，信任新钥'**
  String get chatTrustNewKeyButton;

  /// No description provided for @chatTrustedNewKeySnack.
  ///
  /// In zh, this message translates to:
  /// **'已信任新安全码'**
  String get chatTrustedNewKeySnack;

  /// No description provided for @chatKeyChangedAgainSnack.
  ///
  /// In zh, this message translates to:
  /// **'对方安全码再次发生变更，请重新核对'**
  String get chatKeyChangedAgainSnack;

  /// No description provided for @chatConfirmNewKeyFailedFallback.
  ///
  /// In zh, this message translates to:
  /// **'确认新安全码失败，请稍后重试'**
  String get chatConfirmNewKeyFailedFallback;

  /// No description provided for @chatCancelledNotSentSnack.
  ///
  /// In zh, this message translates to:
  /// **'已取消，未发送消息'**
  String get chatCancelledNotSentSnack;

  /// No description provided for @chatSafetyNumberTitle.
  ///
  /// In zh, this message translates to:
  /// **'与 {peer} 的安全码'**
  String chatSafetyNumberTitle(String peer);

  /// No description provided for @chatSafetyNumberFailedFallback.
  ///
  /// In zh, this message translates to:
  /// **'暂时无法查看安全码，请先发送一条消息建立连接'**
  String get chatSafetyNumberFailedFallback;

  /// No description provided for @chatGroupInfoHeaderOnline.
  ///
  /// In zh, this message translates to:
  /// **'{name}（{total} 人，{online} 人在线）'**
  String chatGroupInfoHeaderOnline(String name, int total, int online);

  /// No description provided for @chatGroupInfoHeaderCount.
  ///
  /// In zh, this message translates to:
  /// **'{name}（{total} 人）'**
  String chatGroupInfoHeaderCount(String name, int total);

  /// No description provided for @chatViewSafetyNumberTooltip.
  ///
  /// In zh, this message translates to:
  /// **'查看安全码'**
  String get chatViewSafetyNumberTooltip;

  /// No description provided for @chatLeaveGroupButton.
  ///
  /// In zh, this message translates to:
  /// **'退出群聊'**
  String get chatLeaveGroupButton;

  /// No description provided for @chatLeaveGroupFailedFallback.
  ///
  /// In zh, this message translates to:
  /// **'退出群聊失败，请检查网络后重试'**
  String get chatLeaveGroupFailedFallback;

  /// No description provided for @chatInviteMemberTitle.
  ///
  /// In zh, this message translates to:
  /// **'邀请新成员'**
  String get chatInviteMemberTitle;

  /// No description provided for @chatInvitedMemberSnack.
  ///
  /// In zh, this message translates to:
  /// **'已邀请 {name} 加入群聊'**
  String chatInvitedMemberSnack(String name);

  /// No description provided for @chatInviteMemberFailedFallback.
  ///
  /// In zh, this message translates to:
  /// **'邀请成员失败，请确认用户名是否正确'**
  String get chatInviteMemberFailedFallback;

  /// No description provided for @chatPreviewOpenedSnack.
  ///
  /// In zh, this message translates to:
  /// **'已打开预览: {fileName}'**
  String chatPreviewOpenedSnack(String fileName);

  /// No description provided for @chatPreviewFailedUseSaveAsSnack.
  ///
  /// In zh, this message translates to:
  /// **'无法预览，请使用「另存为」保存文件'**
  String get chatPreviewFailedUseSaveAsSnack;

  /// No description provided for @chatSecurityNoticeTitle.
  ///
  /// In zh, this message translates to:
  /// **'安全提示'**
  String get chatSecurityNoticeTitle;

  /// No description provided for @chatDangerousFileBody.
  ///
  /// In zh, this message translates to:
  /// **'文件「{fileName}」属于可执行程序或脚本类型，可能包含恶意代码。\n为保障设备安全，应用不会直接运行该文件。确认要将其保存到本地吗？'**
  String chatDangerousFileBody(String fileName);

  /// No description provided for @chatSaveAnywayButton.
  ///
  /// In zh, this message translates to:
  /// **'仍然另存为'**
  String get chatSaveAnywayButton;

  /// No description provided for @chatFileTypeLabel.
  ///
  /// In zh, this message translates to:
  /// **'文件'**
  String get chatFileTypeLabel;

  /// No description provided for @chatSavedToPathSnack.
  ///
  /// In zh, this message translates to:
  /// **'已保存到: {path}'**
  String chatSavedToPathSnack(String path);

  /// No description provided for @chatOpenFolderAction.
  ///
  /// In zh, this message translates to:
  /// **'打开所在目录'**
  String get chatOpenFolderAction;

  /// No description provided for @chatErrLargeFileExportUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'当前设备不支持大文件流式导出，请升级应用版本'**
  String get chatErrLargeFileExportUnsupported;

  /// No description provided for @chatChooseSaveLocationTitle.
  ///
  /// In zh, this message translates to:
  /// **'选择文件保存位置'**
  String get chatChooseSaveLocationTitle;

  /// No description provided for @chatSavedFileSnack.
  ///
  /// In zh, this message translates to:
  /// **'已保存文件: {fileName}'**
  String chatSavedFileSnack(String fileName);

  /// No description provided for @chatDownloadDecryptFailedFallback.
  ///
  /// In zh, this message translates to:
  /// **'文件下载或解密失败，请稍后重试'**
  String get chatDownloadDecryptFailedFallback;

  /// No description provided for @chatGalleryNoPermissionVideo.
  ///
  /// In zh, this message translates to:
  /// **'未获得相册权限，无法保存视频'**
  String get chatGalleryNoPermissionVideo;

  /// No description provided for @chatVideoSavedToGallery.
  ///
  /// In zh, this message translates to:
  /// **'视频已保存到系统相册'**
  String get chatVideoSavedToGallery;

  /// No description provided for @chatSaveVideoFailedFallback.
  ///
  /// In zh, this message translates to:
  /// **'保存视频到相册失败，请检查相册权限和存储空间'**
  String get chatSaveVideoFailedFallback;

  /// No description provided for @chatEncryptedVideoLabel.
  ///
  /// In zh, this message translates to:
  /// **'加密视频'**
  String get chatEncryptedVideoLabel;

  /// No description provided for @chatEncryptedFileLabel.
  ///
  /// In zh, this message translates to:
  /// **'加密文件'**
  String get chatEncryptedFileLabel;

  /// No description provided for @chatEncryptedMediaSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'{type} · {size}'**
  String chatEncryptedMediaSubtitle(String type, String size);

  /// No description provided for @chatPlayButton.
  ///
  /// In zh, this message translates to:
  /// **'播放'**
  String get chatPlayButton;

  /// No description provided for @chatOpenButton.
  ///
  /// In zh, this message translates to:
  /// **'打开'**
  String get chatOpenButton;

  /// No description provided for @chatSaveAsButton.
  ///
  /// In zh, this message translates to:
  /// **'另存为'**
  String get chatSaveAsButton;

  /// No description provided for @chatSaveToGalleryButton.
  ///
  /// In zh, this message translates to:
  /// **'保存到相册'**
  String get chatSaveToGalleryButton;

  /// No description provided for @chatDecryptSaveAsButton.
  ///
  /// In zh, this message translates to:
  /// **'解密另存为'**
  String get chatDecryptSaveAsButton;

  /// No description provided for @chatGroupSubtitleOnline.
  ///
  /// In zh, this message translates to:
  /// **'{total} 位成员（{online} 人在线） · 端到端加密'**
  String chatGroupSubtitleOnline(int total, int online);

  /// No description provided for @chatGroupSubtitleCount.
  ///
  /// In zh, this message translates to:
  /// **'{total} 位成员 · 端到端加密'**
  String chatGroupSubtitleCount(int total);

  /// No description provided for @chatPeerSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'{status} · 端到端加密'**
  String chatPeerSubtitle(String status);

  /// No description provided for @chatGroupMembersTooltip.
  ///
  /// In zh, this message translates to:
  /// **'群成员与安全码'**
  String get chatGroupMembersTooltip;

  /// No description provided for @chatSafetyNumberTooltip.
  ///
  /// In zh, this message translates to:
  /// **'安全码'**
  String get chatSafetyNumberTooltip;

  /// No description provided for @chatCloseChatTooltip.
  ///
  /// In zh, this message translates to:
  /// **'关闭会话'**
  String get chatCloseChatTooltip;

  /// No description provided for @chatBannerDisconnected.
  ///
  /// In zh, this message translates to:
  /// **'当前已断线，重连后才能发送消息（点此重试）'**
  String get chatBannerDisconnected;

  /// No description provided for @chatGroupKeyChangedBanner.
  ///
  /// In zh, this message translates to:
  /// **'群成员 {member} 安全码已变更，需核对后信任'**
  String chatGroupKeyChangedBanner(String member);

  /// No description provided for @chatPeerKeyChangedBanner.
  ///
  /// In zh, this message translates to:
  /// **'对方安全码已变更，需核对后信任'**
  String get chatPeerKeyChangedBanner;

  /// No description provided for @chatVerifyButton.
  ///
  /// In zh, this message translates to:
  /// **'核对'**
  String get chatVerifyButton;

  /// No description provided for @chatLoadEarlierMessages.
  ///
  /// In zh, this message translates to:
  /// **'加载更早消息'**
  String get chatLoadEarlierMessages;

  /// No description provided for @chatPendingImageReady.
  ///
  /// In zh, this message translates to:
  /// **'{size} · 点击发送按钮发送'**
  String chatPendingImageReady(String size);

  /// No description provided for @chatCancelImageTooltip.
  ///
  /// In zh, this message translates to:
  /// **'取消图片'**
  String get chatCancelImageTooltip;

  /// No description provided for @chatPendingAttachmentReady.
  ///
  /// In zh, this message translates to:
  /// **'{kind} · {size} · 点击发送按钮加密发送'**
  String chatPendingAttachmentReady(String kind, String size);

  /// No description provided for @chatCancelAttachmentTooltip.
  ///
  /// In zh, this message translates to:
  /// **'取消附件'**
  String get chatCancelAttachmentTooltip;

  /// No description provided for @chatAttachTooltip.
  ///
  /// In zh, this message translates to:
  /// **'发送图片/视频/文件'**
  String get chatAttachTooltip;

  /// No description provided for @chatInputHint.
  ///
  /// In zh, this message translates to:
  /// **'输入消息'**
  String get chatInputHint;

  /// No description provided for @chatSendTooltip.
  ///
  /// In zh, this message translates to:
  /// **'发送'**
  String get chatSendTooltip;

  /// No description provided for @chatSaveImageTooltip.
  ///
  /// In zh, this message translates to:
  /// **'保存图片'**
  String get chatSaveImageTooltip;

  /// No description provided for @chatGalleryNoWritePermissionImage.
  ///
  /// In zh, this message translates to:
  /// **'未获得相册写入权限，无法保存图片'**
  String get chatGalleryNoWritePermissionImage;

  /// No description provided for @chatImageSavedToGallery.
  ///
  /// In zh, this message translates to:
  /// **'已保存到系统相册'**
  String get chatImageSavedToGallery;

  /// No description provided for @chatImageTypeLabel.
  ///
  /// In zh, this message translates to:
  /// **'图片'**
  String get chatImageTypeLabel;

  /// No description provided for @chatSaveImageUnsupportedPlatform.
  ///
  /// In zh, this message translates to:
  /// **'当前平台暂不支持保存图片'**
  String get chatSaveImageUnsupportedPlatform;

  /// No description provided for @chatSaveImageFailedFallback.
  ///
  /// In zh, this message translates to:
  /// **'保存图片失败，请检查相册权限和存储空间'**
  String get chatSaveImageFailedFallback;

  /// No description provided for @chatVideoPlayError.
  ///
  /// In zh, this message translates to:
  /// **'无法播放该视频，可能是格式暂不支持或文件已损坏'**
  String get chatVideoPlayError;

  /// No description provided for @chatRecordingPrivacyOverlay.
  ///
  /// In zh, this message translates to:
  /// **'检测到正在录屏或投屏，已自动隐藏聊天内容'**
  String get chatRecordingPrivacyOverlay;

  /// No description provided for @chatDefaultGroupTitle.
  ///
  /// In zh, this message translates to:
  /// **'群聊'**
  String get chatDefaultGroupTitle;

  /// No description provided for @settingsTitle.
  ///
  /// In zh, this message translates to:
  /// **'设置'**
  String get settingsTitle;

  /// No description provided for @settingsAccountSection.
  ///
  /// In zh, this message translates to:
  /// **'用户名与服务器'**
  String get settingsAccountSection;

  /// No description provided for @settingsSecuritySection.
  ///
  /// In zh, this message translates to:
  /// **'安全'**
  String get settingsSecuritySection;

  /// No description provided for @settingsNotificationsSection.
  ///
  /// In zh, this message translates to:
  /// **'通知'**
  String get settingsNotificationsSection;

  /// No description provided for @settingsAboutSection.
  ///
  /// In zh, this message translates to:
  /// **'关于'**
  String get settingsAboutSection;

  /// No description provided for @settingsLanguage.
  ///
  /// In zh, this message translates to:
  /// **'语言'**
  String get settingsLanguage;

  /// No description provided for @settingsLanguageDialogTitle.
  ///
  /// In zh, this message translates to:
  /// **'选择语言'**
  String get settingsLanguageDialogTitle;

  /// No description provided for @settingsForceScreenshotBlocked.
  ///
  /// In zh, this message translates to:
  /// **'当前服务器管理员已强制开启禁止截屏，无法手动关闭'**
  String get settingsForceScreenshotBlocked;

  /// No description provided for @settingsForceRecordingBlocked.
  ///
  /// In zh, this message translates to:
  /// **'当前服务器管理员已强制开启禁止录屏，无法手动关闭'**
  String get settingsForceRecordingBlocked;

  /// No description provided for @settingsScreenSecurityFailed.
  ///
  /// In zh, this message translates to:
  /// **'当前系统未能应用屏幕保护策略，请检查系统权限或版本'**
  String get settingsScreenSecurityFailed;

  /// No description provided for @settingsRecordingSecurityFailed.
  ///
  /// In zh, this message translates to:
  /// **'当前系统未能应用录屏保护策略，请检查系统权限或版本'**
  String get settingsRecordingSecurityFailed;

  /// No description provided for @settingsPreventScreenshotEnabled.
  ///
  /// In zh, this message translates to:
  /// **'已开启禁止截屏保护'**
  String get settingsPreventScreenshotEnabled;

  /// No description provided for @settingsPreventScreenshotDisabled.
  ///
  /// In zh, this message translates to:
  /// **'已关闭禁止截屏保护'**
  String get settingsPreventScreenshotDisabled;

  /// No description provided for @settingsPreventRecordingEnabled.
  ///
  /// In zh, this message translates to:
  /// **'已开启禁止录屏保护'**
  String get settingsPreventRecordingEnabled;

  /// No description provided for @settingsPreventRecordingDisabled.
  ///
  /// In zh, this message translates to:
  /// **'已关闭禁止录屏保护'**
  String get settingsPreventRecordingDisabled;

  /// No description provided for @settingsVerifyMasterPwdTitle.
  ///
  /// In zh, this message translates to:
  /// **'验证本地主密码'**
  String get settingsVerifyMasterPwdTitle;

  /// No description provided for @settingsMasterPwdLabel.
  ///
  /// In zh, this message translates to:
  /// **'本地主密码'**
  String get settingsMasterPwdLabel;

  /// No description provided for @settingsSwitchedToMaster.
  ///
  /// In zh, this message translates to:
  /// **'已切换为本地主密码解锁'**
  String get settingsSwitchedToMaster;

  /// No description provided for @settingsSwitchedToPin.
  ///
  /// In zh, this message translates to:
  /// **'已切换为 PIN 码解锁（连续输错 5 次自动回退主密码）'**
  String get settingsSwitchedToPin;

  /// No description provided for @settingsBioUnsupportedDevice.
  ///
  /// In zh, this message translates to:
  /// **'当前设备不支持硬件绑定生物密钥，请使用本地主密码或 PIN 码'**
  String get settingsBioUnsupportedDevice;

  /// No description provided for @settingsSwitchedToBio.
  ///
  /// In zh, this message translates to:
  /// **'已切换为硬件绑定生物验证解锁'**
  String get settingsSwitchedToBio;

  /// No description provided for @settingsErrCurrentMasterEmpty.
  ///
  /// In zh, this message translates to:
  /// **'请输入当前本地主密码'**
  String get settingsErrCurrentMasterEmpty;

  /// No description provided for @settingsErrSetPinFallback.
  ///
  /// In zh, this message translates to:
  /// **'设置 PIN 码失败，请重试'**
  String get settingsErrSetPinFallback;

  /// No description provided for @settingsEditPinTitle.
  ///
  /// In zh, this message translates to:
  /// **'修改 PIN 码'**
  String get settingsEditPinTitle;

  /// No description provided for @settingsEnablePinTitle.
  ///
  /// In zh, this message translates to:
  /// **'启用 PIN 码快捷解锁'**
  String get settingsEnablePinTitle;

  /// No description provided for @settingsPinDialogInfo.
  ///
  /// In zh, this message translates to:
  /// **'需先验证本地主密码。PIN 码要求 6~8 位数字，连续输错 5 次将自动失效并回退主密码。'**
  String get settingsPinDialogInfo;

  /// No description provided for @settingsNewPinLabel.
  ///
  /// In zh, this message translates to:
  /// **'新 PIN 码（6~8 位数字）'**
  String get settingsNewPinLabel;

  /// No description provided for @settingsConfirmPinLabel.
  ///
  /// In zh, this message translates to:
  /// **'确认 PIN 码'**
  String get settingsConfirmPinLabel;

  /// No description provided for @settingsPinSavedSnack.
  ///
  /// In zh, this message translates to:
  /// **'PIN 码已设置'**
  String get settingsPinSavedSnack;

  /// No description provided for @settingsDisablePinTitle.
  ///
  /// In zh, this message translates to:
  /// **'停用并删除 PIN 码'**
  String get settingsDisablePinTitle;

  /// No description provided for @settingsDisablePinBody.
  ///
  /// In zh, this message translates to:
  /// **'确定停用并永久删除已配置的 PIN 快捷解锁槽位吗？之后将改用主密码或生物验证解锁。'**
  String get settingsDisablePinBody;

  /// No description provided for @settingsPinDisabledSnack.
  ///
  /// In zh, this message translates to:
  /// **'已停用并删除 PIN 码解锁'**
  String get settingsPinDisabledSnack;

  /// No description provided for @settingsDisablePinFailedFallback.
  ///
  /// In zh, this message translates to:
  /// **'删除 PIN 码失败，请重试'**
  String get settingsDisablePinFailedFallback;

  /// No description provided for @settingsVerifyMasterForBioTitle.
  ///
  /// In zh, this message translates to:
  /// **'验证主密码以启用生物验证'**
  String get settingsVerifyMasterForBioTitle;

  /// No description provided for @settingsEnableBioFailedFallback.
  ///
  /// In zh, this message translates to:
  /// **'启用生物验证失败，请重试'**
  String get settingsEnableBioFailedFallback;

  /// No description provided for @settingsDisableBioTitle.
  ///
  /// In zh, this message translates to:
  /// **'停用并删除生物验证'**
  String get settingsDisableBioTitle;

  /// No description provided for @settingsDisableBioBody.
  ///
  /// In zh, this message translates to:
  /// **'确定停用生物验证并清除硬件密钥槽位吗？之后将改用本地主密码或 PIN 码解锁。'**
  String get settingsDisableBioBody;

  /// No description provided for @settingsBioDisabledSnack.
  ///
  /// In zh, this message translates to:
  /// **'已停用并删除硬件生物解锁'**
  String get settingsBioDisabledSnack;

  /// No description provided for @settingsDisableBioFailedFallback.
  ///
  /// In zh, this message translates to:
  /// **'停用生物验证失败，请重试'**
  String get settingsDisableBioFailedFallback;

  /// No description provided for @settingsErrNewMasterMinLength.
  ///
  /// In zh, this message translates to:
  /// **'新密码长度至少 {min} 位'**
  String settingsErrNewMasterMinLength(int min);

  /// No description provided for @settingsErrNewMasterMismatch.
  ///
  /// In zh, this message translates to:
  /// **'两次输入的新密码不一致'**
  String get settingsErrNewMasterMismatch;

  /// No description provided for @settingsErrChangeMasterFallback.
  ///
  /// In zh, this message translates to:
  /// **'修改主密码失败，请检查当前密码'**
  String get settingsErrChangeMasterFallback;

  /// No description provided for @settingsChangeMasterTitle.
  ///
  /// In zh, this message translates to:
  /// **'修改本地主密码'**
  String get settingsChangeMasterTitle;

  /// No description provided for @settingsChangeMasterInfo.
  ///
  /// In zh, this message translates to:
  /// **'修改主密码仅重新加密本地主密钥信封，无需重写聊天记录与 Signal 会话。'**
  String get settingsChangeMasterInfo;

  /// No description provided for @settingsCurrentMasterLabel.
  ///
  /// In zh, this message translates to:
  /// **'当前本地主密码'**
  String get settingsCurrentMasterLabel;

  /// No description provided for @settingsNewMasterLabel.
  ///
  /// In zh, this message translates to:
  /// **'新本地主密码（至少 8 位）'**
  String get settingsNewMasterLabel;

  /// No description provided for @settingsConfirmNewMasterLabel.
  ///
  /// In zh, this message translates to:
  /// **'确认新本地主密码'**
  String get settingsConfirmNewMasterLabel;

  /// No description provided for @settingsMasterChangedSnack.
  ///
  /// In zh, this message translates to:
  /// **'本地主密码已修改，原 PIN/生物快捷解锁已自动重置'**
  String get settingsMasterChangedSnack;

  /// No description provided for @settingsAutoLockDialogTitle.
  ///
  /// In zh, this message translates to:
  /// **'自动锁定超时时间'**
  String get settingsAutoLockDialogTitle;

  /// No description provided for @settingsAutoLockImmediate.
  ///
  /// In zh, this message translates to:
  /// **'切后台立即锁定'**
  String get settingsAutoLockImmediate;

  /// No description provided for @settingsAutoLock5MinDefault.
  ///
  /// In zh, this message translates to:
  /// **'5 分钟（默认）'**
  String get settingsAutoLock5MinDefault;

  /// No description provided for @settingsAutoLockNeverPureWarm.
  ///
  /// In zh, this message translates to:
  /// **'从不自动锁定（纯热启动免验）'**
  String get settingsAutoLockNeverPureWarm;

  /// No description provided for @settingsAutoLockSeconds.
  ///
  /// In zh, this message translates to:
  /// **'{seconds} 秒'**
  String settingsAutoLockSeconds(int seconds);

  /// No description provided for @settingsWipeTitle.
  ///
  /// In zh, this message translates to:
  /// **'清除本地聊天记录与密钥'**
  String get settingsWipeTitle;

  /// No description provided for @settingsWipeBody.
  ///
  /// In zh, this message translates to:
  /// **'此操作将永久物理删除本机上的：\n• 全部聊天历史数据库（不保留先前群聊与私人聊天名称）\n• 自动退出已加入的所有群聊并清空服务端未送达消息\n• 本地保险库主密钥与快捷解锁槽\n• 全部 Signal 身份钥与会话密钥\n\n操作不可恢复，删除后对方需重新核对你的 60 位安全码。确定继续吗？'**
  String get settingsWipeBody;

  /// No description provided for @settingsWipeConfirmButton.
  ///
  /// In zh, this message translates to:
  /// **'确认彻底清除'**
  String get settingsWipeConfirmButton;

  /// No description provided for @settingsVerifyMasterForWipeTitle.
  ///
  /// In zh, this message translates to:
  /// **'请输入本地主密码以确认清除'**
  String get settingsVerifyMasterForWipeTitle;

  /// No description provided for @settingsWipeVerifyFailedFallback.
  ///
  /// In zh, this message translates to:
  /// **'主密码验证失败，已取消清除'**
  String get settingsWipeVerifyFailedFallback;

  /// No description provided for @settingsWinExitConfirmTitle.
  ///
  /// In zh, this message translates to:
  /// **'确认关闭窗口时直接退出？'**
  String get settingsWinExitConfirmTitle;

  /// No description provided for @settingsWinExitConfirmBody.
  ///
  /// In zh, this message translates to:
  /// **'开启后，点击窗口关闭按钮将完全退出应用并断开与服务器的连接，退出期间将无法收到任何新消息通知。\n\n如需在后台继续接收通知，请选择「最小化到系统托盘」。'**
  String get settingsWinExitConfirmBody;

  /// No description provided for @settingsWinExitConfirmButton.
  ///
  /// In zh, this message translates to:
  /// **'确认，我知道无法收到通知'**
  String get settingsWinExitConfirmButton;

  /// No description provided for @settingsWinCloseToTraySnack.
  ///
  /// In zh, this message translates to:
  /// **'关闭窗口时将最小化到系统托盘'**
  String get settingsWinCloseToTraySnack;

  /// No description provided for @settingsWinCloseExitSnack.
  ///
  /// In zh, this message translates to:
  /// **'关闭窗口时将直接退出应用'**
  String get settingsWinCloseExitSnack;

  /// No description provided for @settingsAutoUpdateEnabledSnack.
  ///
  /// In zh, this message translates to:
  /// **'已开启每次启动自动检查更新'**
  String get settingsAutoUpdateEnabledSnack;

  /// No description provided for @settingsAutoUpdateDisabledSnack.
  ///
  /// In zh, this message translates to:
  /// **'已关闭启动自动检查更新'**
  String get settingsAutoUpdateDisabledSnack;

  /// No description provided for @settingsUpdateDefaultSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'仅检查 GitHub 最新正式版（Latest），排除草稿版本'**
  String get settingsUpdateDefaultSubtitle;

  /// No description provided for @settingsUpdateCheckingSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'正在连接 GitHub 检查最新正式版…'**
  String get settingsUpdateCheckingSubtitle;

  /// No description provided for @settingsUpdateFoundSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'发现新版本 v{version}，点击查看详情'**
  String settingsUpdateFoundSubtitle(String version);

  /// No description provided for @settingsUpdateLatestSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'当前已是最新版本（v{version}）'**
  String settingsUpdateLatestSubtitle(String version);

  /// No description provided for @settingsUnlockMethodMasterShort.
  ///
  /// In zh, this message translates to:
  /// **'本地主密码'**
  String get settingsUnlockMethodMasterShort;

  /// No description provided for @settingsUnlockMethodPinShort.
  ///
  /// In zh, this message translates to:
  /// **'PIN 码'**
  String get settingsUnlockMethodPinShort;

  /// No description provided for @settingsUnlockMethodBioShort.
  ///
  /// In zh, this message translates to:
  /// **'生物验证'**
  String get settingsUnlockMethodBioShort;

  /// No description provided for @settingsSecuritySummary.
  ///
  /// In zh, this message translates to:
  /// **'解锁方式：{method} · 应用锁 · 本地数据'**
  String settingsSecuritySummary(String method);

  /// No description provided for @settingsNotifEnabledShort.
  ///
  /// In zh, this message translates to:
  /// **'新消息通知已开启'**
  String get settingsNotifEnabledShort;

  /// No description provided for @settingsNotifDisabledShort.
  ///
  /// In zh, this message translates to:
  /// **'新消息通知已关闭'**
  String get settingsNotifDisabledShort;

  /// No description provided for @settingsWinTrayShort.
  ///
  /// In zh, this message translates to:
  /// **'关闭窗口最小化到托盘'**
  String get settingsWinTrayShort;

  /// No description provided for @settingsWinExitShort.
  ///
  /// In zh, this message translates to:
  /// **'关闭窗口直接退出'**
  String get settingsWinExitShort;

  /// No description provided for @settingsAccountInfoHeader.
  ///
  /// In zh, this message translates to:
  /// **'账号信息'**
  String get settingsAccountInfoHeader;

  /// No description provided for @settingsUsernameLabel.
  ///
  /// In zh, this message translates to:
  /// **'用户名'**
  String get settingsUsernameLabel;

  /// No description provided for @settingsCurrentServerLabel.
  ///
  /// In zh, this message translates to:
  /// **'当前服务器'**
  String get settingsCurrentServerLabel;

  /// No description provided for @settingsCopyServerTooltip.
  ///
  /// In zh, this message translates to:
  /// **'复制服务器地址'**
  String get settingsCopyServerTooltip;

  /// No description provided for @settingsServerCopiedSnack.
  ///
  /// In zh, this message translates to:
  /// **'已复制服务器地址'**
  String get settingsServerCopiedSnack;

  /// No description provided for @settingsConnectionStatusLabel.
  ///
  /// In zh, this message translates to:
  /// **'连接状态'**
  String get settingsConnectionStatusLabel;

  /// No description provided for @settingsServerPolicyLabel.
  ///
  /// In zh, this message translates to:
  /// **'服务器功能策略'**
  String get settingsServerPolicyLabel;

  /// No description provided for @settingsServerPolicySyncing.
  ///
  /// In zh, this message translates to:
  /// **'正在同步服务器功能开关…'**
  String get settingsServerPolicySyncing;

  /// No description provided for @settingsServerPolicyOffline.
  ///
  /// In zh, this message translates to:
  /// **'连接服务器后自动同步'**
  String get settingsServerPolicyOffline;

  /// No description provided for @settingsServerPolicySummary.
  ///
  /// In zh, this message translates to:
  /// **'成员列表：{users} · 在线状态：{online} · 强制防截屏：{screenshot} · 强制防录屏：{recording}（由服务器管理员设置）'**
  String settingsServerPolicySummary(
    String users,
    String online,
    String screenshot,
    String recording,
  );

  /// No description provided for @settingsPolicyEnabled.
  ///
  /// In zh, this message translates to:
  /// **'已开启'**
  String get settingsPolicyEnabled;

  /// No description provided for @settingsPolicyDisabled.
  ///
  /// In zh, this message translates to:
  /// **'已关闭'**
  String get settingsPolicyDisabled;

  /// No description provided for @settingsPolicyForced.
  ///
  /// In zh, this message translates to:
  /// **'已强制'**
  String get settingsPolicyForced;

  /// No description provided for @settingsPolicyNotForced.
  ///
  /// In zh, this message translates to:
  /// **'未强制'**
  String get settingsPolicyNotForced;

  /// No description provided for @settingsKeyIsolationTitle.
  ///
  /// In zh, this message translates to:
  /// **'本地密钥隔离'**
  String get settingsKeyIsolationTitle;

  /// No description provided for @settingsKeyIsolationSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'本机保险库、Signal 身份钥与聊天记录按「服务器 + 用户名」独立存储，不同服务器的同名账号使用不同密钥'**
  String get settingsKeyIsolationSubtitle;

  /// No description provided for @settingsLogoutTitle.
  ///
  /// In zh, this message translates to:
  /// **'登出'**
  String get settingsLogoutTitle;

  /// No description provided for @settingsLogoutSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'仅退出登录并锁定内存密钥，保留本地加密记录'**
  String get settingsLogoutSubtitle;

  /// No description provided for @settingsAppLockHeader.
  ///
  /// In zh, this message translates to:
  /// **'应用锁'**
  String get settingsAppLockHeader;

  /// No description provided for @settingsSkipWarmStartOnSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'从后台切回前台无需重新验证（冷启动仍需验证，因密钥绝不明文落盘）'**
  String get settingsSkipWarmStartOnSubtitle;

  /// No description provided for @settingsSkipWarmStartOffSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'从后台切回前台与冷启动均需重新验证'**
  String get settingsSkipWarmStartOffSubtitle;

  /// No description provided for @settingsAutoLockTimeoutTitle.
  ///
  /// In zh, this message translates to:
  /// **'自动锁定超时时间'**
  String get settingsAutoLockTimeoutTitle;

  /// No description provided for @settingsAutoLockTimeoutOnSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'长时间停留在后台时的兜底自动锁定时间'**
  String get settingsAutoLockTimeoutOnSubtitle;

  /// No description provided for @settingsAutoLockTimeoutOffSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'热启动已强制锁定，无需超时设置'**
  String get settingsAutoLockTimeoutOffSubtitle;

  /// No description provided for @settingsLockNowSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'立刻清除内存密钥与敏感缓存并关闭本地数据库'**
  String get settingsLockNowSubtitle;

  /// No description provided for @settingsScreenPrivacyHeader.
  ///
  /// In zh, this message translates to:
  /// **'屏幕隐私保护'**
  String get settingsScreenPrivacyHeader;

  /// No description provided for @settingsForceBothBanner.
  ///
  /// In zh, this message translates to:
  /// **'当前服务器管理员已强制开启禁止截屏与禁止录屏，无法手动关闭；如需恢复自主设置，请登出并更换其他服务器。'**
  String get settingsForceBothBanner;

  /// No description provided for @settingsForceScreenshotOnlyBanner.
  ///
  /// In zh, this message translates to:
  /// **'当前服务器管理员已强制开启禁止截屏，无法手动关闭（禁止录屏仍可自主调节）；如需解除强制锁定，请登出并更换其他服务器。'**
  String get settingsForceScreenshotOnlyBanner;

  /// No description provided for @settingsForceRecordingOnlyBanner.
  ///
  /// In zh, this message translates to:
  /// **'当前服务器管理员已强制开启禁止录屏，无法手动关闭（禁止截屏仍可自主调节）；如需解除强制锁定，请登出并更换其他服务器。'**
  String get settingsForceRecordingOnlyBanner;

  /// No description provided for @settingsPreventScreenshotTitle.
  ///
  /// In zh, this message translates to:
  /// **'禁止截屏'**
  String get settingsPreventScreenshotTitle;

  /// No description provided for @settingsPreventScreenshotForcedSub.
  ///
  /// In zh, this message translates to:
  /// **'已由当前服务器管理员强制锁定开启（更换服务器前不可关闭）'**
  String get settingsPreventScreenshotForcedSub;

  /// No description provided for @settingsPreventScreenshotCoupledSub.
  ///
  /// In zh, this message translates to:
  /// **'阻止系统截屏与任务切换器缩略图；系统层与防录屏联动，两项均关闭时才允许捕获'**
  String get settingsPreventScreenshotCoupledSub;

  /// No description provided for @settingsPreventScreenshotIosSub.
  ///
  /// In zh, this message translates to:
  /// **'启用硬件级防截屏保护（截屏将显示为空白/黑屏）'**
  String get settingsPreventScreenshotIosSub;

  /// No description provided for @settingsPreventRecordingTitle.
  ///
  /// In zh, this message translates to:
  /// **'禁止录屏'**
  String get settingsPreventRecordingTitle;

  /// No description provided for @settingsPreventRecordingForcedSub.
  ///
  /// In zh, this message translates to:
  /// **'已由当前服务器管理员强制锁定开启（更换服务器前不可关闭）'**
  String get settingsPreventRecordingForcedSub;

  /// No description provided for @settingsPreventRecordingCoupledSub.
  ///
  /// In zh, this message translates to:
  /// **'阻止系统录屏与屏幕捕获（在支持的系统上同时启用实时录屏遮罩）'**
  String get settingsPreventRecordingCoupledSub;

  /// No description provided for @settingsPreventRecordingIosSub.
  ///
  /// In zh, this message translates to:
  /// **'检测到系统录屏或 AirPlay 投屏时自动全屏遮蔽聊天内容'**
  String get settingsPreventRecordingIosSub;

  /// No description provided for @settingsUnlockMethodHeader.
  ///
  /// In zh, this message translates to:
  /// **'解锁方式'**
  String get settingsUnlockMethodHeader;

  /// No description provided for @settingsUnlockMasterDefaultTitle.
  ///
  /// In zh, this message translates to:
  /// **'本地主密码（默认，最高安全）'**
  String get settingsUnlockMasterDefaultTitle;

  /// No description provided for @settingsPinEnabledSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'已启用（6~8 位数字，连错 5 次自动回退主密码）'**
  String get settingsPinEnabledSubtitle;

  /// No description provided for @settingsPinNotSetSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'未设置，点击启用'**
  String get settingsPinNotSetSubtitle;

  /// No description provided for @settingsDisableAndDelete.
  ///
  /// In zh, this message translates to:
  /// **'停用并删除'**
  String get settingsDisableAndDelete;

  /// No description provided for @settingsBioHardwareTitle.
  ///
  /// In zh, this message translates to:
  /// **'生物验证（硬件密钥绑定）'**
  String get settingsBioHardwareTitle;

  /// No description provided for @settingsBioUnsupportedSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'当前设备不支持硬件绑定生物密钥（仅支持 Android Keystore / iOS Keychain）'**
  String get settingsBioUnsupportedSubtitle;

  /// No description provided for @settingsBioEnabledSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'已启用（新增或删除指纹/面容时由系统自动失效）'**
  String get settingsBioEnabledSubtitle;

  /// No description provided for @settingsBioAvailableSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'可用，点击验证主密码后绑定系统硬件密钥'**
  String get settingsBioAvailableSubtitle;

  /// No description provided for @settingsChangeMasterTitleTile.
  ///
  /// In zh, this message translates to:
  /// **'修改本地解锁主密码'**
  String get settingsChangeMasterTitleTile;

  /// No description provided for @settingsChangeMasterSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'仅重包主密钥信封，无需重写聊天记录'**
  String get settingsChangeMasterSubtitle;

  /// No description provided for @settingsLocalDataHeader.
  ///
  /// In zh, this message translates to:
  /// **'本地数据'**
  String get settingsLocalDataHeader;

  /// No description provided for @settingsWipeSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'危险操作：删除本地数据库与密钥、退出所有群聊且不保留会话列表'**
  String get settingsWipeSubtitle;

  /// No description provided for @settingsWinCloseHeader.
  ///
  /// In zh, this message translates to:
  /// **'关闭窗口时'**
  String get settingsWinCloseHeader;

  /// No description provided for @settingsWinTrayTitle.
  ///
  /// In zh, this message translates to:
  /// **'最小化到系统托盘'**
  String get settingsWinTrayTitle;

  /// No description provided for @settingsWinTraySubtitle.
  ///
  /// In zh, this message translates to:
  /// **'后台保持连接，可继续收到新消息通知（推荐）'**
  String get settingsWinTraySubtitle;

  /// No description provided for @settingsWinExitTitle.
  ///
  /// In zh, this message translates to:
  /// **'直接退出应用'**
  String get settingsWinExitTitle;

  /// No description provided for @settingsWinExitSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'完全退出并断开连接，退出后无法收到通知'**
  String get settingsWinExitSubtitle;

  /// No description provided for @settingsAppInfoHeader.
  ///
  /// In zh, this message translates to:
  /// **'应用信息'**
  String get settingsAppInfoHeader;

  /// No description provided for @settingsAppNameLabel.
  ///
  /// In zh, this message translates to:
  /// **'应用名称'**
  String get settingsAppNameLabel;

  /// No description provided for @settingsVersionLabel.
  ///
  /// In zh, this message translates to:
  /// **'版本号'**
  String get settingsVersionLabel;

  /// No description provided for @settingsCopyrightLabel.
  ///
  /// In zh, this message translates to:
  /// **'版权所有'**
  String get settingsCopyrightLabel;

  /// No description provided for @settingsUpdatesHeader.
  ///
  /// In zh, this message translates to:
  /// **'版本更新'**
  String get settingsUpdatesHeader;

  /// No description provided for @settingsAutoUpdateSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'每次打开应用时自动检查 GitHub 最新正式版，有新版本时弹窗提醒'**
  String get settingsAutoUpdateSubtitle;

  /// No description provided for @settingsCheckUpdateTitle.
  ///
  /// In zh, this message translates to:
  /// **'检查更新'**
  String get settingsCheckUpdateTitle;

  /// No description provided for @updateErrGitHubUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'GitHub 服务暂时不可用，请稍后再试'**
  String get updateErrGitHubUnavailable;

  /// No description provided for @updateErrFetchFailed.
  ///
  /// In zh, this message translates to:
  /// **'获取版本更新信息失败，请稍后重试'**
  String get updateErrFetchFailed;

  /// No description provided for @updateErrInvalidFormat.
  ///
  /// In zh, this message translates to:
  /// **'版本信息格式异常，请稍后重试'**
  String get updateErrInvalidFormat;

  /// No description provided for @updateErrTimeout.
  ///
  /// In zh, this message translates to:
  /// **'连接 GitHub 检查更新超时，请稍后重试'**
  String get updateErrTimeout;

  /// No description provided for @updateErrTls.
  ///
  /// In zh, this message translates to:
  /// **'连接 GitHub 安全校验失败，请检查网络环境'**
  String get updateErrTls;

  /// No description provided for @updateErrNetwork.
  ///
  /// In zh, this message translates to:
  /// **'无法连接 GitHub 检查更新，请检查网络连接'**
  String get updateErrNetwork;

  /// No description provided for @updateErrParseFailed.
  ///
  /// In zh, this message translates to:
  /// **'解析版本更新信息失败，请稍后重试'**
  String get updateErrParseFailed;

  /// No description provided for @updateErrGeneric.
  ///
  /// In zh, this message translates to:
  /// **'检查更新失败，请稍后重试'**
  String get updateErrGeneric;

  /// No description provided for @updateErrRateLimited.
  ///
  /// In zh, this message translates to:
  /// **'检查更新过于频繁，请稍后再试'**
  String get updateErrRateLimited;

  /// No description provided for @updateDialogTitle.
  ///
  /// In zh, this message translates to:
  /// **'发现新版本 v{version}'**
  String updateDialogTitle(String version);

  /// No description provided for @updateDialogVersionLine.
  ///
  /// In zh, this message translates to:
  /// **'当前版本：v{current}  ->  最新正式版：v{latest}'**
  String updateDialogVersionLine(String current, String latest);

  /// No description provided for @updateDialogVersionLineWithDate.
  ///
  /// In zh, this message translates to:
  /// **'当前版本：v{current}  ->  最新正式版：v{latest}（{date}）'**
  String updateDialogVersionLineWithDate(
    String current,
    String latest,
    String date,
  );

  /// No description provided for @updateDialogDefaultBody.
  ///
  /// In zh, this message translates to:
  /// **'请前往 GitHub Release 页面查看详情并下载安装包。'**
  String get updateDialogDefaultBody;

  /// No description provided for @updateLinkCopiedSnack.
  ///
  /// In zh, this message translates to:
  /// **'已复制下载页面链接到剪贴板'**
  String get updateLinkCopiedSnack;

  /// No description provided for @updateGoDownloadButton.
  ///
  /// In zh, this message translates to:
  /// **'前往下载'**
  String get updateGoDownloadButton;

  /// No description provided for @updateUntrustedUrlSnack.
  ///
  /// In zh, this message translates to:
  /// **'已拦截不受信任的更新下载链接'**
  String get updateUntrustedUrlSnack;

  /// No description provided for @updateOpenBrowserFailedCopiedSnack.
  ///
  /// In zh, this message translates to:
  /// **'无法直接打开浏览器，已将下载链接复制到剪贴板'**
  String get updateOpenBrowserFailedCopiedSnack;

  /// No description provided for @updateCheckingSnack.
  ///
  /// In zh, this message translates to:
  /// **'正在检查最新版本...'**
  String get updateCheckingSnack;

  /// No description provided for @updateNoNewerReleaseSnack.
  ///
  /// In zh, this message translates to:
  /// **'暂未检测到更新的正式版，请前往发布页获取最新版'**
  String get updateNoNewerReleaseSnack;

  /// No description provided for @updateOpenReleasesAction.
  ///
  /// In zh, this message translates to:
  /// **'打开发布页'**
  String get updateOpenReleasesAction;

  /// No description provided for @updateCheckFailedOpenReleasesSnack.
  ///
  /// In zh, this message translates to:
  /// **'检查更新失败，请前往 GitHub 发布页手动下载最新版'**
  String get updateCheckFailedOpenReleasesSnack;

  /// No description provided for @errGenericFallback.
  ///
  /// In zh, this message translates to:
  /// **'操作失败，请稍后重试'**
  String get errGenericFallback;

  /// No description provided for @errHttp400.
  ///
  /// In zh, this message translates to:
  /// **'输入内容有误，请检查后重试'**
  String get errHttp400;

  /// No description provided for @errHttp401.
  ///
  /// In zh, this message translates to:
  /// **'用户名或密码错误，或登录已过期，请重新登录'**
  String get errHttp401;

  /// No description provided for @errHttp403.
  ///
  /// In zh, this message translates to:
  /// **'当前没有权限执行此操作'**
  String get errHttp403;

  /// No description provided for @errHttp404.
  ///
  /// In zh, this message translates to:
  /// **'未找到目标账号、群聊或文件'**
  String get errHttp404;

  /// No description provided for @errHttp409.
  ///
  /// In zh, this message translates to:
  /// **'操作冲突，请刷新后重试'**
  String get errHttp409;

  /// No description provided for @errHttp413.
  ///
  /// In zh, this message translates to:
  /// **'文件过大，超出服务器允许的上限'**
  String get errHttp413;

  /// No description provided for @errHttp426.
  ///
  /// In zh, this message translates to:
  /// **'当前服务器已开启强制屏幕保护，请升级 Qivern 至最新版本后再使用'**
  String get errHttp426;

  /// No description provided for @errHttp429.
  ///
  /// In zh, this message translates to:
  /// **'操作过于频繁，请稍后再试'**
  String get errHttp429;

  /// No description provided for @errHttp5xx.
  ///
  /// In zh, this message translates to:
  /// **'服务器暂时不可用，请稍后再试'**
  String get errHttp5xx;

  /// No description provided for @errTimeout.
  ///
  /// In zh, this message translates to:
  /// **'连接服务器超时，请检查网络、服务器地址或本地网络权限'**
  String get errTimeout;

  /// No description provided for @errTls.
  ///
  /// In zh, this message translates to:
  /// **'安全连接建立失败，请检查服务器 HTTPS 证书配置'**
  String get errTls;

  /// No description provided for @errNetwork.
  ///
  /// In zh, this message translates to:
  /// **'无法连接到服务器，请检查网络连接或服务器地址'**
  String get errNetwork;

  /// No description provided for @errWebSocket.
  ///
  /// In zh, this message translates to:
  /// **'与服务器的实时连接已断开，请检查网络后重试'**
  String get errWebSocket;

  /// No description provided for @errFileSystem.
  ///
  /// In zh, this message translates to:
  /// **'读取或保存本地文件失败，请检查存储空间和文件权限'**
  String get errFileSystem;

  /// No description provided for @errGalDenied.
  ///
  /// In zh, this message translates to:
  /// **'未获得相册权限，请在系统设置中开启后重试'**
  String get errGalDenied;

  /// No description provided for @errGalNoSpace.
  ///
  /// In zh, this message translates to:
  /// **'设备存储空间不足，无法保存到相册'**
  String get errGalNoSpace;

  /// No description provided for @errGalUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'暂不支持将该格式保存到系统相册'**
  String get errGalUnsupported;

  /// No description provided for @errGalGeneric.
  ///
  /// In zh, this message translates to:
  /// **'保存到相册失败，请稍后重试'**
  String get errGalGeneric;

  /// No description provided for @errFormat.
  ///
  /// In zh, this message translates to:
  /// **'数据格式异常，无法处理'**
  String get errFormat;

  /// No description provided for @errArgument.
  ///
  /// In zh, this message translates to:
  /// **'输入内容不符合要求，请检查后重试'**
  String get errArgument;

  /// No description provided for @errSignalUntrustedIdentity.
  ///
  /// In zh, this message translates to:
  /// **'对方安全码已变更，请先核对安全码'**
  String get errSignalUntrustedIdentity;

  /// No description provided for @errSignalInvalidMessage.
  ///
  /// In zh, this message translates to:
  /// **'本地密钥或数据校验失败，请确认密码正确或重置本地数据'**
  String get errSignalInvalidMessage;

  /// No description provided for @errSignalSessionInvalid.
  ///
  /// In zh, this message translates to:
  /// **'加密会话已失效，请稍后重试或重新建立连接'**
  String get errSignalSessionInvalid;

  /// No description provided for @errSignalGeneric.
  ///
  /// In zh, this message translates to:
  /// **'消息加解密失败，请稍后重试'**
  String get errSignalGeneric;

  /// No description provided for @errCameraDenied.
  ///
  /// In zh, this message translates to:
  /// **'未获得相机权限，请在系统设置中允许访问相机'**
  String get errCameraDenied;

  /// No description provided for @errPhotoDenied.
  ///
  /// In zh, this message translates to:
  /// **'未获得相册权限，请在系统设置中允许访问相册'**
  String get errPhotoDenied;

  /// No description provided for @errAuthCanceled.
  ///
  /// In zh, this message translates to:
  /// **'已取消生物识别验证'**
  String get errAuthCanceled;

  /// No description provided for @errAuthLockout.
  ///
  /// In zh, this message translates to:
  /// **'生物识别失败次数过多已暂时锁定，请稍后再试或使用本地主密码'**
  String get errAuthLockout;

  /// No description provided for @errAuthFailed.
  ///
  /// In zh, this message translates to:
  /// **'生物验证未通过或已取消'**
  String get errAuthFailed;

  /// No description provided for @errKeyInvalidated.
  ///
  /// In zh, this message translates to:
  /// **'检测到设备生物特征已变更，请使用本地主密码解锁'**
  String get errKeyInvalidated;

  /// No description provided for @errBiometricUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'当前设备不支持硬件生物验证，请使用主密码或 PIN 码'**
  String get errBiometricUnsupported;

  /// No description provided for @errInvalidAttachmentId.
  ///
  /// In zh, this message translates to:
  /// **'无效的附件标识'**
  String get errInvalidAttachmentId;

  /// No description provided for @errInvalidServerUrl.
  ///
  /// In zh, this message translates to:
  /// **'服务器地址格式无效'**
  String get errInvalidServerUrl;

  /// No description provided for @errUnsupportedUrlScheme.
  ///
  /// In zh, this message translates to:
  /// **'仅支持 https:// 或本地局域网 http:// 地址'**
  String get errUnsupportedUrlScheme;

  /// No description provided for @errPublicServerMustHttps.
  ///
  /// In zh, this message translates to:
  /// **'公网服务器必须使用 https:// 加密连接'**
  String get errPublicServerMustHttps;

  /// No description provided for @errAttachmentExceedsMemoryDownload.
  ///
  /// In zh, this message translates to:
  /// **'附件体积超出内存下载安全上限，请使用流式下载'**
  String get errAttachmentExceedsMemoryDownload;

  /// No description provided for @errAttachmentExceedsMemoryDecrypt.
  ///
  /// In zh, this message translates to:
  /// **'附件体积超出内存解密安全上限，请使用流式文件下载解密'**
  String get errAttachmentExceedsMemoryDecrypt;

  /// No description provided for @errAttachmentInvalidChunkHeader.
  ///
  /// In zh, this message translates to:
  /// **'分块附件块大小头字段非法'**
  String get errAttachmentInvalidChunkHeader;

  /// No description provided for @errAttachmentTruncatedLength.
  ///
  /// In zh, this message translates to:
  /// **'分块附件长度字段截断'**
  String get errAttachmentTruncatedLength;

  /// No description provided for @errAttachmentInvalidChunkCiphertext.
  ///
  /// In zh, this message translates to:
  /// **'分块附件密文长度非法或截断'**
  String get errAttachmentInvalidChunkCiphertext;

  /// No description provided for @errAttachmentMissingFinalChunk.
  ///
  /// In zh, this message translates to:
  /// **'分块附件缺少结束块'**
  String get errAttachmentMissingFinalChunk;

  /// No description provided for @errLegacyAttachmentExceedsMemory.
  ///
  /// In zh, this message translates to:
  /// **'旧版非分块附件体积超出安全内存上限，无法解密'**
  String get errLegacyAttachmentExceedsMemory;

  /// No description provided for @errImageUnsupportedOrCorrupt.
  ///
  /// In zh, this message translates to:
  /// **'不支持的图片格式或文件已损坏'**
  String get errImageUnsupportedOrCorrupt;

  /// No description provided for @errImageTooHighResOrCorrupt.
  ///
  /// In zh, this message translates to:
  /// **'图片分辨率过高（超过 4000 万像素安全上限）或格式已损坏'**
  String get errImageTooHighResOrCorrupt;

  /// No description provided for @errImageTooHighRes.
  ///
  /// In zh, this message translates to:
  /// **'图片分辨率过高（超过 4000 万像素安全上限），请先压缩后再发送'**
  String get errImageTooHighRes;

  /// No description provided for @errImageEmpty.
  ///
  /// In zh, this message translates to:
  /// **'图片文件为空'**
  String get errImageEmpty;

  /// No description provided for @errImageTooLargeAfterCompress.
  ///
  /// In zh, this message translates to:
  /// **'图片压缩后仍超过限制，请选择更小的图片'**
  String get errImageTooLargeAfterCompress;

  /// No description provided for @errDbLocked.
  ///
  /// In zh, this message translates to:
  /// **'数据库已锁定'**
  String get errDbLocked;

  /// No description provided for @errDbDecryptFailed.
  ///
  /// In zh, this message translates to:
  /// **'[解密失败]'**
  String get errDbDecryptFailed;

  /// No description provided for @errDbCiphertextInvalid.
  ///
  /// In zh, this message translates to:
  /// **'数据库密文长度无效或已损坏'**
  String get errDbCiphertextInvalid;

  /// No description provided for @errDbMigrationFailed.
  ///
  /// In zh, this message translates to:
  /// **'旧版聊天记录重加密中断（{count} 条记录解密失败），已回滚并保留原密钥'**
  String errDbMigrationFailed(int count);

  /// No description provided for @errVaultLocked.
  ///
  /// In zh, this message translates to:
  /// **'本地保险库已锁定'**
  String get errVaultLocked;

  /// No description provided for @errSignalVaultLocked.
  ///
  /// In zh, this message translates to:
  /// **'本地保险库未解锁，拒绝访问 Signal 密钥材料'**
  String get errSignalVaultLocked;

  /// No description provided for @errSignalCiphertextInvalid.
  ///
  /// In zh, this message translates to:
  /// **'Signal 密文长度无效或已损坏'**
  String get errSignalCiphertextInvalid;

  /// No description provided for @errSignalStrictEnc1.
  ///
  /// In zh, this message translates to:
  /// **'已启用严格加密模式，拒绝旧版 enc1 密文降级'**
  String get errSignalStrictEnc1;

  /// No description provided for @errSignalStrictPlaintext.
  ///
  /// In zh, this message translates to:
  /// **'已启用严格加密模式，拒绝未加密明文回退'**
  String get errSignalStrictPlaintext;

  /// No description provided for @errIdentityNotInitialized.
  ///
  /// In zh, this message translates to:
  /// **'身份密钥未初始化'**
  String get errIdentityNotInitialized;

  /// No description provided for @errCiphertextTooShort.
  ///
  /// In zh, this message translates to:
  /// **'密文长度无效'**
  String get errCiphertextTooShort;

  /// No description provided for @errSessionLockedOrSwitched.
  ///
  /// In zh, this message translates to:
  /// **'会话已锁定或已切换'**
  String get errSessionLockedOrSwitched;

  /// No description provided for @errSessionLockedOrClosed.
  ///
  /// In zh, this message translates to:
  /// **'会话已锁定或已关闭'**
  String get errSessionLockedOrClosed;

  /// No description provided for @errUnlockCancelled.
  ///
  /// In zh, this message translates to:
  /// **'解锁已取消'**
  String get errUnlockCancelled;

  /// No description provided for @errCannotUnlockNow.
  ///
  /// In zh, this message translates to:
  /// **'当前无法解锁'**
  String get errCannotUnlockNow;

  /// No description provided for @errAppLocked.
  ///
  /// In zh, this message translates to:
  /// **'应用已锁定，请先解锁'**
  String get errAppLocked;

  /// No description provided for @errAuthExpired.
  ///
  /// In zh, this message translates to:
  /// **'登录已过期，请重新登录'**
  String get errAuthExpired;

  /// No description provided for @errKickedByOtherDevice.
  ///
  /// In zh, this message translates to:
  /// **'该账号已在其他设备登录，请先点击顶部横幅重新接管'**
  String get errKickedByOtherDevice;

  /// No description provided for @errKickedShort.
  ///
  /// In zh, this message translates to:
  /// **'账号已在其他设备登录'**
  String get errKickedShort;

  /// No description provided for @errNotConnectedReconnectFailed.
  ///
  /// In zh, this message translates to:
  /// **'当前未连接到服务器，自动重连未成功，请检查网络后重试'**
  String get errNotConnectedReconnectFailed;

  /// No description provided for @errConnectionLost.
  ///
  /// In zh, this message translates to:
  /// **'连接已断开，请重试'**
  String get errConnectionLost;

  /// No description provided for @errServerError.
  ///
  /// In zh, this message translates to:
  /// **'服务端错误'**
  String get errServerError;

  /// No description provided for @errAttachmentInfoIncomplete.
  ///
  /// In zh, this message translates to:
  /// **'文件信息不完整，无法下载'**
  String get errAttachmentInfoIncomplete;

  /// No description provided for @errFileEmptyCannotSend.
  ///
  /// In zh, this message translates to:
  /// **'文件为空，无法发送'**
  String get errFileEmptyCannotSend;

  /// No description provided for @errFileExceedsLimit.
  ///
  /// In zh, this message translates to:
  /// **'文件超过 50 MB 限制'**
  String get errFileExceedsLimit;

  /// No description provided for @errNotInGroup.
  ///
  /// In zh, this message translates to:
  /// **'你已不在该群聊中，无法发送消息'**
  String get errNotInGroup;

  /// No description provided for @errGroupNoOtherMembers.
  ///
  /// In zh, this message translates to:
  /// **'群内没有其他成员'**
  String get errGroupNoOtherMembers;

  /// No description provided for @errGroupSendAllFailed.
  ///
  /// In zh, this message translates to:
  /// **'发送失败，以下成员尚未完成密钥初始化（请让对方先登录一次）：{members}'**
  String errGroupSendAllFailed(String members);

  /// No description provided for @errGroupSendPartialFailed.
  ///
  /// In zh, this message translates to:
  /// **'以下成员暂未完成密钥初始化，本次消息未送达：{members}'**
  String errGroupSendPartialFailed(String members);

  /// No description provided for @errDisconnectedOrLocked.
  ///
  /// In zh, this message translates to:
  /// **'连接已断开或应用已锁定，请重试'**
  String get errDisconnectedOrLocked;

  /// No description provided for @errServerNoResponse.
  ///
  /// In zh, this message translates to:
  /// **'服务器未响应，请检查网络'**
  String get errServerNoResponse;

  /// No description provided for @errNoSafetyNumberSession.
  ///
  /// In zh, this message translates to:
  /// **'尚未与该联系人建立加密连接，请先互发一条消息后再查看安全码'**
  String get errNoSafetyNumberSession;

  /// No description provided for @errClientClosed.
  ///
  /// In zh, this message translates to:
  /// **'客户端已关闭'**
  String get errClientClosed;

  /// No description provided for @errWipeServerGroupsFailed.
  ///
  /// In zh, this message translates to:
  /// **'同步清理服务端群聊记录失败（若当前离线，重连后可能需要手动退群）'**
  String get errWipeServerGroupsFailed;

  /// No description provided for @errWipeLockFailed.
  ///
  /// In zh, this message translates to:
  /// **'锁定本地会话失败'**
  String get errWipeLockFailed;

  /// No description provided for @errWipeDbFailed.
  ///
  /// In zh, this message translates to:
  /// **'删除本地聊天数据库失败'**
  String get errWipeDbFailed;

  /// No description provided for @errWipeVaultFailed.
  ///
  /// In zh, this message translates to:
  /// **'删除本地保险库密钥失败'**
  String get errWipeVaultFailed;

  /// No description provided for @errWipeSignalFailed.
  ///
  /// In zh, this message translates to:
  /// **'删除 Signal 密钥失败'**
  String get errWipeSignalFailed;

  /// No description provided for @errWipeSessionFailed.
  ///
  /// In zh, this message translates to:
  /// **'清理保存的登录状态失败'**
  String get errWipeSessionFailed;

  /// No description provided for @errIncomingGroupKeyChanged.
  ///
  /// In zh, this message translates to:
  /// **'群成员 {member} 的安全码已变更，请先核对安全码确认后再继续聊天。'**
  String errIncomingGroupKeyChanged(String member);

  /// No description provided for @errIncomingPeerKeyChanged.
  ///
  /// In zh, this message translates to:
  /// **'对方安全码已变更，请先核对安全码确认后再继续聊天。'**
  String get errIncomingPeerKeyChanged;

  /// No description provided for @errIncomingGroupKeyUnsynced.
  ///
  /// In zh, this message translates to:
  /// **'群成员 {member} 的设备密钥尚未同步，请让对方重新登录后再试。'**
  String errIncomingGroupKeyUnsynced(String member);

  /// No description provided for @errIncomingPeerKeyUnsynced.
  ///
  /// In zh, this message translates to:
  /// **'对方设备密钥尚未同步，请让对方重新登录后再试。'**
  String get errIncomingPeerKeyUnsynced;

  /// No description provided for @errIncomingDecryptResync.
  ///
  /// In zh, this message translates to:
  /// **'收到一条暂时无法解密的消息，正在重新同步加密会话。'**
  String get errIncomingDecryptResync;

  /// No description provided for @errIncomingDecryptRetry.
  ///
  /// In zh, this message translates to:
  /// **'收到一条暂时无法解密的消息，稍后可重试。'**
  String get errIncomingDecryptRetry;

  /// No description provided for @errIncomingDecryptTempError.
  ///
  /// In zh, this message translates to:
  /// **'消息解密遇到临时异常，稍后可重试。'**
  String get errIncomingDecryptTempError;

  /// No description provided for @vaultWrongPassword.
  ///
  /// In zh, this message translates to:
  /// **'本地主密码错误'**
  String get vaultWrongPassword;

  /// No description provided for @vaultRateLimited.
  ///
  /// In zh, this message translates to:
  /// **'主密码连续验证失败，请等待 {seconds} 秒后再试'**
  String vaultRateLimited(int seconds);

  /// No description provided for @vaultWrongPin.
  ///
  /// In zh, this message translates to:
  /// **'PIN 码错误，还可尝试 {remaining} 次'**
  String vaultWrongPin(int remaining);

  /// No description provided for @vaultPinLocked.
  ///
  /// In zh, this message translates to:
  /// **'PIN 码连续输错 5 次，已清除 PIN 快捷解锁，请使用本地主密码解锁'**
  String get vaultPinLocked;

  /// No description provided for @vaultBioFailed.
  ///
  /// In zh, this message translates to:
  /// **'生物验证未通过，请重试或改用主密码解锁'**
  String get vaultBioFailed;

  /// No description provided for @vaultBioInvalidated.
  ///
  /// In zh, this message translates to:
  /// **'检测到设备生物特征变更，生物解锁密钥已自动失效，请使用本地主密码解锁'**
  String get vaultBioInvalidated;

  /// No description provided for @vaultBioUnsupportedPlatform.
  ///
  /// In zh, this message translates to:
  /// **'当前平台不支持硬件绑定生物密钥，请使用本地主密码或 PIN 码'**
  String get vaultBioUnsupportedPlatform;

  /// No description provided for @vaultBioEnableFailed.
  ///
  /// In zh, this message translates to:
  /// **'启用硬件生物解锁失败'**
  String get vaultBioEnableFailed;

  /// No description provided for @vaultBioCanceledNotEnabled.
  ///
  /// In zh, this message translates to:
  /// **'已取消生物验证，未启用'**
  String get vaultBioCanceledNotEnabled;

  /// No description provided for @vaultBioLockoutWait.
  ///
  /// In zh, this message translates to:
  /// **'生物验证失败次数过多已被系统临时锁定，请稍后再试'**
  String get vaultBioLockoutWait;

  /// No description provided for @vaultBioFailedNotEnabled.
  ///
  /// In zh, this message translates to:
  /// **'生物验证未通过，未启用'**
  String get vaultBioFailedNotEnabled;

  /// No description provided for @vaultBioEnableRetry.
  ///
  /// In zh, this message translates to:
  /// **'启用生物验证失败，请稍后重试'**
  String get vaultBioEnableRetry;

  /// No description provided for @vaultBioUnsupportedUnlock.
  ///
  /// In zh, this message translates to:
  /// **'当前平台不支持硬件绑定生物密钥，请使用本地主密码解锁'**
  String get vaultBioUnsupportedUnlock;

  /// No description provided for @vaultBioCanceledUnlock.
  ///
  /// In zh, this message translates to:
  /// **'已取消生物验证，请重试或改用主密码解锁'**
  String get vaultBioCanceledUnlock;

  /// No description provided for @vaultBioLockoutUnlock.
  ///
  /// In zh, this message translates to:
  /// **'生物验证尝试次数过多已被系统锁定，请改用主密码解锁'**
  String get vaultBioLockoutUnlock;

  /// No description provided for @vaultMasterMinLength.
  ///
  /// In zh, this message translates to:
  /// **'本地主密码长度至少 {min} 位'**
  String vaultMasterMinLength(int min);

  /// No description provided for @vaultAlreadyExists.
  ///
  /// In zh, this message translates to:
  /// **'该账号已存在本地保险库，请直接解锁或重置本地数据'**
  String get vaultAlreadyExists;

  /// No description provided for @vaultLegacyKeyNotFound.
  ///
  /// In zh, this message translates to:
  /// **'未找到旧版明文数据库密钥'**
  String get vaultLegacyKeyNotFound;

  /// No description provided for @vaultNewMasterMinLength.
  ///
  /// In zh, this message translates to:
  /// **'新密码长度至少 {min} 位'**
  String vaultNewMasterMinLength(int min);

  /// No description provided for @vaultPinNotEnabled.
  ///
  /// In zh, this message translates to:
  /// **'尚未启用 PIN 码解锁，请使用本地主密码'**
  String get vaultPinNotEnabled;

  /// No description provided for @vaultPinMetaCorrupt.
  ///
  /// In zh, this message translates to:
  /// **'PIN 元数据格式损坏'**
  String get vaultPinMetaCorrupt;

  /// No description provided for @vaultPinDataErrorNoPenalty.
  ///
  /// In zh, this message translates to:
  /// **'PIN 快捷解锁数据异常（未扣减尝试次数），请改用主密码或重新设置 PIN'**
  String get vaultPinDataErrorNoPenalty;

  /// No description provided for @vaultBioEnableReason.
  ///
  /// In zh, this message translates to:
  /// **'验证生物特征以启用硬件级快捷解锁'**
  String get vaultBioEnableReason;

  /// No description provided for @vaultBioUnlockReason.
  ///
  /// In zh, this message translates to:
  /// **'验证身份以解锁 Qivern'**
  String get vaultBioUnlockReason;

  /// No description provided for @vaultBioPromptTitleEnable.
  ///
  /// In zh, this message translates to:
  /// **'生物识别验证'**
  String get vaultBioPromptTitleEnable;

  /// No description provided for @vaultBioPromptTitleUnlock.
  ///
  /// In zh, this message translates to:
  /// **'生物识别解锁'**
  String get vaultBioPromptTitleUnlock;

  /// No description provided for @vaultBioPromptCancel.
  ///
  /// In zh, this message translates to:
  /// **'取消'**
  String get vaultBioPromptCancel;

  /// No description provided for @vaultBioPromptUsePassword.
  ///
  /// In zh, this message translates to:
  /// **'改用密码'**
  String get vaultBioPromptUsePassword;

  /// No description provided for @vaultBioNotEnabled.
  ///
  /// In zh, this message translates to:
  /// **'尚未启用生物验证解锁'**
  String get vaultBioNotEnabled;

  /// No description provided for @vaultBioUnavailableNow.
  ///
  /// In zh, this message translates to:
  /// **'当前设备硬件生物验证不可用，请使用本地主密码解锁'**
  String get vaultBioUnavailableNow;

  /// No description provided for @vaultBioLegacyNonHardware.
  ///
  /// In zh, this message translates to:
  /// **'检测到旧版非硬件绑定生物解锁数据，已自动清理，请使用主密码重新启用'**
  String get vaultBioLegacyNonHardware;

  /// No description provided for @vaultBioMetaCorrupt.
  ///
  /// In zh, this message translates to:
  /// **'生物解锁元数据损坏，已清除，请使用本地主密码解锁'**
  String get vaultBioMetaCorrupt;

  /// No description provided for @vaultNotInitialized.
  ///
  /// In zh, this message translates to:
  /// **'尚未初始化本地保险库'**
  String get vaultNotInitialized;

  /// No description provided for @vaultMetaCorrupt.
  ///
  /// In zh, this message translates to:
  /// **'本地保险库元数据格式损坏'**
  String get vaultMetaCorrupt;

  /// No description provided for @vaultDataCorruptReset.
  ///
  /// In zh, this message translates to:
  /// **'本地保险库数据损坏，无法解析，请重置本地数据'**
  String get vaultDataCorruptReset;

  /// No description provided for @mediaPreviewImage.
  ///
  /// In zh, this message translates to:
  /// **'[图片]'**
  String get mediaPreviewImage;

  /// No description provided for @mediaPreviewVideo.
  ///
  /// In zh, this message translates to:
  /// **'[视频] {name}'**
  String mediaPreviewVideo(String name);

  /// No description provided for @mediaPreviewFile.
  ///
  /// In zh, this message translates to:
  /// **'[文件] {name}'**
  String mediaPreviewFile(String name);

  /// No description provided for @mediaInvalidImage.
  ///
  /// In zh, this message translates to:
  /// **'[图片消息无效]'**
  String get mediaInvalidImage;

  /// No description provided for @mediaCorruptOrLargeImage.
  ///
  /// In zh, this message translates to:
  /// **'[图片消息损坏或过大]'**
  String get mediaCorruptOrLargeImage;

  /// No description provided for @mediaInvalidVideo.
  ///
  /// In zh, this message translates to:
  /// **'[视频消息无效]'**
  String get mediaInvalidVideo;

  /// No description provided for @mediaInvalidFile.
  ///
  /// In zh, this message translates to:
  /// **'[文件消息无效]'**
  String get mediaInvalidFile;

  /// No description provided for @notifChannelName.
  ///
  /// In zh, this message translates to:
  /// **'加密消息通知'**
  String get notifChannelName;

  /// No description provided for @notifChannelDesc.
  ///
  /// In zh, this message translates to:
  /// **'收到 Qivern 新加密消息时通知'**
  String get notifChannelDesc;

  /// No description provided for @notifTitle.
  ///
  /// In zh, this message translates to:
  /// **'新消息通知'**
  String get notifTitle;

  /// No description provided for @notifBody.
  ///
  /// In zh, this message translates to:
  /// **'您收到一条新加密消息，请进入应用查看'**
  String get notifBody;

  /// No description provided for @trayShowWindow.
  ///
  /// In zh, this message translates to:
  /// **'显示主窗口'**
  String get trayShowWindow;

  /// No description provided for @trayExitApp.
  ///
  /// In zh, this message translates to:
  /// **'退出程序'**
  String get trayExitApp;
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
