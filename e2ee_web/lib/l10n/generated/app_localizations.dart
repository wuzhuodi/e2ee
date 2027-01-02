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

  /// No description provided for @commonSend.
  ///
  /// In zh, this message translates to:
  /// **'发送'**
  String get commonSend;

  /// No description provided for @commonEdit.
  ///
  /// In zh, this message translates to:
  /// **'修改'**
  String get commonEdit;

  /// No description provided for @commonLater.
  ///
  /// In zh, this message translates to:
  /// **'稍后'**
  String get commonLater;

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

  /// No description provided for @commonEnforced.
  ///
  /// In zh, this message translates to:
  /// **'已强制'**
  String get commonEnforced;

  /// No description provided for @commonNotEnforced.
  ///
  /// In zh, this message translates to:
  /// **'未强制'**
  String get commonNotEnforced;

  /// No description provided for @commonBack.
  ///
  /// In zh, this message translates to:
  /// **'上一步'**
  String get commonBack;

  /// No description provided for @commonNext.
  ///
  /// In zh, this message translates to:
  /// **'下一步'**
  String get commonNext;

  /// No description provided for @commonRetry.
  ///
  /// In zh, this message translates to:
  /// **'重试'**
  String get commonRetry;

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

  /// No description provided for @langCardSubtitleZh.
  ///
  /// In zh, this message translates to:
  /// **'Simplified Chinese'**
  String get langCardSubtitleZh;

  /// No description provided for @langCardSubtitleEn.
  ///
  /// In zh, this message translates to:
  /// **'英语'**
  String get langCardSubtitleEn;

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

  /// No description provided for @langSwitchTooltip.
  ///
  /// In zh, this message translates to:
  /// **'切换语言'**
  String get langSwitchTooltip;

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

  /// No description provided for @loginRecentServersTooltip.
  ///
  /// In zh, this message translates to:
  /// **'最近登录的服务器'**
  String get loginRecentServersTooltip;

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

  /// No description provided for @loginAutoLoginLabel.
  ///
  /// In zh, this message translates to:
  /// **'在此浏览器自动登录'**
  String get loginAutoLoginLabel;

  /// No description provided for @loginButton.
  ///
  /// In zh, this message translates to:
  /// **'登录'**
  String get loginButton;

  /// No description provided for @loginBrowserStorageNotice.
  ///
  /// In zh, this message translates to:
  /// **'聊天记录保存在此浏览器，清除站点数据会删除本地记录。'**
  String get loginBrowserStorageNotice;

  /// No description provided for @loginErrReadStorage.
  ///
  /// In zh, this message translates to:
  /// **'读取浏览器数据失败，请允许此站点使用本地存储后重试'**
  String get loginErrReadStorage;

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

  /// No description provided for @loginErrFailed.
  ///
  /// In zh, this message translates to:
  /// **'登录失败，请稍后重试'**
  String get loginErrFailed;

  /// No description provided for @unlockTitleWelcome.
  ///
  /// In zh, this message translates to:
  /// **'欢迎与初始化设置'**
  String get unlockTitleWelcome;

  /// No description provided for @unlockTitleLocked.
  ///
  /// In zh, this message translates to:
  /// **'解锁本地加密数据'**
  String get unlockTitleLocked;

  /// No description provided for @unlockSwitchAccount.
  ///
  /// In zh, this message translates to:
  /// **'切换账号'**
  String get unlockSwitchAccount;

  /// No description provided for @unlockLockedHint.
  ///
  /// In zh, this message translates to:
  /// **'本地聊天记录与 Signal 密钥已锁定'**
  String get unlockLockedHint;

  /// No description provided for @unlockBiometricButton.
  ///
  /// In zh, this message translates to:
  /// **'使用生物验证解锁'**
  String get unlockBiometricButton;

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

  /// No description provided for @unlockErrPasswordFailed.
  ///
  /// In zh, this message translates to:
  /// **'解锁失败，请确认主密码是否正确'**
  String get unlockErrPasswordFailed;

  /// No description provided for @unlockErrPinLength.
  ///
  /// In zh, this message translates to:
  /// **'请输入 {min}~{max} 位数字 PIN 码'**
  String unlockErrPinLength(int min, int max);

  /// No description provided for @unlockErrPinFailed.
  ///
  /// In zh, this message translates to:
  /// **'PIN 码验证失败，请重试'**
  String get unlockErrPinFailed;

  /// No description provided for @unlockErrBiometricFailed.
  ///
  /// In zh, this message translates to:
  /// **'生物验证未通过，请改用密码解锁'**
  String get unlockErrBiometricFailed;

  /// No description provided for @unlockErrSwitchAccountFailed.
  ///
  /// In zh, this message translates to:
  /// **'切换账号失败，请重试'**
  String get unlockErrSwitchAccountFailed;

  /// No description provided for @unlockErrResetFailed.
  ///
  /// In zh, this message translates to:
  /// **'重置本地数据失败，请重试'**
  String get unlockErrResetFailed;

  /// No description provided for @unlockErrSessionRelocked.
  ///
  /// In zh, this message translates to:
  /// **'打开会话失败，本地保险库已重新锁定，请再次解锁'**
  String get unlockErrSessionRelocked;

  /// No description provided for @unlockResetDialogTitle.
  ///
  /// In zh, this message translates to:
  /// **'重置本地加密数据'**
  String get unlockResetDialogTitle;

  /// No description provided for @unlockResetDialogBody.
  ///
  /// In zh, this message translates to:
  /// **'此操作将永久删除账号“{username}”在本机上的：\n• 本地聊天历史数据库（不保留先前群聊与私人聊天名称）\n• 自动退出已加入的所有群聊并清空未送达离线消息\n• 本地保险库主密钥与快捷解锁槽\n• 本机 Signal 身份钥与会话密钥\n\n清除后可重新设置本地主密码并正常使用（对方需重新核对你的安全码）。'**
  String unlockResetDialogBody(String username);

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

  /// No description provided for @welcomeTitle.
  ///
  /// In zh, this message translates to:
  /// **'欢迎使用 {appName}'**
  String welcomeTitle(String appName);

  /// No description provided for @welcomeAccountWithServer.
  ///
  /// In zh, this message translates to:
  /// **'已登录账号：{username}（{server}）'**
  String welcomeAccountWithServer(String username, String server);

  /// No description provided for @welcomeAccountOnly.
  ///
  /// In zh, this message translates to:
  /// **'已登录账号：{username}'**
  String welcomeAccountOnly(String username);

  /// No description provided for @welcomeIntro.
  ///
  /// In zh, this message translates to:
  /// **'首次在此客户端使用该账号，请根据你的习惯完成以下设置（之后随时可在「设置」中调整）。'**
  String get welcomeIntro;

  /// No description provided for @welcomeStepMaster.
  ///
  /// In zh, this message translates to:
  /// **'1. 本地主密码'**
  String get welcomeStepMaster;

  /// No description provided for @welcomeStepUnlockNew.
  ///
  /// In zh, this message translates to:
  /// **'2. 解锁与应用锁'**
  String get welcomeStepUnlockNew;

  /// No description provided for @welcomeStepNotifNew.
  ///
  /// In zh, this message translates to:
  /// **'3. 通知与更新'**
  String get welcomeStepNotifNew;

  /// No description provided for @welcomeStepUnlockExisting.
  ///
  /// In zh, this message translates to:
  /// **'1. 解锁与应用锁'**
  String get welcomeStepUnlockExisting;

  /// No description provided for @welcomeStepNotifExisting.
  ///
  /// In zh, this message translates to:
  /// **'2. 通知与更新'**
  String get welcomeStepNotifExisting;

  /// No description provided for @welcomeFinishButton.
  ///
  /// In zh, this message translates to:
  /// **'完成设置并进入聊天'**
  String get welcomeFinishButton;

  /// No description provided for @welcomeMasterHint.
  ///
  /// In zh, this message translates to:
  /// **'请设置本地主密码，用于加密此浏览器中的聊天记录和 Signal 私钥。忘记密码将无法恢复历史消息。'**
  String get welcomeMasterHint;

  /// No description provided for @welcomeMasterLabel.
  ///
  /// In zh, this message translates to:
  /// **'设置本地主密码（至少 8 位）'**
  String get welcomeMasterLabel;

  /// No description provided for @welcomeMasterConfirmLabel.
  ///
  /// In zh, this message translates to:
  /// **'确认本地主密码'**
  String get welcomeMasterConfirmLabel;

  /// No description provided for @welcomeErrMasterMinLen.
  ///
  /// In zh, this message translates to:
  /// **'本地主密码长度至少 {min} 位'**
  String welcomeErrMasterMinLen(int min);

  /// No description provided for @welcomeErrMasterMismatch.
  ///
  /// In zh, this message translates to:
  /// **'两次输入的本地主密码不一致'**
  String get welcomeErrMasterMismatch;

  /// No description provided for @welcomeErrPinFormat.
  ///
  /// In zh, this message translates to:
  /// **'PIN 码需为 {min}~{max} 位纯数字'**
  String welcomeErrPinFormat(int min, int max);

  /// No description provided for @welcomeErrPinMismatch.
  ///
  /// In zh, this message translates to:
  /// **'两次输入的 PIN 码不一致'**
  String get welcomeErrPinMismatch;

  /// No description provided for @welcomeErrNeedMasterForPin.
  ///
  /// In zh, this message translates to:
  /// **'请输入本地主密码以启用新的 PIN 码'**
  String get welcomeErrNeedMasterForPin;

  /// No description provided for @welcomeErrBioUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'当前设备不支持硬件生物验证，请选择主密码或 PIN 码'**
  String get welcomeErrBioUnsupported;

  /// No description provided for @welcomeErrNeedMasterForBio.
  ///
  /// In zh, this message translates to:
  /// **'请输入本地主密码以绑定生物验证密钥'**
  String get welcomeErrNeedMasterForBio;

  /// No description provided for @welcomeErrSaveFailed.
  ///
  /// In zh, this message translates to:
  /// **'保存设置失败，请重试'**
  String get welcomeErrSaveFailed;

  /// No description provided for @welcomeUnlockMethodHeader.
  ///
  /// In zh, this message translates to:
  /// **'日常解锁方式'**
  String get welcomeUnlockMethodHeader;

  /// No description provided for @welcomeMethodPasswordTitle.
  ///
  /// In zh, this message translates to:
  /// **'本地主密码（推荐，最高安全）'**
  String get welcomeMethodPasswordTitle;

  /// No description provided for @welcomeMethodPasswordSub.
  ///
  /// In zh, this message translates to:
  /// **'每次解锁均输入完整主密码'**
  String get welcomeMethodPasswordSub;

  /// No description provided for @welcomeMethodPinTitle.
  ///
  /// In zh, this message translates to:
  /// **'PIN 码快捷解锁'**
  String get welcomeMethodPinTitle;

  /// No description provided for @welcomeMethodPinSub.
  ///
  /// In zh, this message translates to:
  /// **'6~8 位纯数字，连续输错 5 次自动回退主密码'**
  String get welcomeMethodPinSub;

  /// No description provided for @welcomeNewPinOptionalLabel.
  ///
  /// In zh, this message translates to:
  /// **'新 PIN 码（留空保留原 PIN，或输入 6~8 位重设）'**
  String get welcomeNewPinOptionalLabel;

  /// No description provided for @welcomeSetPinLabel.
  ///
  /// In zh, this message translates to:
  /// **'设置 PIN 码（6~8 位数字）'**
  String get welcomeSetPinLabel;

  /// No description provided for @welcomeConfirmPinLabel.
  ///
  /// In zh, this message translates to:
  /// **'确认 PIN 码'**
  String get welcomeConfirmPinLabel;

  /// No description provided for @welcomeVerifyMasterForPinLabel.
  ///
  /// In zh, this message translates to:
  /// **'验证本地主密码（用于加密绑定 PIN）'**
  String get welcomeVerifyMasterForPinLabel;

  /// No description provided for @welcomeMethodBioTitle.
  ///
  /// In zh, this message translates to:
  /// **'生物验证（指纹 / 面容）'**
  String get welcomeMethodBioTitle;

  /// No description provided for @welcomeMethodBioSubAvailable.
  ///
  /// In zh, this message translates to:
  /// **'使用系统硬件密钥库绑定生物识别快捷解锁'**
  String get welcomeMethodBioSubAvailable;

  /// No description provided for @welcomeMethodBioSubUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'当前设备不支持硬件绑定生物验证（仅支持 Android / iOS）'**
  String get welcomeMethodBioSubUnavailable;

  /// No description provided for @welcomeVerifyMasterForBioLabel.
  ///
  /// In zh, this message translates to:
  /// **'验证本地主密码（用于绑定硬件生物密钥）'**
  String get welcomeVerifyMasterForBioLabel;

  /// No description provided for @welcomeAppLockHeader.
  ///
  /// In zh, this message translates to:
  /// **'应用锁策略'**
  String get welcomeAppLockHeader;

  /// No description provided for @welcomeWarmStartTitle.
  ///
  /// In zh, this message translates to:
  /// **'热启动免验证'**
  String get welcomeWarmStartTitle;

  /// No description provided for @welcomeWarmStartSubOn.
  ///
  /// In zh, this message translates to:
  /// **'从后台切回前台无需重复验证（冷启动仍需验证）'**
  String get welcomeWarmStartSubOn;

  /// No description provided for @welcomeWarmStartSubOff.
  ///
  /// In zh, this message translates to:
  /// **'切入后台即自动锁定，每次回到前台均需验证'**
  String get welcomeWarmStartSubOff;

  /// No description provided for @welcomeAutoLockTimeoutLabel.
  ///
  /// In zh, this message translates to:
  /// **'后台自动锁定超时时间'**
  String get welcomeAutoLockTimeoutLabel;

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

  /// No description provided for @welcomeNotifSub.
  ///
  /// In zh, this message translates to:
  /// **'在后台或非当前会话收到消息时弹出隐私通知（不显示发送者与内容）'**
  String get welcomeNotifSub;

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

  /// No description provided for @welcomeAutoUpdateSub.
  ///
  /// In zh, this message translates to:
  /// **'启动后自动检查 GitHub 最新正式版（排除草稿版本），有新版本时提醒'**
  String get welcomeAutoUpdateSub;

  /// No description provided for @homeMenuNewDm.
  ///
  /// In zh, this message translates to:
  /// **'发起单聊'**
  String get homeMenuNewDm;

  /// No description provided for @homeMenuNewGroup.
  ///
  /// In zh, this message translates to:
  /// **'创建群聊'**
  String get homeMenuNewGroup;

  /// No description provided for @homeMenuServerMembers.
  ///
  /// In zh, this message translates to:
  /// **'查看服务器成员'**
  String get homeMenuServerMembers;

  /// No description provided for @homeMembersDisabled.
  ///
  /// In zh, this message translates to:
  /// **'服务器管理员已关闭成员列表显示'**
  String get homeMembersDisabled;

  /// No description provided for @homeMembersHeaderOnline.
  ///
  /// In zh, this message translates to:
  /// **'服务器成员（{online}/{total} 在线）'**
  String homeMembersHeaderOnline(int online, int total);

  /// No description provided for @homeMembersHeaderTotal.
  ///
  /// In zh, this message translates to:
  /// **'服务器成员（共 {total} 人）'**
  String homeMembersHeaderTotal(int total);

  /// No description provided for @homeMembersRefreshTooltip.
  ///
  /// In zh, this message translates to:
  /// **'刷新成员列表'**
  String get homeMembersRefreshTooltip;

  /// No description provided for @homeMembersRefreshFailed.
  ///
  /// In zh, this message translates to:
  /// **'刷新成员列表失败'**
  String get homeMembersRefreshFailed;

  /// No description provided for @homeMembersLoading.
  ///
  /// In zh, this message translates to:
  /// **'正在加载成员列表…'**
  String get homeMembersLoading;

  /// No description provided for @homeMembersOfflineHint.
  ///
  /// In zh, this message translates to:
  /// **'当前未连接服务器，连接后可查看成员列表'**
  String get homeMembersOfflineHint;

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

  /// No description provided for @homeErrEmptyPeer.
  ///
  /// In zh, this message translates to:
  /// **'请输入对方用户名'**
  String get homeErrEmptyPeer;

  /// No description provided for @homeSelectFromServerMembers.
  ///
  /// In zh, this message translates to:
  /// **'从服务器成员选择：'**
  String get homeSelectFromServerMembers;

  /// No description provided for @homeConnectedSemantics.
  ///
  /// In zh, this message translates to:
  /// **'已连接服务器'**
  String get homeConnectedSemantics;

  /// No description provided for @homeDisconnectedSemantics.
  ///
  /// In zh, this message translates to:
  /// **'未连接服务器'**
  String get homeDisconnectedSemantics;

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

  /// No description provided for @homeRefreshFailed.
  ///
  /// In zh, this message translates to:
  /// **'刷新失败，请检查网络后重试'**
  String get homeRefreshFailed;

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

  /// No description provided for @homeBannerCheckUpdate.
  ///
  /// In zh, this message translates to:
  /// **'检查更新'**
  String get homeBannerCheckUpdate;

  /// No description provided for @homeBannerRelogin.
  ///
  /// In zh, this message translates to:
  /// **'重新登录'**
  String get homeBannerRelogin;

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

  /// No description provided for @homeEmptySearch.
  ///
  /// In zh, this message translates to:
  /// **'没有匹配的会话'**
  String get homeEmptySearch;

  /// No description provided for @homeEmptyWithMembers.
  ///
  /// In zh, this message translates to:
  /// **'暂无会话，可点击右上角成员图标或右下角 + 开始聊天'**
  String get homeEmptyWithMembers;

  /// No description provided for @homeEmptyDefault.
  ///
  /// In zh, this message translates to:
  /// **'暂无会话，点右下角 + 开始单聊或群聊'**
  String get homeEmptyDefault;

  /// No description provided for @homeSafetyNumberChangedTooltip.
  ///
  /// In zh, this message translates to:
  /// **'对方安全码已变更，待核对'**
  String get homeSafetyNumberChangedTooltip;

  /// No description provided for @homeUnreadSemantics.
  ///
  /// In zh, this message translates to:
  /// **'{count} 条未读消息'**
  String homeUnreadSemantics(int count);

  /// No description provided for @homeFabTooltip.
  ///
  /// In zh, this message translates to:
  /// **'新建单聊或群聊'**
  String get homeFabTooltip;

  /// No description provided for @homeWidePlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'选择会话或发起聊天'**
  String get homeWidePlaceholder;

  /// No description provided for @homeYesterdayTime.
  ///
  /// In zh, this message translates to:
  /// **'昨天 {time}'**
  String homeYesterdayTime(String time);

  /// No description provided for @groupDefaultName.
  ///
  /// In zh, this message translates to:
  /// **'群聊'**
  String get groupDefaultName;

  /// No description provided for @groupCreateTitle.
  ///
  /// In zh, this message translates to:
  /// **'创建加密群聊'**
  String get groupCreateTitle;

  /// No description provided for @groupNameLabel.
  ///
  /// In zh, this message translates to:
  /// **'群名称'**
  String get groupNameLabel;

  /// No description provided for @groupNameHint.
  ///
  /// In zh, this message translates to:
  /// **'例如：测试群'**
  String get groupNameHint;

  /// No description provided for @groupMembersLabel.
  ///
  /// In zh, this message translates to:
  /// **'成员用户名（逗号或空格分隔）'**
  String get groupMembersLabel;

  /// No description provided for @groupMembersHint.
  ///
  /// In zh, this message translates to:
  /// **'例如：2, 3（自动包含自己）'**
  String get groupMembersHint;

  /// No description provided for @groupPickMembersLabel.
  ///
  /// In zh, this message translates to:
  /// **'点选服务器成员：'**
  String get groupPickMembersLabel;

  /// No description provided for @groupErrEmptyName.
  ///
  /// In zh, this message translates to:
  /// **'请填写群名称'**
  String get groupErrEmptyName;

  /// No description provided for @groupErrEmptyMembers.
  ///
  /// In zh, this message translates to:
  /// **'请至少填写一位其他成员用户名'**
  String get groupErrEmptyMembers;

  /// No description provided for @groupErrCreateFailed.
  ///
  /// In zh, this message translates to:
  /// **'创建群聊失败，请检查网络或成员用户名'**
  String get groupErrCreateFailed;

  /// No description provided for @groupInfoTitleOnline.
  ///
  /// In zh, this message translates to:
  /// **'{name}（{total} 人，{online} 人在线）'**
  String groupInfoTitleOnline(String name, int total, int online);

  /// No description provided for @groupInfoTitle.
  ///
  /// In zh, this message translates to:
  /// **'{name}（{total} 人）'**
  String groupInfoTitle(String name, int total);

  /// No description provided for @groupLeave.
  ///
  /// In zh, this message translates to:
  /// **'退出群聊'**
  String get groupLeave;

  /// No description provided for @groupLeaveFailed.
  ///
  /// In zh, this message translates to:
  /// **'退出群聊失败，请检查网络后重试'**
  String get groupLeaveFailed;

  /// No description provided for @groupInviteTitle.
  ///
  /// In zh, this message translates to:
  /// **'邀请新成员'**
  String get groupInviteTitle;

  /// No description provided for @groupInviteSuccess.
  ///
  /// In zh, this message translates to:
  /// **'已邀请 {name} 加入群聊'**
  String groupInviteSuccess(String name);

  /// No description provided for @groupInviteFailed.
  ///
  /// In zh, this message translates to:
  /// **'邀请成员失败，请确认用户名是否正确'**
  String get groupInviteFailed;

  /// No description provided for @groupSubtitleOnline.
  ///
  /// In zh, this message translates to:
  /// **'{total} 位成员（{online} 人在线） · 端到端加密'**
  String groupSubtitleOnline(int total, int online);

  /// No description provided for @groupSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'{total} 位成员 · 端到端加密'**
  String groupSubtitle(int total);

  /// No description provided for @groupMembersAndSafetyTooltip.
  ///
  /// In zh, this message translates to:
  /// **'群成员与安全码'**
  String get groupMembersAndSafetyTooltip;

  /// No description provided for @groupErrNotMember.
  ///
  /// In zh, this message translates to:
  /// **'你已不在该群聊中，无法发送消息'**
  String get groupErrNotMember;

  /// No description provided for @groupErrNoOtherMembers.
  ///
  /// In zh, this message translates to:
  /// **'群内没有其他成员'**
  String get groupErrNoOtherMembers;

  /// No description provided for @groupErrAllUninitialized.
  ///
  /// In zh, this message translates to:
  /// **'发送失败，以下成员尚未完成密钥初始化（请让对方先登录一次）：{peers}'**
  String groupErrAllUninitialized(String peers);

  /// No description provided for @groupNoticePartialUndelivered.
  ///
  /// In zh, this message translates to:
  /// **'以下成员暂未完成密钥初始化，本次消息未送达：{peers}'**
  String groupNoticePartialUndelivered(String peers);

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

  /// No description provided for @chatAttachTooltip.
  ///
  /// In zh, this message translates to:
  /// **'发送图片/视频/文件'**
  String get chatAttachTooltip;

  /// No description provided for @chatSendFailed.
  ///
  /// In zh, this message translates to:
  /// **'消息发送失败，请稍后重试'**
  String get chatSendFailed;

  /// No description provided for @chatAttachImageTitle.
  ///
  /// In zh, this message translates to:
  /// **'发送图片'**
  String get chatAttachImageTitle;

  /// No description provided for @chatAttachImageSub.
  ///
  /// In zh, this message translates to:
  /// **'选择本地图片'**
  String get chatAttachImageSub;

  /// No description provided for @chatAttachVideoTitle.
  ///
  /// In zh, this message translates to:
  /// **'发送视频'**
  String get chatAttachVideoTitle;

  /// No description provided for @chatAttachVideoSub.
  ///
  /// In zh, this message translates to:
  /// **'端到端加密传输，上限 50 MB'**
  String get chatAttachVideoSub;

  /// No description provided for @chatAttachFileTitle.
  ///
  /// In zh, this message translates to:
  /// **'发送文件'**
  String get chatAttachFileTitle;

  /// No description provided for @chatAttachFileSub.
  ///
  /// In zh, this message translates to:
  /// **'任意文档/压缩包等，端到端加密，上限 50 MB'**
  String get chatAttachFileSub;

  /// No description provided for @chatPickerLabelImage.
  ///
  /// In zh, this message translates to:
  /// **'图片'**
  String get chatPickerLabelImage;

  /// No description provided for @chatPickerLabelVideo.
  ///
  /// In zh, this message translates to:
  /// **'视频'**
  String get chatPickerLabelVideo;

  /// No description provided for @chatErrPickImage.
  ///
  /// In zh, this message translates to:
  /// **'选择图片失败，请检查文件权限'**
  String get chatErrPickImage;

  /// No description provided for @chatErrProcessImage.
  ///
  /// In zh, this message translates to:
  /// **'图片处理失败，请换一张图片重试'**
  String get chatErrProcessImage;

  /// No description provided for @chatErrPickVideo.
  ///
  /// In zh, this message translates to:
  /// **'选择视频失败，请检查文件权限'**
  String get chatErrPickVideo;

  /// No description provided for @chatErrReadVideo.
  ///
  /// In zh, this message translates to:
  /// **'读取视频失败，请重新选择'**
  String get chatErrReadVideo;

  /// No description provided for @chatErrPickFile.
  ///
  /// In zh, this message translates to:
  /// **'选择文件失败，请重试'**
  String get chatErrPickFile;

  /// No description provided for @chatErrReadFile.
  ///
  /// In zh, this message translates to:
  /// **'读取文件失败，请检查文件是否完整'**
  String get chatErrReadFile;

  /// No description provided for @chatSafetyTitle.
  ///
  /// In zh, this message translates to:
  /// **'安全码已变更'**
  String get chatSafetyTitle;

  /// No description provided for @chatSafetyBody.
  ///
  /// In zh, this message translates to:
  /// **'用户 \"{peer}\" 的安全码发生了变更。这可能是对方更换了设备，也可能是有人试图冒充（中间人攻击）。'**
  String chatSafetyBody(String peer);

  /// No description provided for @chatSafetyVerifyHint.
  ///
  /// In zh, this message translates to:
  /// **'请通过当面、电话等可信渠道，与对方核对下面的 60 位安全码：'**
  String get chatSafetyVerifyHint;

  /// No description provided for @chatSafetyTrustButton.
  ///
  /// In zh, this message translates to:
  /// **'已核对，信任新钥'**
  String get chatSafetyTrustButton;

  /// No description provided for @chatSafetyTrustedSnack.
  ///
  /// In zh, this message translates to:
  /// **'已信任新安全码'**
  String get chatSafetyTrustedSnack;

  /// No description provided for @chatSafetyChangedAgainSnack.
  ///
  /// In zh, this message translates to:
  /// **'对方安全码再次发生变更，请重新核对'**
  String get chatSafetyChangedAgainSnack;

  /// No description provided for @chatSafetyAcceptFailed.
  ///
  /// In zh, this message translates to:
  /// **'确认新安全码失败，请稍后重试'**
  String get chatSafetyAcceptFailed;

  /// No description provided for @chatSafetyCancelledSnack.
  ///
  /// In zh, this message translates to:
  /// **'已取消，未发送消息'**
  String get chatSafetyCancelledSnack;

  /// No description provided for @chatSafetyDialogTitle.
  ///
  /// In zh, this message translates to:
  /// **'与 {peer} 的安全码'**
  String chatSafetyDialogTitle(String peer);

  /// No description provided for @chatSafetyViewFailed.
  ///
  /// In zh, this message translates to:
  /// **'暂时无法查看安全码，请先发送一条消息建立连接'**
  String get chatSafetyViewFailed;

  /// No description provided for @chatSafetyViewTooltip.
  ///
  /// In zh, this message translates to:
  /// **'查看安全码'**
  String get chatSafetyViewTooltip;

  /// No description provided for @chatSafetyToolbarTooltip.
  ///
  /// In zh, this message translates to:
  /// **'安全码'**
  String get chatSafetyToolbarTooltip;

  /// No description provided for @chatCloseTooltip.
  ///
  /// In zh, this message translates to:
  /// **'关闭会话'**
  String get chatCloseTooltip;

  /// No description provided for @chatDangerTitle.
  ///
  /// In zh, this message translates to:
  /// **'安全提示'**
  String get chatDangerTitle;

  /// No description provided for @chatDangerBody.
  ///
  /// In zh, this message translates to:
  /// **'文件「{fileName}」属于可执行程序、脚本或高危类型，可能包含恶意代码。\n请确认来源可信后再下载到本地。确认要继续下载吗？'**
  String chatDangerBody(String fileName);

  /// No description provided for @chatDangerContinue.
  ///
  /// In zh, this message translates to:
  /// **'仍然下载'**
  String get chatDangerContinue;

  /// No description provided for @chatAttachmentDownloadFailed.
  ///
  /// In zh, this message translates to:
  /// **'文件下载或解密失败，请稍后重试'**
  String get chatAttachmentDownloadFailed;

  /// No description provided for @chatEncryptedVideo.
  ///
  /// In zh, this message translates to:
  /// **'加密视频'**
  String get chatEncryptedVideo;

  /// No description provided for @chatEncryptedFile.
  ///
  /// In zh, this message translates to:
  /// **'加密文件'**
  String get chatEncryptedFile;

  /// No description provided for @chatPlay.
  ///
  /// In zh, this message translates to:
  /// **'播放'**
  String get chatPlay;

  /// No description provided for @chatDownload.
  ///
  /// In zh, this message translates to:
  /// **'下载'**
  String get chatDownload;

  /// No description provided for @chatDecryptSaveAs.
  ///
  /// In zh, this message translates to:
  /// **'解密另存为'**
  String get chatDecryptSaveAs;

  /// No description provided for @chatPeerStatusE2ee.
  ///
  /// In zh, this message translates to:
  /// **'{status} · 端到端加密'**
  String chatPeerStatusE2ee(String status);

  /// No description provided for @chatBannerDisconnected.
  ///
  /// In zh, this message translates to:
  /// **'当前已断线，重连后才能发送消息（点此重试）'**
  String get chatBannerDisconnected;

  /// No description provided for @chatBannerGroupKeyChanged.
  ///
  /// In zh, this message translates to:
  /// **'群成员 {peer} 安全码已变更，需核对后信任'**
  String chatBannerGroupKeyChanged(String peer);

  /// No description provided for @chatBannerPeerKeyChanged.
  ///
  /// In zh, this message translates to:
  /// **'对方安全码已变更，需核对后信任'**
  String get chatBannerPeerKeyChanged;

  /// No description provided for @chatBannerVerifyButton.
  ///
  /// In zh, this message translates to:
  /// **'核对'**
  String get chatBannerVerifyButton;

  /// No description provided for @chatLoadEarlier.
  ///
  /// In zh, this message translates to:
  /// **'加载更早消息'**
  String get chatLoadEarlier;

  /// No description provided for @chatPendingImageSub.
  ///
  /// In zh, this message translates to:
  /// **'{size} · 点击发送按钮发送'**
  String chatPendingImageSub(String size);

  /// No description provided for @chatPendingImageCancelTooltip.
  ///
  /// In zh, this message translates to:
  /// **'取消图片'**
  String get chatPendingImageCancelTooltip;

  /// No description provided for @chatPendingAttachmentSub.
  ///
  /// In zh, this message translates to:
  /// **'{kind} · {size} · 点击发送按钮加密发送'**
  String chatPendingAttachmentSub(String kind, String size);

  /// No description provided for @chatPendingAttachmentCancelTooltip.
  ///
  /// In zh, this message translates to:
  /// **'取消附件'**
  String get chatPendingAttachmentCancelTooltip;

  /// No description provided for @chatKindVideo.
  ///
  /// In zh, this message translates to:
  /// **'视频'**
  String get chatKindVideo;

  /// No description provided for @chatKindFile.
  ///
  /// In zh, this message translates to:
  /// **'文件'**
  String get chatKindFile;

  /// No description provided for @chatSaveImageTooltip.
  ///
  /// In zh, this message translates to:
  /// **'保存图片'**
  String get chatSaveImageTooltip;

  /// No description provided for @chatNoticeGroupIdentityChanged.
  ///
  /// In zh, this message translates to:
  /// **'群成员 {peer} 的安全码已变更，请先核对安全码确认后再继续聊天。'**
  String chatNoticeGroupIdentityChanged(String peer);

  /// No description provided for @chatNoticePeerIdentityChanged.
  ///
  /// In zh, this message translates to:
  /// **'对方安全码已变更，请先核对安全码确认后再继续聊天。'**
  String get chatNoticePeerIdentityChanged;

  /// No description provided for @chatNoticeGroupKeyNotSynced.
  ///
  /// In zh, this message translates to:
  /// **'群成员 {peer} 的设备密钥尚未同步，请让对方重新登录后再试。'**
  String chatNoticeGroupKeyNotSynced(String peer);

  /// No description provided for @chatNoticePeerKeyNotSynced.
  ///
  /// In zh, this message translates to:
  /// **'对方设备密钥尚未同步，请让对方重新登录后再试。'**
  String get chatNoticePeerKeyNotSynced;

  /// No description provided for @chatNoticeDecryptResync.
  ///
  /// In zh, this message translates to:
  /// **'收到一条暂时无法解密的消息，正在重新同步加密会话。'**
  String get chatNoticeDecryptResync;

  /// No description provided for @chatNoticeDecryptRetry.
  ///
  /// In zh, this message translates to:
  /// **'收到一条暂时无法解密的消息，稍后可重试。'**
  String get chatNoticeDecryptRetry;

  /// No description provided for @chatNoticeDecryptTempError.
  ///
  /// In zh, this message translates to:
  /// **'消息解密遇到临时异常，稍后可重试。'**
  String get chatNoticeDecryptTempError;

  /// No description provided for @chatVideoPlayError.
  ///
  /// In zh, this message translates to:
  /// **'无法播放该视频，可能是格式暂不支持或文件已损坏'**
  String get chatVideoPlayError;

  /// No description provided for @chatVideoDownloadTooltip.
  ///
  /// In zh, this message translates to:
  /// **'下载视频'**
  String get chatVideoDownloadTooltip;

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

  /// No description provided for @mediaCorruptOrOversizeImage.
  ///
  /// In zh, this message translates to:
  /// **'[图片消息损坏或过大]'**
  String get mediaCorruptOrOversizeImage;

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

  /// No description provided for @mediaErrImageTooLarge.
  ///
  /// In zh, this message translates to:
  /// **'图片超过 50 MB 限制'**
  String get mediaErrImageTooLarge;

  /// No description provided for @mediaErrVideoEmpty.
  ///
  /// In zh, this message translates to:
  /// **'视频文件为空'**
  String get mediaErrVideoEmpty;

  /// No description provided for @mediaErrVideoTooLarge.
  ///
  /// In zh, this message translates to:
  /// **'视频超过 50 MB 上限，请选择更小的视频'**
  String get mediaErrVideoTooLarge;

  /// No description provided for @mediaErrFileEmpty.
  ///
  /// In zh, this message translates to:
  /// **'文件为空'**
  String get mediaErrFileEmpty;

  /// No description provided for @mediaErrFileEmptySend.
  ///
  /// In zh, this message translates to:
  /// **'文件为空，无法发送'**
  String get mediaErrFileEmptySend;

  /// No description provided for @mediaErrFileTooLarge.
  ///
  /// In zh, this message translates to:
  /// **'文件超过 50 MB 上限'**
  String get mediaErrFileTooLarge;

  /// No description provided for @mediaErrAttachmentTooLarge.
  ///
  /// In zh, this message translates to:
  /// **'附件超过 50 MB 限制'**
  String get mediaErrAttachmentTooLarge;

  /// No description provided for @mediaErrUnsupportedImage.
  ///
  /// In zh, this message translates to:
  /// **'不支持的图片格式或文件已损坏'**
  String get mediaErrUnsupportedImage;

  /// No description provided for @mediaErrImageResCorrupt.
  ///
  /// In zh, this message translates to:
  /// **'图片分辨率过高（超过 4000 万像素安全上限）或格式已损坏'**
  String get mediaErrImageResCorrupt;

  /// No description provided for @mediaErrImageResTooHigh.
  ///
  /// In zh, this message translates to:
  /// **'图片分辨率过高（超过 4000 万像素安全上限），请先压缩后再发送'**
  String get mediaErrImageResTooHigh;

  /// No description provided for @mediaErrImageEmpty.
  ///
  /// In zh, this message translates to:
  /// **'图片文件为空'**
  String get mediaErrImageEmpty;

  /// No description provided for @mediaErrImageStillTooLarge.
  ///
  /// In zh, this message translates to:
  /// **'图片压缩后仍超过限制，请选择更小的图片'**
  String get mediaErrImageStillTooLarge;

  /// No description provided for @settingsTitle.
  ///
  /// In zh, this message translates to:
  /// **'设置'**
  String get settingsTitle;

  /// No description provided for @settingsSectionAccount.
  ///
  /// In zh, this message translates to:
  /// **'用户名与服务器'**
  String get settingsSectionAccount;

  /// No description provided for @settingsSectionSecurity.
  ///
  /// In zh, this message translates to:
  /// **'安全'**
  String get settingsSectionSecurity;

  /// No description provided for @settingsSectionNotifications.
  ///
  /// In zh, this message translates to:
  /// **'通知'**
  String get settingsSectionNotifications;

  /// No description provided for @settingsSectionAbout.
  ///
  /// In zh, this message translates to:
  /// **'关于'**
  String get settingsSectionAbout;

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

  /// No description provided for @settingsSecuritySummary.
  ///
  /// In zh, this message translates to:
  /// **'解锁方式：{method} · 应用锁 · 本地数据'**
  String settingsSecuritySummary(String method);

  /// No description provided for @settingsMethodPassword.
  ///
  /// In zh, this message translates to:
  /// **'本地主密码'**
  String get settingsMethodPassword;

  /// No description provided for @settingsMethodPin.
  ///
  /// In zh, this message translates to:
  /// **'PIN 码'**
  String get settingsMethodPin;

  /// No description provided for @settingsMethodBiometric.
  ///
  /// In zh, this message translates to:
  /// **'生物验证'**
  String get settingsMethodBiometric;

  /// No description provided for @settingsNotifEnabledSummary.
  ///
  /// In zh, this message translates to:
  /// **'新消息通知已开启'**
  String get settingsNotifEnabledSummary;

  /// No description provided for @settingsNotifDisabledSummary.
  ///
  /// In zh, this message translates to:
  /// **'新消息通知已关闭'**
  String get settingsNotifDisabledSummary;

  /// No description provided for @settingsPromptMasterTitle.
  ///
  /// In zh, this message translates to:
  /// **'验证本地主密码'**
  String get settingsPromptMasterTitle;

  /// No description provided for @settingsMasterPasswordLabel.
  ///
  /// In zh, this message translates to:
  /// **'本地主密码'**
  String get settingsMasterPasswordLabel;

  /// No description provided for @settingsSwitchedPassword.
  ///
  /// In zh, this message translates to:
  /// **'已切换为本地主密码解锁'**
  String get settingsSwitchedPassword;

  /// No description provided for @settingsSwitchedPin.
  ///
  /// In zh, this message translates to:
  /// **'已切换为 PIN 码解锁（连续输错 5 次自动回退主密码）'**
  String get settingsSwitchedPin;

  /// No description provided for @settingsSwitchedBio.
  ///
  /// In zh, this message translates to:
  /// **'已切换为硬件绑定生物验证解锁'**
  String get settingsSwitchedBio;

  /// No description provided for @settingsBioUnsupportedSnack.
  ///
  /// In zh, this message translates to:
  /// **'当前设备不支持硬件绑定生物密钥，请使用本地主密码或 PIN 码'**
  String get settingsBioUnsupportedSnack;

  /// No description provided for @settingsErrEnterCurrentMaster.
  ///
  /// In zh, this message translates to:
  /// **'请输入当前本地主密码'**
  String get settingsErrEnterCurrentMaster;

  /// No description provided for @settingsErrSetPinFailed.
  ///
  /// In zh, this message translates to:
  /// **'设置 PIN 码失败，请重试'**
  String get settingsErrSetPinFailed;

  /// No description provided for @settingsPinDialogTitleEdit.
  ///
  /// In zh, this message translates to:
  /// **'修改 PIN 码'**
  String get settingsPinDialogTitleEdit;

  /// No description provided for @settingsPinDialogTitleEnable.
  ///
  /// In zh, this message translates to:
  /// **'启用 PIN 码快捷解锁'**
  String get settingsPinDialogTitleEnable;

  /// No description provided for @settingsPinDialogHint.
  ///
  /// In zh, this message translates to:
  /// **'需先验证本地主密码。PIN 码要求 6~8 位数字，连续输错 5 次将自动失效并回退主密码。'**
  String get settingsPinDialogHint;

  /// No description provided for @settingsNewPinLabel.
  ///
  /// In zh, this message translates to:
  /// **'新 PIN 码（6~8 位数字）'**
  String get settingsNewPinLabel;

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

  /// No description provided for @settingsConfirmDelete.
  ///
  /// In zh, this message translates to:
  /// **'确认删除'**
  String get settingsConfirmDelete;

  /// No description provided for @settingsPinDisabledSnack.
  ///
  /// In zh, this message translates to:
  /// **'已停用并删除 PIN 码解锁'**
  String get settingsPinDisabledSnack;

  /// No description provided for @settingsPinDisableFailed.
  ///
  /// In zh, this message translates to:
  /// **'删除 PIN 码失败，请重试'**
  String get settingsPinDisableFailed;

  /// No description provided for @settingsEnableBioPrompt.
  ///
  /// In zh, this message translates to:
  /// **'验证主密码以启用生物验证'**
  String get settingsEnableBioPrompt;

  /// No description provided for @settingsEnableBioFailed.
  ///
  /// In zh, this message translates to:
  /// **'启用生物验证失败，请重试'**
  String get settingsEnableBioFailed;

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

  /// No description provided for @settingsBioDisableFailed.
  ///
  /// In zh, this message translates to:
  /// **'停用生物验证失败，请重试'**
  String get settingsBioDisableFailed;

  /// No description provided for @settingsErrNewMasterMinLen.
  ///
  /// In zh, this message translates to:
  /// **'新密码长度至少 {min} 位'**
  String settingsErrNewMasterMinLen(int min);

  /// No description provided for @settingsErrNewMasterMismatch.
  ///
  /// In zh, this message translates to:
  /// **'两次输入的新密码不一致'**
  String get settingsErrNewMasterMismatch;

  /// No description provided for @settingsErrChangeMasterFailed.
  ///
  /// In zh, this message translates to:
  /// **'修改主密码失败，请检查当前密码'**
  String get settingsErrChangeMasterFailed;

  /// No description provided for @settingsChangeMasterTitle.
  ///
  /// In zh, this message translates to:
  /// **'修改本地主密码'**
  String get settingsChangeMasterTitle;

  /// No description provided for @settingsChangeMasterHint.
  ///
  /// In zh, this message translates to:
  /// **'修改主密码仅重新加密本地主密钥信封，无需重写聊天记录与 Signal 会话。'**
  String get settingsChangeMasterHint;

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

  /// No description provided for @settingsAutoLockTitle.
  ///
  /// In zh, this message translates to:
  /// **'自动锁定超时时间'**
  String get settingsAutoLockTitle;

  /// No description provided for @settingsAutoLockImmediate.
  ///
  /// In zh, this message translates to:
  /// **'立即锁定'**
  String get settingsAutoLockImmediate;

  /// No description provided for @settingsAutoLockBgImmediate.
  ///
  /// In zh, this message translates to:
  /// **'切后台立即锁定'**
  String get settingsAutoLockBgImmediate;

  /// No description provided for @settingsAutoLock1m.
  ///
  /// In zh, this message translates to:
  /// **'1 分钟'**
  String get settingsAutoLock1m;

  /// No description provided for @settingsAutoLock5m.
  ///
  /// In zh, this message translates to:
  /// **'5 分钟'**
  String get settingsAutoLock5m;

  /// No description provided for @settingsAutoLock5mDefault.
  ///
  /// In zh, this message translates to:
  /// **'5 分钟（默认）'**
  String get settingsAutoLock5mDefault;

  /// No description provided for @settingsAutoLock15m.
  ///
  /// In zh, this message translates to:
  /// **'15 分钟'**
  String get settingsAutoLock15m;

  /// No description provided for @settingsAutoLockNever.
  ///
  /// In zh, this message translates to:
  /// **'从不自动锁定'**
  String get settingsAutoLockNever;

  /// No description provided for @settingsAutoLockNeverWarm.
  ///
  /// In zh, this message translates to:
  /// **'从不自动锁定（纯热启动免验）'**
  String get settingsAutoLockNeverWarm;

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

  /// No description provided for @settingsWipePromptMaster.
  ///
  /// In zh, this message translates to:
  /// **'请输入本地主密码以确认清除'**
  String get settingsWipePromptMaster;

  /// No description provided for @settingsWipeMasterFailed.
  ///
  /// In zh, this message translates to:
  /// **'主密码验证失败，已取消清除'**
  String get settingsWipeMasterFailed;

  /// No description provided for @settingsAccountInfoHeader.
  ///
  /// In zh, this message translates to:
  /// **'账号信息'**
  String get settingsAccountInfoHeader;

  /// No description provided for @settingsUsername.
  ///
  /// In zh, this message translates to:
  /// **'用户名'**
  String get settingsUsername;

  /// No description provided for @settingsCurrentServer.
  ///
  /// In zh, this message translates to:
  /// **'当前服务器'**
  String get settingsCurrentServer;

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

  /// No description provided for @settingsConnectionStatus.
  ///
  /// In zh, this message translates to:
  /// **'连接状态'**
  String get settingsConnectionStatus;

  /// No description provided for @settingsServerPolicy.
  ///
  /// In zh, this message translates to:
  /// **'服务器功能策略'**
  String get settingsServerPolicy;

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

  /// No description provided for @settingsServerPolicyDetail.
  ///
  /// In zh, this message translates to:
  /// **'成员列表：{users} · 在线状态：{online} · 强制防截屏：{ss} · 强制防录屏：{sr}（由服务器管理员设置）'**
  String settingsServerPolicyDetail(
    String users,
    String online,
    String ss,
    String sr,
  );

  /// No description provided for @settingsKeyIsolationTitle.
  ///
  /// In zh, this message translates to:
  /// **'本地密钥隔离'**
  String get settingsKeyIsolationTitle;

  /// No description provided for @settingsKeyIsolationSub.
  ///
  /// In zh, this message translates to:
  /// **'本机保险库、Signal 身份钥与聊天记录按「服务器 + 用户名」独立存储，不同服务器的同名账号使用不同密钥'**
  String get settingsKeyIsolationSub;

  /// No description provided for @settingsLogout.
  ///
  /// In zh, this message translates to:
  /// **'登出'**
  String get settingsLogout;

  /// No description provided for @settingsLogoutSub.
  ///
  /// In zh, this message translates to:
  /// **'仅退出登录并锁定内存密钥，保留本地加密记录'**
  String get settingsLogoutSub;

  /// No description provided for @settingsAppLockHeader.
  ///
  /// In zh, this message translates to:
  /// **'应用锁'**
  String get settingsAppLockHeader;

  /// No description provided for @settingsWarmStartSubOn.
  ///
  /// In zh, this message translates to:
  /// **'从后台切回前台无需重新验证（冷启动仍需验证，因密钥绝不明文落盘）'**
  String get settingsWarmStartSubOn;

  /// No description provided for @settingsWarmStartSubOff.
  ///
  /// In zh, this message translates to:
  /// **'从后台切回前台与冷启动均需重新验证'**
  String get settingsWarmStartSubOff;

  /// No description provided for @settingsAutoLockSubOn.
  ///
  /// In zh, this message translates to:
  /// **'长时间停留在后台时的兜底自动锁定时间'**
  String get settingsAutoLockSubOn;

  /// No description provided for @settingsAutoLockSubOff.
  ///
  /// In zh, this message translates to:
  /// **'热启动已强制锁定，无需超时设置'**
  String get settingsAutoLockSubOff;

  /// No description provided for @settingsLockNowTitle.
  ///
  /// In zh, this message translates to:
  /// **'立即锁定'**
  String get settingsLockNowTitle;

  /// No description provided for @settingsLockNowSub.
  ///
  /// In zh, this message translates to:
  /// **'立刻清除内存密钥与敏感缓存并关闭本地数据库'**
  String get settingsLockNowSub;

  /// No description provided for @settingsBrowserPrivacyTitle.
  ///
  /// In zh, this message translates to:
  /// **'浏览器隐私保护'**
  String get settingsBrowserPrivacyTitle;

  /// No description provided for @settingsBrowserPrivacySub.
  ///
  /// In zh, this message translates to:
  /// **'切换标签时隐藏聊天内容。浏览器无法阻止系统截屏或录屏。'**
  String get settingsBrowserPrivacySub;

  /// No description provided for @settingsUnlockMethodHeader.
  ///
  /// In zh, this message translates to:
  /// **'解锁方式'**
  String get settingsUnlockMethodHeader;

  /// No description provided for @settingsPasswordDefaultTitle.
  ///
  /// In zh, this message translates to:
  /// **'本地主密码（默认，最高安全）'**
  String get settingsPasswordDefaultTitle;

  /// No description provided for @settingsPinEnabledSub.
  ///
  /// In zh, this message translates to:
  /// **'已启用（6~8 位数字，连错 5 次自动回退主密码）'**
  String get settingsPinEnabledSub;

  /// No description provided for @settingsPinNotSetSub.
  ///
  /// In zh, this message translates to:
  /// **'未设置，点击启用'**
  String get settingsPinNotSetSub;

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

  /// No description provided for @settingsBioWebSub.
  ///
  /// In zh, this message translates to:
  /// **'网页版支持主密码和 PIN 码解锁'**
  String get settingsBioWebSub;

  /// No description provided for @settingsBioEnabledSub.
  ///
  /// In zh, this message translates to:
  /// **'已启用（新增或删除指纹/面容时由系统自动失效）'**
  String get settingsBioEnabledSub;

  /// No description provided for @settingsBioAvailableSub.
  ///
  /// In zh, this message translates to:
  /// **'可用，点击验证主密码后绑定系统硬件密钥'**
  String get settingsBioAvailableSub;

  /// No description provided for @settingsChangeMasterSub.
  ///
  /// In zh, this message translates to:
  /// **'仅重包主密钥信封，无需重写聊天记录'**
  String get settingsChangeMasterSub;

  /// No description provided for @settingsLocalDataHeader.
  ///
  /// In zh, this message translates to:
  /// **'本地数据'**
  String get settingsLocalDataHeader;

  /// No description provided for @settingsWipeSub.
  ///
  /// In zh, this message translates to:
  /// **'危险操作：删除本地数据库与密钥、退出所有群聊且不保留会话列表'**
  String get settingsWipeSub;

  /// No description provided for @settingsNotifWebSub.
  ///
  /// In zh, this message translates to:
  /// **'需允许浏览器通知并保持页面打开。通知隐藏发送者和内容。'**
  String get settingsNotifWebSub;

  /// No description provided for @settingsAppInfoHeader.
  ///
  /// In zh, this message translates to:
  /// **'应用信息'**
  String get settingsAppInfoHeader;

  /// No description provided for @settingsAppName.
  ///
  /// In zh, this message translates to:
  /// **'应用名称'**
  String get settingsAppName;

  /// No description provided for @settingsAppVersion.
  ///
  /// In zh, this message translates to:
  /// **'版本号'**
  String get settingsAppVersion;

  /// No description provided for @settingsCopyright.
  ///
  /// In zh, this message translates to:
  /// **'版权所有'**
  String get settingsCopyright;

  /// No description provided for @settingsAutoUpdateSub.
  ///
  /// In zh, this message translates to:
  /// **'每次打开应用时自动检查 GitHub 最新正式版，有新版本时弹窗提醒'**
  String get settingsAutoUpdateSub;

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

  /// No description provided for @settingsCheckUpdateTitle.
  ///
  /// In zh, this message translates to:
  /// **'检查更新'**
  String get settingsCheckUpdateTitle;

  /// No description provided for @settingsCheckUpdateDefaultSub.
  ///
  /// In zh, this message translates to:
  /// **'仅检查 GitHub 最新正式版（Latest），排除草稿版本'**
  String get settingsCheckUpdateDefaultSub;

  /// No description provided for @settingsCheckUpdateCheckingSub.
  ///
  /// In zh, this message translates to:
  /// **'正在连接 GitHub 检查最新正式版…'**
  String get settingsCheckUpdateCheckingSub;

  /// No description provided for @settingsCheckUpdateFoundSub.
  ///
  /// In zh, this message translates to:
  /// **'发现新版本 v{version}，点击查看详情'**
  String settingsCheckUpdateFoundSub(String version);

  /// No description provided for @settingsCheckUpdateUpToDate.
  ///
  /// In zh, this message translates to:
  /// **'当前已是最新版本（v{version}）'**
  String settingsCheckUpdateUpToDate(String version);

  /// No description provided for @updateErrRateLimit.
  ///
  /// In zh, this message translates to:
  /// **'GitHub 接口当前触发访问限流，请稍后再试或直接前往 Releases 页面查看'**
  String get updateErrRateLimit;

  /// No description provided for @updateErrServerUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'GitHub 服务暂时不可用，请稍后再试'**
  String get updateErrServerUnavailable;

  /// No description provided for @updateErrFetchFailed.
  ///
  /// In zh, this message translates to:
  /// **'获取版本更新信息失败，请稍后重试'**
  String get updateErrFetchFailed;

  /// No description provided for @updateErrBadFormat.
  ///
  /// In zh, this message translates to:
  /// **'版本信息格式异常，请稍后重试'**
  String get updateErrBadFormat;

  /// No description provided for @updateErrTimeout.
  ///
  /// In zh, this message translates to:
  /// **'连接 GitHub 检查更新超时，请稍后重试'**
  String get updateErrTimeout;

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

  /// No description provided for @updateErrTooFrequent.
  ///
  /// In zh, this message translates to:
  /// **'检查更新过于频繁，请稍后再试'**
  String get updateErrTooFrequent;

  /// No description provided for @updateDialogTitle.
  ///
  /// In zh, this message translates to:
  /// **'发现新版本 v{version}'**
  String updateDialogTitle(String version);

  /// No description provided for @updateDialogVersionCompare.
  ///
  /// In zh, this message translates to:
  /// **'当前版本：v{current}  ->  最新正式版：v{latest}{date}'**
  String updateDialogVersionCompare(String current, String latest, String date);

  /// No description provided for @updateDialogDateSuffix.
  ///
  /// In zh, this message translates to:
  /// **'（{date}）'**
  String updateDialogDateSuffix(String date);

  /// No description provided for @updateDialogEmptyNotes.
  ///
  /// In zh, this message translates to:
  /// **'请前往 GitHub Release 页面查看详情并下载安装包。'**
  String get updateDialogEmptyNotes;

  /// No description provided for @updateCopyLink.
  ///
  /// In zh, this message translates to:
  /// **'复制链接'**
  String get updateCopyLink;

  /// No description provided for @updateLinkCopied.
  ///
  /// In zh, this message translates to:
  /// **'已复制下载页面链接到剪贴板'**
  String get updateLinkCopied;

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

  /// No description provided for @updateCheckingSnack.
  ///
  /// In zh, this message translates to:
  /// **'正在检查最新版本...'**
  String get updateCheckingSnack;

  /// No description provided for @updateNotFoundSnack.
  ///
  /// In zh, this message translates to:
  /// **'暂未检测到更新的正式版，请前往发布页获取最新版'**
  String get updateNotFoundSnack;

  /// No description provided for @updateFailedVisitReleases.
  ///
  /// In zh, this message translates to:
  /// **'检查更新失败，请前往 GitHub 发布页手动下载最新版'**
  String get updateFailedVisitReleases;

  /// No description provided for @updateOpenReleases.
  ///
  /// In zh, this message translates to:
  /// **'打开发布页'**
  String get updateOpenReleases;

  /// No description provided for @notifNewEncryptedMessage.
  ///
  /// In zh, this message translates to:
  /// **'收到新的加密消息'**
  String get notifNewEncryptedMessage;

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

  /// No description provided for @vaultBiometricFailed.
  ///
  /// In zh, this message translates to:
  /// **'生物验证未通过，请重试或改用主密码解锁'**
  String get vaultBiometricFailed;

  /// No description provided for @vaultBiometricInvalidated.
  ///
  /// In zh, this message translates to:
  /// **'检测到设备生物特征变更，生物解锁密钥已自动失效，请使用本地主密码解锁'**
  String get vaultBiometricInvalidated;

  /// No description provided for @vaultLocked.
  ///
  /// In zh, this message translates to:
  /// **'本地保险库已锁定'**
  String get vaultLocked;

  /// No description provided for @vaultBrowserUsePasswordOrPin.
  ///
  /// In zh, this message translates to:
  /// **'请使用主密码或 PIN 码'**
  String get vaultBrowserUsePasswordOrPin;

  /// No description provided for @vaultAlreadyExists.
  ///
  /// In zh, this message translates to:
  /// **'该账号已存在本地保险库，请直接解锁或重置本地数据'**
  String get vaultAlreadyExists;

  /// No description provided for @vaultPinNotEnabled.
  ///
  /// In zh, this message translates to:
  /// **'尚未启用 PIN 码解锁，请使用本地主密码'**
  String get vaultPinNotEnabled;

  /// No description provided for @vaultPinMetaCorrupted.
  ///
  /// In zh, this message translates to:
  /// **'PIN 元数据格式损坏'**
  String get vaultPinMetaCorrupted;

  /// No description provided for @vaultPinDataError.
  ///
  /// In zh, this message translates to:
  /// **'PIN 快捷解锁数据异常（未扣减尝试次数），请改用主密码或重新设置 PIN'**
  String get vaultPinDataError;

  /// No description provided for @vaultBioWrapReason.
  ///
  /// In zh, this message translates to:
  /// **'验证生物特征以启用硬件级快捷解锁'**
  String get vaultBioWrapReason;

  /// No description provided for @vaultBioUnwrapReason.
  ///
  /// In zh, this message translates to:
  /// **'验证身份以解锁 Qivern'**
  String get vaultBioUnwrapReason;

  /// No description provided for @vaultBioNotEnabled.
  ///
  /// In zh, this message translates to:
  /// **'尚未启用生物验证解锁'**
  String get vaultBioNotEnabled;

  /// No description provided for @vaultBioUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'当前设备硬件生物验证不可用，请使用本地主密码解锁'**
  String get vaultBioUnavailable;

  /// No description provided for @vaultBioLegacyCleared.
  ///
  /// In zh, this message translates to:
  /// **'检测到旧版非硬件绑定生物解锁数据，已自动清理，请使用主密码重新启用'**
  String get vaultBioLegacyCleared;

  /// No description provided for @vaultBioMetaCorrupted.
  ///
  /// In zh, this message translates to:
  /// **'生物解锁元数据损坏，已清除，请使用本地主密码解锁'**
  String get vaultBioMetaCorrupted;

  /// No description provided for @vaultNotInitialized.
  ///
  /// In zh, this message translates to:
  /// **'尚未初始化本地保险库'**
  String get vaultNotInitialized;

  /// No description provided for @vaultMetaFormatCorrupted.
  ///
  /// In zh, this message translates to:
  /// **'本地保险库元数据格式损坏'**
  String get vaultMetaFormatCorrupted;

  /// No description provided for @vaultDataCorruptedReset.
  ///
  /// In zh, this message translates to:
  /// **'本地保险库数据损坏，无法解析，请重置本地数据'**
  String get vaultDataCorruptedReset;

  /// No description provided for @errWasmInitFailed.
  ///
  /// In zh, this message translates to:
  /// **'加密模块加载失败，请检查浏览器是否支持 WebAssembly，并重新加载页面。'**
  String get errWasmInitFailed;

  /// No description provided for @errGenericFallback.
  ///
  /// In zh, this message translates to:
  /// **'操作失败，请稍后重试'**
  String get errGenericFallback;

  /// No description provided for @errScreenPolicyWebUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'该账号要求系统级屏幕保护，请使用原生客户端登录'**
  String get errScreenPolicyWebUnsupported;

  /// No description provided for @errServerForceScreenUpgrade.
  ///
  /// In zh, this message translates to:
  /// **'当前服务器已开启强制屏幕保护，请将 Qivern 升级至最新版本后再使用'**
  String get errServerForceScreenUpgrade;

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

  /// No description provided for @errHttpClientWeb.
  ///
  /// In zh, this message translates to:
  /// **'无法连接，请检查地址、网络和证书，并确认服务器允许此网页跨域访问'**
  String get errHttpClientWeb;

  /// No description provided for @errWebSocketDisconnected.
  ///
  /// In zh, this message translates to:
  /// **'与服务器的实时连接已断开，请检查网络后重试'**
  String get errWebSocketDisconnected;

  /// No description provided for @errInvalidFormat.
  ///
  /// In zh, this message translates to:
  /// **'数据格式异常，无法处理'**
  String get errInvalidFormat;

  /// No description provided for @errInvalidArgument.
  ///
  /// In zh, this message translates to:
  /// **'输入内容不符合要求，请检查后重试'**
  String get errInvalidArgument;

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

  /// No description provided for @errSignalInvalidSession.
  ///
  /// In zh, this message translates to:
  /// **'加密会话已失效，请稍后重试或重新建立连接'**
  String get errSignalInvalidSession;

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

  /// No description provided for @errBioCanceled.
  ///
  /// In zh, this message translates to:
  /// **'已取消生物识别验证'**
  String get errBioCanceled;

  /// No description provided for @errBioLockout.
  ///
  /// In zh, this message translates to:
  /// **'生物识别失败次数过多已暂时锁定，请稍后再试或使用本地主密码'**
  String get errBioLockout;

  /// No description provided for @errBioAuthFailed.
  ///
  /// In zh, this message translates to:
  /// **'生物验证未通过或已取消'**
  String get errBioAuthFailed;

  /// No description provided for @errBioKeyInvalidated.
  ///
  /// In zh, this message translates to:
  /// **'检测到设备生物特征已变更，请使用本地主密码解锁'**
  String get errBioKeyInvalidated;

  /// No description provided for @errBioUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'当前设备不支持硬件生物验证，请使用主密码或 PIN 码'**
  String get errBioUnsupported;

  /// No description provided for @errInvalidAttachmentId.
  ///
  /// In zh, this message translates to:
  /// **'无效的附件标识'**
  String get errInvalidAttachmentId;

  /// No description provided for @errInvalidServerUrl.
  ///
  /// In zh, this message translates to:
  /// **'请填写有效的服务器域名或 HTTPS 地址，不含账号、查询参数或片段'**
  String get errInvalidServerUrl;

  /// No description provided for @errApiLoginFailed.
  ///
  /// In zh, this message translates to:
  /// **'登录失败'**
  String get errApiLoginFailed;

  /// No description provided for @errApiUploadKeysFailed.
  ///
  /// In zh, this message translates to:
  /// **'上传公钥失败'**
  String get errApiUploadKeysFailed;

  /// No description provided for @errApiFetchKeysFailed.
  ///
  /// In zh, this message translates to:
  /// **'获取对方公钥失败'**
  String get errApiFetchKeysFailed;

  /// No description provided for @errApiCheckIdentityFailed.
  ///
  /// In zh, this message translates to:
  /// **'检查对方身份密钥失败'**
  String get errApiCheckIdentityFailed;

  /// No description provided for @errApiPreKeyCountFailed.
  ///
  /// In zh, this message translates to:
  /// **'查询预钥余量失败'**
  String get errApiPreKeyCountFailed;

  /// No description provided for @errApiUploadFileFailed.
  ///
  /// In zh, this message translates to:
  /// **'上传文件失败'**
  String get errApiUploadFileFailed;

  /// No description provided for @errApiDownloadFileFailed.
  ///
  /// In zh, this message translates to:
  /// **'下载文件失败'**
  String get errApiDownloadFileFailed;

  /// No description provided for @errApiCreateGroupFailed.
  ///
  /// In zh, this message translates to:
  /// **'创建群聊失败'**
  String get errApiCreateGroupFailed;

  /// No description provided for @errApiListGroupsFailed.
  ///
  /// In zh, this message translates to:
  /// **'获取群聊列表失败'**
  String get errApiListGroupsFailed;

  /// No description provided for @errApiGetGroupFailed.
  ///
  /// In zh, this message translates to:
  /// **'获取群聊信息失败'**
  String get errApiGetGroupFailed;

  /// No description provided for @errApiInviteMemberFailed.
  ///
  /// In zh, this message translates to:
  /// **'邀请成员失败'**
  String get errApiInviteMemberFailed;

  /// No description provided for @errApiLeaveGroupFailed.
  ///
  /// In zh, this message translates to:
  /// **'退出群聊失败'**
  String get errApiLeaveGroupFailed;

  /// No description provided for @errApiClearConversationsFailed.
  ///
  /// In zh, this message translates to:
  /// **'清理服务端会话失败'**
  String get errApiClearConversationsFailed;

  /// No description provided for @errApiServerConfigFailed.
  ///
  /// In zh, this message translates to:
  /// **'获取服务器配置失败'**
  String get errApiServerConfigFailed;

  /// No description provided for @errApiFetchUsersFailed.
  ///
  /// In zh, this message translates to:
  /// **'获取成员列表失败'**
  String get errApiFetchUsersFailed;

  /// No description provided for @errApiFetchPresenceFailed.
  ///
  /// In zh, this message translates to:
  /// **'查询在线状态失败'**
  String get errApiFetchPresenceFailed;

  /// No description provided for @errChunkHeaderInvalid.
  ///
  /// In zh, this message translates to:
  /// **'分块附件块大小头字段非法'**
  String get errChunkHeaderInvalid;

  /// No description provided for @errChunkLengthTruncated.
  ///
  /// In zh, this message translates to:
  /// **'分块附件长度字段截断'**
  String get errChunkLengthTruncated;

  /// No description provided for @errChunkCiphertextInvalid.
  ///
  /// In zh, this message translates to:
  /// **'分块附件密文长度非法或截断'**
  String get errChunkCiphertextInvalid;

  /// No description provided for @errChunkMissingFinal.
  ///
  /// In zh, this message translates to:
  /// **'分块附件缺少结束块'**
  String get errChunkMissingFinal;

  /// No description provided for @errCiphertextLengthInvalid.
  ///
  /// In zh, this message translates to:
  /// **'密文长度无效'**
  String get errCiphertextLengthInvalid;

  /// No description provided for @errDbLocked.
  ///
  /// In zh, this message translates to:
  /// **'数据库已锁定'**
  String get errDbLocked;

  /// No description provided for @errDbUnsupportedFormat.
  ///
  /// In zh, this message translates to:
  /// **'不支持的消息存储格式'**
  String get errDbUnsupportedFormat;

  /// No description provided for @errDbCorruptedCiphertext.
  ///
  /// In zh, this message translates to:
  /// **'数据库密文长度无效或已损坏'**
  String get errDbCorruptedCiphertext;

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

  /// No description provided for @errSignalUnknownFormat.
  ///
  /// In zh, this message translates to:
  /// **'未知的 Signal 存储格式'**
  String get errSignalUnknownFormat;

  /// No description provided for @errSignalIdentityNotInit.
  ///
  /// In zh, this message translates to:
  /// **'身份密钥未初始化'**
  String get errSignalIdentityNotInit;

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

  /// No description provided for @errUnlockUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'当前无法解锁'**
  String get errUnlockUnavailable;

  /// No description provided for @errAppLocked.
  ///
  /// In zh, this message translates to:
  /// **'应用已锁定，请先解锁'**
  String get errAppLocked;

  /// No description provided for @errSessionExpired.
  ///
  /// In zh, this message translates to:
  /// **'登录已过期，请重新登录'**
  String get errSessionExpired;

  /// No description provided for @errKickedBannerHint.
  ///
  /// In zh, this message translates to:
  /// **'该账号已在其他设备登录，请先点击顶部横幅重新接管'**
  String get errKickedBannerHint;

  /// No description provided for @errKickedOtherDevice.
  ///
  /// In zh, this message translates to:
  /// **'账号已在其他设备登录'**
  String get errKickedOtherDevice;

  /// No description provided for @errAutoReconnectFailed.
  ///
  /// In zh, this message translates to:
  /// **'当前未连接到服务器，自动重连未成功，请检查网络后重试'**
  String get errAutoReconnectFailed;

  /// No description provided for @errConnectionLostRetry.
  ///
  /// In zh, this message translates to:
  /// **'连接已断开，请重试'**
  String get errConnectionLostRetry;

  /// No description provided for @errConnectionLostOrLocked.
  ///
  /// In zh, this message translates to:
  /// **'连接已断开或应用已锁定，请重试'**
  String get errConnectionLostOrLocked;

  /// No description provided for @errServerError.
  ///
  /// In zh, this message translates to:
  /// **'服务端错误'**
  String get errServerError;

  /// No description provided for @errServerNoResponse.
  ///
  /// In zh, this message translates to:
  /// **'服务器未响应，请检查网络'**
  String get errServerNoResponse;

  /// No description provided for @errAttachmentIncomplete.
  ///
  /// In zh, this message translates to:
  /// **'文件信息不完整，无法下载'**
  String get errAttachmentIncomplete;

  /// No description provided for @errSafetyNumberNoSession.
  ///
  /// In zh, this message translates to:
  /// **'尚未与该联系人建立加密连接，请先互发一条消息后再查看安全码'**
  String get errSafetyNumberNoSession;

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

  /// No description provided for @errWipeSignalKeysFailed.
  ///
  /// In zh, this message translates to:
  /// **'删除 Signal 密钥失败'**
  String get errWipeSignalKeysFailed;

  /// No description provided for @errWipeSessionFailed.
  ///
  /// In zh, this message translates to:
  /// **'清理保存的登录状态失败'**
  String get errWipeSessionFailed;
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
