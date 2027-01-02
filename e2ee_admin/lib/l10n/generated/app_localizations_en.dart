// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get commonCancel => 'Cancel';

  @override
  String get commonClose => 'Close';

  @override
  String get commonDone => 'Done';

  @override
  String get commonCopy => 'Copy';

  @override
  String get commonBrowse => 'Browse…';

  @override
  String get commonAbout => 'About';

  @override
  String get commonLater => 'Later';

  @override
  String get commonShowContent => 'Show';

  @override
  String get commonHideContent => 'Hide';

  @override
  String get commonShowPassword => 'Show password';

  @override
  String get commonHidePassword => 'Hide password';

  @override
  String get commonEnabled => 'Enabled';

  @override
  String get commonDisabled => 'Disabled';

  @override
  String get commonForcedOn => 'Enforced';

  @override
  String get commonNotForced => 'Not enforced';

  @override
  String get commonOnline => 'Online';

  @override
  String get commonOffline => 'Offline';

  @override
  String get langTitle => 'Choose Your Language';

  @override
  String get langSubtitle =>
      'You can switch languages anytime from the top bar';

  @override
  String get langContinue => 'Continue';

  @override
  String get langNameZh => '简体中文';

  @override
  String get langNameEn => 'English';

  @override
  String get langSwitchTooltip => 'Switch language';

  @override
  String get langShortZh => '中文';

  @override
  String get langShortEn => 'EN';

  @override
  String get errOperationFailed =>
      'Operation failed. Please check your network connection or server configuration.';

  @override
  String get errTimeout =>
      'Connection or command timed out. Please check the server IP, SSH port, and proxy settings.';

  @override
  String get errSshAuthFailed =>
      'SSH authentication failed. Please check your username, password, or private key.';

  @override
  String get errSshAuthAborted =>
      'Connection cancelled (host fingerprint not confirmed or authentication aborted).';

  @override
  String get errSshHostKeyFailed =>
      'Server SSH host key verification failed. Connection aborted.';

  @override
  String get errSshChannelOpenFailed =>
      'Unable to open remote SSH session channel. Please try again later.';

  @override
  String get errSocketRefused =>
      'Connection refused. Please confirm the server SSH service is running and the port is correct.';

  @override
  String get errSocketTimedOut =>
      'Connection to server timed out. Please check whether a firewall or local proxy (such as TUN mode) is blocking the SSH port.';

  @override
  String get errSocketHostLookup =>
      'Unable to resolve server hostname or address. Please check your input.';

  @override
  String get errSocketGeneric =>
      'Network error. Unable to connect to the server via SSH.';

  @override
  String get errFileSystem =>
      'Local file read/write failed. Please check the file path and permissions.';

  @override
  String get errInvalidFormat =>
      'Invalid key or response format. Please check the private key or server directory.';

  @override
  String errReadSecretFailed(String detail) {
    return 'Failed to read saved SSH credentials from the system credential store: $detail';
  }

  @override
  String errWriteSecretFailed(String detail) {
    return 'Failed to save SSH credentials to the system credential store: $detail';
  }

  @override
  String errDeleteSecretFailed(String detail) {
    return 'Failed to remove SSH credentials from the system credential store. Please check Credential Manager manually: $detail';
  }

  @override
  String errLoadKnownHostsFailed(String detail) {
    return 'Unable to read SSH host fingerprints from secure storage: $detail';
  }

  @override
  String errMigrateKnownHostsFailed(String detail) {
    return 'Failed to migrate SSH host fingerprints to secure storage: $detail';
  }

  @override
  String get errKnownHostsNotObject => 'known_hosts root is not a JSON object';

  @override
  String errKnownHostsCorrupted(String detail) {
    return 'SSH host fingerprint data in secure storage is corrupted. Automatic downgrade to trust-on-first-use was rejected; please inspect Credential Manager: $detail';
  }

  @override
  String errSaveKnownHostsFailed(String detail) {
    return 'Unable to securely save SSH host fingerprint to Credential Manager. Plaintext fallback was rejected; please check the Windows Credential Manager service: $detail';
  }

  @override
  String get sshInvalidAppDir =>
      'Server deployment directory must be a canonical absolute path (no . / .., //, or trailing slash).';

  @override
  String get sshInvalidServiceName =>
      'Invalid systemd service name or unsupported characters.';

  @override
  String get sshSelectPrivateKey =>
      'Please select a local SSH private key file.';

  @override
  String get sshPrivateKeyNotFound =>
      'The specified SSH private key file does not exist.';

  @override
  String get sshEnterPassword => 'Please enter the SSH login password.';

  @override
  String get sshKnownHostEntryCorrupted =>
      'Local known-host fingerprint record is corrupted. Connection was rejected to prevent MITM attacks; please verify and reset the host fingerprint.';

  @override
  String get sshDisconnected => 'SSH connection closed';

  @override
  String sshInitialLogsFailed(String detail) {
    return 'Failed to fetch initial service logs: $detail';
  }

  @override
  String get sshNotConnected =>
      'Not connected to a server. Please establish an SSH connection first.';

  @override
  String get sshNoProfileSelected => 'No server profile selected.';

  @override
  String get sshVenvNotFound =>
      'Server Python virtual environment not found. Please verify the deployment directory.';

  @override
  String sshRemoteExecFailed(String detail) {
    return 'Remote execution failed: $detail';
  }

  @override
  String sshRemoteNoOutput(String exitCode) {
    return 'Remote server returned no output (exit code $exitCode).';
  }

  @override
  String get sshRemoteInvalidResponse =>
      'Remote management script returned an invalid response.';

  @override
  String get sshServerRejectedRequest =>
      'Server rejected the management request.';

  @override
  String get sshUnsupportedServiceAction =>
      'Unsupported service control action.';

  @override
  String get sshSudoPasswordRequired =>
      'The current SSH account does not have passwordless sudo privileges. Please use root or configure passwordless systemctl.';

  @override
  String get sshServiceOpFailed => 'Service operation failed';

  @override
  String sshServiceOpFailedDetail(String detail) {
    return 'Service operation failed: $detail';
  }

  @override
  String sshReadLogsFailed(String detail) {
    return 'Unable to read logs: $detail';
  }

  @override
  String get sshNoLogsOutput => '(No service log output)';

  @override
  String get sshBackupPermissionDenied =>
      'This non-root SSH account lacks permission to write backups to data/.backups on the server. Use root or grant the account chat group write access.';

  @override
  String get sshBackupInvalidPath =>
      'Failed to create remote database snapshot (path validation failed).';

  @override
  String get sshRemoteInvalidUsername =>
      'Invalid username format (must be 1–64 characters with no whitespace or control characters).';

  @override
  String get sshRemoteMissingParams => 'Missing management request parameters.';

  @override
  String get sshRemoteDecodeFailed =>
      'Failed to decode management request parameters.';

  @override
  String sshRemoteAppDirNotFound(String appDir) {
    return 'Server application directory not found at $appDir. Please check the deployment path.';
  }

  @override
  String get sshRemotePasswordTooShort =>
      'Password must be at least 8 characters long.';

  @override
  String get sshRemoteNewPasswordTooShort =>
      'New password must be at least 8 characters long.';

  @override
  String sshRemoteUserExists(String username) {
    return 'User $username already exists.';
  }

  @override
  String sshRemoteUserNotFound(String username) {
    return 'User $username does not exist.';
  }

  @override
  String get sshRemoteGroupNotFound =>
      'This group does not exist or has already been dissolved.';

  @override
  String sshRemoteUnknownAction(String action) {
    return 'Unknown management action: $action';
  }

  @override
  String sshRemoteServerError(String detail) {
    return 'Server execution error: $detail';
  }

  @override
  String sshRemoteUptimeDays(String days, String hours, String mins) {
    return '${days}d ${hours}h ${mins}m';
  }

  @override
  String sshRemoteUptimeHours(String hours, String mins) {
    return '${hours}h ${mins}m';
  }

  @override
  String sshRemoteUptimeMins(String mins) {
    return '${mins}m';
  }

  @override
  String get updateGitHubUnavailable =>
      'GitHub service is temporarily unavailable. Please try again later.';

  @override
  String get updateFetchFailed =>
      'Failed to fetch update information. Please try again later.';

  @override
  String get updateFormatError =>
      'Invalid version information format. Please try again later.';

  @override
  String get updateTimeout =>
      'Timed out connecting to GitHub to check for updates. Please try again later.';

  @override
  String get updateTlsFailed =>
      'TLS security verification failed while connecting to GitHub. Please check your network.';

  @override
  String get updateNetworkFailed =>
      'Unable to connect to GitHub to check for updates. Please check your network connection.';

  @override
  String get updateParseFailed =>
      'Failed to parse update information. Please try again later.';

  @override
  String get updateCheckFailed =>
      'Update check failed. Please try again later.';

  @override
  String get updateRateLimited =>
      'Too many update checks. Please try again later.';

  @override
  String updateNewVersionTitle(String version) {
    return 'New version v$version available';
  }

  @override
  String updateVersionCompare(String current, String latest) {
    return 'Current: v$current  ->  Latest release: v$latest';
  }

  @override
  String updateVersionCompareWithDate(
    String current,
    String latest,
    String date,
  ) {
    return 'Current: v$current  ->  Latest release: v$latest ($date)';
  }

  @override
  String get updateDefaultReleaseNotes =>
      'Visit the GitHub Release page for details and to download qivern-admin-windows.zip.';

  @override
  String get updateLinkCopied => 'Download page link copied to clipboard';

  @override
  String get updateCopyLink => 'Copy link';

  @override
  String get updateGoDownload => 'Download';

  @override
  String get updateUntrustedUrlBlocked =>
      'Blocked untrusted update download link';

  @override
  String get updateBrowserFallbackCopied =>
      'Could not open browser directly; download link copied to clipboard';

  @override
  String get updateOnlyLatestHint =>
      'Checks GitHub Latest stable releases only (excludes drafts and pre-releases)';

  @override
  String get updateAutoCheckEnabled =>
      'Automatic update check on startup enabled';

  @override
  String get updateAutoCheckDisabled =>
      'Automatic update check on startup disabled';

  @override
  String get updateCheckingStatus =>
      'Connecting to GitHub to check for the latest release…';

  @override
  String updateFoundSubtitle(String version) {
    return 'New version v$version available — click for details';
  }

  @override
  String updateUpToDate(String version) {
    return 'You are up to date (v$version)';
  }

  @override
  String get updateSectionAppInfo => 'Application Info';

  @override
  String get updateAppNameLabel => 'Application Name';

  @override
  String get updateVersionLabel => 'Version';

  @override
  String get updateCopyrightLabel => 'Copyright';

  @override
  String get updateSectionUpdates => 'Software Updates';

  @override
  String get updateAutoCheckTitle =>
      'Automatically check for updates on startup';

  @override
  String get updateAutoCheckSubtitle =>
      'Automatically check GitHub Latest releases on launch and notify when a new version is available';

  @override
  String get updateCheckAction => 'Check for Updates';

  @override
  String get connectPrivateKeyFilterLabel => 'SSH Private Key Files';

  @override
  String get connectHostKeyChangedTitle =>
      'Warning: Server SSH Fingerprint Changed';

  @override
  String get connectHostKeyConfirmTitle =>
      'Confirm Server SSH Host Fingerprint';

  @override
  String connectHostKeyChangedBody(String host, int port) {
    return 'The host key returned by $host:$port does not match the previously saved key! Unless you reinstalled the server or rotated its SSH keys, this may indicate a man-in-the-middle attack.';
  }

  @override
  String connectHostKeyFirstBody(String host, int port) {
    return 'Connecting to $host:$port for the first time. Please verify the server\'s SSH host key fingerprint:';
  }

  @override
  String connectHostKeyType(String keyType) {
    return 'Key type: $keyType';
  }

  @override
  String get connectHostKeyVerifyMd5Hint =>
      'Verification tip: run ssh-keygen -E md5 -lf /etc/ssh/ssh_host_*.pub on the server to verify this MD5 fingerprint.';

  @override
  String get connectHostKeyVerifySha256Hint =>
      'Verification tip: run ssh-keygen -lf /etc/ssh/ssh_host_*.pub on the server to verify this SHA256 fingerprint.';

  @override
  String get connectHostKeyPreviousLabel =>
      'Previously saved key type & fingerprint:';

  @override
  String get connectHostKeyDisconnect => 'Disconnect & Cancel';

  @override
  String get connectHostKeyUpdateContinue => 'Update Fingerprint & Continue';

  @override
  String get connectHostKeyTrustConnect => 'Trust & Connect';

  @override
  String get connectErrHostEmpty => 'Please enter the server IP or hostname.';

  @override
  String get connectErrPortRange => 'SSH port must be between 1 and 65535.';

  @override
  String get connectErrUsernameEmpty =>
      'Please enter the SSH username (e.g., root).';

  @override
  String get connectErrAppDirInvalid =>
      'Server deployment directory must be an absolute path (default /opt/chat).';

  @override
  String get connectErrServiceEmpty =>
      'Please enter the systemd service name (default chat).';

  @override
  String get connectSidebarBrand => 'Qivern Server Admin';

  @override
  String get connectNewServer => 'New Server Connection';

  @override
  String get connectEmptyProfiles =>
      'No saved servers yet\nServers are saved here automatically after connecting';

  @override
  String get connectRemoveProfileTooltip => 'Remove saved profile';

  @override
  String connectAboutSubtitle(String version) {
    return 'v$version · Check for updates';
  }

  @override
  String get connectSidebarFooter =>
      'Direct management over encrypted SSH — no public admin port required';

  @override
  String get connectFormTitle => 'SSH Remote Connection';

  @override
  String get connectFormSubtitle =>
      'Connect to a Linux server (Debian / Ubuntu) running the Qivern chat server';

  @override
  String get connectRemarkLabel => 'Display Name (optional)';

  @override
  String get connectRemarkHint => 'e.g. Primary Server';

  @override
  String get connectHostLabel => 'Server IP or Hostname';

  @override
  String get connectHostHint => 'e.g. 203.0.113.10 or chat.example.com';

  @override
  String get connectPortLabel => 'SSH Port';

  @override
  String get connectUsernameLabel => 'SSH Username';

  @override
  String get connectAuthPassword => 'Password';

  @override
  String get connectAuthPrivateKey => 'SSH Private Key';

  @override
  String get connectPrivateKeyPathLabel =>
      'Private Key File Path (OpenSSH / PEM)';

  @override
  String get connectPasswordLabel => 'SSH Login Password';

  @override
  String get connectPassphraseLabel => 'Key Passphrase (leave blank if none)';

  @override
  String get connectRememberSecret =>
      'Securely remember credentials in Windows Credential Manager';

  @override
  String get connectPathSettings => 'Path Settings';

  @override
  String get connectAppDirLabel => 'Server Deployment Directory';

  @override
  String get connectServiceNameLabel => 'systemd Service Name';

  @override
  String get connectConnectingBtn => 'Connecting and loading data…';

  @override
  String get connectConnectBtn => 'Connect to Server';

  @override
  String get usersErrUsernameEmpty => 'Please enter a username.';

  @override
  String get usersErrPasswordTooShort =>
      'Password must be at least 8 characters long.';

  @override
  String get usersCreateFailed => 'Failed to create account';

  @override
  String get usersCreateTitle => 'Create New Server Account';

  @override
  String get usersUsernameLabel => 'Username';

  @override
  String get usersUsernameHint => 'e.g. alice';

  @override
  String get usersPasswordLabel => 'Login Password (min. 8 characters)';

  @override
  String get usersGenPasswordTooltip =>
      'Generate a random 14-character strong password';

  @override
  String get usersCreateConfirm => 'Create Account';

  @override
  String get usersCreateSuccessTitle => 'Account Created';

  @override
  String usersCredentialsText(String username, String password) {
    return 'Username: $username\nPassword: $password';
  }

  @override
  String get usersCredentialsCopied =>
      'New account credentials copied to clipboard';

  @override
  String get usersCopyCredentials => 'Copy Credentials';

  @override
  String get usersErrNewPasswordTooShort =>
      'New password must be at least 8 characters long.';

  @override
  String get usersResetPasswordFailed => 'Failed to reset password';

  @override
  String usersResetPasswordTitle(String username) {
    return 'Reset Password: $username';
  }

  @override
  String get usersNewPasswordLabel => 'New Login Password (min. 8 characters)';

  @override
  String get usersRevokeOnReset =>
      'Also revoke existing login tokens and disconnect active sessions';

  @override
  String get usersResetConfirm => 'Confirm Reset';

  @override
  String usersResetSuccess(String username) {
    return 'Password reset for $username';
  }

  @override
  String get usersCopyNewPassword => 'Copy New Password';

  @override
  String usersKickTitle(String username) {
    return 'Force Disconnect: $username';
  }

  @override
  String usersKickBody(String username) {
    return 'This will immediately instruct the server to terminate active connections for \"$username\".';
  }

  @override
  String usersKickRevokeTokens(int count) {
    return 'Also revoke all active login tokens ($count total; user will need to sign in again)';
  }

  @override
  String get usersKickConfirm => 'Force Disconnect';

  @override
  String usersKickSuccess(String username) {
    return 'Force disconnect sent to $username';
  }

  @override
  String get usersKickFailed => 'Failed to force disconnect user';

  @override
  String usersDeleteTitle(String username) {
    return 'Delete Account: $username';
  }

  @override
  String usersDeleteBody(String username) {
    return 'Permanently delete user \"$username\"?\n\nThis action cannot be undone. The server will automatically:\n• Revoke all sessions and terminate online connections\n• Remove the user\'s key bundles, undelivered offline ciphertexts, and uploaded encrypted attachments\n• Remove the user from all joined groups';
  }

  @override
  String get usersDeleteConfirm => 'Delete Permanently';

  @override
  String usersDeleteSuccess(String username) {
    return 'Account $username deleted';
  }

  @override
  String get usersDeleteFailed => 'Failed to delete account';

  @override
  String get usersScreenSecFailed =>
      'Failed to update user screen protection policy';

  @override
  String usersScreenSecTitle(String username) {
    return 'Per-User Screen Protection: $username';
  }

  @override
  String get usersScreenSecDesc =>
      'Applies only to this account and combines via logical OR with global server enforcement (enabled if either is on). Pushed to online clients within ~2 seconds.';

  @override
  String get usersForceScreenshotTitle =>
      'Force block screenshots for this user';

  @override
  String get usersForceScreenshotGlobalHint =>
      'Currently enforced globally by the server (turning this off still inherits global enforcement)';

  @override
  String get usersForceScreenshotUserHint =>
      'When enabled, this user cannot disable screenshot blocking in client settings';

  @override
  String get usersForceRecordingTitle =>
      'Force block screen recording for this user';

  @override
  String get usersForceRecordingGlobalHint =>
      'Currently enforced globally by the server (turning this off still inherits global enforcement)';

  @override
  String get usersForceRecordingUserHint =>
      'When enabled, this user cannot disable screen recording blocking in client settings';

  @override
  String get usersSaveAndPush => 'Save & Push';

  @override
  String usersScreenSecUpdated(String username) {
    return 'Updated per-user screen protection for $username; online clients will sync within ~2 seconds';
  }

  @override
  String usersLegacyServerNotice(String appDir) {
    return 'Note: $appDir on the remote server appears to be running an older server version. Account operations still work, but real-time presence and live policy push require updating the server/ directory.';
  }

  @override
  String get usersStatTotal => 'Registered Accounts';

  @override
  String get usersStatOnline => 'Currently Online';

  @override
  String get usersStatOnlineLiveSub => 'Active WebSocket connections';

  @override
  String get usersStatOnlineLegacySub => 'Upgrade server for exact stats';

  @override
  String get usersStatSessions => 'Active Sessions';

  @override
  String get usersStatSessionsSub => 'Tokens valid for 30 days';

  @override
  String get usersStatKeys => 'Keys Uploaded';

  @override
  String get usersStatKeysSub => 'Uploaded automatically on first client login';

  @override
  String get usersSearchHint => 'Search username…';

  @override
  String get usersCreateBtn => 'New Account';

  @override
  String get usersEmptyList =>
      'No accounts on this server yet. Click the button above to create one.';

  @override
  String get usersNoSearchMatch => 'No matching usernames';

  @override
  String usersMetaCreated(int id, String createdAt) {
    return 'ID: $id · Created $createdAt';
  }

  @override
  String usersMetaCreatedOnline(int id, String createdAt, String onlineSince) {
    return 'ID: $id · Created $createdAt · Online since $onlineSince';
  }

  @override
  String get usersKeysReady => 'Keys ready';

  @override
  String get usersKeysNotInit => 'Keys not initialized';

  @override
  String usersSessionPendingChip(int sessions, int pending) {
    return 'Sessions $sessions · Pending $pending';
  }

  @override
  String get usersChipForceScreenshot => 'No screenshots';

  @override
  String get usersChipForceRecording => 'No recording';

  @override
  String get usersActionScreenSec => 'Protection';

  @override
  String get usersActionResetPwd => 'Reset Password';

  @override
  String get usersActionKick => 'Disconnect';

  @override
  String get usersActionDeleteTooltip => 'Delete account';

  @override
  String get policyUpdated =>
      'Server feature policy updated; online clients will sync within ~2 seconds';

  @override
  String get policyUpdateFailed => 'Failed to update feature policy';

  @override
  String get policyTitle => 'Client Directory & Presence Policy';

  @override
  String get policySubtitle =>
      'Each policy can be configured independently. Changes are pushed to all online clients via WebSocket within ~2 seconds without restarting the server.';

  @override
  String get policyShowUsersTitle => 'Show Server User Directory (show_users)';

  @override
  String get policyShowUsersDesc =>
      'Enabled: Clients show the Server Members directory for picking users in direct chats, new groups, and invites.\nDisabled: The server disables /api/users (returns 403); users must enter exact usernames manually.';

  @override
  String get policyShowOnlineTitle => 'Show Online Presence (show_online)';

  @override
  String get policyShowOnlineDesc =>
      'Enabled: Clients display real-time online/offline status on avatars, chat headers, and group member lists (works for known contacts and group members even when the directory is disabled).\nDisabled: The server stops pushing presence events and clients hide online indicators and counts.';

  @override
  String get policyForceScreenshotTitle =>
      'Enforce Screenshot Blocking (force_prevent_screenshot)';

  @override
  String get policyForceScreenshotDesc =>
      'Enabled: Forces all clients (Android / iOS / Windows) on this server to block screenshots; users cannot disable it while connected to this server.\nDisabled: Users control screenshot blocking themselves under Settings → Security → Screen Privacy.';

  @override
  String get policyForceRecordingTitle =>
      'Enforce Screen Recording Blocking (force_prevent_screen_recording)';

  @override
  String get policyForceRecordingDesc =>
      'Enabled: Forces all clients (Android / iOS / Windows) on this server to block screen recording; users cannot disable it while connected to this server.\nDisabled: Users control screen recording blocking themselves under Settings → Security → Screen Privacy.';

  @override
  String get policyMatrixBothOn =>
      'Active policy: Clients can browse the full server directory to start chats and view real-time online/offline status across lists, direct chats, and groups.';

  @override
  String get policyMatrixUsersOnly =>
      'Active policy: Clients can browse the server directory to start direct/group chats, while all online indicators, counts, and presence updates are hidden.';

  @override
  String get policyMatrixOnlineOnly =>
      'Active policy: The Server Members directory is hidden and user enumeration is disabled, while real-time online status remains visible for known contacts and group members.';

  @override
  String get policyMatrixBothOff =>
      'Active policy: Maximum privacy mode — neither the server member directory nor online/offline presence is exposed to clients.';

  @override
  String groupsDissolveTitle(String name) {
    return 'Dissolve Group: $name';
  }

  @override
  String groupsDissolveBody(String name, int count) {
    return 'Force dissolve group \"$name\" ($count members)?\nUndelivered offline messages for this group will be cleared and online members will be notified to remove the group.';
  }

  @override
  String get groupsDissolveConfirm => 'Dissolve Group';

  @override
  String groupsDissolveSuccess(String name) {
    return 'Group \"$name\" dissolved';
  }

  @override
  String get groupsDissolveFailed => 'Failed to dissolve group';

  @override
  String get groupsCleanupTitle => 'Advanced Staging Queue Cleanup';

  @override
  String get groupsCleanupDesc =>
      'In addition to removing records older than 7 days, you can forcefully purge undelivered staged data:';

  @override
  String get groupsCleanupAllPending =>
      'Purge all undelivered offline message ciphertexts';

  @override
  String get groupsCleanupAllAttachments =>
      'Purge all staged encrypted media and file attachments';

  @override
  String get groupsCleanupExecute => 'Run Cleanup';

  @override
  String groupsCleanupSummary(
    String sessions,
    String pending,
    String attachments,
    String orphans,
  ) {
    return 'Cleanup complete: $sessions expired sessions, $pending offline messages, $attachments encrypted attachments, $orphans orphan files removed';
  }

  @override
  String get groupsCleanupFailed => 'Cleanup failed';

  @override
  String get groupsStatDbSize => 'SQLite Database Size';

  @override
  String get groupsStatPending => 'Pending Offline Messages';

  @override
  String groupsStatPendingValue(int count) {
    return '$count';
  }

  @override
  String groupsStatPendingSub(String size) {
    return 'Using $size (auto-deleted upon delivery ACK)';
  }

  @override
  String get groupsStatAttachments => 'Staged Encrypted Attachments';

  @override
  String groupsStatAttachmentsValue(int count) {
    return '$count files';
  }

  @override
  String groupsStatAttachmentsSub(String size) {
    return 'Disk usage $size (retained up to 7 days)';
  }

  @override
  String get groupsStatSessions => 'Session Token Records';

  @override
  String groupsStatSessionsValue(int count) {
    return '$count';
  }

  @override
  String groupsStatSessionsSub(int expired) {
    return '$expired expired';
  }

  @override
  String get groupsBtnQuickCleanup => 'Clean Expired Cache & Orphan Files';

  @override
  String get groupsBtnDeepCleanup => 'Advanced Queue Cleanup…';

  @override
  String groupsListHeader(int count) {
    return 'Server Groups ($count total)';
  }

  @override
  String get groupsEmpty => 'No groups on this server yet';

  @override
  String groupsMemberCount(int count) {
    return '($count members)';
  }

  @override
  String groupsMetaLine(
    String id,
    String creator,
    String createdAt,
    int pending,
  ) {
    return 'Group ID: $id · Creator: $creator · Created $createdAt · Pending: $pending';
  }

  @override
  String get groupsDissolveBtn => 'Dissolve';

  @override
  String get dashServiceActionRestart => 'Restart';

  @override
  String get dashServiceActionStart => 'Start';

  @override
  String get dashServiceActionStop => 'Stop';

  @override
  String dashConfirmServiceTitle(String action, String target) {
    return 'Confirm $action service ($target)?';
  }

  @override
  String get dashConfirmStopBody =>
      'Stopping the service will disconnect all chat clients and prevent messaging until the service is started again.';

  @override
  String get dashConfirmRestartBody =>
      'Restarting the service will briefly interrupt active WebSocket connections (clients automatically reconnect within seconds).';

  @override
  String dashConfirmServiceBtn(String action) {
    return 'Confirm $action';
  }

  @override
  String dashServiceSuccess(String action, String target) {
    return 'Service $target: $action succeeded';
  }

  @override
  String dashServiceFailed(String action) {
    return 'Failed to $action service';
  }

  @override
  String get dashStatHostOs => 'Host & OS';

  @override
  String get dashStatUptimeLoad => 'Uptime & Load';

  @override
  String dashStatLoadAvg(String load) {
    return 'Load Average: $load';
  }

  @override
  String dashStatMemory(String percent) {
    return 'Memory Usage ($percent%)';
  }

  @override
  String dashStatMemorySub(String total) {
    return 'Total $total';
  }

  @override
  String dashStatDisk(String percent) {
    return 'Disk Usage ($percent%)';
  }

  @override
  String dashStatDiskSub(String total) {
    return 'Total $total';
  }

  @override
  String get dashSystemdTitle => 'systemd Service Status & Control';

  @override
  String dashChatServiceLine(String unit, String status) {
    return 'Chat Backend ($unit): $status';
  }

  @override
  String dashServiceSince(String since) {
    return 'Started: $since';
  }

  @override
  String dashNginxServiceLine(String status) {
    return 'Reverse Proxy (nginx.service): $status';
  }

  @override
  String get dashRestartNginx => 'Restart Nginx';

  @override
  String get dashChatRunning => 'Chat Service Running';

  @override
  String get dashChatStopped => 'Chat Service Stopped';

  @override
  String get dashAutoRefresh => 'Auto-refresh';

  @override
  String get dashRefreshAllTooltip => 'Refresh all data now';

  @override
  String get dashRefreshFailed => 'Refresh failed';

  @override
  String get dashDisconnect => 'Disconnect';

  @override
  String get dashNavUsers => 'Accounts';

  @override
  String get dashNavFeatures => 'Feature Policies';

  @override
  String get dashNavGroupsStorage => 'Groups & Storage';

  @override
  String get dashNavOpsLogs => 'Operations & Logs';

  @override
  String get backupFileFilterLabel => 'SQLite Database Backup';

  @override
  String backupDownloadSuccess(String size, String path) {
    return 'Database backup downloaded ($size): $path';
  }

  @override
  String get backupDownloadFailed => 'Failed to download database backup';

  @override
  String get backupCardTitle => 'Online Database Backup';

  @override
  String get backupCardDesc =>
      'Creates a consistent snapshot using the SQLite Online Backup API without interrupting chat service and downloads it over SFTP (the server stores no plaintext messages — only accounts, key bundles, group metadata, and undelivered ciphertexts).';

  @override
  String get backupDownloadBtn => 'Backup & Download chat.db';

  @override
  String logsHeader(String service) {
    return 'Service Logs (journalctl -u $service)';
  }

  @override
  String logsLinesLabel(int count) {
    return '$count lines';
  }

  @override
  String get logsRefreshBtn => 'Refresh Logs';

  @override
  String get logsCopied => 'All logs copied to clipboard';
}
