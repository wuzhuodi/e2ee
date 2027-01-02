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
  String get commonConfirm => 'Confirm';

  @override
  String get commonOk => 'OK';

  @override
  String get commonClose => 'Close';

  @override
  String get commonSave => 'Save';

  @override
  String get commonEdit => 'Edit';

  @override
  String get commonCreate => 'Create';

  @override
  String get commonInvite => 'Invite';

  @override
  String get commonOnline => 'Online';

  @override
  String get commonOffline => 'Offline';

  @override
  String get commonReconnecting => 'Reconnecting';

  @override
  String get commonShowPassword => 'Show password';

  @override
  String get commonHidePassword => 'Hide password';

  @override
  String commonMeSuffix(String name) {
    return '$name (You)';
  }

  @override
  String get commonDeleteConfirm => 'Delete';

  @override
  String get commonLater => 'Later';

  @override
  String get commonCopyLink => 'Copy Link';

  @override
  String get langTitle => 'Choose Your Language';

  @override
  String get langSubtitle => 'You can change this anytime in Settings';

  @override
  String get langContinue => 'Continue';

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
  String get langSwitcherTooltip => 'Switch language';

  @override
  String get loginHeading => 'Connect to your chat server';

  @override
  String get loginSubheading =>
      'Sign in with the server address and account provided by your administrator.';

  @override
  String get loginServerLabel => 'Server Address';

  @override
  String get loginServerHint => 'chat.example.com';

  @override
  String get loginRecentServersTooltip => 'Recent servers';

  @override
  String get loginInsecureHttpWarning =>
      'You are connecting to a remote server over plain HTTP. Credentials may be intercepted; always use HTTPS for public deployments.';

  @override
  String get loginUsernameLabel => 'Username';

  @override
  String get loginPasswordLabel => 'Password';

  @override
  String get loginAutoLoginTitle => 'Auto sign-in';

  @override
  String get loginAutoLoginEnabledSubtitle =>
      'Automatically restore your session and open the unlock screen on restart';

  @override
  String get loginAutoLoginDisabledSubtitle =>
      'Do not persist session token; sign out on exit (local encrypted history is kept)';

  @override
  String get loginButton => 'Sign In';

  @override
  String get loginErrEmptyServer => 'Please enter a server address';

  @override
  String get loginErrEmptyUsername => 'Please enter your username';

  @override
  String get loginErrEmptyPassword => 'Please enter your password';

  @override
  String get loginErrFallback => 'Sign-in failed. Please try again later.';

  @override
  String get unlockTitle => 'Unlock Local Encrypted Data';

  @override
  String get unlockWelcomeTitle => 'Welcome & Initial Setup';

  @override
  String get unlockSwitchAccount => 'Switch Account';

  @override
  String get unlockSubtitle => 'Local chat history and Signal keys are locked';

  @override
  String get unlockWithBiometric => 'Unlock with Biometrics';

  @override
  String get unlockPinLabel => 'Enter PIN (6–8 digits)';

  @override
  String get unlockPinButton => 'Unlock with PIN';

  @override
  String get unlockPasswordLabel => 'Enter Local Master Password';

  @override
  String get unlockPasswordButton => 'Unlock with Master Password';

  @override
  String unlockWaitSeconds(int seconds) {
    return 'Wait ${seconds}s before retrying';
  }

  @override
  String get unlockUsePassword => 'Use Master Password';

  @override
  String get unlockUsePin => 'Use PIN';

  @override
  String get unlockUseBiometric => 'Use Biometrics';

  @override
  String get unlockForgotReset => 'Forgot Master Password / Reset Local Data';

  @override
  String get unlockErrEmptyPassword =>
      'Please enter your local master password';

  @override
  String unlockErrPinLength(int min, int max) {
    return 'Please enter a $min–$max digit PIN';
  }

  @override
  String get unlockErrFailedFallback =>
      'Unlock failed. Please check your master password.';

  @override
  String get unlockErrPinFailedFallback =>
      'PIN verification failed. Please try again.';

  @override
  String get unlockErrBioFailedFallback =>
      'Biometric verification failed. Please unlock with your password.';

  @override
  String get unlockErrSwitchFailedFallback =>
      'Failed to switch accounts. Please try again.';

  @override
  String get unlockErrReopenFailed =>
      'Failed to open session. Your local vault has been re-locked; please unlock again.';

  @override
  String get unlockErrResetFailedFallback =>
      'Failed to reset local data. Please try again.';

  @override
  String get unlockResetTitle => 'Reset Local Encrypted Data';

  @override
  String unlockResetBody(String username) {
    return 'This will permanently delete the following local data for \"$username\" on this device:\n• Local chat history database (including previous group and DM names)\n• Leave all joined groups and clear undelivered offline messages\n• Local vault master key and quick unlock slots\n• Local Signal identity key and session keys\n\nAfter resetting, you can set a new local master password (contacts will need to re-verify your safety number).';
  }

  @override
  String unlockResetConfirmLabel(String username) {
    return 'Type \"$username\" or \"RESET\" to confirm';
  }

  @override
  String get unlockResetConfirmButton => 'Confirm Reset';

  @override
  String welcomeGreeting(String appName) {
    return 'Welcome to $appName';
  }

  @override
  String welcomeLoggedInWithServer(String username, String server) {
    return 'Signed in as: $username ($server)';
  }

  @override
  String welcomeLoggedInUserOnly(String username) {
    return 'Signed in as: $username';
  }

  @override
  String get welcomeIntro =>
      'This is your first time using this account on this client. Customize your preferences below (you can change them anytime in Settings).';

  @override
  String get welcomeStep1Master => '1. Master Password';

  @override
  String get welcomeStep2Unlock => '2. Unlock & App Lock';

  @override
  String get welcomeStep3Notif => '3. Notifications & Updates';

  @override
  String get welcomeStep1UnlockShort => '1. Unlock & App Lock';

  @override
  String get welcomeStep2NotifShort => '2. Notifications & Updates';

  @override
  String get welcomePrevStep => 'Back';

  @override
  String get welcomeNextStep => 'Next';

  @override
  String get welcomeFinishButton => 'Finish & Start Chatting';

  @override
  String welcomeErrMasterMinLength(int min) {
    return 'Local master password must be at least $min characters';
  }

  @override
  String get welcomeErrMasterMismatch => 'Local master passwords do not match';

  @override
  String welcomeErrPinDigits(int min, int max) {
    return 'PIN must be $min–$max digits';
  }

  @override
  String get welcomeErrPinMismatch => 'PINs do not match';

  @override
  String get welcomeErrMasterForPin =>
      'Please enter your local master password to enable a new PIN';

  @override
  String get welcomeErrBioUnsupported =>
      'Hardware biometrics are not supported on this device. Please choose master password or PIN.';

  @override
  String get welcomeErrMasterForBio =>
      'Please enter your local master password to bind biometric keys';

  @override
  String get welcomeErrSaveFallback =>
      'Failed to save settings. Please try again.';

  @override
  String get welcomeLegacyMigrationBanner =>
      'Unprotected legacy local data was detected. Set a local master password to upgrade seamlessly with Argon2id envelope encryption.';

  @override
  String get welcomeMasterPasswordBanner =>
      'The server only relays ciphertext with zero plaintext access. Set a local master password to encrypt your local chat history and Signal private keys (12+ characters recommended; forgetting it makes local history unrecoverable).';

  @override
  String get welcomeMasterPwdLabel => 'Set Local Master Password (8+ chars)';

  @override
  String get welcomeMasterConfirmLabel => 'Confirm Local Master Password';

  @override
  String get welcomeUnlockMethodHeader => 'Unlock Method';

  @override
  String get welcomeUnlockMasterTitle => 'Local Master Password (Recommended)';

  @override
  String get welcomeUnlockMasterSubtitle =>
      'Enter your full master password each time you unlock';

  @override
  String get welcomeUnlockPinTitle => 'Quick PIN Unlock';

  @override
  String get welcomeUnlockPinSubtitle =>
      '6–8 digits; reverts to master password after 5 failed attempts';

  @override
  String get welcomePinKeepOrResetLabel =>
      'New PIN (leave blank to keep current, or enter 6–8 digits)';

  @override
  String get welcomePinSetLabel => 'Set PIN (6–8 digits)';

  @override
  String get welcomePinConfirmLabel => 'Confirm PIN';

  @override
  String get welcomeMasterVerifyForPinLabel =>
      'Verify master password (to bind PIN)';

  @override
  String get welcomeUnlockBioTitle => 'Biometrics (Fingerprint / Face ID)';

  @override
  String get welcomeUnlockBioSupportedSubtitle =>
      'Hardware-backed biometric quick unlock via system keystore';

  @override
  String get welcomeUnlockBioUnsupportedSubtitle =>
      'Hardware-backed biometrics are not supported on this device (Android / iOS only)';

  @override
  String get welcomeMasterVerifyForBioLabel =>
      'Verify master password (to bind hardware biometric key)';

  @override
  String get welcomeAppLockHeader => 'App Lock Policy';

  @override
  String get welcomeSkipWarmStartTitle => 'Skip unlock on warm resume';

  @override
  String get welcomeSkipWarmStartOnSubtitle =>
      'Returning from background skips unlock (cold start still requires unlock)';

  @override
  String get welcomeSkipWarmStartOffSubtitle =>
      'Lock immediately when backgrounded; unlock required on every resume';

  @override
  String get welcomeBgAutoLockTimeoutTitle => 'Background Auto-Lock Timeout';

  @override
  String get welcomeTimeoutImmediate => 'Lock immediately';

  @override
  String get welcomeTimeout1Min => '1 minute';

  @override
  String get welcomeTimeout5Min => '5 minutes';

  @override
  String get welcomeTimeout15Min => '15 minutes';

  @override
  String get welcomeTimeoutNever => 'Never auto-lock';

  @override
  String get welcomeNotifHeader => 'Notifications';

  @override
  String get welcomeNotifTitle => 'Local Message Notifications';

  @override
  String get welcomeNotifSubtitle =>
      'Show privacy-safe notifications in the background or other chats (sender & content hidden)';

  @override
  String get welcomeWinCloseHeader => 'When Closing Window (Windows)';

  @override
  String get welcomeWinCloseTrayTitle =>
      'Minimize to System Tray (Recommended)';

  @override
  String get welcomeWinCloseTraySubtitle =>
      'Stay connected in the background to keep receiving notifications';

  @override
  String get welcomeWinCloseExitTitle => 'Exit Application';

  @override
  String get welcomeWinCloseExitSubtitle =>
      'Quit completely and disconnect from the server';

  @override
  String get welcomeWinCloseExitWarning =>
      'Note: Exiting completely disconnects from the server and you will not receive notifications while closed.';

  @override
  String get welcomeUpdateHeader => 'Updates';

  @override
  String get welcomeAutoUpdateTitle => 'Check for Updates on Startup';

  @override
  String get welcomeAutoUpdateSubtitle =>
      'Automatically check GitHub latest stable release (excluding drafts) on launch';

  @override
  String get homeNewDm => 'New Direct Chat';

  @override
  String get homeCreateGroup => 'Create Group Chat';

  @override
  String get homeViewServerMembers => 'Server Members';

  @override
  String get homeServerMembersDisabled =>
      'The server administrator has disabled the member list';

  @override
  String homeServerMembersOnlineHeader(int online, int total) {
    return 'Server Members ($online/$total online)';
  }

  @override
  String homeServerMembersCountHeader(int total) {
    return 'Server Members ($total)';
  }

  @override
  String get homeRefreshMembersTooltip => 'Refresh member list';

  @override
  String get homeRefreshMembersFailed => 'Failed to refresh member list';

  @override
  String get homeLoadingMembers => 'Loading members…';

  @override
  String get homeOfflineMembersHint =>
      'Offline. Connect to the server to view members.';

  @override
  String get homeNewChatTitle => 'New Chat';

  @override
  String get homePeerUsernameLabel => 'Contact username';

  @override
  String get homeSelectFromMembers => 'Select from server members:';

  @override
  String get homeErrEmptyPeer => 'Please enter a username';

  @override
  String get homeCreateGroupTitle => 'Create Encrypted Group';

  @override
  String get homeGroupNameLabel => 'Group name';

  @override
  String get homeGroupNameHint => 'e.g. Project Team';

  @override
  String get homeGroupMembersLabel =>
      'Member usernames (comma or space separated)';

  @override
  String get homeGroupMembersHint =>
      'e.g. alice, bob (you are included automatically)';

  @override
  String get homePickServerMembers => 'Pick server members:';

  @override
  String get homeErrEmptyGroupName => 'Please enter a group name';

  @override
  String get homeErrEmptyGroupMembers =>
      'Please enter at least one other member';

  @override
  String get homeErrCreateGroupFallback =>
      'Failed to create group. Check your network or member usernames.';

  @override
  String homeYesterdayTime(String time) {
    return 'Yesterday $time';
  }

  @override
  String get homeConnectedSemantic => 'Connected to server';

  @override
  String get homeDisconnectedSemantic => 'Disconnected from server';

  @override
  String get homeConnectedTooltip => 'Server connected';

  @override
  String get homeDisconnectedTooltip => 'Server disconnected';

  @override
  String get homeServerMembersTooltip => 'Server members';

  @override
  String get homeLockNowTooltip => 'Lock now';

  @override
  String get homeRefreshGroupsAndMembersTooltip => 'Refresh groups & members';

  @override
  String get homeRefreshGroupsTooltip => 'Refresh groups';

  @override
  String get homeReconnectTooltip => 'Reconnect';

  @override
  String get homeRefreshFailedFallback =>
      'Refresh failed. Check your network and try again.';

  @override
  String get homeSettingsTooltip => 'Settings';

  @override
  String get homeSearchHint => 'Search chats';

  @override
  String get homeClearSearchTooltip => 'Clear search';

  @override
  String get homeUpgradeRequiredFallback =>
      'This server enforces screen protection. Please upgrade Qivern to the latest version.';

  @override
  String get homeCheckUpdateButton => 'Check Updates';

  @override
  String get homeAuthExpiredFallback =>
      'Session expired. Please sign in again.';

  @override
  String get homeReloginButton => 'Sign In Again';

  @override
  String get homeBannerKicked =>
      'Signed in on another device (tap to take over)';

  @override
  String get homeBannerReconnecting =>
      'Disconnected. Reconnecting… (tap to retry)';

  @override
  String get homeBannerOffline => 'Not connected to server (tap to retry)';

  @override
  String get homeNoMatchingChats => 'No matching conversations';

  @override
  String get homeNoChatsWithMembers =>
      'No chats yet. Tap the members icon above or + below to start.';

  @override
  String get homeNoChatsDefault =>
      'No chats yet. Tap + below to start a direct or group chat.';

  @override
  String get homeKeyChangedTooltip =>
      'Contact safety number changed — verification needed';

  @override
  String homeUnreadSemantic(int count) {
    return '$count unread messages';
  }

  @override
  String get homeNewChatFabTooltip => 'New chat or group';

  @override
  String get homeSelectChatPlaceholder =>
      'Select a conversation or start a new chat';

  @override
  String get chatSendFailedFallback =>
      'Failed to send message. Please try again.';

  @override
  String get chatAttachImageTitle => 'Send Image';

  @override
  String get chatAttachImageSubtitle => 'Gallery / Camera / Local photo';

  @override
  String get chatAttachVideoTitle => 'Send Video';

  @override
  String get chatAttachVideoSubtitle => 'End-to-end encrypted, up to 50 MB';

  @override
  String get chatAttachFileTitle => 'Send File';

  @override
  String get chatAttachFileSubtitle =>
      'Documents, archives, etc. End-to-end encrypted, up to 50 MB';

  @override
  String get chatPickVideoGallery => 'Choose Video from Gallery';

  @override
  String get chatPickImageGallery => 'Choose Photo from Gallery';

  @override
  String get chatRecordVideo => 'Record Video';

  @override
  String get chatTakePhoto => 'Take Photo';

  @override
  String get chatPickImageFailedFallback =>
      'Failed to pick image. Please check photo or camera permissions.';

  @override
  String get chatProcessImageFailedFallback =>
      'Failed to process image. Please try another photo.';

  @override
  String get chatVideoTypeLabel => 'Video';

  @override
  String get chatPickVideoFailedFallback =>
      'Failed to pick video. Please check photo or camera permissions.';

  @override
  String get chatErrEmptyVideo => 'Video file is empty';

  @override
  String get chatErrVideoTooLarge =>
      'Video exceeds the 50 MB limit. Please choose a smaller video.';

  @override
  String get chatReadVideoFailedFallback =>
      'Failed to read video. Please select again.';

  @override
  String get chatPickFileFailedFallback =>
      'Failed to pick file. Please try again.';

  @override
  String get chatErrEmptyFile => 'File is empty';

  @override
  String get chatErrFileTooLarge => 'File exceeds the 50 MB limit';

  @override
  String get chatReadFileFailedFallback =>
      'Failed to read file. Please verify the file is intact.';

  @override
  String get chatSafetyNumberChangedTitle => 'Safety Number Changed';

  @override
  String chatSafetyNumberChangedBody(String peer) {
    return 'The safety number for \"$peer\" has changed. They may have switched devices, or someone could be attempting a man-in-the-middle attack.';
  }

  @override
  String get chatSafetyNumberVerifyHint =>
      'Verify the 60-digit safety number below with them through a trusted channel (in person or by phone):';

  @override
  String get chatTrustNewKeyButton => 'Verified, Trust New Key';

  @override
  String get chatTrustedNewKeySnack => 'New safety number trusted';

  @override
  String get chatKeyChangedAgainSnack =>
      'Safety number changed again. Please re-verify.';

  @override
  String get chatConfirmNewKeyFailedFallback =>
      'Failed to trust new safety number. Please try again.';

  @override
  String get chatCancelledNotSentSnack => 'Cancelled; message not sent';

  @override
  String chatSafetyNumberTitle(String peer) {
    return 'Safety Number with $peer';
  }

  @override
  String get chatSafetyNumberFailedFallback =>
      'Unable to view safety number yet. Send a message first to establish encryption.';

  @override
  String chatGroupInfoHeaderOnline(String name, int total, int online) {
    return '$name ($total members, $online online)';
  }

  @override
  String chatGroupInfoHeaderCount(String name, int total) {
    return '$name ($total members)';
  }

  @override
  String get chatViewSafetyNumberTooltip => 'View safety number';

  @override
  String get chatLeaveGroupButton => 'Leave Group';

  @override
  String get chatLeaveGroupFailedFallback =>
      'Failed to leave group. Check your network and try again.';

  @override
  String get chatInviteMemberTitle => 'Invite New Member';

  @override
  String chatInvitedMemberSnack(String name) {
    return 'Invited $name to the group';
  }

  @override
  String get chatInviteMemberFailedFallback =>
      'Failed to invite member. Please check the username.';

  @override
  String chatPreviewOpenedSnack(String fileName) {
    return 'Opened preview: $fileName';
  }

  @override
  String get chatPreviewFailedUseSaveAsSnack =>
      'Unable to preview. Use \"Save As\" instead.';

  @override
  String get chatSecurityNoticeTitle => 'Security Warning';

  @override
  String chatDangerousFileBody(String fileName) {
    return 'The file \"$fileName\" is an executable or script that may contain malicious code.\nFor your safety, Qivern will not run it directly. Are you sure you want to save it locally?';
  }

  @override
  String get chatSaveAnywayButton => 'Save Anyway';

  @override
  String get chatFileTypeLabel => 'File';

  @override
  String chatSavedToPathSnack(String path) {
    return 'Saved to: $path';
  }

  @override
  String get chatOpenFolderAction => 'Show in Folder';

  @override
  String get chatErrLargeFileExportUnsupported =>
      'Streaming export for large files is not supported on this device. Please update Qivern.';

  @override
  String get chatChooseSaveLocationTitle => 'Choose Save Location';

  @override
  String chatSavedFileSnack(String fileName) {
    return 'Saved file: $fileName';
  }

  @override
  String get chatDownloadDecryptFailedFallback =>
      'Failed to download or decrypt file. Please try again.';

  @override
  String get chatGalleryNoPermissionVideo =>
      'Gallery permission denied. Unable to save video.';

  @override
  String get chatVideoSavedToGallery => 'Video saved to gallery';

  @override
  String get chatSaveVideoFailedFallback =>
      'Failed to save video. Check gallery permissions and storage space.';

  @override
  String get chatEncryptedVideoLabel => 'Encrypted Video';

  @override
  String get chatEncryptedFileLabel => 'Encrypted File';

  @override
  String chatEncryptedMediaSubtitle(String type, String size) {
    return '$type · $size';
  }

  @override
  String get chatPlayButton => 'Play';

  @override
  String get chatOpenButton => 'Open';

  @override
  String get chatSaveAsButton => 'Save As';

  @override
  String get chatSaveToGalleryButton => 'Save to Gallery';

  @override
  String get chatDecryptSaveAsButton => 'Decrypt & Save';

  @override
  String chatGroupSubtitleOnline(int total, int online) {
    return '$total members ($online online) · E2EE';
  }

  @override
  String chatGroupSubtitleCount(int total) {
    return '$total members · E2EE';
  }

  @override
  String chatPeerSubtitle(String status) {
    return '$status · E2EE';
  }

  @override
  String get chatGroupMembersTooltip => 'Group members & safety numbers';

  @override
  String get chatSafetyNumberTooltip => 'Safety number';

  @override
  String get chatCloseChatTooltip => 'Close conversation';

  @override
  String get chatBannerDisconnected =>
      'Disconnected. Reconnect to send messages (tap to retry)';

  @override
  String chatGroupKeyChangedBanner(String member) {
    return 'Member $member\'s safety number changed — verify to trust';
  }

  @override
  String get chatPeerKeyChangedBanner =>
      'Contact safety number changed — verify to trust';

  @override
  String get chatVerifyButton => 'Verify';

  @override
  String get chatLoadEarlierMessages => 'Load earlier messages';

  @override
  String chatPendingImageReady(String size) {
    return '$size · Tap Send to deliver';
  }

  @override
  String get chatCancelImageTooltip => 'Remove image';

  @override
  String chatPendingAttachmentReady(String kind, String size) {
    return '$kind · $size · Tap Send to encrypt & deliver';
  }

  @override
  String get chatCancelAttachmentTooltip => 'Remove attachment';

  @override
  String get chatAttachTooltip => 'Send image / video / file';

  @override
  String get chatInputHint => 'Type a message';

  @override
  String get chatSendTooltip => 'Send';

  @override
  String get chatSaveImageTooltip => 'Save image';

  @override
  String get chatGalleryNoWritePermissionImage =>
      'Gallery write permission denied. Unable to save image.';

  @override
  String get chatImageSavedToGallery => 'Saved to gallery';

  @override
  String get chatImageTypeLabel => 'Image';

  @override
  String get chatSaveImageUnsupportedPlatform =>
      'Saving images is not supported on this platform';

  @override
  String get chatSaveImageFailedFallback =>
      'Failed to save image. Check gallery permissions and storage space.';

  @override
  String get chatVideoPlayError =>
      'Unable to play this video. The format may be unsupported or the file may be corrupted.';

  @override
  String get chatRecordingPrivacyOverlay =>
      'Screen recording or mirroring detected. Chat content is hidden.';

  @override
  String get chatDefaultGroupTitle => 'Group Chat';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsAccountSection => 'Account & Server';

  @override
  String get settingsSecuritySection => 'Security';

  @override
  String get settingsNotificationsSection => 'Notifications';

  @override
  String get settingsAboutSection => 'About';

  @override
  String get settingsLanguage => 'Language';

  @override
  String get settingsLanguageDialogTitle => 'Choose Language';

  @override
  String get settingsForceScreenshotBlocked =>
      'Screenshot protection is enforced by the server administrator and cannot be turned off';

  @override
  String get settingsForceRecordingBlocked =>
      'Screen recording protection is enforced by the server administrator and cannot be turned off';

  @override
  String get settingsScreenSecurityFailed =>
      'Failed to apply screen protection on this system. Check OS permissions or version.';

  @override
  String get settingsRecordingSecurityFailed =>
      'Failed to apply screen recording protection on this system. Check OS permissions or version.';

  @override
  String get settingsPreventScreenshotEnabled =>
      'Screenshot protection enabled';

  @override
  String get settingsPreventScreenshotDisabled =>
      'Screenshot protection disabled';

  @override
  String get settingsPreventRecordingEnabled =>
      'Screen recording protection enabled';

  @override
  String get settingsPreventRecordingDisabled =>
      'Screen recording protection disabled';

  @override
  String get settingsVerifyMasterPwdTitle => 'Verify Local Master Password';

  @override
  String get settingsMasterPwdLabel => 'Local master password';

  @override
  String get settingsSwitchedToMaster => 'Switched to master password unlock';

  @override
  String get settingsSwitchedToPin =>
      'Switched to PIN unlock (reverts to master password after 5 failed attempts)';

  @override
  String get settingsBioUnsupportedDevice =>
      'Hardware-backed biometrics are not supported on this device. Use master password or PIN.';

  @override
  String get settingsSwitchedToBio =>
      'Switched to hardware-backed biometric unlock';

  @override
  String get settingsErrCurrentMasterEmpty =>
      'Please enter your current local master password';

  @override
  String get settingsErrSetPinFallback =>
      'Failed to set PIN. Please try again.';

  @override
  String get settingsEditPinTitle => 'Change PIN';

  @override
  String get settingsEnablePinTitle => 'Enable Quick PIN Unlock';

  @override
  String get settingsPinDialogInfo =>
      'Verify your local master password first. PIN must be 6–8 digits and resets after 5 failed attempts.';

  @override
  String get settingsNewPinLabel => 'New PIN (6–8 digits)';

  @override
  String get settingsConfirmPinLabel => 'Confirm PIN';

  @override
  String get settingsPinSavedSnack => 'PIN saved';

  @override
  String get settingsDisablePinTitle => 'Disable & Delete PIN';

  @override
  String get settingsDisablePinBody =>
      'Permanently disable and remove the quick PIN unlock slot? You will unlock with your master password or biometrics instead.';

  @override
  String get settingsPinDisabledSnack => 'PIN unlock disabled and deleted';

  @override
  String get settingsDisablePinFailedFallback =>
      'Failed to delete PIN. Please try again.';

  @override
  String get settingsVerifyMasterForBioTitle =>
      'Verify Master Password to Enable Biometrics';

  @override
  String get settingsEnableBioFailedFallback =>
      'Failed to enable biometric unlock. Please try again.';

  @override
  String get settingsDisableBioTitle => 'Disable & Delete Biometrics';

  @override
  String get settingsDisableBioBody =>
      'Disable biometric unlock and delete the hardware keystore slot? You will unlock with your master password or PIN instead.';

  @override
  String get settingsBioDisabledSnack => 'Hardware biometric unlock disabled';

  @override
  String get settingsDisableBioFailedFallback =>
      'Failed to disable biometric unlock. Please try again.';

  @override
  String settingsErrNewMasterMinLength(int min) {
    return 'New password must be at least $min characters';
  }

  @override
  String get settingsErrNewMasterMismatch => 'New passwords do not match';

  @override
  String get settingsErrChangeMasterFallback =>
      'Failed to change master password. Check your current password.';

  @override
  String get settingsChangeMasterTitle => 'Change Local Master Password';

  @override
  String get settingsChangeMasterInfo =>
      'Changing your master password only re-wraps the local key envelope; chat history and Signal sessions remain untouched.';

  @override
  String get settingsCurrentMasterLabel => 'Current local master password';

  @override
  String get settingsNewMasterLabel => 'New local master password (8+ chars)';

  @override
  String get settingsConfirmNewMasterLabel =>
      'Confirm new local master password';

  @override
  String get settingsMasterChangedSnack =>
      'Master password changed. Previous PIN and biometric slots were reset.';

  @override
  String get settingsAutoLockDialogTitle => 'Auto-Lock Timeout';

  @override
  String get settingsAutoLockImmediate => 'Lock immediately when backgrounded';

  @override
  String get settingsAutoLock5MinDefault => '5 minutes (default)';

  @override
  String get settingsAutoLockNeverPureWarm =>
      'Never auto-lock (pure warm resume)';

  @override
  String settingsAutoLockSeconds(int seconds) {
    return '$seconds seconds';
  }

  @override
  String get settingsWipeTitle => 'Clear Local Chat History & Keys';

  @override
  String get settingsWipeBody =>
      'This will permanently delete on this device:\n• All local chat history databases (no group or DM names retained)\n• Leave all joined groups and clear undelivered server messages\n• Local vault master key and quick unlock slots\n• All Signal identity and session keys\n\nThis cannot be undone; contacts will need to re-verify your 60-digit safety number. Continue?';

  @override
  String get settingsWipeConfirmButton => 'Permanently Clear';

  @override
  String get settingsVerifyMasterForWipeTitle =>
      'Enter Master Password to Confirm Wipe';

  @override
  String get settingsWipeVerifyFailedFallback =>
      'Master password verification failed; wipe cancelled';

  @override
  String get settingsWinExitConfirmTitle =>
      'Exit application when closing window?';

  @override
  String get settingsWinExitConfirmBody =>
      'Closing the window will completely exit Qivern and disconnect from the server. You will not receive any new message notifications while closed.\n\nChoose \"Minimize to System Tray\" to keep receiving notifications in the background.';

  @override
  String get settingsWinExitConfirmButton =>
      'Confirm (no notifications when closed)';

  @override
  String get settingsWinCloseToTraySnack =>
      'Closing the window will minimize to the system tray';

  @override
  String get settingsWinCloseExitSnack =>
      'Closing the window will exit the application';

  @override
  String get settingsAutoUpdateEnabledSnack =>
      'Automatic startup update checks enabled';

  @override
  String get settingsAutoUpdateDisabledSnack =>
      'Automatic startup update checks disabled';

  @override
  String get settingsUpdateDefaultSubtitle =>
      'Checks GitHub latest stable release only (excludes drafts)';

  @override
  String get settingsUpdateCheckingSubtitle =>
      'Checking GitHub for the latest release…';

  @override
  String settingsUpdateFoundSubtitle(String version) {
    return 'New version v$version available — tap for details';
  }

  @override
  String settingsUpdateLatestSubtitle(String version) {
    return 'You are up to date (v$version)';
  }

  @override
  String get settingsUnlockMethodMasterShort => 'Master Password';

  @override
  String get settingsUnlockMethodPinShort => 'PIN';

  @override
  String get settingsUnlockMethodBioShort => 'Biometrics';

  @override
  String settingsSecuritySummary(String method) {
    return 'Unlock: $method · App Lock · Local Data';
  }

  @override
  String get settingsNotifEnabledShort => 'Notifications on';

  @override
  String get settingsNotifDisabledShort => 'Notifications off';

  @override
  String get settingsWinTrayShort => 'Minimize to tray on close';

  @override
  String get settingsWinExitShort => 'Exit on close';

  @override
  String get settingsAccountInfoHeader => 'Account Info';

  @override
  String get settingsUsernameLabel => 'Username';

  @override
  String get settingsCurrentServerLabel => 'Current Server';

  @override
  String get settingsCopyServerTooltip => 'Copy server address';

  @override
  String get settingsServerCopiedSnack => 'Server address copied';

  @override
  String get settingsConnectionStatusLabel => 'Connection Status';

  @override
  String get settingsServerPolicyLabel => 'Server Policies';

  @override
  String get settingsServerPolicySyncing => 'Syncing server policies…';

  @override
  String get settingsServerPolicyOffline =>
      'Will sync once connected to server';

  @override
  String settingsServerPolicySummary(
    String users,
    String online,
    String screenshot,
    String recording,
  ) {
    return 'Member list: $users · Online status: $online · Enforce anti-screenshot: $screenshot · Enforce anti-recording: $recording (set by server admin)';
  }

  @override
  String get settingsPolicyEnabled => 'On';

  @override
  String get settingsPolicyDisabled => 'Off';

  @override
  String get settingsPolicyForced => 'Enforced';

  @override
  String get settingsPolicyNotForced => 'Not enforced';

  @override
  String get settingsKeyIsolationTitle => 'Local Key Isolation';

  @override
  String get settingsKeyIsolationSubtitle =>
      'Local vault, Signal identity keys, and chat history are isolated per (server + username); identical usernames on different servers use distinct keys';

  @override
  String get settingsLogoutTitle => 'Sign Out';

  @override
  String get settingsLogoutSubtitle =>
      'Sign out and lock keys in memory while keeping local encrypted history';

  @override
  String get settingsAppLockHeader => 'App Lock';

  @override
  String get settingsSkipWarmStartOnSubtitle =>
      'Returning from background skips unlock (cold start still requires unlock since keys are never stored in plaintext)';

  @override
  String get settingsSkipWarmStartOffSubtitle =>
      'Unlock is required on both background resume and cold start';

  @override
  String get settingsAutoLockTimeoutTitle => 'Auto-Lock Timeout';

  @override
  String get settingsAutoLockTimeoutOnSubtitle =>
      'Fallback auto-lock timeout while staying in the background';

  @override
  String get settingsAutoLockTimeoutOffSubtitle =>
      'Immediate lock on background is active; timeout not needed';

  @override
  String get settingsLockNowSubtitle =>
      'Immediately wipe keys from memory, clear caches, and close the local database';

  @override
  String get settingsScreenPrivacyHeader => 'Screen Privacy Protection';

  @override
  String get settingsForceBothBanner =>
      'The server administrator enforces both anti-screenshot and anti-recording protection. Sign out and switch servers to restore local control.';

  @override
  String get settingsForceScreenshotOnlyBanner =>
      'The server administrator enforces anti-screenshot protection (anti-recording remains configurable). Sign out and switch servers to lift this lock.';

  @override
  String get settingsForceRecordingOnlyBanner =>
      'The server administrator enforces anti-recording protection (anti-screenshot remains configurable). Sign out and switch servers to lift this lock.';

  @override
  String get settingsPreventScreenshotTitle => 'Prevent Screenshots';

  @override
  String get settingsPreventScreenshotForcedSub =>
      'Enforced by the server administrator (cannot be disabled on this server)';

  @override
  String get settingsPreventScreenshotCoupledSub =>
      'Blocks system screenshots and app switcher previews; coupled with anti-recording at the OS layer (both must be off to allow capture)';

  @override
  String get settingsPreventScreenshotIosSub =>
      'Hardware-level screenshot protection (screenshots appear blank/black)';

  @override
  String get settingsPreventRecordingTitle => 'Prevent Screen Recording';

  @override
  String get settingsPreventRecordingForcedSub =>
      'Enforced by the server administrator (cannot be disabled on this server)';

  @override
  String get settingsPreventRecordingCoupledSub =>
      'Blocks screen recording and capture (with live recording privacy overlay where supported)';

  @override
  String get settingsPreventRecordingIosSub =>
      'Automatically hides chat content when screen recording or AirPlay mirroring is active';

  @override
  String get settingsUnlockMethodHeader => 'Unlock Method';

  @override
  String get settingsUnlockMasterDefaultTitle =>
      'Local Master Password (Default, Highest Security)';

  @override
  String get settingsPinEnabledSubtitle =>
      'Enabled (6–8 digits; reverts to master password after 5 failed attempts)';

  @override
  String get settingsPinNotSetSubtitle => 'Not set — tap to enable';

  @override
  String get settingsDisableAndDelete => 'Disable & Delete';

  @override
  String get settingsBioHardwareTitle => 'Biometrics (Hardware-Backed)';

  @override
  String get settingsBioUnsupportedSubtitle =>
      'Hardware-backed biometric keys are not supported on this device (Android Keystore / iOS Keychain only)';

  @override
  String get settingsBioEnabledSubtitle =>
      'Enabled (auto-invalidated by the OS if biometric enrollment changes)';

  @override
  String get settingsBioAvailableSubtitle =>
      'Available — tap to verify master password and bind hardware key';

  @override
  String get settingsChangeMasterTitleTile => 'Change Local Master Password';

  @override
  String get settingsChangeMasterSubtitle =>
      'Re-wraps the key envelope only without rewriting chat history';

  @override
  String get settingsLocalDataHeader => 'Local Data';

  @override
  String get settingsWipeSubtitle =>
      'Danger: delete local database & keys, leave all groups, and clear conversation list';

  @override
  String get settingsWinCloseHeader => 'When Closing Window';

  @override
  String get settingsWinTrayTitle => 'Minimize to System Tray';

  @override
  String get settingsWinTraySubtitle =>
      'Stay connected in the background to keep receiving notifications (recommended)';

  @override
  String get settingsWinExitTitle => 'Exit Application';

  @override
  String get settingsWinExitSubtitle =>
      'Quit completely and disconnect; no notifications while closed';

  @override
  String get settingsAppInfoHeader => 'App Info';

  @override
  String get settingsAppNameLabel => 'App Name';

  @override
  String get settingsVersionLabel => 'Version';

  @override
  String get settingsCopyrightLabel => 'Copyright';

  @override
  String get settingsUpdatesHeader => 'Updates';

  @override
  String get settingsAutoUpdateSubtitle =>
      'Automatically check GitHub latest stable release on launch and notify when an update is available';

  @override
  String get settingsCheckUpdateTitle => 'Check for Updates';

  @override
  String get updateErrGitHubUnavailable =>
      'GitHub is temporarily unavailable. Please try again later.';

  @override
  String get updateErrFetchFailed =>
      'Failed to fetch release information. Please try again later.';

  @override
  String get updateErrInvalidFormat =>
      'Unexpected release data format. Please try again later.';

  @override
  String get updateErrTimeout =>
      'Timed out connecting to GitHub. Please try again later.';

  @override
  String get updateErrTls =>
      'Secure connection to GitHub failed. Please check your network.';

  @override
  String get updateErrNetwork =>
      'Unable to reach GitHub. Please check your internet connection.';

  @override
  String get updateErrParseFailed =>
      'Failed to parse release notes. Please try again later.';

  @override
  String get updateErrGeneric => 'Update check failed. Please try again later.';

  @override
  String get updateErrRateLimited =>
      'Too many update checks. Please try again later.';

  @override
  String updateDialogTitle(String version) {
    return 'Update Available: v$version';
  }

  @override
  String updateDialogVersionLine(String current, String latest) {
    return 'Current: v$current  ->  Latest: v$latest';
  }

  @override
  String updateDialogVersionLineWithDate(
    String current,
    String latest,
    String date,
  ) {
    return 'Current: v$current  ->  Latest: v$latest ($date)';
  }

  @override
  String get updateDialogDefaultBody =>
      'Visit the GitHub Releases page for details and installers.';

  @override
  String get updateLinkCopiedSnack => 'Download page link copied to clipboard';

  @override
  String get updateGoDownloadButton => 'Download';

  @override
  String get updateUntrustedUrlSnack =>
      'Blocked an untrusted update download URL';

  @override
  String get updateOpenBrowserFailedCopiedSnack =>
      'Could not open browser. Download link copied to clipboard.';

  @override
  String get updateCheckingSnack => 'Checking for the latest version…';

  @override
  String get updateNoNewerReleaseSnack =>
      'No newer stable release detected yet. Visit the Releases page to download.';

  @override
  String get updateOpenReleasesAction => 'Open Releases';

  @override
  String get updateCheckFailedOpenReleasesSnack =>
      'Update check failed. Visit GitHub Releases to download manually.';

  @override
  String get errGenericFallback => 'Operation failed. Please try again later.';

  @override
  String get errHttp400 => 'Invalid input. Please check and try again.';

  @override
  String get errHttp401 =>
      'Invalid username or password, or your session has expired. Please sign in again.';

  @override
  String get errHttp403 => 'You do not have permission to perform this action.';

  @override
  String get errHttp404 => 'Target account, group, or file was not found.';

  @override
  String get errHttp409 => 'Action conflict. Please refresh and try again.';

  @override
  String get errHttp413 => 'File is too large and exceeds the server limit.';

  @override
  String get errHttp426 =>
      'This server enforces screen protection. Please upgrade Qivern to the latest version.';

  @override
  String get errHttp429 => 'Too many requests. Please try again later.';

  @override
  String get errHttp5xx =>
      'Server is temporarily unavailable. Please try again later.';

  @override
  String get errTimeout =>
      'Connection to server timed out. Check your network, server address, or local network permission.';

  @override
  String get errTls =>
      'Failed to establish a secure connection. Check the server\'s HTTPS certificate.';

  @override
  String get errNetwork =>
      'Unable to connect to the server. Check your network connection or server address.';

  @override
  String get errWebSocket =>
      'Real-time connection to the server was lost. Check your network and try again.';

  @override
  String get errFileSystem =>
      'Failed to read or save local file. Check storage space and permissions.';

  @override
  String get errGalDenied =>
      'Gallery permission denied. Please enable it in system settings and try again.';

  @override
  String get errGalNoSpace => 'Not enough storage space to save to gallery.';

  @override
  String get errGalUnsupported =>
      'This media format is not supported by the system gallery.';

  @override
  String get errGalGeneric =>
      'Failed to save to gallery. Please try again later.';

  @override
  String get errFormat => 'Invalid data format.';

  @override
  String get errArgument => 'Invalid input. Please check and try again.';

  @override
  String get errSignalUntrustedIdentity =>
      'Contact safety number has changed. Please verify it first.';

  @override
  String get errSignalInvalidMessage =>
      'Local key or data verification failed. Check your password or reset local data.';

  @override
  String get errSignalSessionInvalid =>
      'Encrypted session is invalid. Please retry or reconnect.';

  @override
  String get errSignalGeneric =>
      'Message encryption/decryption failed. Please try again later.';

  @override
  String get errCameraDenied =>
      'Camera permission denied. Please allow camera access in system settings.';

  @override
  String get errPhotoDenied =>
      'Photo library permission denied. Please allow photo access in system settings.';

  @override
  String get errAuthCanceled => 'Biometric verification cancelled.';

  @override
  String get errAuthLockout =>
      'Too many failed biometric attempts. Try again later or use your master password.';

  @override
  String get errAuthFailed => 'Biometric verification failed or was cancelled.';

  @override
  String get errKeyInvalidated =>
      'Device biometrics changed. Please unlock with your local master password.';

  @override
  String get errBiometricUnsupported =>
      'Hardware biometrics are not supported on this device. Use master password or PIN.';

  @override
  String get errInvalidAttachmentId => 'Invalid attachment identifier';

  @override
  String get errInvalidServerUrl => 'Invalid server address format';

  @override
  String get errUnsupportedUrlScheme =>
      'Only https:// or local LAN http:// addresses are supported';

  @override
  String get errPublicServerMustHttps =>
      'Public servers must use encrypted https:// connections';

  @override
  String get errAttachmentExceedsMemoryDownload =>
      'Attachment exceeds in-memory download limit; use streaming download';

  @override
  String get errAttachmentExceedsMemoryDecrypt =>
      'Attachment exceeds in-memory decryption limit; use streaming file decryption';

  @override
  String get errAttachmentInvalidChunkHeader =>
      'Invalid chunked attachment chunk-size header';

  @override
  String get errAttachmentTruncatedLength =>
      'Truncated chunked attachment length field';

  @override
  String get errAttachmentInvalidChunkCiphertext =>
      'Invalid or truncated chunked attachment ciphertext';

  @override
  String get errAttachmentMissingFinalChunk =>
      'Chunked attachment is missing the final chunk';

  @override
  String get errLegacyAttachmentExceedsMemory =>
      'Legacy non-chunked attachment exceeds safe memory limit';

  @override
  String get errImageUnsupportedOrCorrupt =>
      'Unsupported image format or corrupted file';

  @override
  String get errImageTooHighResOrCorrupt =>
      'Image resolution exceeds the 40 MP safety limit or file is corrupted';

  @override
  String get errImageTooHighRes =>
      'Image resolution exceeds the 40 MP safety limit. Please resize it before sending.';

  @override
  String get errImageEmpty => 'Image file is empty';

  @override
  String get errImageTooLargeAfterCompress =>
      'Image is still too large after compression. Please choose a smaller image.';

  @override
  String get errDbLocked => 'Database is locked';

  @override
  String get errDbDecryptFailed => '[Decryption failed]';

  @override
  String get errDbCiphertextInvalid =>
      'Database ciphertext is invalid or corrupted';

  @override
  String errDbMigrationFailed(int count) {
    return 'Legacy chat history re-encryption aborted ($count rows failed to decrypt); rolled back and kept original key';
  }

  @override
  String get errVaultLocked => 'Local vault is locked';

  @override
  String get errSignalVaultLocked =>
      'Local vault is locked; access to Signal key material denied';

  @override
  String get errSignalCiphertextInvalid =>
      'Signal ciphertext is invalid or corrupted';

  @override
  String get errSignalStrictEnc1 =>
      'Strict encryption mode enabled; legacy enc1 downgrade rejected';

  @override
  String get errSignalStrictPlaintext =>
      'Strict encryption mode enabled; plaintext fallback rejected';

  @override
  String get errIdentityNotInitialized => 'Identity key is not initialized';

  @override
  String get errCiphertextTooShort => 'Invalid ciphertext length';

  @override
  String get errSessionLockedOrSwitched => 'Session is locked or switched';

  @override
  String get errSessionLockedOrClosed => 'Session is locked or closed';

  @override
  String get errUnlockCancelled => 'Unlock cancelled';

  @override
  String get errCannotUnlockNow => 'Unable to unlock right now';

  @override
  String get errAppLocked => 'App is locked. Please unlock first.';

  @override
  String get errAuthExpired => 'Session expired. Please sign in again.';

  @override
  String get errKickedByOtherDevice =>
      'Signed in on another device. Tap the top banner to take over.';

  @override
  String get errKickedShort => 'Signed in on another device';

  @override
  String get errNotConnectedReconnectFailed =>
      'Not connected to server and auto-reconnect failed. Check your network and try again.';

  @override
  String get errConnectionLost => 'Connection lost. Please try again.';

  @override
  String get errServerError => 'Server error';

  @override
  String get errAttachmentInfoIncomplete =>
      'Attachment metadata is incomplete and cannot be downloaded';

  @override
  String get errFileEmptyCannotSend => 'File is empty and cannot be sent';

  @override
  String get errFileExceedsLimit => 'File exceeds the 50 MB limit';

  @override
  String get errNotInGroup =>
      'You are no longer in this group and cannot send messages';

  @override
  String get errGroupNoOtherMembers => 'No other members in this group';

  @override
  String errGroupSendAllFailed(String members) {
    return 'Delivery failed; the following members have not initialized their keys yet (ask them to sign in once): $members';
  }

  @override
  String errGroupSendPartialFailed(String members) {
    return 'The following members have not initialized their keys yet and did not receive this message: $members';
  }

  @override
  String get errDisconnectedOrLocked =>
      'Disconnected or app locked. Please try again.';

  @override
  String get errServerNoResponse =>
      'Server did not respond. Please check your network.';

  @override
  String get errNoSafetyNumberSession =>
      'No encrypted session established with this contact yet. Exchange a message first to view the safety number.';

  @override
  String get errClientClosed => 'Client closed';

  @override
  String get errWipeServerGroupsFailed =>
      'Failed to clear server group memberships (if offline, you may need to leave groups manually after reconnecting)';

  @override
  String get errWipeLockFailed => 'Failed to lock local session';

  @override
  String get errWipeDbFailed => 'Failed to delete local chat database';

  @override
  String get errWipeVaultFailed => 'Failed to delete local vault keys';

  @override
  String get errWipeSignalFailed => 'Failed to delete Signal keys';

  @override
  String get errWipeSessionFailed => 'Failed to clear saved session';

  @override
  String errIncomingGroupKeyChanged(String member) {
    return 'Member $member\'s safety number has changed. Please verify and confirm it before continuing.';
  }

  @override
  String get errIncomingPeerKeyChanged =>
      'Contact\'s safety number has changed. Please verify and confirm it before continuing.';

  @override
  String errIncomingGroupKeyUnsynced(String member) {
    return 'Member $member\'s device keys are not synced yet. Ask them to sign in again.';
  }

  @override
  String get errIncomingPeerKeyUnsynced =>
      'Contact\'s device keys are not synced yet. Ask them to sign in again.';

  @override
  String get errIncomingDecryptResync =>
      'Received a message that could not be decrypted. Resynchronizing encrypted session.';

  @override
  String get errIncomingDecryptRetry =>
      'Received a message that could not be decrypted right now. You may retry later.';

  @override
  String get errIncomingDecryptTempError =>
      'Temporary error decrypting message. Please try again later.';

  @override
  String get vaultWrongPassword => 'Incorrect local master password';

  @override
  String vaultRateLimited(int seconds) {
    return 'Too many failed master password attempts. Please wait ${seconds}s before retrying.';
  }

  @override
  String vaultWrongPin(int remaining) {
    return 'Incorrect PIN. $remaining attempts remaining.';
  }

  @override
  String get vaultPinLocked =>
      'PIN entered incorrectly 5 times. Quick PIN unlock has been cleared; please unlock with your local master password.';

  @override
  String get vaultBioFailed =>
      'Biometric verification failed. Try again or unlock with your master password.';

  @override
  String get vaultBioInvalidated =>
      'Device biometrics changed. Biometric unlock key was invalidated; please unlock with your local master password.';

  @override
  String get vaultBioUnsupportedPlatform =>
      'Hardware-backed biometrics are not supported on this platform. Use master password or PIN.';

  @override
  String get vaultBioEnableFailed =>
      'Failed to enable hardware biometric unlock';

  @override
  String get vaultBioCanceledNotEnabled =>
      'Biometric verification cancelled; not enabled';

  @override
  String get vaultBioLockoutWait =>
      'Too many failed biometric attempts; temporarily locked by the system. Try again later.';

  @override
  String get vaultBioFailedNotEnabled =>
      'Biometric verification failed; not enabled';

  @override
  String get vaultBioEnableRetry =>
      'Failed to enable biometric verification. Please try again.';

  @override
  String get vaultBioUnsupportedUnlock =>
      'Hardware-backed biometrics are not supported on this platform. Unlock with your local master password.';

  @override
  String get vaultBioCanceledUnlock =>
      'Biometric verification cancelled. Retry or unlock with your master password.';

  @override
  String get vaultBioLockoutUnlock =>
      'Too many biometric attempts; locked by the system. Please unlock with your master password.';

  @override
  String vaultMasterMinLength(int min) {
    return 'Local master password must be at least $min characters';
  }

  @override
  String get vaultAlreadyExists =>
      'A local vault already exists for this account. Unlock it or reset local data.';

  @override
  String get vaultLegacyKeyNotFound =>
      'Legacy plaintext database key not found';

  @override
  String vaultNewMasterMinLength(int min) {
    return 'New password must be at least $min characters';
  }

  @override
  String get vaultPinNotEnabled =>
      'PIN unlock is not enabled. Please use your local master password.';

  @override
  String get vaultPinMetaCorrupt => 'PIN metadata is corrupted';

  @override
  String get vaultPinDataErrorNoPenalty =>
      'PIN unlock data error (attempts not deducted). Use your master password or reconfigure PIN.';

  @override
  String get vaultBioEnableReason =>
      'Authenticate to enable hardware-backed biometric unlock';

  @override
  String get vaultBioUnlockReason => 'Authenticate to unlock Qivern';

  @override
  String get vaultBioPromptTitleEnable => 'Biometric Verification';

  @override
  String get vaultBioPromptTitleUnlock => 'Biometric Unlock';

  @override
  String get vaultBioPromptCancel => 'Cancel';

  @override
  String get vaultBioPromptUsePassword => 'Use Password';

  @override
  String get vaultBioNotEnabled => 'Biometric unlock is not enabled';

  @override
  String get vaultBioUnavailableNow =>
      'Hardware biometrics are currently unavailable on this device. Unlock with your local master password.';

  @override
  String get vaultBioLegacyNonHardware =>
      'Legacy non-hardware biometric data was detected and cleared. Re-enable using your master password.';

  @override
  String get vaultBioMetaCorrupt =>
      'Biometric unlock metadata is corrupted and has been cleared. Unlock with your local master password.';

  @override
  String get vaultNotInitialized => 'Local vault has not been initialized';

  @override
  String get vaultMetaCorrupt => 'Local vault metadata is corrupted';

  @override
  String get vaultDataCorruptReset =>
      'Local vault data is corrupted and unreadable. Please reset local data.';

  @override
  String get mediaPreviewImage => '[Image]';

  @override
  String mediaPreviewVideo(String name) {
    return '[Video] $name';
  }

  @override
  String mediaPreviewFile(String name) {
    return '[File] $name';
  }

  @override
  String get mediaInvalidImage => '[Invalid image message]';

  @override
  String get mediaCorruptOrLargeImage => '[Corrupted or oversized image]';

  @override
  String get mediaInvalidVideo => '[Invalid video message]';

  @override
  String get mediaInvalidFile => '[Invalid file message]';

  @override
  String get notifChannelName => 'Encrypted Messages';

  @override
  String get notifChannelDesc =>
      'Notifications for new encrypted Qivern messages';

  @override
  String get notifTitle => 'New Message';

  @override
  String get notifBody =>
      'You have a new encrypted message. Open Qivern to view it.';

  @override
  String get trayShowWindow => 'Show Window';

  @override
  String get trayExitApp => 'Exit';
}
