// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get commonCancel => '取消';

  @override
  String get commonConfirm => '确认';

  @override
  String get commonOk => '确定';

  @override
  String get commonClose => '关闭';

  @override
  String get commonSave => '保存';

  @override
  String get commonSend => '发送';

  @override
  String get commonEdit => '修改';

  @override
  String get commonLater => '稍后';

  @override
  String get commonCreate => '创建';

  @override
  String get commonInvite => '邀请';

  @override
  String get commonOnline => '在线';

  @override
  String get commonOffline => '离线';

  @override
  String get commonReconnecting => '重连中';

  @override
  String get commonShowPassword => '显示密码';

  @override
  String get commonHidePassword => '隐藏密码';

  @override
  String commonMeSuffix(String name) {
    return '$name（我）';
  }

  @override
  String get commonEnabled => '已开启';

  @override
  String get commonDisabled => '已关闭';

  @override
  String get commonEnforced => '已强制';

  @override
  String get commonNotEnforced => '未强制';

  @override
  String get commonBack => '上一步';

  @override
  String get commonNext => '下一步';

  @override
  String get commonRetry => '重试';

  @override
  String get langTitle => '选择语言';

  @override
  String get langSubtitle => '您可以随时在「设置」中更改语言';

  @override
  String get langContinue => '继续';

  @override
  String get langNameZh => '简体中文';

  @override
  String get langNameEn => 'English';

  @override
  String get langCardSubtitleZh => 'Simplified Chinese';

  @override
  String get langCardSubtitleEn => '英语';

  @override
  String get langShortZh => '中文';

  @override
  String get langShortEn => 'EN';

  @override
  String get langSwitchTooltip => '切换语言';

  @override
  String get loginHeading => '连接到你的聊天服务器';

  @override
  String get loginSubheading => '请使用管理员提供的服务器地址和账号。';

  @override
  String get loginServerLabel => '服务器地址';

  @override
  String get loginRecentServersTooltip => '最近登录的服务器';

  @override
  String get loginUsernameLabel => '用户名';

  @override
  String get loginPasswordLabel => '密码';

  @override
  String get loginAutoLoginLabel => '在此浏览器自动登录';

  @override
  String get loginButton => '登录';

  @override
  String get loginBrowserStorageNotice => '聊天记录保存在此浏览器，清除站点数据会删除本地记录。';

  @override
  String get loginErrReadStorage => '读取浏览器数据失败，请允许此站点使用本地存储后重试';

  @override
  String get loginErrEmptyServer => '请输入服务器地址';

  @override
  String get loginErrEmptyUsername => '请输入用户名';

  @override
  String get loginErrEmptyPassword => '请输入密码';

  @override
  String get loginErrFailed => '登录失败，请稍后重试';

  @override
  String get unlockTitleWelcome => '欢迎与初始化设置';

  @override
  String get unlockTitleLocked => '解锁本地加密数据';

  @override
  String get unlockSwitchAccount => '切换账号';

  @override
  String get unlockLockedHint => '本地聊天记录与 Signal 密钥已锁定';

  @override
  String get unlockBiometricButton => '使用生物验证解锁';

  @override
  String get unlockPinLabel => '输入 PIN 码（6~8 位数字）';

  @override
  String get unlockPinButton => 'PIN 码解锁';

  @override
  String get unlockPasswordLabel => '输入本地主密码';

  @override
  String get unlockPasswordButton => '主密码解锁';

  @override
  String unlockWaitSeconds(int seconds) {
    return '请等待 $seconds 秒后再试';
  }

  @override
  String get unlockUsePassword => '改用主密码解锁';

  @override
  String get unlockUsePin => '改用 PIN 码';

  @override
  String get unlockUseBiometric => '改用生物验证';

  @override
  String get unlockForgotReset => '忘记主密码 / 重置本地数据';

  @override
  String get unlockErrEmptyPassword => '请输入本地主密码';

  @override
  String get unlockErrPasswordFailed => '解锁失败，请确认主密码是否正确';

  @override
  String unlockErrPinLength(int min, int max) {
    return '请输入 $min~$max 位数字 PIN 码';
  }

  @override
  String get unlockErrPinFailed => 'PIN 码验证失败，请重试';

  @override
  String get unlockErrBiometricFailed => '生物验证未通过，请改用密码解锁';

  @override
  String get unlockErrSwitchAccountFailed => '切换账号失败，请重试';

  @override
  String get unlockErrResetFailed => '重置本地数据失败，请重试';

  @override
  String get unlockErrSessionRelocked => '打开会话失败，本地保险库已重新锁定，请再次解锁';

  @override
  String get unlockResetDialogTitle => '重置本地加密数据';

  @override
  String unlockResetDialogBody(String username) {
    return '此操作将永久删除账号“$username”在本机上的：\n• 本地聊天历史数据库（不保留先前群聊与私人聊天名称）\n• 自动退出已加入的所有群聊并清空未送达离线消息\n• 本地保险库主密钥与快捷解锁槽\n• 本机 Signal 身份钥与会话密钥\n\n清除后可重新设置本地主密码并正常使用（对方需重新核对你的安全码）。';
  }

  @override
  String unlockResetConfirmLabel(String username) {
    return '请输入“$username”或“RESET”以确认';
  }

  @override
  String get unlockResetConfirmButton => '确认重置';

  @override
  String welcomeTitle(String appName) {
    return '欢迎使用 $appName';
  }

  @override
  String welcomeAccountWithServer(String username, String server) {
    return '已登录账号：$username（$server）';
  }

  @override
  String welcomeAccountOnly(String username) {
    return '已登录账号：$username';
  }

  @override
  String get welcomeIntro => '首次在此客户端使用该账号，请根据你的习惯完成以下设置（之后随时可在「设置」中调整）。';

  @override
  String get welcomeStepMaster => '1. 本地主密码';

  @override
  String get welcomeStepUnlockNew => '2. 解锁与应用锁';

  @override
  String get welcomeStepNotifNew => '3. 通知与更新';

  @override
  String get welcomeStepUnlockExisting => '1. 解锁与应用锁';

  @override
  String get welcomeStepNotifExisting => '2. 通知与更新';

  @override
  String get welcomeFinishButton => '完成设置并进入聊天';

  @override
  String get welcomeMasterHint =>
      '请设置本地主密码，用于加密此浏览器中的聊天记录和 Signal 私钥。忘记密码将无法恢复历史消息。';

  @override
  String get welcomeMasterLabel => '设置本地主密码（至少 8 位）';

  @override
  String get welcomeMasterConfirmLabel => '确认本地主密码';

  @override
  String welcomeErrMasterMinLen(int min) {
    return '本地主密码长度至少 $min 位';
  }

  @override
  String get welcomeErrMasterMismatch => '两次输入的本地主密码不一致';

  @override
  String welcomeErrPinFormat(int min, int max) {
    return 'PIN 码需为 $min~$max 位纯数字';
  }

  @override
  String get welcomeErrPinMismatch => '两次输入的 PIN 码不一致';

  @override
  String get welcomeErrNeedMasterForPin => '请输入本地主密码以启用新的 PIN 码';

  @override
  String get welcomeErrBioUnsupported => '当前设备不支持硬件生物验证，请选择主密码或 PIN 码';

  @override
  String get welcomeErrNeedMasterForBio => '请输入本地主密码以绑定生物验证密钥';

  @override
  String get welcomeErrSaveFailed => '保存设置失败，请重试';

  @override
  String get welcomeUnlockMethodHeader => '日常解锁方式';

  @override
  String get welcomeMethodPasswordTitle => '本地主密码（推荐，最高安全）';

  @override
  String get welcomeMethodPasswordSub => '每次解锁均输入完整主密码';

  @override
  String get welcomeMethodPinTitle => 'PIN 码快捷解锁';

  @override
  String get welcomeMethodPinSub => '6~8 位纯数字，连续输错 5 次自动回退主密码';

  @override
  String get welcomeNewPinOptionalLabel => '新 PIN 码（留空保留原 PIN，或输入 6~8 位重设）';

  @override
  String get welcomeSetPinLabel => '设置 PIN 码（6~8 位数字）';

  @override
  String get welcomeConfirmPinLabel => '确认 PIN 码';

  @override
  String get welcomeVerifyMasterForPinLabel => '验证本地主密码（用于加密绑定 PIN）';

  @override
  String get welcomeMethodBioTitle => '生物验证（指纹 / 面容）';

  @override
  String get welcomeMethodBioSubAvailable => '使用系统硬件密钥库绑定生物识别快捷解锁';

  @override
  String get welcomeMethodBioSubUnavailable =>
      '当前设备不支持硬件绑定生物验证（仅支持 Android / iOS）';

  @override
  String get welcomeVerifyMasterForBioLabel => '验证本地主密码（用于绑定硬件生物密钥）';

  @override
  String get welcomeAppLockHeader => '应用锁策略';

  @override
  String get welcomeWarmStartTitle => '热启动免验证';

  @override
  String get welcomeWarmStartSubOn => '从后台切回前台无需重复验证（冷启动仍需验证）';

  @override
  String get welcomeWarmStartSubOff => '切入后台即自动锁定，每次回到前台均需验证';

  @override
  String get welcomeAutoLockTimeoutLabel => '后台自动锁定超时时间';

  @override
  String get welcomeNotifHeader => '消息通知';

  @override
  String get welcomeNotifTitle => '新消息本地通知';

  @override
  String get welcomeNotifSub => '在后台或非当前会话收到消息时弹出隐私通知（不显示发送者与内容）';

  @override
  String get welcomeUpdateHeader => '版本更新';

  @override
  String get welcomeAutoUpdateTitle => '每次启动应用自动检查更新';

  @override
  String get welcomeAutoUpdateSub => '启动后自动检查 GitHub 最新正式版（排除草稿版本），有新版本时提醒';

  @override
  String get homeMenuNewDm => '发起单聊';

  @override
  String get homeMenuNewGroup => '创建群聊';

  @override
  String get homeMenuServerMembers => '查看服务器成员';

  @override
  String get homeMembersDisabled => '服务器管理员已关闭成员列表显示';

  @override
  String homeMembersHeaderOnline(int online, int total) {
    return '服务器成员（$online/$total 在线）';
  }

  @override
  String homeMembersHeaderTotal(int total) {
    return '服务器成员（共 $total 人）';
  }

  @override
  String get homeMembersRefreshTooltip => '刷新成员列表';

  @override
  String get homeMembersRefreshFailed => '刷新成员列表失败';

  @override
  String get homeMembersLoading => '正在加载成员列表…';

  @override
  String get homeMembersOfflineHint => '当前未连接服务器，连接后可查看成员列表';

  @override
  String get homeNewChatTitle => '新聊天';

  @override
  String get homePeerUsernameLabel => '对方用户名';

  @override
  String get homeErrEmptyPeer => '请输入对方用户名';

  @override
  String get homeSelectFromServerMembers => '从服务器成员选择：';

  @override
  String get homeConnectedSemantics => '已连接服务器';

  @override
  String get homeDisconnectedSemantics => '未连接服务器';

  @override
  String get homeConnectedTooltip => '服务器已连接';

  @override
  String get homeDisconnectedTooltip => '服务器未连接';

  @override
  String get homeServerMembersTooltip => '服务器成员';

  @override
  String get homeLockNowTooltip => '立即锁定';

  @override
  String get homeRefreshGroupsAndMembersTooltip => '刷新群组与成员';

  @override
  String get homeRefreshGroupsTooltip => '刷新群组';

  @override
  String get homeReconnectTooltip => '重新连接';

  @override
  String get homeRefreshFailed => '刷新失败，请检查网络后重试';

  @override
  String get homeSettingsTooltip => '设置';

  @override
  String get homeSearchHint => '搜索会话';

  @override
  String get homeClearSearchTooltip => '清空搜索';

  @override
  String get homeBannerCheckUpdate => '检查更新';

  @override
  String get homeBannerRelogin => '重新登录';

  @override
  String get homeBannerKicked => '该账号已在其他设备登录（点此重新接管）';

  @override
  String get homeBannerReconnecting => '连接已断开，正在重连（点此重试）';

  @override
  String get homeBannerOffline => '未连接到服务器（点此重试）';

  @override
  String get homeEmptySearch => '没有匹配的会话';

  @override
  String get homeEmptyWithMembers => '暂无会话，可点击右上角成员图标或右下角 + 开始聊天';

  @override
  String get homeEmptyDefault => '暂无会话，点右下角 + 开始单聊或群聊';

  @override
  String get homeSafetyNumberChangedTooltip => '对方安全码已变更，待核对';

  @override
  String homeUnreadSemantics(int count) {
    return '$count 条未读消息';
  }

  @override
  String get homeFabTooltip => '新建单聊或群聊';

  @override
  String get homeWidePlaceholder => '选择会话或发起聊天';

  @override
  String homeYesterdayTime(String time) {
    return '昨天 $time';
  }

  @override
  String get groupDefaultName => '群聊';

  @override
  String get groupCreateTitle => '创建加密群聊';

  @override
  String get groupNameLabel => '群名称';

  @override
  String get groupNameHint => '例如：测试群';

  @override
  String get groupMembersLabel => '成员用户名（逗号或空格分隔）';

  @override
  String get groupMembersHint => '例如：2, 3（自动包含自己）';

  @override
  String get groupPickMembersLabel => '点选服务器成员：';

  @override
  String get groupErrEmptyName => '请填写群名称';

  @override
  String get groupErrEmptyMembers => '请至少填写一位其他成员用户名';

  @override
  String get groupErrCreateFailed => '创建群聊失败，请检查网络或成员用户名';

  @override
  String groupInfoTitleOnline(String name, int total, int online) {
    return '$name（$total 人，$online 人在线）';
  }

  @override
  String groupInfoTitle(String name, int total) {
    return '$name（$total 人）';
  }

  @override
  String get groupLeave => '退出群聊';

  @override
  String get groupLeaveFailed => '退出群聊失败，请检查网络后重试';

  @override
  String get groupInviteTitle => '邀请新成员';

  @override
  String groupInviteSuccess(String name) {
    return '已邀请 $name 加入群聊';
  }

  @override
  String get groupInviteFailed => '邀请成员失败，请确认用户名是否正确';

  @override
  String groupSubtitleOnline(int total, int online) {
    return '$total 位成员（$online 人在线） · 端到端加密';
  }

  @override
  String groupSubtitle(int total) {
    return '$total 位成员 · 端到端加密';
  }

  @override
  String get groupMembersAndSafetyTooltip => '群成员与安全码';

  @override
  String get groupErrNotMember => '你已不在该群聊中，无法发送消息';

  @override
  String get groupErrNoOtherMembers => '群内没有其他成员';

  @override
  String groupErrAllUninitialized(String peers) {
    return '发送失败，以下成员尚未完成密钥初始化（请让对方先登录一次）：$peers';
  }

  @override
  String groupNoticePartialUndelivered(String peers) {
    return '以下成员暂未完成密钥初始化，本次消息未送达：$peers';
  }

  @override
  String get chatInputHint => '输入消息';

  @override
  String get chatSendTooltip => '发送';

  @override
  String get chatAttachTooltip => '发送图片/视频/文件';

  @override
  String get chatSendFailed => '消息发送失败，请稍后重试';

  @override
  String get chatAttachImageTitle => '发送图片';

  @override
  String get chatAttachImageSub => '选择本地图片';

  @override
  String get chatAttachVideoTitle => '发送视频';

  @override
  String get chatAttachVideoSub => '端到端加密传输，上限 50 MB';

  @override
  String get chatAttachFileTitle => '发送文件';

  @override
  String get chatAttachFileSub => '任意文档/压缩包等，端到端加密，上限 50 MB';

  @override
  String get chatPickerLabelImage => '图片';

  @override
  String get chatPickerLabelVideo => '视频';

  @override
  String get chatErrPickImage => '选择图片失败，请检查文件权限';

  @override
  String get chatErrProcessImage => '图片处理失败，请换一张图片重试';

  @override
  String get chatErrPickVideo => '选择视频失败，请检查文件权限';

  @override
  String get chatErrReadVideo => '读取视频失败，请重新选择';

  @override
  String get chatErrPickFile => '选择文件失败，请重试';

  @override
  String get chatErrReadFile => '读取文件失败，请检查文件是否完整';

  @override
  String get chatSafetyTitle => '安全码已变更';

  @override
  String chatSafetyBody(String peer) {
    return '用户 \"$peer\" 的安全码发生了变更。这可能是对方更换了设备，也可能是有人试图冒充（中间人攻击）。';
  }

  @override
  String get chatSafetyVerifyHint => '请通过当面、电话等可信渠道，与对方核对下面的 60 位安全码：';

  @override
  String get chatSafetyTrustButton => '已核对，信任新钥';

  @override
  String get chatSafetyTrustedSnack => '已信任新安全码';

  @override
  String get chatSafetyChangedAgainSnack => '对方安全码再次发生变更，请重新核对';

  @override
  String get chatSafetyAcceptFailed => '确认新安全码失败，请稍后重试';

  @override
  String get chatSafetyCancelledSnack => '已取消，未发送消息';

  @override
  String chatSafetyDialogTitle(String peer) {
    return '与 $peer 的安全码';
  }

  @override
  String get chatSafetyViewFailed => '暂时无法查看安全码，请先发送一条消息建立连接';

  @override
  String get chatSafetyViewTooltip => '查看安全码';

  @override
  String get chatSafetyToolbarTooltip => '安全码';

  @override
  String get chatCloseTooltip => '关闭会话';

  @override
  String get chatDangerTitle => '安全提示';

  @override
  String chatDangerBody(String fileName) {
    return '文件「$fileName」属于可执行程序、脚本或高危类型，可能包含恶意代码。\n请确认来源可信后再下载到本地。确认要继续下载吗？';
  }

  @override
  String get chatDangerContinue => '仍然下载';

  @override
  String get chatAttachmentDownloadFailed => '文件下载或解密失败，请稍后重试';

  @override
  String get chatEncryptedVideo => '加密视频';

  @override
  String get chatEncryptedFile => '加密文件';

  @override
  String get chatPlay => '播放';

  @override
  String get chatDownload => '下载';

  @override
  String get chatDecryptSaveAs => '解密另存为';

  @override
  String chatPeerStatusE2ee(String status) {
    return '$status · 端到端加密';
  }

  @override
  String get chatBannerDisconnected => '当前已断线，重连后才能发送消息（点此重试）';

  @override
  String chatBannerGroupKeyChanged(String peer) {
    return '群成员 $peer 安全码已变更，需核对后信任';
  }

  @override
  String get chatBannerPeerKeyChanged => '对方安全码已变更，需核对后信任';

  @override
  String get chatBannerVerifyButton => '核对';

  @override
  String get chatLoadEarlier => '加载更早消息';

  @override
  String chatPendingImageSub(String size) {
    return '$size · 点击发送按钮发送';
  }

  @override
  String get chatPendingImageCancelTooltip => '取消图片';

  @override
  String chatPendingAttachmentSub(String kind, String size) {
    return '$kind · $size · 点击发送按钮加密发送';
  }

  @override
  String get chatPendingAttachmentCancelTooltip => '取消附件';

  @override
  String get chatKindVideo => '视频';

  @override
  String get chatKindFile => '文件';

  @override
  String get chatSaveImageTooltip => '保存图片';

  @override
  String chatNoticeGroupIdentityChanged(String peer) {
    return '群成员 $peer 的安全码已变更，请先核对安全码确认后再继续聊天。';
  }

  @override
  String get chatNoticePeerIdentityChanged => '对方安全码已变更，请先核对安全码确认后再继续聊天。';

  @override
  String chatNoticeGroupKeyNotSynced(String peer) {
    return '群成员 $peer 的设备密钥尚未同步，请让对方重新登录后再试。';
  }

  @override
  String get chatNoticePeerKeyNotSynced => '对方设备密钥尚未同步，请让对方重新登录后再试。';

  @override
  String get chatNoticeDecryptResync => '收到一条暂时无法解密的消息，正在重新同步加密会话。';

  @override
  String get chatNoticeDecryptRetry => '收到一条暂时无法解密的消息，稍后可重试。';

  @override
  String get chatNoticeDecryptTempError => '消息解密遇到临时异常，稍后可重试。';

  @override
  String get chatVideoPlayError => '无法播放该视频，可能是格式暂不支持或文件已损坏';

  @override
  String get chatVideoDownloadTooltip => '下载视频';

  @override
  String get mediaPreviewImage => '[图片]';

  @override
  String mediaPreviewVideo(String name) {
    return '[视频] $name';
  }

  @override
  String mediaPreviewFile(String name) {
    return '[文件] $name';
  }

  @override
  String get mediaInvalidImage => '[图片消息无效]';

  @override
  String get mediaCorruptOrOversizeImage => '[图片消息损坏或过大]';

  @override
  String get mediaInvalidVideo => '[视频消息无效]';

  @override
  String get mediaInvalidFile => '[文件消息无效]';

  @override
  String get mediaErrImageTooLarge => '图片超过 50 MB 限制';

  @override
  String get mediaErrVideoEmpty => '视频文件为空';

  @override
  String get mediaErrVideoTooLarge => '视频超过 50 MB 上限，请选择更小的视频';

  @override
  String get mediaErrFileEmpty => '文件为空';

  @override
  String get mediaErrFileEmptySend => '文件为空，无法发送';

  @override
  String get mediaErrFileTooLarge => '文件超过 50 MB 上限';

  @override
  String get mediaErrAttachmentTooLarge => '附件超过 50 MB 限制';

  @override
  String get mediaErrUnsupportedImage => '不支持的图片格式或文件已损坏';

  @override
  String get mediaErrImageResCorrupt => '图片分辨率过高（超过 4000 万像素安全上限）或格式已损坏';

  @override
  String get mediaErrImageResTooHigh => '图片分辨率过高（超过 4000 万像素安全上限），请先压缩后再发送';

  @override
  String get mediaErrImageEmpty => '图片文件为空';

  @override
  String get mediaErrImageStillTooLarge => '图片压缩后仍超过限制，请选择更小的图片';

  @override
  String get settingsTitle => '设置';

  @override
  String get settingsSectionAccount => '用户名与服务器';

  @override
  String get settingsSectionSecurity => '安全';

  @override
  String get settingsSectionNotifications => '通知';

  @override
  String get settingsSectionAbout => '关于';

  @override
  String get settingsLanguage => '语言';

  @override
  String get settingsLanguageDialogTitle => '选择语言';

  @override
  String settingsSecuritySummary(String method) {
    return '解锁方式：$method · 应用锁 · 本地数据';
  }

  @override
  String get settingsMethodPassword => '本地主密码';

  @override
  String get settingsMethodPin => 'PIN 码';

  @override
  String get settingsMethodBiometric => '生物验证';

  @override
  String get settingsNotifEnabledSummary => '新消息通知已开启';

  @override
  String get settingsNotifDisabledSummary => '新消息通知已关闭';

  @override
  String get settingsPromptMasterTitle => '验证本地主密码';

  @override
  String get settingsMasterPasswordLabel => '本地主密码';

  @override
  String get settingsSwitchedPassword => '已切换为本地主密码解锁';

  @override
  String get settingsSwitchedPin => '已切换为 PIN 码解锁（连续输错 5 次自动回退主密码）';

  @override
  String get settingsSwitchedBio => '已切换为硬件绑定生物验证解锁';

  @override
  String get settingsBioUnsupportedSnack => '当前设备不支持硬件绑定生物密钥，请使用本地主密码或 PIN 码';

  @override
  String get settingsErrEnterCurrentMaster => '请输入当前本地主密码';

  @override
  String get settingsErrSetPinFailed => '设置 PIN 码失败，请重试';

  @override
  String get settingsPinDialogTitleEdit => '修改 PIN 码';

  @override
  String get settingsPinDialogTitleEnable => '启用 PIN 码快捷解锁';

  @override
  String get settingsPinDialogHint =>
      '需先验证本地主密码。PIN 码要求 6~8 位数字，连续输错 5 次将自动失效并回退主密码。';

  @override
  String get settingsNewPinLabel => '新 PIN 码（6~8 位数字）';

  @override
  String get settingsPinSavedSnack => 'PIN 码已设置';

  @override
  String get settingsDisablePinTitle => '停用并删除 PIN 码';

  @override
  String get settingsDisablePinBody =>
      '确定停用并永久删除已配置的 PIN 快捷解锁槽位吗？之后将改用主密码或生物验证解锁。';

  @override
  String get settingsConfirmDelete => '确认删除';

  @override
  String get settingsPinDisabledSnack => '已停用并删除 PIN 码解锁';

  @override
  String get settingsPinDisableFailed => '删除 PIN 码失败，请重试';

  @override
  String get settingsEnableBioPrompt => '验证主密码以启用生物验证';

  @override
  String get settingsEnableBioFailed => '启用生物验证失败，请重试';

  @override
  String get settingsDisableBioTitle => '停用并删除生物验证';

  @override
  String get settingsDisableBioBody =>
      '确定停用生物验证并清除硬件密钥槽位吗？之后将改用本地主密码或 PIN 码解锁。';

  @override
  String get settingsBioDisabledSnack => '已停用并删除硬件生物解锁';

  @override
  String get settingsBioDisableFailed => '停用生物验证失败，请重试';

  @override
  String settingsErrNewMasterMinLen(int min) {
    return '新密码长度至少 $min 位';
  }

  @override
  String get settingsErrNewMasterMismatch => '两次输入的新密码不一致';

  @override
  String get settingsErrChangeMasterFailed => '修改主密码失败，请检查当前密码';

  @override
  String get settingsChangeMasterTitle => '修改本地主密码';

  @override
  String get settingsChangeMasterHint =>
      '修改主密码仅重新加密本地主密钥信封，无需重写聊天记录与 Signal 会话。';

  @override
  String get settingsCurrentMasterLabel => '当前本地主密码';

  @override
  String get settingsNewMasterLabel => '新本地主密码（至少 8 位）';

  @override
  String get settingsConfirmNewMasterLabel => '确认新本地主密码';

  @override
  String get settingsMasterChangedSnack => '本地主密码已修改，原 PIN/生物快捷解锁已自动重置';

  @override
  String get settingsAutoLockTitle => '自动锁定超时时间';

  @override
  String get settingsAutoLockImmediate => '立即锁定';

  @override
  String get settingsAutoLockBgImmediate => '切后台立即锁定';

  @override
  String get settingsAutoLock1m => '1 分钟';

  @override
  String get settingsAutoLock5m => '5 分钟';

  @override
  String get settingsAutoLock5mDefault => '5 分钟（默认）';

  @override
  String get settingsAutoLock15m => '15 分钟';

  @override
  String get settingsAutoLockNever => '从不自动锁定';

  @override
  String get settingsAutoLockNeverWarm => '从不自动锁定（纯热启动免验）';

  @override
  String settingsAutoLockSeconds(int seconds) {
    return '$seconds 秒';
  }

  @override
  String get settingsWipeTitle => '清除本地聊天记录与密钥';

  @override
  String get settingsWipeBody =>
      '此操作将永久物理删除本机上的：\n• 全部聊天历史数据库（不保留先前群聊与私人聊天名称）\n• 自动退出已加入的所有群聊并清空服务端未送达消息\n• 本地保险库主密钥与快捷解锁槽\n• 全部 Signal 身份钥与会话密钥\n\n操作不可恢复，删除后对方需重新核对你的 60 位安全码。确定继续吗？';

  @override
  String get settingsWipeConfirmButton => '确认彻底清除';

  @override
  String get settingsWipePromptMaster => '请输入本地主密码以确认清除';

  @override
  String get settingsWipeMasterFailed => '主密码验证失败，已取消清除';

  @override
  String get settingsAccountInfoHeader => '账号信息';

  @override
  String get settingsUsername => '用户名';

  @override
  String get settingsCurrentServer => '当前服务器';

  @override
  String get settingsCopyServerTooltip => '复制服务器地址';

  @override
  String get settingsServerCopiedSnack => '已复制服务器地址';

  @override
  String get settingsConnectionStatus => '连接状态';

  @override
  String get settingsServerPolicy => '服务器功能策略';

  @override
  String get settingsServerPolicySyncing => '正在同步服务器功能开关…';

  @override
  String get settingsServerPolicyOffline => '连接服务器后自动同步';

  @override
  String settingsServerPolicyDetail(
    String users,
    String online,
    String ss,
    String sr,
  ) {
    return '成员列表：$users · 在线状态：$online · 强制防截屏：$ss · 强制防录屏：$sr（由服务器管理员设置）';
  }

  @override
  String get settingsKeyIsolationTitle => '本地密钥隔离';

  @override
  String get settingsKeyIsolationSub =>
      '本机保险库、Signal 身份钥与聊天记录按「服务器 + 用户名」独立存储，不同服务器的同名账号使用不同密钥';

  @override
  String get settingsLogout => '登出';

  @override
  String get settingsLogoutSub => '仅退出登录并锁定内存密钥，保留本地加密记录';

  @override
  String get settingsAppLockHeader => '应用锁';

  @override
  String get settingsWarmStartSubOn => '从后台切回前台无需重新验证（冷启动仍需验证，因密钥绝不明文落盘）';

  @override
  String get settingsWarmStartSubOff => '从后台切回前台与冷启动均需重新验证';

  @override
  String get settingsAutoLockSubOn => '长时间停留在后台时的兜底自动锁定时间';

  @override
  String get settingsAutoLockSubOff => '热启动已强制锁定，无需超时设置';

  @override
  String get settingsLockNowTitle => '立即锁定';

  @override
  String get settingsLockNowSub => '立刻清除内存密钥与敏感缓存并关闭本地数据库';

  @override
  String get settingsBrowserPrivacyTitle => '浏览器隐私保护';

  @override
  String get settingsBrowserPrivacySub => '切换标签时隐藏聊天内容。浏览器无法阻止系统截屏或录屏。';

  @override
  String get settingsUnlockMethodHeader => '解锁方式';

  @override
  String get settingsPasswordDefaultTitle => '本地主密码（默认，最高安全）';

  @override
  String get settingsPinEnabledSub => '已启用（6~8 位数字，连错 5 次自动回退主密码）';

  @override
  String get settingsPinNotSetSub => '未设置，点击启用';

  @override
  String get settingsDisableAndDelete => '停用并删除';

  @override
  String get settingsBioHardwareTitle => '生物验证（硬件密钥绑定）';

  @override
  String get settingsBioWebSub => '网页版支持主密码和 PIN 码解锁';

  @override
  String get settingsBioEnabledSub => '已启用（新增或删除指纹/面容时由系统自动失效）';

  @override
  String get settingsBioAvailableSub => '可用，点击验证主密码后绑定系统硬件密钥';

  @override
  String get settingsChangeMasterSub => '仅重包主密钥信封，无需重写聊天记录';

  @override
  String get settingsLocalDataHeader => '本地数据';

  @override
  String get settingsWipeSub => '危险操作：删除本地数据库与密钥、退出所有群聊且不保留会话列表';

  @override
  String get settingsNotifWebSub => '需允许浏览器通知并保持页面打开。通知隐藏发送者和内容。';

  @override
  String get settingsAppInfoHeader => '应用信息';

  @override
  String get settingsAppName => '应用名称';

  @override
  String get settingsAppVersion => '版本号';

  @override
  String get settingsCopyright => '版权所有';

  @override
  String get settingsAutoUpdateSub => '每次打开应用时自动检查 GitHub 最新正式版，有新版本时弹窗提醒';

  @override
  String get settingsAutoUpdateEnabledSnack => '已开启每次启动自动检查更新';

  @override
  String get settingsAutoUpdateDisabledSnack => '已关闭启动自动检查更新';

  @override
  String get settingsCheckUpdateTitle => '检查更新';

  @override
  String get settingsCheckUpdateDefaultSub => '仅检查 GitHub 最新正式版（Latest），排除草稿版本';

  @override
  String get settingsCheckUpdateCheckingSub => '正在连接 GitHub 检查最新正式版…';

  @override
  String settingsCheckUpdateFoundSub(String version) {
    return '发现新版本 v$version，点击查看详情';
  }

  @override
  String settingsCheckUpdateUpToDate(String version) {
    return '当前已是最新版本（v$version）';
  }

  @override
  String get updateErrRateLimit => 'GitHub 接口当前触发访问限流，请稍后再试或直接前往 Releases 页面查看';

  @override
  String get updateErrServerUnavailable => 'GitHub 服务暂时不可用，请稍后再试';

  @override
  String get updateErrFetchFailed => '获取版本更新信息失败，请稍后重试';

  @override
  String get updateErrBadFormat => '版本信息格式异常，请稍后重试';

  @override
  String get updateErrTimeout => '连接 GitHub 检查更新超时，请稍后重试';

  @override
  String get updateErrNetwork => '无法连接 GitHub 检查更新，请检查网络连接';

  @override
  String get updateErrParseFailed => '解析版本更新信息失败，请稍后重试';

  @override
  String get updateErrGeneric => '检查更新失败，请稍后重试';

  @override
  String get updateErrTooFrequent => '检查更新过于频繁，请稍后再试';

  @override
  String updateDialogTitle(String version) {
    return '发现新版本 v$version';
  }

  @override
  String updateDialogVersionCompare(
    String current,
    String latest,
    String date,
  ) {
    return '当前版本：v$current  ->  最新正式版：v$latest$date';
  }

  @override
  String updateDialogDateSuffix(String date) {
    return '（$date）';
  }

  @override
  String get updateDialogEmptyNotes => '请前往 GitHub Release 页面查看详情并下载安装包。';

  @override
  String get updateCopyLink => '复制链接';

  @override
  String get updateLinkCopied => '已复制下载页面链接到剪贴板';

  @override
  String get updateGoDownload => '前往下载';

  @override
  String get updateUntrustedUrlBlocked => '已拦截不受信任的更新下载链接';

  @override
  String get updateBrowserFallbackCopied => '无法直接打开浏览器，已将下载链接复制到剪贴板';

  @override
  String get updateCheckingSnack => '正在检查最新版本...';

  @override
  String get updateNotFoundSnack => '暂未检测到更新的正式版，请前往发布页获取最新版';

  @override
  String get updateFailedVisitReleases => '检查更新失败，请前往 GitHub 发布页手动下载最新版';

  @override
  String get updateOpenReleases => '打开发布页';

  @override
  String get notifNewEncryptedMessage => '收到新的加密消息';

  @override
  String get vaultWrongPassword => '本地主密码错误';

  @override
  String vaultRateLimited(int seconds) {
    return '主密码连续验证失败，请等待 $seconds 秒后再试';
  }

  @override
  String vaultWrongPin(int remaining) {
    return 'PIN 码错误，还可尝试 $remaining 次';
  }

  @override
  String get vaultPinLocked => 'PIN 码连续输错 5 次，已清除 PIN 快捷解锁，请使用本地主密码解锁';

  @override
  String get vaultBiometricFailed => '生物验证未通过，请重试或改用主密码解锁';

  @override
  String get vaultBiometricInvalidated => '检测到设备生物特征变更，生物解锁密钥已自动失效，请使用本地主密码解锁';

  @override
  String get vaultLocked => '本地保险库已锁定';

  @override
  String get vaultBrowserUsePasswordOrPin => '请使用主密码或 PIN 码';

  @override
  String get vaultAlreadyExists => '该账号已存在本地保险库，请直接解锁或重置本地数据';

  @override
  String get vaultPinNotEnabled => '尚未启用 PIN 码解锁，请使用本地主密码';

  @override
  String get vaultPinMetaCorrupted => 'PIN 元数据格式损坏';

  @override
  String get vaultPinDataError => 'PIN 快捷解锁数据异常（未扣减尝试次数），请改用主密码或重新设置 PIN';

  @override
  String get vaultBioWrapReason => '验证生物特征以启用硬件级快捷解锁';

  @override
  String get vaultBioUnwrapReason => '验证身份以解锁 Qivern';

  @override
  String get vaultBioNotEnabled => '尚未启用生物验证解锁';

  @override
  String get vaultBioUnavailable => '当前设备硬件生物验证不可用，请使用本地主密码解锁';

  @override
  String get vaultBioLegacyCleared => '检测到旧版非硬件绑定生物解锁数据，已自动清理，请使用主密码重新启用';

  @override
  String get vaultBioMetaCorrupted => '生物解锁元数据损坏，已清除，请使用本地主密码解锁';

  @override
  String get vaultNotInitialized => '尚未初始化本地保险库';

  @override
  String get vaultMetaFormatCorrupted => '本地保险库元数据格式损坏';

  @override
  String get vaultDataCorruptedReset => '本地保险库数据损坏，无法解析，请重置本地数据';

  @override
  String get errWasmInitFailed => '加密模块加载失败，请检查浏览器是否支持 WebAssembly，并重新加载页面。';

  @override
  String get errGenericFallback => '操作失败，请稍后重试';

  @override
  String get errScreenPolicyWebUnsupported => '该账号要求系统级屏幕保护，请使用原生客户端登录';

  @override
  String get errServerForceScreenUpgrade =>
      '当前服务器已开启强制屏幕保护，请将 Qivern 升级至最新版本后再使用';

  @override
  String get errHttp400 => '输入内容有误，请检查后重试';

  @override
  String get errHttp401 => '用户名或密码错误，或登录已过期，请重新登录';

  @override
  String get errHttp403 => '当前没有权限执行此操作';

  @override
  String get errHttp404 => '未找到目标账号、群聊或文件';

  @override
  String get errHttp409 => '操作冲突，请刷新后重试';

  @override
  String get errHttp413 => '文件过大，超出服务器允许的上限';

  @override
  String get errHttp429 => '操作过于频繁，请稍后再试';

  @override
  String get errHttp5xx => '服务器暂时不可用，请稍后再试';

  @override
  String get errTimeout => '连接服务器超时，请检查网络、服务器地址或本地网络权限';

  @override
  String get errHttpClientWeb => '无法连接，请检查地址、网络和证书，并确认服务器允许此网页跨域访问';

  @override
  String get errWebSocketDisconnected => '与服务器的实时连接已断开，请检查网络后重试';

  @override
  String get errInvalidFormat => '数据格式异常，无法处理';

  @override
  String get errInvalidArgument => '输入内容不符合要求，请检查后重试';

  @override
  String get errSignalUntrustedIdentity => '对方安全码已变更，请先核对安全码';

  @override
  String get errSignalInvalidMessage => '本地密钥或数据校验失败，请确认密码正确或重置本地数据';

  @override
  String get errSignalInvalidSession => '加密会话已失效，请稍后重试或重新建立连接';

  @override
  String get errSignalGeneric => '消息加解密失败，请稍后重试';

  @override
  String get errCameraDenied => '未获得相机权限，请在系统设置中允许访问相机';

  @override
  String get errPhotoDenied => '未获得相册权限，请在系统设置中允许访问相册';

  @override
  String get errBioCanceled => '已取消生物识别验证';

  @override
  String get errBioLockout => '生物识别失败次数过多已暂时锁定，请稍后再试或使用本地主密码';

  @override
  String get errBioAuthFailed => '生物验证未通过或已取消';

  @override
  String get errBioKeyInvalidated => '检测到设备生物特征已变更，请使用本地主密码解锁';

  @override
  String get errBioUnsupported => '当前设备不支持硬件生物验证，请使用主密码或 PIN 码';

  @override
  String get errInvalidAttachmentId => '无效的附件标识';

  @override
  String get errInvalidServerUrl => '请填写有效的服务器域名或 HTTPS 地址，不含账号、查询参数或片段';

  @override
  String get errApiLoginFailed => '登录失败';

  @override
  String get errApiUploadKeysFailed => '上传公钥失败';

  @override
  String get errApiFetchKeysFailed => '获取对方公钥失败';

  @override
  String get errApiCheckIdentityFailed => '检查对方身份密钥失败';

  @override
  String get errApiPreKeyCountFailed => '查询预钥余量失败';

  @override
  String get errApiUploadFileFailed => '上传文件失败';

  @override
  String get errApiDownloadFileFailed => '下载文件失败';

  @override
  String get errApiCreateGroupFailed => '创建群聊失败';

  @override
  String get errApiListGroupsFailed => '获取群聊列表失败';

  @override
  String get errApiGetGroupFailed => '获取群聊信息失败';

  @override
  String get errApiInviteMemberFailed => '邀请成员失败';

  @override
  String get errApiLeaveGroupFailed => '退出群聊失败';

  @override
  String get errApiClearConversationsFailed => '清理服务端会话失败';

  @override
  String get errApiServerConfigFailed => '获取服务器配置失败';

  @override
  String get errApiFetchUsersFailed => '获取成员列表失败';

  @override
  String get errApiFetchPresenceFailed => '查询在线状态失败';

  @override
  String get errChunkHeaderInvalid => '分块附件块大小头字段非法';

  @override
  String get errChunkLengthTruncated => '分块附件长度字段截断';

  @override
  String get errChunkCiphertextInvalid => '分块附件密文长度非法或截断';

  @override
  String get errChunkMissingFinal => '分块附件缺少结束块';

  @override
  String get errCiphertextLengthInvalid => '密文长度无效';

  @override
  String get errDbLocked => '数据库已锁定';

  @override
  String get errDbUnsupportedFormat => '不支持的消息存储格式';

  @override
  String get errDbCorruptedCiphertext => '数据库密文长度无效或已损坏';

  @override
  String get errSignalVaultLocked => '本地保险库未解锁，拒绝访问 Signal 密钥材料';

  @override
  String get errSignalCiphertextInvalid => 'Signal 密文长度无效或已损坏';

  @override
  String get errSignalUnknownFormat => '未知的 Signal 存储格式';

  @override
  String get errSignalIdentityNotInit => '身份密钥未初始化';

  @override
  String get errSessionLockedOrSwitched => '会话已锁定或已切换';

  @override
  String get errSessionLockedOrClosed => '会话已锁定或已关闭';

  @override
  String get errUnlockCancelled => '解锁已取消';

  @override
  String get errUnlockUnavailable => '当前无法解锁';

  @override
  String get errAppLocked => '应用已锁定，请先解锁';

  @override
  String get errSessionExpired => '登录已过期，请重新登录';

  @override
  String get errKickedBannerHint => '该账号已在其他设备登录，请先点击顶部横幅重新接管';

  @override
  String get errKickedOtherDevice => '账号已在其他设备登录';

  @override
  String get errAutoReconnectFailed => '当前未连接到服务器，自动重连未成功，请检查网络后重试';

  @override
  String get errConnectionLostRetry => '连接已断开，请重试';

  @override
  String get errConnectionLostOrLocked => '连接已断开或应用已锁定，请重试';

  @override
  String get errServerError => '服务端错误';

  @override
  String get errServerNoResponse => '服务器未响应，请检查网络';

  @override
  String get errAttachmentIncomplete => '文件信息不完整，无法下载';

  @override
  String get errSafetyNumberNoSession => '尚未与该联系人建立加密连接，请先互发一条消息后再查看安全码';

  @override
  String get errClientClosed => '客户端已关闭';

  @override
  String get errWipeServerGroupsFailed => '同步清理服务端群聊记录失败（若当前离线，重连后可能需要手动退群）';

  @override
  String get errWipeLockFailed => '锁定本地会话失败';

  @override
  String get errWipeDbFailed => '删除本地聊天数据库失败';

  @override
  String get errWipeVaultFailed => '删除本地保险库密钥失败';

  @override
  String get errWipeSignalKeysFailed => '删除 Signal 密钥失败';

  @override
  String get errWipeSessionFailed => '清理保存的登录状态失败';
}
