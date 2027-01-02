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
  String get commonEdit => '修改';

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
  String get commonDeleteConfirm => '确认删除';

  @override
  String get commonLater => '稍后';

  @override
  String get commonCopyLink => '复制链接';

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
  String get langSubtitleZh => 'Simplified Chinese';

  @override
  String get langSubtitleEn => '英语';

  @override
  String get langShortZh => '中文';

  @override
  String get langShortEn => 'EN';

  @override
  String get langSwitcherTooltip => '切换语言';

  @override
  String get loginHeading => '连接到你的聊天服务器';

  @override
  String get loginSubheading => '请使用管理员提供的服务器地址和账号。';

  @override
  String get loginServerLabel => '服务器地址';

  @override
  String get loginServerHint => 'chat.example.com';

  @override
  String get loginRecentServersTooltip => '最近登录的服务器';

  @override
  String get loginInsecureHttpWarning =>
      '当前使用明文 HTTP 连接非本机服务器，登录凭据可能被网络嗅探；公网部署请务必使用 HTTPS。';

  @override
  String get loginUsernameLabel => '用户名';

  @override
  String get loginPasswordLabel => '密码';

  @override
  String get loginAutoLoginTitle => '自动登录';

  @override
  String get loginAutoLoginEnabledSubtitle => '清后台重启后自动恢复会话并进入解锁页';

  @override
  String get loginAutoLoginDisabledSubtitle => '令牌不落盘，清后台或退出后立即退出登录（保留本地加密记录）';

  @override
  String get loginButton => '登录';

  @override
  String get loginErrEmptyServer => '请输入服务器地址';

  @override
  String get loginErrEmptyUsername => '请输入用户名';

  @override
  String get loginErrEmptyPassword => '请输入密码';

  @override
  String get loginErrFallback => '登录失败，请稍后重试';

  @override
  String get unlockTitle => '解锁本地加密数据';

  @override
  String get unlockWelcomeTitle => '欢迎与初始化设置';

  @override
  String get unlockSwitchAccount => '切换账号';

  @override
  String get unlockSubtitle => '本地聊天记录与 Signal 密钥已锁定';

  @override
  String get unlockWithBiometric => '使用生物验证解锁';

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
  String unlockErrPinLength(int min, int max) {
    return '请输入 $min~$max 位数字 PIN 码';
  }

  @override
  String get unlockErrFailedFallback => '解锁失败，请确认主密码是否正确';

  @override
  String get unlockErrPinFailedFallback => 'PIN 码验证失败，请重试';

  @override
  String get unlockErrBioFailedFallback => '生物验证未通过，请改用密码解锁';

  @override
  String get unlockErrSwitchFailedFallback => '切换账号失败，请重试';

  @override
  String get unlockErrReopenFailed => '打开会话失败，本地保险库已重新锁定，请再次解锁';

  @override
  String get unlockErrResetFailedFallback => '重置本地数据失败，请重试';

  @override
  String get unlockResetTitle => '重置本地加密数据';

  @override
  String unlockResetBody(String username) {
    return '此操作将永久删除账号“$username”在本机上的：\n• 本地聊天历史数据库（不保留先前群聊与私人聊天名称）\n• 自动退出已加入的所有群聊并清空未送达离线消息\n• 本地保险库主密钥与快捷解锁槽\n• 本机 Signal 身份钥与会话密钥\n\n清除后可重新设置本地主密码并正常使用（对方需重新核对你的安全码）。';
  }

  @override
  String unlockResetConfirmLabel(String username) {
    return '请输入“$username”或“RESET”以确认';
  }

  @override
  String get unlockResetConfirmButton => '确认重置';

  @override
  String welcomeGreeting(String appName) {
    return '欢迎使用 $appName';
  }

  @override
  String welcomeLoggedInWithServer(String username, String server) {
    return '已登录账号：$username（$server）';
  }

  @override
  String welcomeLoggedInUserOnly(String username) {
    return '已登录账号：$username';
  }

  @override
  String get welcomeIntro => '首次在此客户端使用该账号，请根据你的习惯完成以下设置（之后随时可在「设置」中调整）。';

  @override
  String get welcomeStep1Master => '1. 本地主密码';

  @override
  String get welcomeStep2Unlock => '2. 解锁与应用锁';

  @override
  String get welcomeStep3Notif => '3. 通知与更新';

  @override
  String get welcomeStep1UnlockShort => '1. 解锁与应用锁';

  @override
  String get welcomeStep2NotifShort => '2. 通知与更新';

  @override
  String get welcomePrevStep => '上一步';

  @override
  String get welcomeNextStep => '下一步';

  @override
  String get welcomeFinishButton => '完成设置并进入聊天';

  @override
  String welcomeErrMasterMinLength(int min) {
    return '本地主密码长度至少 $min 位';
  }

  @override
  String get welcomeErrMasterMismatch => '两次输入的本地主密码不一致';

  @override
  String welcomeErrPinDigits(int min, int max) {
    return 'PIN 码需为 $min~$max 位纯数字';
  }

  @override
  String get welcomeErrPinMismatch => '两次输入的 PIN 码不一致';

  @override
  String get welcomeErrMasterForPin => '请输入本地主密码以启用新的 PIN 码';

  @override
  String get welcomeErrBioUnsupported => '当前设备不支持硬件生物验证，请选择主密码或 PIN 码';

  @override
  String get welcomeErrMasterForBio => '请输入本地主密码以绑定生物验证密钥';

  @override
  String get welcomeErrSaveFallback => '保存设置失败，请重试';

  @override
  String get welcomeLegacyMigrationBanner =>
      '检测到旧版未受密码保护的本地数据，请设置本地主密码以使用 Argon2id 信封加密无缝升级迁移。';

  @override
  String get welcomeMasterPasswordBanner =>
      '服务端仅做零明文密文转发。请设置一个本地主密码用于加密本机聊天记录与 Signal 私钥（建议使用 12 位以上密码；忘记主密码将无法解密本机历史）。';

  @override
  String get welcomeMasterPwdLabel => '设置本地主密码（至少 8 位）';

  @override
  String get welcomeMasterConfirmLabel => '确认本地主密码';

  @override
  String get welcomeUnlockMethodHeader => '日常解锁方式';

  @override
  String get welcomeUnlockMasterTitle => '本地主密码（推荐，最高安全）';

  @override
  String get welcomeUnlockMasterSubtitle => '每次解锁均输入完整主密码';

  @override
  String get welcomeUnlockPinTitle => 'PIN 码快捷解锁';

  @override
  String get welcomeUnlockPinSubtitle => '6~8 位纯数字，连续输错 5 次自动回退主密码';

  @override
  String get welcomePinKeepOrResetLabel => '新 PIN 码（留空保留原 PIN，或输入 6~8 位重设）';

  @override
  String get welcomePinSetLabel => '设置 PIN 码（6~8 位数字）';

  @override
  String get welcomePinConfirmLabel => '确认 PIN 码';

  @override
  String get welcomeMasterVerifyForPinLabel => '验证本地主密码（用于加密绑定 PIN）';

  @override
  String get welcomeUnlockBioTitle => '生物验证（指纹 / 面容）';

  @override
  String get welcomeUnlockBioSupportedSubtitle => '使用系统硬件密钥库绑定生物识别快捷解锁';

  @override
  String get welcomeUnlockBioUnsupportedSubtitle =>
      '当前设备不支持硬件绑定生物验证（仅支持 Android / iOS）';

  @override
  String get welcomeMasterVerifyForBioLabel => '验证本地主密码（用于绑定硬件生物密钥）';

  @override
  String get welcomeAppLockHeader => '应用锁策略';

  @override
  String get welcomeSkipWarmStartTitle => '热启动免验证';

  @override
  String get welcomeSkipWarmStartOnSubtitle => '从后台切回前台无需重复验证（冷启动仍需验证）';

  @override
  String get welcomeSkipWarmStartOffSubtitle => '切入后台即自动锁定，每次回到前台均需验证';

  @override
  String get welcomeBgAutoLockTimeoutTitle => '后台自动锁定超时时间';

  @override
  String get welcomeTimeoutImmediate => '立即锁定';

  @override
  String get welcomeTimeout1Min => '1 分钟';

  @override
  String get welcomeTimeout5Min => '5 分钟';

  @override
  String get welcomeTimeout15Min => '15 分钟';

  @override
  String get welcomeTimeoutNever => '从不自动锁定';

  @override
  String get welcomeNotifHeader => '消息通知';

  @override
  String get welcomeNotifTitle => '新消息本地通知';

  @override
  String get welcomeNotifSubtitle => '在后台或非当前会话收到消息时弹出隐私通知（不显示发送者与内容）';

  @override
  String get welcomeWinCloseHeader => '关闭窗口时（Windows）';

  @override
  String get welcomeWinCloseTrayTitle => '最小化到系统托盘（推荐）';

  @override
  String get welcomeWinCloseTraySubtitle => '后台保持服务器连接，可继续接收新消息通知';

  @override
  String get welcomeWinCloseExitTitle => '直接退出应用';

  @override
  String get welcomeWinCloseExitSubtitle => '完全退出进程并断开与服务器的连接';

  @override
  String get welcomeWinCloseExitWarning => '注意：直接退出应用将断开服务器连接，退出期间无法收到任何新消息通知。';

  @override
  String get welcomeUpdateHeader => '版本更新';

  @override
  String get welcomeAutoUpdateTitle => '每次启动应用自动检查更新';

  @override
  String get welcomeAutoUpdateSubtitle =>
      '启动后自动检查 GitHub 最新正式版（排除草稿版本），有新版本时提醒';

  @override
  String get homeNewDm => '发起单聊';

  @override
  String get homeCreateGroup => '创建群聊';

  @override
  String get homeViewServerMembers => '查看服务器成员';

  @override
  String get homeServerMembersDisabled => '服务器管理员已关闭成员列表显示';

  @override
  String homeServerMembersOnlineHeader(int online, int total) {
    return '服务器成员（$online/$total 在线）';
  }

  @override
  String homeServerMembersCountHeader(int total) {
    return '服务器成员（共 $total 人）';
  }

  @override
  String get homeRefreshMembersTooltip => '刷新成员列表';

  @override
  String get homeRefreshMembersFailed => '刷新成员列表失败';

  @override
  String get homeLoadingMembers => '正在加载成员列表…';

  @override
  String get homeOfflineMembersHint => '当前未连接服务器，连接后可查看成员列表';

  @override
  String get homeNewChatTitle => '新聊天';

  @override
  String get homePeerUsernameLabel => '对方用户名';

  @override
  String get homeSelectFromMembers => '从服务器成员选择：';

  @override
  String get homeErrEmptyPeer => '请输入对方用户名';

  @override
  String get homeCreateGroupTitle => '创建加密群聊';

  @override
  String get homeGroupNameLabel => '群名称';

  @override
  String get homeGroupNameHint => '例如：测试群';

  @override
  String get homeGroupMembersLabel => '成员用户名（逗号或空格分隔）';

  @override
  String get homeGroupMembersHint => '例如：2, 3（自动包含自己）';

  @override
  String get homePickServerMembers => '点选服务器成员：';

  @override
  String get homeErrEmptyGroupName => '请填写群名称';

  @override
  String get homeErrEmptyGroupMembers => '请至少填写一位其他成员用户名';

  @override
  String get homeErrCreateGroupFallback => '创建群聊失败，请检查网络或成员用户名';

  @override
  String homeYesterdayTime(String time) {
    return '昨天 $time';
  }

  @override
  String get homeConnectedSemantic => '已连接服务器';

  @override
  String get homeDisconnectedSemantic => '未连接服务器';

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
  String get homeRefreshFailedFallback => '刷新失败，请检查网络后重试';

  @override
  String get homeSettingsTooltip => '设置';

  @override
  String get homeSearchHint => '搜索会话';

  @override
  String get homeClearSearchTooltip => '清空搜索';

  @override
  String get homeUpgradeRequiredFallback =>
      '当前服务器已开启强制屏幕保护，请将 Qivern 升级至最新版本后再使用';

  @override
  String get homeCheckUpdateButton => '检查更新';

  @override
  String get homeAuthExpiredFallback => '登录已过期，请重新登录';

  @override
  String get homeReloginButton => '重新登录';

  @override
  String get homeBannerKicked => '该账号已在其他设备登录（点此重新接管）';

  @override
  String get homeBannerReconnecting => '连接已断开，正在重连（点此重试）';

  @override
  String get homeBannerOffline => '未连接到服务器（点此重试）';

  @override
  String get homeNoMatchingChats => '没有匹配的会话';

  @override
  String get homeNoChatsWithMembers => '暂无会话，可点击右上角成员图标或右下角 + 开始聊天';

  @override
  String get homeNoChatsDefault => '暂无会话，点右下角 + 开始单聊或群聊';

  @override
  String get homeKeyChangedTooltip => '对方安全码已变更，待核对';

  @override
  String homeUnreadSemantic(int count) {
    return '$count 条未读消息';
  }

  @override
  String get homeNewChatFabTooltip => '新建单聊或群聊';

  @override
  String get homeSelectChatPlaceholder => '选择会话或发起聊天';

  @override
  String get chatSendFailedFallback => '消息发送失败，请稍后重试';

  @override
  String get chatAttachImageTitle => '发送图片';

  @override
  String get chatAttachImageSubtitle => '相册 / 拍照 / 本地图片';

  @override
  String get chatAttachVideoTitle => '发送视频';

  @override
  String get chatAttachVideoSubtitle => '端到端加密传输，上限 50 MB';

  @override
  String get chatAttachFileTitle => '发送文件';

  @override
  String get chatAttachFileSubtitle => '任意文档/压缩包等，端到端加密，上限 50 MB';

  @override
  String get chatPickVideoGallery => '从相册选择视频';

  @override
  String get chatPickImageGallery => '从相册选择图片';

  @override
  String get chatRecordVideo => '拍摄视频';

  @override
  String get chatTakePhoto => '拍照';

  @override
  String get chatPickImageFailedFallback => '选择图片失败，请检查相册或相机权限';

  @override
  String get chatProcessImageFailedFallback => '图片处理失败，请换一张图片重试';

  @override
  String get chatVideoTypeLabel => '视频';

  @override
  String get chatPickVideoFailedFallback => '选择视频失败，请检查相册或相机权限';

  @override
  String get chatErrEmptyVideo => '视频文件为空';

  @override
  String get chatErrVideoTooLarge => '视频超过 50 MB 上限，请选择更小的视频';

  @override
  String get chatReadVideoFailedFallback => '读取视频失败，请重新选择';

  @override
  String get chatPickFileFailedFallback => '选择文件失败，请重试';

  @override
  String get chatErrEmptyFile => '文件为空';

  @override
  String get chatErrFileTooLarge => '文件超过 50 MB 上限';

  @override
  String get chatReadFileFailedFallback => '读取文件失败，请检查文件是否完整';

  @override
  String get chatSafetyNumberChangedTitle => '安全码已变更';

  @override
  String chatSafetyNumberChangedBody(String peer) {
    return '用户 \"$peer\" 的安全码发生了变更。这可能是对方更换了设备，也可能是有人试图冒充（中间人攻击）。';
  }

  @override
  String get chatSafetyNumberVerifyHint => '请通过当面、电话等可信渠道，与对方核对下面的 60 位安全码：';

  @override
  String get chatTrustNewKeyButton => '已核对，信任新钥';

  @override
  String get chatTrustedNewKeySnack => '已信任新安全码';

  @override
  String get chatKeyChangedAgainSnack => '对方安全码再次发生变更，请重新核对';

  @override
  String get chatConfirmNewKeyFailedFallback => '确认新安全码失败，请稍后重试';

  @override
  String get chatCancelledNotSentSnack => '已取消，未发送消息';

  @override
  String chatSafetyNumberTitle(String peer) {
    return '与 $peer 的安全码';
  }

  @override
  String get chatSafetyNumberFailedFallback => '暂时无法查看安全码，请先发送一条消息建立连接';

  @override
  String chatGroupInfoHeaderOnline(String name, int total, int online) {
    return '$name（$total 人，$online 人在线）';
  }

  @override
  String chatGroupInfoHeaderCount(String name, int total) {
    return '$name（$total 人）';
  }

  @override
  String get chatViewSafetyNumberTooltip => '查看安全码';

  @override
  String get chatLeaveGroupButton => '退出群聊';

  @override
  String get chatLeaveGroupFailedFallback => '退出群聊失败，请检查网络后重试';

  @override
  String get chatInviteMemberTitle => '邀请新成员';

  @override
  String chatInvitedMemberSnack(String name) {
    return '已邀请 $name 加入群聊';
  }

  @override
  String get chatInviteMemberFailedFallback => '邀请成员失败，请确认用户名是否正确';

  @override
  String chatPreviewOpenedSnack(String fileName) {
    return '已打开预览: $fileName';
  }

  @override
  String get chatPreviewFailedUseSaveAsSnack => '无法预览，请使用「另存为」保存文件';

  @override
  String get chatSecurityNoticeTitle => '安全提示';

  @override
  String chatDangerousFileBody(String fileName) {
    return '文件「$fileName」属于可执行程序或脚本类型，可能包含恶意代码。\n为保障设备安全，应用不会直接运行该文件。确认要将其保存到本地吗？';
  }

  @override
  String get chatSaveAnywayButton => '仍然另存为';

  @override
  String get chatFileTypeLabel => '文件';

  @override
  String chatSavedToPathSnack(String path) {
    return '已保存到: $path';
  }

  @override
  String get chatOpenFolderAction => '打开所在目录';

  @override
  String get chatErrLargeFileExportUnsupported => '当前设备不支持大文件流式导出，请升级应用版本';

  @override
  String get chatChooseSaveLocationTitle => '选择文件保存位置';

  @override
  String chatSavedFileSnack(String fileName) {
    return '已保存文件: $fileName';
  }

  @override
  String get chatDownloadDecryptFailedFallback => '文件下载或解密失败，请稍后重试';

  @override
  String get chatGalleryNoPermissionVideo => '未获得相册权限，无法保存视频';

  @override
  String get chatVideoSavedToGallery => '视频已保存到系统相册';

  @override
  String get chatSaveVideoFailedFallback => '保存视频到相册失败，请检查相册权限和存储空间';

  @override
  String get chatEncryptedVideoLabel => '加密视频';

  @override
  String get chatEncryptedFileLabel => '加密文件';

  @override
  String chatEncryptedMediaSubtitle(String type, String size) {
    return '$type · $size';
  }

  @override
  String get chatPlayButton => '播放';

  @override
  String get chatOpenButton => '打开';

  @override
  String get chatSaveAsButton => '另存为';

  @override
  String get chatSaveToGalleryButton => '保存到相册';

  @override
  String get chatDecryptSaveAsButton => '解密另存为';

  @override
  String chatGroupSubtitleOnline(int total, int online) {
    return '$total 位成员（$online 人在线） · 端到端加密';
  }

  @override
  String chatGroupSubtitleCount(int total) {
    return '$total 位成员 · 端到端加密';
  }

  @override
  String chatPeerSubtitle(String status) {
    return '$status · 端到端加密';
  }

  @override
  String get chatGroupMembersTooltip => '群成员与安全码';

  @override
  String get chatSafetyNumberTooltip => '安全码';

  @override
  String get chatCloseChatTooltip => '关闭会话';

  @override
  String get chatBannerDisconnected => '当前已断线，重连后才能发送消息（点此重试）';

  @override
  String chatGroupKeyChangedBanner(String member) {
    return '群成员 $member 安全码已变更，需核对后信任';
  }

  @override
  String get chatPeerKeyChangedBanner => '对方安全码已变更，需核对后信任';

  @override
  String get chatVerifyButton => '核对';

  @override
  String get chatLoadEarlierMessages => '加载更早消息';

  @override
  String chatPendingImageReady(String size) {
    return '$size · 点击发送按钮发送';
  }

  @override
  String get chatCancelImageTooltip => '取消图片';

  @override
  String chatPendingAttachmentReady(String kind, String size) {
    return '$kind · $size · 点击发送按钮加密发送';
  }

  @override
  String get chatCancelAttachmentTooltip => '取消附件';

  @override
  String get chatAttachTooltip => '发送图片/视频/文件';

  @override
  String get chatInputHint => '输入消息';

  @override
  String get chatSendTooltip => '发送';

  @override
  String get chatSaveImageTooltip => '保存图片';

  @override
  String get chatGalleryNoWritePermissionImage => '未获得相册写入权限，无法保存图片';

  @override
  String get chatImageSavedToGallery => '已保存到系统相册';

  @override
  String get chatImageTypeLabel => '图片';

  @override
  String get chatSaveImageUnsupportedPlatform => '当前平台暂不支持保存图片';

  @override
  String get chatSaveImageFailedFallback => '保存图片失败，请检查相册权限和存储空间';

  @override
  String get chatVideoPlayError => '无法播放该视频，可能是格式暂不支持或文件已损坏';

  @override
  String get chatRecordingPrivacyOverlay => '检测到正在录屏或投屏，已自动隐藏聊天内容';

  @override
  String get chatDefaultGroupTitle => '群聊';

  @override
  String get settingsTitle => '设置';

  @override
  String get settingsAccountSection => '用户名与服务器';

  @override
  String get settingsSecuritySection => '安全';

  @override
  String get settingsNotificationsSection => '通知';

  @override
  String get settingsAboutSection => '关于';

  @override
  String get settingsLanguage => '语言';

  @override
  String get settingsLanguageDialogTitle => '选择语言';

  @override
  String get settingsForceScreenshotBlocked => '当前服务器管理员已强制开启禁止截屏，无法手动关闭';

  @override
  String get settingsForceRecordingBlocked => '当前服务器管理员已强制开启禁止录屏，无法手动关闭';

  @override
  String get settingsScreenSecurityFailed => '当前系统未能应用屏幕保护策略，请检查系统权限或版本';

  @override
  String get settingsRecordingSecurityFailed => '当前系统未能应用录屏保护策略，请检查系统权限或版本';

  @override
  String get settingsPreventScreenshotEnabled => '已开启禁止截屏保护';

  @override
  String get settingsPreventScreenshotDisabled => '已关闭禁止截屏保护';

  @override
  String get settingsPreventRecordingEnabled => '已开启禁止录屏保护';

  @override
  String get settingsPreventRecordingDisabled => '已关闭禁止录屏保护';

  @override
  String get settingsVerifyMasterPwdTitle => '验证本地主密码';

  @override
  String get settingsMasterPwdLabel => '本地主密码';

  @override
  String get settingsSwitchedToMaster => '已切换为本地主密码解锁';

  @override
  String get settingsSwitchedToPin => '已切换为 PIN 码解锁（连续输错 5 次自动回退主密码）';

  @override
  String get settingsBioUnsupportedDevice => '当前设备不支持硬件绑定生物密钥，请使用本地主密码或 PIN 码';

  @override
  String get settingsSwitchedToBio => '已切换为硬件绑定生物验证解锁';

  @override
  String get settingsErrCurrentMasterEmpty => '请输入当前本地主密码';

  @override
  String get settingsErrSetPinFallback => '设置 PIN 码失败，请重试';

  @override
  String get settingsEditPinTitle => '修改 PIN 码';

  @override
  String get settingsEnablePinTitle => '启用 PIN 码快捷解锁';

  @override
  String get settingsPinDialogInfo =>
      '需先验证本地主密码。PIN 码要求 6~8 位数字，连续输错 5 次将自动失效并回退主密码。';

  @override
  String get settingsNewPinLabel => '新 PIN 码（6~8 位数字）';

  @override
  String get settingsConfirmPinLabel => '确认 PIN 码';

  @override
  String get settingsPinSavedSnack => 'PIN 码已设置';

  @override
  String get settingsDisablePinTitle => '停用并删除 PIN 码';

  @override
  String get settingsDisablePinBody =>
      '确定停用并永久删除已配置的 PIN 快捷解锁槽位吗？之后将改用主密码或生物验证解锁。';

  @override
  String get settingsPinDisabledSnack => '已停用并删除 PIN 码解锁';

  @override
  String get settingsDisablePinFailedFallback => '删除 PIN 码失败，请重试';

  @override
  String get settingsVerifyMasterForBioTitle => '验证主密码以启用生物验证';

  @override
  String get settingsEnableBioFailedFallback => '启用生物验证失败，请重试';

  @override
  String get settingsDisableBioTitle => '停用并删除生物验证';

  @override
  String get settingsDisableBioBody =>
      '确定停用生物验证并清除硬件密钥槽位吗？之后将改用本地主密码或 PIN 码解锁。';

  @override
  String get settingsBioDisabledSnack => '已停用并删除硬件生物解锁';

  @override
  String get settingsDisableBioFailedFallback => '停用生物验证失败，请重试';

  @override
  String settingsErrNewMasterMinLength(int min) {
    return '新密码长度至少 $min 位';
  }

  @override
  String get settingsErrNewMasterMismatch => '两次输入的新密码不一致';

  @override
  String get settingsErrChangeMasterFallback => '修改主密码失败，请检查当前密码';

  @override
  String get settingsChangeMasterTitle => '修改本地主密码';

  @override
  String get settingsChangeMasterInfo =>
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
  String get settingsAutoLockDialogTitle => '自动锁定超时时间';

  @override
  String get settingsAutoLockImmediate => '切后台立即锁定';

  @override
  String get settingsAutoLock5MinDefault => '5 分钟（默认）';

  @override
  String get settingsAutoLockNeverPureWarm => '从不自动锁定（纯热启动免验）';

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
  String get settingsVerifyMasterForWipeTitle => '请输入本地主密码以确认清除';

  @override
  String get settingsWipeVerifyFailedFallback => '主密码验证失败，已取消清除';

  @override
  String get settingsWinExitConfirmTitle => '确认关闭窗口时直接退出？';

  @override
  String get settingsWinExitConfirmBody =>
      '开启后，点击窗口关闭按钮将完全退出应用并断开与服务器的连接，退出期间将无法收到任何新消息通知。\n\n如需在后台继续接收通知，请选择「最小化到系统托盘」。';

  @override
  String get settingsWinExitConfirmButton => '确认，我知道无法收到通知';

  @override
  String get settingsWinCloseToTraySnack => '关闭窗口时将最小化到系统托盘';

  @override
  String get settingsWinCloseExitSnack => '关闭窗口时将直接退出应用';

  @override
  String get settingsAutoUpdateEnabledSnack => '已开启每次启动自动检查更新';

  @override
  String get settingsAutoUpdateDisabledSnack => '已关闭启动自动检查更新';

  @override
  String get settingsUpdateDefaultSubtitle => '仅检查 GitHub 最新正式版（Latest），排除草稿版本';

  @override
  String get settingsUpdateCheckingSubtitle => '正在连接 GitHub 检查最新正式版…';

  @override
  String settingsUpdateFoundSubtitle(String version) {
    return '发现新版本 v$version，点击查看详情';
  }

  @override
  String settingsUpdateLatestSubtitle(String version) {
    return '当前已是最新版本（v$version）';
  }

  @override
  String get settingsUnlockMethodMasterShort => '本地主密码';

  @override
  String get settingsUnlockMethodPinShort => 'PIN 码';

  @override
  String get settingsUnlockMethodBioShort => '生物验证';

  @override
  String settingsSecuritySummary(String method) {
    return '解锁方式：$method · 应用锁 · 本地数据';
  }

  @override
  String get settingsNotifEnabledShort => '新消息通知已开启';

  @override
  String get settingsNotifDisabledShort => '新消息通知已关闭';

  @override
  String get settingsWinTrayShort => '关闭窗口最小化到托盘';

  @override
  String get settingsWinExitShort => '关闭窗口直接退出';

  @override
  String get settingsAccountInfoHeader => '账号信息';

  @override
  String get settingsUsernameLabel => '用户名';

  @override
  String get settingsCurrentServerLabel => '当前服务器';

  @override
  String get settingsCopyServerTooltip => '复制服务器地址';

  @override
  String get settingsServerCopiedSnack => '已复制服务器地址';

  @override
  String get settingsConnectionStatusLabel => '连接状态';

  @override
  String get settingsServerPolicyLabel => '服务器功能策略';

  @override
  String get settingsServerPolicySyncing => '正在同步服务器功能开关…';

  @override
  String get settingsServerPolicyOffline => '连接服务器后自动同步';

  @override
  String settingsServerPolicySummary(
    String users,
    String online,
    String screenshot,
    String recording,
  ) {
    return '成员列表：$users · 在线状态：$online · 强制防截屏：$screenshot · 强制防录屏：$recording（由服务器管理员设置）';
  }

  @override
  String get settingsPolicyEnabled => '已开启';

  @override
  String get settingsPolicyDisabled => '已关闭';

  @override
  String get settingsPolicyForced => '已强制';

  @override
  String get settingsPolicyNotForced => '未强制';

  @override
  String get settingsKeyIsolationTitle => '本地密钥隔离';

  @override
  String get settingsKeyIsolationSubtitle =>
      '本机保险库、Signal 身份钥与聊天记录按「服务器 + 用户名」独立存储，不同服务器的同名账号使用不同密钥';

  @override
  String get settingsLogoutTitle => '登出';

  @override
  String get settingsLogoutSubtitle => '仅退出登录并锁定内存密钥，保留本地加密记录';

  @override
  String get settingsAppLockHeader => '应用锁';

  @override
  String get settingsSkipWarmStartOnSubtitle =>
      '从后台切回前台无需重新验证（冷启动仍需验证，因密钥绝不明文落盘）';

  @override
  String get settingsSkipWarmStartOffSubtitle => '从后台切回前台与冷启动均需重新验证';

  @override
  String get settingsAutoLockTimeoutTitle => '自动锁定超时时间';

  @override
  String get settingsAutoLockTimeoutOnSubtitle => '长时间停留在后台时的兜底自动锁定时间';

  @override
  String get settingsAutoLockTimeoutOffSubtitle => '热启动已强制锁定，无需超时设置';

  @override
  String get settingsLockNowSubtitle => '立刻清除内存密钥与敏感缓存并关闭本地数据库';

  @override
  String get settingsScreenPrivacyHeader => '屏幕隐私保护';

  @override
  String get settingsForceBothBanner =>
      '当前服务器管理员已强制开启禁止截屏与禁止录屏，无法手动关闭；如需恢复自主设置，请登出并更换其他服务器。';

  @override
  String get settingsForceScreenshotOnlyBanner =>
      '当前服务器管理员已强制开启禁止截屏，无法手动关闭（禁止录屏仍可自主调节）；如需解除强制锁定，请登出并更换其他服务器。';

  @override
  String get settingsForceRecordingOnlyBanner =>
      '当前服务器管理员已强制开启禁止录屏，无法手动关闭（禁止截屏仍可自主调节）；如需解除强制锁定，请登出并更换其他服务器。';

  @override
  String get settingsPreventScreenshotTitle => '禁止截屏';

  @override
  String get settingsPreventScreenshotForcedSub =>
      '已由当前服务器管理员强制锁定开启（更换服务器前不可关闭）';

  @override
  String get settingsPreventScreenshotCoupledSub =>
      '阻止系统截屏与任务切换器缩略图；系统层与防录屏联动，两项均关闭时才允许捕获';

  @override
  String get settingsPreventScreenshotIosSub => '启用硬件级防截屏保护（截屏将显示为空白/黑屏）';

  @override
  String get settingsPreventRecordingTitle => '禁止录屏';

  @override
  String get settingsPreventRecordingForcedSub =>
      '已由当前服务器管理员强制锁定开启（更换服务器前不可关闭）';

  @override
  String get settingsPreventRecordingCoupledSub =>
      '阻止系统录屏与屏幕捕获（在支持的系统上同时启用实时录屏遮罩）';

  @override
  String get settingsPreventRecordingIosSub => '检测到系统录屏或 AirPlay 投屏时自动全屏遮蔽聊天内容';

  @override
  String get settingsUnlockMethodHeader => '解锁方式';

  @override
  String get settingsUnlockMasterDefaultTitle => '本地主密码（默认，最高安全）';

  @override
  String get settingsPinEnabledSubtitle => '已启用（6~8 位数字，连错 5 次自动回退主密码）';

  @override
  String get settingsPinNotSetSubtitle => '未设置，点击启用';

  @override
  String get settingsDisableAndDelete => '停用并删除';

  @override
  String get settingsBioHardwareTitle => '生物验证（硬件密钥绑定）';

  @override
  String get settingsBioUnsupportedSubtitle =>
      '当前设备不支持硬件绑定生物密钥（仅支持 Android Keystore / iOS Keychain）';

  @override
  String get settingsBioEnabledSubtitle => '已启用（新增或删除指纹/面容时由系统自动失效）';

  @override
  String get settingsBioAvailableSubtitle => '可用，点击验证主密码后绑定系统硬件密钥';

  @override
  String get settingsChangeMasterTitleTile => '修改本地解锁主密码';

  @override
  String get settingsChangeMasterSubtitle => '仅重包主密钥信封，无需重写聊天记录';

  @override
  String get settingsLocalDataHeader => '本地数据';

  @override
  String get settingsWipeSubtitle => '危险操作：删除本地数据库与密钥、退出所有群聊且不保留会话列表';

  @override
  String get settingsWinCloseHeader => '关闭窗口时';

  @override
  String get settingsWinTrayTitle => '最小化到系统托盘';

  @override
  String get settingsWinTraySubtitle => '后台保持连接，可继续收到新消息通知（推荐）';

  @override
  String get settingsWinExitTitle => '直接退出应用';

  @override
  String get settingsWinExitSubtitle => '完全退出并断开连接，退出后无法收到通知';

  @override
  String get settingsAppInfoHeader => '应用信息';

  @override
  String get settingsAppNameLabel => '应用名称';

  @override
  String get settingsVersionLabel => '版本号';

  @override
  String get settingsCopyrightLabel => '版权所有';

  @override
  String get settingsUpdatesHeader => '版本更新';

  @override
  String get settingsAutoUpdateSubtitle => '每次打开应用时自动检查 GitHub 最新正式版，有新版本时弹窗提醒';

  @override
  String get settingsCheckUpdateTitle => '检查更新';

  @override
  String get updateErrGitHubUnavailable => 'GitHub 服务暂时不可用，请稍后再试';

  @override
  String get updateErrFetchFailed => '获取版本更新信息失败，请稍后重试';

  @override
  String get updateErrInvalidFormat => '版本信息格式异常，请稍后重试';

  @override
  String get updateErrTimeout => '连接 GitHub 检查更新超时，请稍后重试';

  @override
  String get updateErrTls => '连接 GitHub 安全校验失败，请检查网络环境';

  @override
  String get updateErrNetwork => '无法连接 GitHub 检查更新，请检查网络连接';

  @override
  String get updateErrParseFailed => '解析版本更新信息失败，请稍后重试';

  @override
  String get updateErrGeneric => '检查更新失败，请稍后重试';

  @override
  String get updateErrRateLimited => '检查更新过于频繁，请稍后再试';

  @override
  String updateDialogTitle(String version) {
    return '发现新版本 v$version';
  }

  @override
  String updateDialogVersionLine(String current, String latest) {
    return '当前版本：v$current  ->  最新正式版：v$latest';
  }

  @override
  String updateDialogVersionLineWithDate(
    String current,
    String latest,
    String date,
  ) {
    return '当前版本：v$current  ->  最新正式版：v$latest（$date）';
  }

  @override
  String get updateDialogDefaultBody => '请前往 GitHub Release 页面查看详情并下载安装包。';

  @override
  String get updateLinkCopiedSnack => '已复制下载页面链接到剪贴板';

  @override
  String get updateGoDownloadButton => '前往下载';

  @override
  String get updateUntrustedUrlSnack => '已拦截不受信任的更新下载链接';

  @override
  String get updateOpenBrowserFailedCopiedSnack => '无法直接打开浏览器，已将下载链接复制到剪贴板';

  @override
  String get updateCheckingSnack => '正在检查最新版本...';

  @override
  String get updateNoNewerReleaseSnack => '暂未检测到更新的正式版，请前往发布页获取最新版';

  @override
  String get updateOpenReleasesAction => '打开发布页';

  @override
  String get updateCheckFailedOpenReleasesSnack =>
      '检查更新失败，请前往 GitHub 发布页手动下载最新版';

  @override
  String get errGenericFallback => '操作失败，请稍后重试';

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
  String get errHttp426 => '当前服务器已开启强制屏幕保护，请升级 Qivern 至最新版本后再使用';

  @override
  String get errHttp429 => '操作过于频繁，请稍后再试';

  @override
  String get errHttp5xx => '服务器暂时不可用，请稍后再试';

  @override
  String get errTimeout => '连接服务器超时，请检查网络、服务器地址或本地网络权限';

  @override
  String get errTls => '安全连接建立失败，请检查服务器 HTTPS 证书配置';

  @override
  String get errNetwork => '无法连接到服务器，请检查网络连接或服务器地址';

  @override
  String get errWebSocket => '与服务器的实时连接已断开，请检查网络后重试';

  @override
  String get errFileSystem => '读取或保存本地文件失败，请检查存储空间和文件权限';

  @override
  String get errGalDenied => '未获得相册权限，请在系统设置中开启后重试';

  @override
  String get errGalNoSpace => '设备存储空间不足，无法保存到相册';

  @override
  String get errGalUnsupported => '暂不支持将该格式保存到系统相册';

  @override
  String get errGalGeneric => '保存到相册失败，请稍后重试';

  @override
  String get errFormat => '数据格式异常，无法处理';

  @override
  String get errArgument => '输入内容不符合要求，请检查后重试';

  @override
  String get errSignalUntrustedIdentity => '对方安全码已变更，请先核对安全码';

  @override
  String get errSignalInvalidMessage => '本地密钥或数据校验失败，请确认密码正确或重置本地数据';

  @override
  String get errSignalSessionInvalid => '加密会话已失效，请稍后重试或重新建立连接';

  @override
  String get errSignalGeneric => '消息加解密失败，请稍后重试';

  @override
  String get errCameraDenied => '未获得相机权限，请在系统设置中允许访问相机';

  @override
  String get errPhotoDenied => '未获得相册权限，请在系统设置中允许访问相册';

  @override
  String get errAuthCanceled => '已取消生物识别验证';

  @override
  String get errAuthLockout => '生物识别失败次数过多已暂时锁定，请稍后再试或使用本地主密码';

  @override
  String get errAuthFailed => '生物验证未通过或已取消';

  @override
  String get errKeyInvalidated => '检测到设备生物特征已变更，请使用本地主密码解锁';

  @override
  String get errBiometricUnsupported => '当前设备不支持硬件生物验证，请使用主密码或 PIN 码';

  @override
  String get errInvalidAttachmentId => '无效的附件标识';

  @override
  String get errInvalidServerUrl => '服务器地址格式无效';

  @override
  String get errUnsupportedUrlScheme => '仅支持 https:// 或本地局域网 http:// 地址';

  @override
  String get errPublicServerMustHttps => '公网服务器必须使用 https:// 加密连接';

  @override
  String get errAttachmentExceedsMemoryDownload => '附件体积超出内存下载安全上限，请使用流式下载';

  @override
  String get errAttachmentExceedsMemoryDecrypt => '附件体积超出内存解密安全上限，请使用流式文件下载解密';

  @override
  String get errAttachmentInvalidChunkHeader => '分块附件块大小头字段非法';

  @override
  String get errAttachmentTruncatedLength => '分块附件长度字段截断';

  @override
  String get errAttachmentInvalidChunkCiphertext => '分块附件密文长度非法或截断';

  @override
  String get errAttachmentMissingFinalChunk => '分块附件缺少结束块';

  @override
  String get errLegacyAttachmentExceedsMemory => '旧版非分块附件体积超出安全内存上限，无法解密';

  @override
  String get errImageUnsupportedOrCorrupt => '不支持的图片格式或文件已损坏';

  @override
  String get errImageTooHighResOrCorrupt => '图片分辨率过高（超过 4000 万像素安全上限）或格式已损坏';

  @override
  String get errImageTooHighRes => '图片分辨率过高（超过 4000 万像素安全上限），请先压缩后再发送';

  @override
  String get errImageEmpty => '图片文件为空';

  @override
  String get errImageTooLargeAfterCompress => '图片压缩后仍超过限制，请选择更小的图片';

  @override
  String get errDbLocked => '数据库已锁定';

  @override
  String get errDbDecryptFailed => '[解密失败]';

  @override
  String get errDbCiphertextInvalid => '数据库密文长度无效或已损坏';

  @override
  String errDbMigrationFailed(int count) {
    return '旧版聊天记录重加密中断（$count 条记录解密失败），已回滚并保留原密钥';
  }

  @override
  String get errVaultLocked => '本地保险库已锁定';

  @override
  String get errSignalVaultLocked => '本地保险库未解锁，拒绝访问 Signal 密钥材料';

  @override
  String get errSignalCiphertextInvalid => 'Signal 密文长度无效或已损坏';

  @override
  String get errSignalStrictEnc1 => '已启用严格加密模式，拒绝旧版 enc1 密文降级';

  @override
  String get errSignalStrictPlaintext => '已启用严格加密模式，拒绝未加密明文回退';

  @override
  String get errIdentityNotInitialized => '身份密钥未初始化';

  @override
  String get errCiphertextTooShort => '密文长度无效';

  @override
  String get errSessionLockedOrSwitched => '会话已锁定或已切换';

  @override
  String get errSessionLockedOrClosed => '会话已锁定或已关闭';

  @override
  String get errUnlockCancelled => '解锁已取消';

  @override
  String get errCannotUnlockNow => '当前无法解锁';

  @override
  String get errAppLocked => '应用已锁定，请先解锁';

  @override
  String get errAuthExpired => '登录已过期，请重新登录';

  @override
  String get errKickedByOtherDevice => '该账号已在其他设备登录，请先点击顶部横幅重新接管';

  @override
  String get errKickedShort => '账号已在其他设备登录';

  @override
  String get errNotConnectedReconnectFailed => '当前未连接到服务器，自动重连未成功，请检查网络后重试';

  @override
  String get errConnectionLost => '连接已断开，请重试';

  @override
  String get errServerError => '服务端错误';

  @override
  String get errAttachmentInfoIncomplete => '文件信息不完整，无法下载';

  @override
  String get errFileEmptyCannotSend => '文件为空，无法发送';

  @override
  String get errFileExceedsLimit => '文件超过 50 MB 限制';

  @override
  String get errNotInGroup => '你已不在该群聊中，无法发送消息';

  @override
  String get errGroupNoOtherMembers => '群内没有其他成员';

  @override
  String errGroupSendAllFailed(String members) {
    return '发送失败，以下成员尚未完成密钥初始化（请让对方先登录一次）：$members';
  }

  @override
  String errGroupSendPartialFailed(String members) {
    return '以下成员暂未完成密钥初始化，本次消息未送达：$members';
  }

  @override
  String get errDisconnectedOrLocked => '连接已断开或应用已锁定，请重试';

  @override
  String get errServerNoResponse => '服务器未响应，请检查网络';

  @override
  String get errNoSafetyNumberSession => '尚未与该联系人建立加密连接，请先互发一条消息后再查看安全码';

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
  String get errWipeSignalFailed => '删除 Signal 密钥失败';

  @override
  String get errWipeSessionFailed => '清理保存的登录状态失败';

  @override
  String errIncomingGroupKeyChanged(String member) {
    return '群成员 $member 的安全码已变更，请先核对安全码确认后再继续聊天。';
  }

  @override
  String get errIncomingPeerKeyChanged => '对方安全码已变更，请先核对安全码确认后再继续聊天。';

  @override
  String errIncomingGroupKeyUnsynced(String member) {
    return '群成员 $member 的设备密钥尚未同步，请让对方重新登录后再试。';
  }

  @override
  String get errIncomingPeerKeyUnsynced => '对方设备密钥尚未同步，请让对方重新登录后再试。';

  @override
  String get errIncomingDecryptResync => '收到一条暂时无法解密的消息，正在重新同步加密会话。';

  @override
  String get errIncomingDecryptRetry => '收到一条暂时无法解密的消息，稍后可重试。';

  @override
  String get errIncomingDecryptTempError => '消息解密遇到临时异常，稍后可重试。';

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
  String get vaultBioFailed => '生物验证未通过，请重试或改用主密码解锁';

  @override
  String get vaultBioInvalidated => '检测到设备生物特征变更，生物解锁密钥已自动失效，请使用本地主密码解锁';

  @override
  String get vaultBioUnsupportedPlatform => '当前平台不支持硬件绑定生物密钥，请使用本地主密码或 PIN 码';

  @override
  String get vaultBioEnableFailed => '启用硬件生物解锁失败';

  @override
  String get vaultBioCanceledNotEnabled => '已取消生物验证，未启用';

  @override
  String get vaultBioLockoutWait => '生物验证失败次数过多已被系统临时锁定，请稍后再试';

  @override
  String get vaultBioFailedNotEnabled => '生物验证未通过，未启用';

  @override
  String get vaultBioEnableRetry => '启用生物验证失败，请稍后重试';

  @override
  String get vaultBioUnsupportedUnlock => '当前平台不支持硬件绑定生物密钥，请使用本地主密码解锁';

  @override
  String get vaultBioCanceledUnlock => '已取消生物验证，请重试或改用主密码解锁';

  @override
  String get vaultBioLockoutUnlock => '生物验证尝试次数过多已被系统锁定，请改用主密码解锁';

  @override
  String vaultMasterMinLength(int min) {
    return '本地主密码长度至少 $min 位';
  }

  @override
  String get vaultAlreadyExists => '该账号已存在本地保险库，请直接解锁或重置本地数据';

  @override
  String get vaultLegacyKeyNotFound => '未找到旧版明文数据库密钥';

  @override
  String vaultNewMasterMinLength(int min) {
    return '新密码长度至少 $min 位';
  }

  @override
  String get vaultPinNotEnabled => '尚未启用 PIN 码解锁，请使用本地主密码';

  @override
  String get vaultPinMetaCorrupt => 'PIN 元数据格式损坏';

  @override
  String get vaultPinDataErrorNoPenalty =>
      'PIN 快捷解锁数据异常（未扣减尝试次数），请改用主密码或重新设置 PIN';

  @override
  String get vaultBioEnableReason => '验证生物特征以启用硬件级快捷解锁';

  @override
  String get vaultBioUnlockReason => '验证身份以解锁 Qivern';

  @override
  String get vaultBioPromptTitleEnable => '生物识别验证';

  @override
  String get vaultBioPromptTitleUnlock => '生物识别解锁';

  @override
  String get vaultBioPromptCancel => '取消';

  @override
  String get vaultBioPromptUsePassword => '改用密码';

  @override
  String get vaultBioNotEnabled => '尚未启用生物验证解锁';

  @override
  String get vaultBioUnavailableNow => '当前设备硬件生物验证不可用，请使用本地主密码解锁';

  @override
  String get vaultBioLegacyNonHardware => '检测到旧版非硬件绑定生物解锁数据，已自动清理，请使用主密码重新启用';

  @override
  String get vaultBioMetaCorrupt => '生物解锁元数据损坏，已清除，请使用本地主密码解锁';

  @override
  String get vaultNotInitialized => '尚未初始化本地保险库';

  @override
  String get vaultMetaCorrupt => '本地保险库元数据格式损坏';

  @override
  String get vaultDataCorruptReset => '本地保险库数据损坏，无法解析，请重置本地数据';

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
  String get mediaCorruptOrLargeImage => '[图片消息损坏或过大]';

  @override
  String get mediaInvalidVideo => '[视频消息无效]';

  @override
  String get mediaInvalidFile => '[文件消息无效]';

  @override
  String get notifChannelName => '加密消息通知';

  @override
  String get notifChannelDesc => '收到 Qivern 新加密消息时通知';

  @override
  String get notifTitle => '新消息通知';

  @override
  String get notifBody => '您收到一条新加密消息，请进入应用查看';

  @override
  String get trayShowWindow => '显示主窗口';

  @override
  String get trayExitApp => '退出程序';
}
