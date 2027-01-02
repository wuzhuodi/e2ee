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
  String get commonClose => '关闭';

  @override
  String get commonDone => '完成';

  @override
  String get commonCopy => '复制';

  @override
  String get commonBrowse => '浏览…';

  @override
  String get commonAbout => '关于';

  @override
  String get commonLater => '稍后';

  @override
  String get commonShowContent => '显示内容';

  @override
  String get commonHideContent => '隐藏内容';

  @override
  String get commonShowPassword => '显示密码';

  @override
  String get commonHidePassword => '隐藏密码';

  @override
  String get commonEnabled => '已开启';

  @override
  String get commonDisabled => '已关闭';

  @override
  String get commonForcedOn => '已强制开启';

  @override
  String get commonNotForced => '未强制';

  @override
  String get commonOnline => '在线';

  @override
  String get commonOffline => '离线';

  @override
  String get langTitle => '选择语言';

  @override
  String get langSubtitle => '您可以随时在顶部栏切换语言';

  @override
  String get langContinue => '继续';

  @override
  String get langNameZh => '简体中文';

  @override
  String get langNameEn => 'English';

  @override
  String get langSwitchTooltip => '切换语言';

  @override
  String get langShortZh => '中文';

  @override
  String get langShortEn => 'EN';

  @override
  String get errOperationFailed => '操作失败，请检查网络连接或服务器配置';

  @override
  String get errTimeout => '连接或命令执行超时，请检查服务器 IP、SSH 端口及网络代理设置';

  @override
  String get errSshAuthFailed => 'SSH 认证失败，请检查用户名、密码或私钥是否正确';

  @override
  String get errSshAuthAborted => '已取消连接（主机指纹未确认或认证中止）';

  @override
  String get errSshHostKeyFailed => '服务器 SSH 主机密钥校验未通过，连接已中止';

  @override
  String get errSshChannelOpenFailed => '无法打开远程 SSH 会话通道，请稍后重试';

  @override
  String get errSocketRefused => '连接被拒绝，请确认服务器 SSH 服务已启动且端口号正确';

  @override
  String get errSocketTimedOut => '连接服务器超时，请检查防火墙或本地代理（如 TUN 模式）是否拦截了 SSH 端口';

  @override
  String get errSocketHostLookup => '无法解析服务器域名或地址，请检查输入是否正确';

  @override
  String get errSocketGeneric => '网络连接异常，无法通过 SSH 连接到服务器';

  @override
  String get errFileSystem => '本地文件读写失败，请检查文件路径和访问权限';

  @override
  String get errInvalidFormat => '密钥或返回数据格式无效，请检查私钥内容或服务端目录';

  @override
  String errReadSecretFailed(String detail) {
    return '从系统凭据管理器读取已保存的 SSH 凭据失败：$detail';
  }

  @override
  String errWriteSecretFailed(String detail) {
    return '保存 SSH 凭据到系统凭据管理器失败：$detail';
  }

  @override
  String errDeleteSecretFailed(String detail) {
    return '从系统凭据管理器清除 SSH 凭据失败，请手动检查凭据管理器：$detail';
  }

  @override
  String errLoadKnownHostsFailed(String detail) {
    return '无法读取系统安全存储中的 SSH 主机指纹列表：$detail';
  }

  @override
  String errMigrateKnownHostsFailed(String detail) {
    return '迁移 SSH 主机指纹至系统安全存储失败：$detail';
  }

  @override
  String get errKnownHostsNotObject => 'known_hosts 根节点不是 JSON 对象';

  @override
  String errKnownHostsCorrupted(String detail) {
    return '系统安全存储中的 SSH 主机指纹数据已损坏，已拒绝自动降级信任，请排查凭据管理器：$detail';
  }

  @override
  String errSaveKnownHostsFailed(String detail) {
    return '无法将 SSH 主机指纹安全保存到系统凭据管理器，已拒绝明文回退，请检查系统凭据管理器服务状态：$detail';
  }

  @override
  String get sshInvalidAppDir => '服务端部署目录必须为规范绝对路径（不可含 . / ..、// 或末尾斜杠）';

  @override
  String get sshInvalidServiceName => 'systemd 服务名格式不合法或包含不支持的字符';

  @override
  String get sshSelectPrivateKey => '请选择本地 SSH 私钥文件';

  @override
  String get sshPrivateKeyNotFound => '指定的 SSH 私钥文件不存在';

  @override
  String get sshEnterPassword => '请输入 SSH 登录密码';

  @override
  String get sshKnownHostEntryCorrupted =>
      '本地已知主机指纹记录已损坏，为防止中间人攻击已拒绝连接，请核实后重置主机指纹';

  @override
  String get sshDisconnected => 'SSH 连接已断开';

  @override
  String sshInitialLogsFailed(String detail) {
    return '初始读取服务日志失败：$detail';
  }

  @override
  String get sshNotConnected => '当前未连接到服务器，请先建立 SSH 连接';

  @override
  String get sshNoProfileSelected => '尚未选择服务器配置';

  @override
  String get sshVenvNotFound => '未找到服务端 Python 虚拟环境，请确认部署路径是否正确';

  @override
  String sshRemoteExecFailed(String detail) {
    return '远程执行失败：$detail';
  }

  @override
  String sshRemoteNoOutput(String exitCode) {
    return '远程服务器未返回结果（退出码 $exitCode）';
  }

  @override
  String get sshRemoteInvalidResponse => '远程管理脚本返回格式异常';

  @override
  String get sshServerRejectedRequest => '服务端拒绝了该管理请求';

  @override
  String get sshUnsupportedServiceAction => '不支持的服务控制动作';

  @override
  String get sshSudoPasswordRequired =>
      '当前 SSH 账号无免密 sudo 权限，请使用 root 账号或配置免密 systemctl 权限';

  @override
  String get sshServiceOpFailed => '服务操作失败';

  @override
  String sshServiceOpFailedDetail(String detail) {
    return '服务操作失败：$detail';
  }

  @override
  String sshReadLogsFailed(String detail) {
    return '无法读取日志：$detail';
  }

  @override
  String get sshNoLogsOutput => '（暂无服务日志输出）';

  @override
  String get sshBackupPermissionDenied =>
      '当前非 root SSH 账号无权向服务端 data/.backups 目录写入备份，请使用 root 或赋予该账号 chat 组写权限';

  @override
  String get sshBackupInvalidPath => '生成远程数据库快照失败（路径校验未通过）';

  @override
  String get sshRemoteInvalidUsername => '用户名格式无效（需为 1~64 位且不能包含空白或控制字符）';

  @override
  String get sshRemoteMissingParams => '缺少管理请求参数';

  @override
  String get sshRemoteDecodeFailed => '管理请求参数解码失败';

  @override
  String sshRemoteAppDirNotFound(String appDir) {
    return '未在 $appDir 找到服务端程序目录，请检查部署路径';
  }

  @override
  String get sshRemotePasswordTooShort => '密码长度至少需要 8 位';

  @override
  String get sshRemoteNewPasswordTooShort => '新密码长度至少需要 8 位';

  @override
  String sshRemoteUserExists(String username) {
    return '用户 $username 已存在';
  }

  @override
  String sshRemoteUserNotFound(String username) {
    return '用户 $username 不存在';
  }

  @override
  String get sshRemoteGroupNotFound => '该群组不存在或已被解散';

  @override
  String sshRemoteUnknownAction(String action) {
    return '未知管理操作: $action';
  }

  @override
  String sshRemoteServerError(String detail) {
    return '服务端执行异常: $detail';
  }

  @override
  String sshRemoteUptimeDays(String days, String hours, String mins) {
    return '$days 天 $hours 小时 $mins 分钟';
  }

  @override
  String sshRemoteUptimeHours(String hours, String mins) {
    return '$hours 小时 $mins 分钟';
  }

  @override
  String sshRemoteUptimeMins(String mins) {
    return '$mins 分钟';
  }

  @override
  String get updateGitHubUnavailable => 'GitHub 服务暂时不可用，请稍后再试';

  @override
  String get updateFetchFailed => '获取版本更新信息失败，请稍后重试';

  @override
  String get updateFormatError => '版本信息格式异常，请稍后重试';

  @override
  String get updateTimeout => '连接 GitHub 检查更新超时，请稍后重试';

  @override
  String get updateTlsFailed => '连接 GitHub 安全校验失败，请检查网络环境';

  @override
  String get updateNetworkFailed => '无法连接 GitHub 检查更新，请检查网络连接';

  @override
  String get updateParseFailed => '解析版本更新信息失败，请稍后重试';

  @override
  String get updateCheckFailed => '检查更新失败，请稍后重试';

  @override
  String get updateRateLimited => '检查更新过于频繁，请稍后再试';

  @override
  String updateNewVersionTitle(String version) {
    return '发现新版本 v$version';
  }

  @override
  String updateVersionCompare(String current, String latest) {
    return '当前版本：v$current  ->  最新正式版：v$latest';
  }

  @override
  String updateVersionCompareWithDate(
    String current,
    String latest,
    String date,
  ) {
    return '当前版本：v$current  ->  最新正式版：v$latest（$date）';
  }

  @override
  String get updateDefaultReleaseNotes =>
      '请前往 GitHub Release 页面查看详情并下载 qivern-admin-windows.zip。';

  @override
  String get updateLinkCopied => '已复制下载页面链接到剪贴板';

  @override
  String get updateCopyLink => '复制链接';

  @override
  String get updateGoDownload => '前往下载';

  @override
  String get updateUntrustedUrlBlocked => '已拦截不受信任的更新下载链接';

  @override
  String get updateBrowserFallbackCopied => '无法直接打开浏览器，已将下载链接复制到剪贴板';

  @override
  String get updateOnlyLatestHint => '仅检查 GitHub 最新正式版（Latest），排除草稿版本';

  @override
  String get updateAutoCheckEnabled => '已开启每次启动自动检查更新';

  @override
  String get updateAutoCheckDisabled => '已关闭启动自动检查更新';

  @override
  String get updateCheckingStatus => '正在连接 GitHub 检查最新正式版…';

  @override
  String updateFoundSubtitle(String version) {
    return '发现新版本 v$version，点击查看详情';
  }

  @override
  String updateUpToDate(String version) {
    return '当前已是最新版本（v$version）';
  }

  @override
  String get updateSectionAppInfo => '应用信息';

  @override
  String get updateAppNameLabel => '应用名称';

  @override
  String get updateVersionLabel => '版本号';

  @override
  String get updateCopyrightLabel => '版权所有';

  @override
  String get updateSectionUpdates => '版本更新';

  @override
  String get updateAutoCheckTitle => '每次启动应用自动检查更新';

  @override
  String get updateAutoCheckSubtitle => '每次打开应用时自动检查 GitHub 最新正式版，有新版本时弹窗提醒';

  @override
  String get updateCheckAction => '检查更新';

  @override
  String get connectPrivateKeyFilterLabel => 'SSH 私钥文件';

  @override
  String get connectHostKeyChangedTitle => '警告：服务器 SSH 指纹已变化';

  @override
  String get connectHostKeyConfirmTitle => '确认服务器 SSH 主机指纹';

  @override
  String connectHostKeyChangedBody(String host, int port) {
    return '服务器 $host:$port 返回的主机密钥与上次记录不一致！除非你确认重装过服务器系统或更换过 SSH 密钥，否则可能存在中间人攻击风险。';
  }

  @override
  String connectHostKeyFirstBody(String host, int port) {
    return '首次连接到 $host:$port，请核对该服务器的 SSH 主机密钥指纹：';
  }

  @override
  String connectHostKeyType(String keyType) {
    return '密钥类型：$keyType';
  }

  @override
  String get connectHostKeyVerifyMd5Hint =>
      '核对提示：可在服务器执行 ssh-keygen -E md5 -lf /etc/ssh/ssh_host_*.pub 核对该 MD5 指纹。';

  @override
  String get connectHostKeyVerifySha256Hint =>
      '核对提示：可在服务器执行 ssh-keygen -lf /etc/ssh/ssh_host_*.pub 核对该 SHA256 指纹。';

  @override
  String get connectHostKeyPreviousLabel => '此前保存的算法与指纹：';

  @override
  String get connectHostKeyDisconnect => '断开并取消';

  @override
  String get connectHostKeyUpdateContinue => '确认更新指纹并继续';

  @override
  String get connectHostKeyTrustConnect => '信任并连接';

  @override
  String get connectErrHostEmpty => '请输入服务器 IP 或域名';

  @override
  String get connectErrPortRange => 'SSH 端口需在 1 ~ 65535 之间';

  @override
  String get connectErrUsernameEmpty => '请输入 SSH 登录用户名（如 root）';

  @override
  String get connectErrAppDirInvalid => '服务端部署目录需为绝对路径（默认 /opt/chat）';

  @override
  String get connectErrServiceEmpty => '请输入 systemd 服务名称（默认 chat）';

  @override
  String get connectSidebarBrand => 'Qivern 服务器管理';

  @override
  String get connectNewServer => '新建服务器连接';

  @override
  String get connectEmptyProfiles => '暂无已保存的服务器\n连接成功后将自动保存在此处';

  @override
  String get connectRemoveProfileTooltip => '移除保存的配置';

  @override
  String connectAboutSubtitle(String version) {
    return 'v$version · 检查更新';
  }

  @override
  String get connectSidebarFooter => '通过加密 SSH 通道直连管理，无需暴露公网后台端口';

  @override
  String get connectFormTitle => 'SSH 远程连接配置';

  @override
  String get connectFormSubtitle =>
      '连接部署了 Qivern 聊天服务端的 Linux 服务器（Debian / Ubuntu）';

  @override
  String get connectRemarkLabel => '备注名称（可选）';

  @override
  String get connectRemarkHint => '例如：主服务器';

  @override
  String get connectHostLabel => '服务器 IP 或域名';

  @override
  String get connectHostHint => '例如：203.0.113.10 或 chat.example.com';

  @override
  String get connectPortLabel => 'SSH 端口';

  @override
  String get connectUsernameLabel => 'SSH 用户名';

  @override
  String get connectAuthPassword => '密码认证';

  @override
  String get connectAuthPrivateKey => 'SSH 私钥文件';

  @override
  String get connectPrivateKeyPathLabel => '私钥文件路径（OpenSSH / PEM）';

  @override
  String get connectPasswordLabel => 'SSH 登录密码';

  @override
  String get connectPassphraseLabel => '私钥口令 Passphrase（无口令可留空）';

  @override
  String get connectRememberSecret => '在 Windows 凭据管理器中安全记住密码';

  @override
  String get connectPathSettings => '路径设置';

  @override
  String get connectAppDirLabel => '服务端部署目录';

  @override
  String get connectServiceNameLabel => 'systemd 服务名';

  @override
  String get connectConnectingBtn => '正在连接并加载数据…';

  @override
  String get connectConnectBtn => '连接服务器';

  @override
  String get usersErrUsernameEmpty => '请输入用户名';

  @override
  String get usersErrPasswordTooShort => '密码长度至少需要 8 位';

  @override
  String get usersCreateFailed => '创建账号失败';

  @override
  String get usersCreateTitle => '创建服务器新账号';

  @override
  String get usersUsernameLabel => '用户名';

  @override
  String get usersUsernameHint => '例如：alice';

  @override
  String get usersPasswordLabel => '登录密码（至少 8 位）';

  @override
  String get usersGenPasswordTooltip => '随机生成 14 位强密码';

  @override
  String get usersCreateConfirm => '创建账号';

  @override
  String get usersCreateSuccessTitle => '账号创建成功';

  @override
  String usersCredentialsText(String username, String password) {
    return '用户名：$username\n密码：$password';
  }

  @override
  String get usersCredentialsCopied => '已复制新账号凭据到剪贴板';

  @override
  String get usersCopyCredentials => '复制账号密码';

  @override
  String get usersErrNewPasswordTooShort => '新密码长度至少需要 8 位';

  @override
  String get usersResetPasswordFailed => '重置密码失败';

  @override
  String usersResetPasswordTitle(String username) {
    return '重置密码：$username';
  }

  @override
  String get usersNewPasswordLabel => '新登录密码（至少 8 位）';

  @override
  String get usersRevokeOnReset => '同时吊销该账号现有登录令牌并强制踢下线';

  @override
  String get usersResetConfirm => '确认重置';

  @override
  String usersResetSuccess(String username) {
    return '已重置 $username 的密码';
  }

  @override
  String get usersCopyNewPassword => '复制新密码';

  @override
  String usersKickTitle(String username) {
    return '强制下线：$username';
  }

  @override
  String usersKickBody(String username) {
    return '将立即向服务端投递断开连接指令，终止「$username」当前的在线连接。';
  }

  @override
  String usersKickRevokeTokens(int count) {
    return '同时吊销全部有效登录令牌（共 $count 个，需重新输入密码登录）';
  }

  @override
  String get usersKickConfirm => '确认踢下线';

  @override
  String usersKickSuccess(String username) {
    return '已向 $username 发送强制下线指令';
  }

  @override
  String get usersKickFailed => '强制下线失败';

  @override
  String usersDeleteTitle(String username) {
    return '删除账号：$username';
  }

  @override
  String usersDeleteBody(String username) {
    return '确认彻底删除用户「$username」吗？\n\n此操作不可撤销，服务端将自动：\n• 吊销该账号全部会话并断开在线连接\n• 清理该账号的公钥包、未投递离线密文与上传的加密附件\n• 将其从所有已加入的群聊中移除';
  }

  @override
  String get usersDeleteConfirm => '确认彻底删除';

  @override
  String usersDeleteSuccess(String username) {
    return '账号 $username 已删除';
  }

  @override
  String get usersDeleteFailed => '删除账号失败';

  @override
  String get usersScreenSecFailed => '更新用户屏幕保护策略失败';

  @override
  String usersScreenSecTitle(String username) {
    return '单用户屏幕保护：$username';
  }

  @override
  String get usersScreenSecDesc =>
      '仅对该账号生效，与服务器全局强制开关按逻辑或叠加（任一开启即生效）；保存后约 2 秒内自动推送至该用户在线客户端。';

  @override
  String get usersForceScreenshotTitle => '单独强制禁止截屏';

  @override
  String get usersForceScreenshotGlobalHint => '当前服务器已全局强制禁止截屏（此项关闭后仍受全局策略约束）';

  @override
  String get usersForceScreenshotUserHint => '开启后该用户无法在客户端设置中自行关闭禁止截屏';

  @override
  String get usersForceRecordingTitle => '单独强制禁止录屏';

  @override
  String get usersForceRecordingGlobalHint => '当前服务器已全局强制禁止录屏（此项关闭后仍受全局策略约束）';

  @override
  String get usersForceRecordingUserHint => '开启后该用户无法在客户端设置中自行关闭禁止录屏';

  @override
  String get usersSaveAndPush => '保存并推送';

  @override
  String usersScreenSecUpdated(String username) {
    return '已更新 $username 的单独屏幕保护策略，在线客户端将在约 2 秒内同步生效';
  }

  @override
  String usersLegacyServerNotice(String appDir) {
    return '提示：检测到远程服务器上的 $appDir 仍为旧版服务端代码，账号增删改密仍可正常写入数据库，但实时在线状态与免重启开关推送需将最新 server/ 目录更新至服务器后生效。';
  }

  @override
  String get usersStatTotal => '总注册账号';

  @override
  String get usersStatOnline => '当前实时在线';

  @override
  String get usersStatOnlineLiveSub => 'WebSocket 活跃连接';

  @override
  String get usersStatOnlineLegacySub => '需升级服务端以精确统计';

  @override
  String get usersStatSessions => '有效登录会话';

  @override
  String get usersStatSessionsSub => '30 天有效期内令牌';

  @override
  String get usersStatKeys => '已上传公钥账号';

  @override
  String get usersStatKeysSub => '首次登录客户端后自动上传';

  @override
  String get usersSearchHint => '搜索用户名…';

  @override
  String get usersCreateBtn => '创建新账号';

  @override
  String get usersEmptyList => '服务器暂无账号，请点击右上角创建';

  @override
  String get usersNoSearchMatch => '无匹配的用户名';

  @override
  String usersMetaCreated(int id, String createdAt) {
    return 'ID: $id · 创建于 $createdAt';
  }

  @override
  String usersMetaCreatedOnline(int id, String createdAt, String onlineSince) {
    return 'ID: $id · 创建于 $createdAt · 上线于 $onlineSince';
  }

  @override
  String get usersKeysReady => '公钥已就绪';

  @override
  String get usersKeysNotInit => '未初始化公钥';

  @override
  String usersSessionPendingChip(int sessions, int pending) {
    return '会话 $sessions · 待收离线 $pending';
  }

  @override
  String get usersChipForceScreenshot => '强制禁截屏';

  @override
  String get usersChipForceRecording => '强制禁录屏';

  @override
  String get usersActionScreenSec => '屏幕保护';

  @override
  String get usersActionResetPwd => '重置密码';

  @override
  String get usersActionKick => '踢下线';

  @override
  String get usersActionDeleteTooltip => '删除该账号';

  @override
  String get policyUpdated => '服务器功能开关已更新，在线客户端将在约 2 秒内自动同步生效';

  @override
  String get policyUpdateFailed => '更新功能开关失败';

  @override
  String get policyTitle => '客户端人员与在线状态策略';

  @override
  String get policySubtitle =>
      '两项功能完全独立设置，修改后运行中的服务端会在约 2 秒内通过 WebSocket 自动同步给所有在线客户端，无需重启服务。';

  @override
  String get policyShowUsersTitle => '显示服务器内人员列表 (show_users)';

  @override
  String get policyShowUsersDesc =>
      '开启：客户端主页显示「服务器成员」入口，新建单聊、创建群聊及群内邀请时可直接点选成员。\n关闭：服务端禁用 /api/users 接口（返回 403），用户只能通过手动输入对方准确用户名发起会话。';

  @override
  String get policyShowOnlineTitle => '显示在线状态 (show_online)';

  @override
  String get policyShowOnlineDesc =>
      '开启：客户端在单聊头像、聊天页顶部、群成员列表中实时展示在线/离线状态（即使关闭上方成员列表，已知联系人与同群成员仍可正常看到在线状态）。\n关闭：服务端停止推送一切 presence 上下线帧，所有客户端界面隐藏在线圆点与在线人数统计。';

  @override
  String get policyForceScreenshotTitle => '强制禁止截屏 (force_prevent_screenshot)';

  @override
  String get policyForceScreenshotDesc =>
      '开启：强制本服务器下的所有客户端（Android / iOS / Windows）开启禁止截屏保护，用户无法在设置中手动关闭，除非更换其他服务器。\n关闭：由各客户端用户在「设置 → 安全 → 屏幕隐私保护」中自行决定是否允许截屏。';

  @override
  String get policyForceRecordingTitle =>
      '强制禁止录屏 (force_prevent_screen_recording)';

  @override
  String get policyForceRecordingDesc =>
      '开启：强制本服务器下的所有客户端（Android / iOS / Windows）开启禁止录屏保护，用户无法在设置中手动关闭，除非更换其他服务器。\n关闭：由各客户端用户在「设置 → 安全 → 屏幕隐私保护」中自行决定是否允许录屏。';

  @override
  String get policyMatrixBothOn =>
      '当前策略：客户端可查看服务器完整成员目录并直接发起聊天，同时在成员列表、单聊与群聊中实时展示在线/离线状态。';

  @override
  String get policyMatrixUsersOnly =>
      '当前策略：客户端可查看服务器成员目录并快捷选人发起单聊/群聊，但隐藏一切在线圆点、在线人数与上下线状态。';

  @override
  String get policyMatrixOnlineOnly =>
      '当前策略：客户端隐藏「服务器成员」入口且禁止拉取全服用户名单（防枚举），但对用户已知的单聊联系人与同群成员仍实时显示在线状态。';

  @override
  String get policyMatrixBothOff =>
      '当前策略：最高隐私模式——既不公开服务器成员列表，也不向任何客户端展示在线/离线状态。';

  @override
  String groupsDissolveTitle(String name) {
    return '解散群聊：$name';
  }

  @override
  String groupsDissolveBody(String name, int count) {
    return '确认强制解散群聊「$name」（共 $count 位成员）吗？\n解散后将清空该群尚未投递的离线密文，并通知在线成员移除该群聊。';
  }

  @override
  String get groupsDissolveConfirm => '确认解散';

  @override
  String groupsDissolveSuccess(String name) {
    return '已解散群聊「$name」';
  }

  @override
  String get groupsDissolveFailed => '解散群聊失败';

  @override
  String get groupsCleanupTitle => '高级暂存队列清理';

  @override
  String get groupsCleanupDesc => '除了清理超过 7 天的过期记录外，你还可以强制清空尚未送达的暂存数据：';

  @override
  String get groupsCleanupAllPending => '清空全部未送达的离线消息密文';

  @override
  String get groupsCleanupAllAttachments => '清空全部暂存的加密视频与文件附件';

  @override
  String get groupsCleanupExecute => '执行清理';

  @override
  String groupsCleanupSummary(
    String sessions,
    String pending,
    String attachments,
    String orphans,
  ) {
    return '清理完成：过期会话 $sessions 条，离线密文 $pending 条，加密附件 $attachments 个，残留附件文件 $orphans 个';
  }

  @override
  String get groupsCleanupFailed => '清理失败';

  @override
  String get groupsStatDbSize => 'SQLite 数据库体积';

  @override
  String get groupsStatPending => '待投递离线密文';

  @override
  String groupsStatPendingValue(int count) {
    return '$count 条';
  }

  @override
  String groupsStatPendingSub(String size) {
    return '占用 $size（送达 ACK 后自动删除）';
  }

  @override
  String get groupsStatAttachments => '加密附件暂存';

  @override
  String groupsStatAttachmentsValue(int count) {
    return '$count 个文件';
  }

  @override
  String groupsStatAttachmentsSub(String size) {
    return '磁盘占用 $size（最长保留 7 天）';
  }

  @override
  String get groupsStatSessions => '登录令牌表记录';

  @override
  String groupsStatSessionsValue(int count) {
    return '$count 条';
  }

  @override
  String groupsStatSessionsSub(int expired) {
    return '其中已过期 $expired 条';
  }

  @override
  String get groupsBtnQuickCleanup => '一键清理过期缓存与孤立文件';

  @override
  String get groupsBtnDeepCleanup => '高级暂存队列清理…';

  @override
  String groupsListHeader(int count) {
    return '服务器群聊列表（共 $count 个）';
  }

  @override
  String get groupsEmpty => '当前服务器暂无任何群组';

  @override
  String groupsMemberCount(int count) {
    return '($count 人)';
  }

  @override
  String groupsMetaLine(
    String id,
    String creator,
    String createdAt,
    int pending,
  ) {
    return '群 ID: $id · 创建者: $creator · 创建于 $createdAt · 待投递群密文: $pending 条';
  }

  @override
  String get groupsDissolveBtn => '解散群聊';

  @override
  String get dashServiceActionRestart => '重启';

  @override
  String get dashServiceActionStart => '启动';

  @override
  String get dashServiceActionStop => '停止';

  @override
  String dashConfirmServiceTitle(String action, String target) {
    return '确认$action服务 ($target)？';
  }

  @override
  String get dashConfirmStopBody => '停止服务后所有聊天客户端将断开连接且无法收发消息，直到再次启动服务。';

  @override
  String get dashConfirmRestartBody =>
      '重启服务将短暂断开当前在线的 WebSocket 连接（客户端会在数秒内自动重连）。';

  @override
  String dashConfirmServiceBtn(String action) {
    return '确认$action';
  }

  @override
  String dashServiceSuccess(String action, String target) {
    return '已成功$action服务：$target';
  }

  @override
  String dashServiceFailed(String action) {
    return '$action服务失败';
  }

  @override
  String get dashStatHostOs => '主机与系统';

  @override
  String get dashStatUptimeLoad => '系统运行时长与负载';

  @override
  String dashStatLoadAvg(String load) {
    return 'Load Average: $load';
  }

  @override
  String dashStatMemory(String percent) {
    return '内存占用 ($percent%)';
  }

  @override
  String dashStatMemorySub(String total) {
    return '总内存 $total';
  }

  @override
  String dashStatDisk(String percent) {
    return '磁盘占用 ($percent%)';
  }

  @override
  String dashStatDiskSub(String total) {
    return '总空间 $total';
  }

  @override
  String get dashSystemdTitle => 'systemd 服务状态与控制';

  @override
  String dashChatServiceLine(String unit, String status) {
    return '聊天后端服务 ($unit)：$status';
  }

  @override
  String dashServiceSince(String since) {
    return '启动时间：$since';
  }

  @override
  String dashNginxServiceLine(String status) {
    return '反向代理服务 (nginx.service)：$status';
  }

  @override
  String get dashRestartNginx => '重启 Nginx';

  @override
  String get dashChatRunning => '聊天服务运行中';

  @override
  String get dashChatStopped => '聊天服务未运行';

  @override
  String get dashAutoRefresh => '自动刷新';

  @override
  String get dashRefreshAllTooltip => '立即刷新全部数据';

  @override
  String get dashRefreshFailed => '刷新失败';

  @override
  String get dashDisconnect => '断开连接';

  @override
  String get dashNavUsers => '账号管理';

  @override
  String get dashNavFeatures => '功能开关设置';

  @override
  String get dashNavGroupsStorage => '群聊与存储';

  @override
  String get dashNavOpsLogs => '服务运维与日志';

  @override
  String get backupFileFilterLabel => 'SQLite 数据库备份';

  @override
  String backupDownloadSuccess(String size, String path) {
    return '数据库备份下载成功（$size）：$path';
  }

  @override
  String get backupDownloadFailed => '备份下载数据库失败';

  @override
  String get backupCardTitle => '数据库在线备份下载';

  @override
  String get backupCardDesc =>
      '通过 SQLite Online Backup API 在不中断聊天服务的情况下生成一致性快照，并经 SFTP 加密下载到本机（服务端不存储明文聊天记录，仅包含账号、公钥包、群关系与未投递密文）。';

  @override
  String get backupDownloadBtn => '一键备份并下载 chat.db';

  @override
  String logsHeader(String service) {
    return '服务运行日志 (journalctl -u $service)';
  }

  @override
  String logsLinesLabel(int count) {
    return '$count 行';
  }

  @override
  String get logsRefreshBtn => '刷新日志';

  @override
  String get logsCopied => '已复制全部日志到剪贴板';
}
