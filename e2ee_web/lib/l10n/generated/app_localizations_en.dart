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
  String get commonSend => 'Send';

  @override
  String get commonEdit => 'Edit';

  @override
  String get commonLater => 'Later';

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
  String get commonEnabled => 'Enabled';

  @override
  String get commonDisabled => 'Disabled';

  @override
  String get commonEnforced => 'Enforced';

  @override
  String get commonNotEnforced => 'Not enforced';

  @override
  String get commonBack => 'Back';

  @override
  String get commonNext => 'Next';

  @override
  String get commonRetry => 'Retry';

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
  String get langCardSubtitleZh => 'Simplified Chinese';

  @override
  String get langCardSubtitleEn => '英语';

  @override
  String get langShortZh => '中文';

  @override
  String get langShortEn => 'EN';

  @override
  String get langSwitchTooltip => 'Switch language';

  @override
  String get loginHeading => 'Connect to your chat server';

  @override
  String get loginSubheading =>
      'Use the server address and account provided by your administrator.';

  @override
  String get loginServerLabel => 'Server address';

  @override
  String get loginRecentServersTooltip => 'Recent servers';

  @override
  String get loginUsernameLabel => 'Username';

  @override
  String get loginPasswordLabel => 'Password';

  @override
  String get loginAutoLoginLabel => 'Sign in automatically in this browser';

  @override
  String get loginButton => 'Sign In';

  @override
  String get loginBrowserStorageNotice =>
      'Chat history is stored in this browser. Clearing site data will delete local history.';

  @override
  String get loginErrReadStorage =>
      'Failed to read browser data. Please allow local storage for this site and try again.';

  @override
  String get loginErrEmptyServer => 'Please enter a server address.';

  @override
  String get loginErrEmptyUsername => 'Please enter your username.';

  @override
  String get loginErrEmptyPassword => 'Please enter your password.';

  @override
  String get loginErrFailed => 'Sign-in failed. Please try again later.';

  @override
  String get unlockTitleWelcome => 'Welcome & Setup';

  @override
  String get unlockTitleLocked => 'Unlock Local Encrypted Data';

  @override
  String get unlockSwitchAccount => 'Switch Account';

  @override
  String get unlockLockedHint =>
      'Local chat history and Signal keys are locked';

  @override
  String get unlockBiometricButton => 'Unlock with Biometrics';

  @override
  String get unlockPinLabel => 'Enter PIN (6–8 digits)';

  @override
  String get unlockPinButton => 'Unlock with PIN';

  @override
  String get unlockPasswordLabel => 'Enter local master password';

  @override
  String get unlockPasswordButton => 'Unlock with Master Password';

  @override
  String unlockWaitSeconds(int seconds) {
    return 'Please wait ${seconds}s before trying again';
  }

  @override
  String get unlockUsePassword => 'Use Master Password';

  @override
  String get unlockUsePin => 'Use PIN';

  @override
  String get unlockUseBiometric => 'Use Biometrics';

  @override
  String get unlockForgotReset => 'Forgot master password / Reset local data';

  @override
  String get unlockErrEmptyPassword =>
      'Please enter your local master password.';

  @override
  String get unlockErrPasswordFailed =>
      'Unlock failed. Please check your master password.';

  @override
  String unlockErrPinLength(int min, int max) {
    return 'Please enter a $min–$max digit PIN.';
  }

  @override
  String get unlockErrPinFailed => 'PIN verification failed. Please try again.';

  @override
  String get unlockErrBiometricFailed =>
      'Biometric verification failed. Please unlock with your password.';

  @override
  String get unlockErrSwitchAccountFailed =>
      'Failed to switch account. Please try again.';

  @override
  String get unlockErrResetFailed =>
      'Failed to reset local data. Please try again.';

  @override
  String get unlockErrSessionRelocked =>
      'Failed to open session. Your local vault has been re-locked; please unlock again.';

  @override
  String get unlockResetDialogTitle => 'Reset Local Encrypted Data';

  @override
  String unlockResetDialogBody(String username) {
    return 'This will permanently delete local data for \"$username\" on this device:\n• Local chat history database (no previous group or direct chat names kept)\n• Automatically leave all joined groups and clear undelivered offline messages\n• Local vault master key and quick-unlock slots\n• Local Signal identity key and session keys\n\nAfter resetting, you can set a new local master password and continue using Qivern (contacts will need to re-verify your safety number).';
  }

  @override
  String unlockResetConfirmLabel(String username) {
    return 'Type \"$username\" or \"RESET\" to confirm';
  }

  @override
  String get unlockResetConfirmButton => 'Confirm Reset';

  @override
  String welcomeTitle(String appName) {
    return 'Welcome to $appName';
  }

  @override
  String welcomeAccountWithServer(String username, String server) {
    return 'Signed in as $username ($server)';
  }

  @override
  String welcomeAccountOnly(String username) {
    return 'Signed in as $username';
  }

  @override
  String get welcomeIntro =>
      'First time using this account here? Customize your preferences below (you can change them anytime in Settings).';

  @override
  String get welcomeStepMaster => '1. Master Password';

  @override
  String get welcomeStepUnlockNew => '2. Unlock & Lock';

  @override
  String get welcomeStepNotifNew => '3. Alerts & Updates';

  @override
  String get welcomeStepUnlockExisting => '1. Unlock & Lock';

  @override
  String get welcomeStepNotifExisting => '2. Alerts & Updates';

  @override
  String get welcomeFinishButton => 'Finish & Start Chatting';

  @override
  String get welcomeMasterHint =>
      'Set a local master password to encrypt chat history and Signal private keys in this browser. If forgotten, local message history cannot be recovered.';

  @override
  String get welcomeMasterLabel =>
      'Set local master password (at least 8 characters)';

  @override
  String get welcomeMasterConfirmLabel => 'Confirm local master password';

  @override
  String welcomeErrMasterMinLen(int min) {
    return 'Local master password must be at least $min characters.';
  }

  @override
  String get welcomeErrMasterMismatch => 'Master passwords do not match.';

  @override
  String welcomeErrPinFormat(int min, int max) {
    return 'PIN must be $min–$max digits.';
  }

  @override
  String get welcomeErrPinMismatch => 'PINs do not match.';

  @override
  String get welcomeErrNeedMasterForPin =>
      'Please enter your local master password to enable the new PIN.';

  @override
  String get welcomeErrBioUnsupported =>
      'Hardware biometric unlock is not supported on this device. Please choose Master Password or PIN.';

  @override
  String get welcomeErrNeedMasterForBio =>
      'Please enter your local master password to bind the biometric key.';

  @override
  String get welcomeErrSaveFailed =>
      'Failed to save settings. Please try again.';

  @override
  String get welcomeUnlockMethodHeader => 'Unlock Method';

  @override
  String get welcomeMethodPasswordTitle =>
      'Master Password (Recommended, Most Secure)';

  @override
  String get welcomeMethodPasswordSub =>
      'Enter your full master password every time you unlock';

  @override
  String get welcomeMethodPinTitle => 'Quick PIN Unlock';

  @override
  String get welcomeMethodPinSub =>
      '6–8 digits; falls back to master password after 5 wrong attempts';

  @override
  String get welcomeNewPinOptionalLabel =>
      'New PIN (leave blank to keep current, or enter 6–8 digits)';

  @override
  String get welcomeSetPinLabel => 'Set PIN (6–8 digits)';

  @override
  String get welcomeConfirmPinLabel => 'Confirm PIN';

  @override
  String get welcomeVerifyMasterForPinLabel =>
      'Verify master password (to bind PIN)';

  @override
  String get welcomeMethodBioTitle => 'Biometrics (Fingerprint / Face)';

  @override
  String get welcomeMethodBioSubAvailable =>
      'Bind quick biometric unlock using the system hardware keystore';

  @override
  String get welcomeMethodBioSubUnavailable =>
      'Hardware-bound biometrics are not available here (Android / iOS only)';

  @override
  String get welcomeVerifyMasterForBioLabel =>
      'Verify master password (to bind hardware biometric key)';

  @override
  String get welcomeAppLockHeader => 'App Lock Policy';

  @override
  String get welcomeWarmStartTitle => 'Skip Unlock on Warm Resume';

  @override
  String get welcomeWarmStartSubOn =>
      'No re-verification when returning from background (cold start still requires unlock)';

  @override
  String get welcomeWarmStartSubOff =>
      'Locks automatically when backgrounded; verification required on every resume';

  @override
  String get welcomeAutoLockTimeoutLabel => 'Background Auto-Lock Timeout';

  @override
  String get welcomeNotifHeader => 'Notifications';

  @override
  String get welcomeNotifTitle => 'New Message Notifications';

  @override
  String get welcomeNotifSub =>
      'Show privacy-preserving notifications when in the background or another chat (hides sender and content)';

  @override
  String get welcomeUpdateHeader => 'Updates';

  @override
  String get welcomeAutoUpdateTitle => 'Check for Updates on Startup';

  @override
  String get welcomeAutoUpdateSub =>
      'Automatically check GitHub for the latest stable release (excluding drafts) on startup';

  @override
  String get homeMenuNewDm => 'New Direct Chat';

  @override
  String get homeMenuNewGroup => 'Create Group';

  @override
  String get homeMenuServerMembers => 'View Server Members';

  @override
  String get homeMembersDisabled =>
      'The server administrator has disabled the member list.';

  @override
  String homeMembersHeaderOnline(int online, int total) {
    return 'Server Members ($online/$total online)';
  }

  @override
  String homeMembersHeaderTotal(int total) {
    return 'Server Members ($total)';
  }

  @override
  String get homeMembersRefreshTooltip => 'Refresh member list';

  @override
  String get homeMembersRefreshFailed => 'Failed to refresh member list.';

  @override
  String get homeMembersLoading => 'Loading member list…';

  @override
  String get homeMembersOfflineHint =>
      'Not connected to the server. Connect to view the member list.';

  @override
  String get homeNewChatTitle => 'New Chat';

  @override
  String get homePeerUsernameLabel => 'Peer username';

  @override
  String get homeErrEmptyPeer => 'Please enter a username.';

  @override
  String get homeSelectFromServerMembers => 'Select from server members:';

  @override
  String get homeConnectedSemantics => 'Connected to server';

  @override
  String get homeDisconnectedSemantics => 'Disconnected from server';

  @override
  String get homeConnectedTooltip => 'Server connected';

  @override
  String get homeDisconnectedTooltip => 'Server disconnected';

  @override
  String get homeServerMembersTooltip => 'Server members';

  @override
  String get homeLockNowTooltip => 'Lock now';

  @override
  String get homeRefreshGroupsAndMembersTooltip => 'Refresh groups and members';

  @override
  String get homeRefreshGroupsTooltip => 'Refresh groups';

  @override
  String get homeReconnectTooltip => 'Reconnect';

  @override
  String get homeRefreshFailed =>
      'Refresh failed. Please check your connection and try again.';

  @override
  String get homeSettingsTooltip => 'Settings';

  @override
  String get homeSearchHint => 'Search conversations';

  @override
  String get homeClearSearchTooltip => 'Clear search';

  @override
  String get homeBannerCheckUpdate => 'Check Updates';

  @override
  String get homeBannerRelogin => 'Sign In Again';

  @override
  String get homeBannerKicked =>
      'Signed in on another device (tap to take over)';

  @override
  String get homeBannerReconnecting =>
      'Disconnected, reconnecting (tap to retry)';

  @override
  String get homeBannerOffline => 'Not connected to server (tap to retry)';

  @override
  String get homeEmptySearch => 'No matching conversations';

  @override
  String get homeEmptyWithMembers =>
      'No conversations yet. Tap the members icon above or + below to start chatting.';

  @override
  String get homeEmptyDefault =>
      'No conversations yet. Tap + below to start a direct or group chat.';

  @override
  String get homeSafetyNumberChangedTooltip =>
      'Safety number changed — verification needed';

  @override
  String homeUnreadSemantics(int count) {
    return '$count unread messages';
  }

  @override
  String get homeFabTooltip => 'New direct or group chat';

  @override
  String get homeWidePlaceholder => 'Select a conversation or start a new chat';

  @override
  String homeYesterdayTime(String time) {
    return 'Yesterday $time';
  }

  @override
  String get groupDefaultName => 'Group Chat';

  @override
  String get groupCreateTitle => 'Create Encrypted Group';

  @override
  String get groupNameLabel => 'Group name';

  @override
  String get groupNameHint => 'e.g. Project Team';

  @override
  String get groupMembersLabel => 'Member usernames (comma or space separated)';

  @override
  String get groupMembersHint =>
      'e.g. alice, bob (you are added automatically)';

  @override
  String get groupPickMembersLabel => 'Pick server members:';

  @override
  String get groupErrEmptyName => 'Please enter a group name.';

  @override
  String get groupErrEmptyMembers => 'Please enter at least one other member.';

  @override
  String get groupErrCreateFailed =>
      'Failed to create group. Check your connection and usernames.';

  @override
  String groupInfoTitleOnline(String name, int total, int online) {
    return '$name ($total members, $online online)';
  }

  @override
  String groupInfoTitle(String name, int total) {
    return '$name ($total members)';
  }

  @override
  String get groupLeave => 'Leave Group';

  @override
  String get groupLeaveFailed =>
      'Failed to leave group. Please check your connection and try again.';

  @override
  String get groupInviteTitle => 'Invite New Member';

  @override
  String groupInviteSuccess(String name) {
    return 'Invited $name to the group.';
  }

  @override
  String get groupInviteFailed =>
      'Failed to invite member. Please verify the username.';

  @override
  String groupSubtitleOnline(int total, int online) {
    return '$total members ($online online) · End-to-end encrypted';
  }

  @override
  String groupSubtitle(int total) {
    return '$total members · End-to-end encrypted';
  }

  @override
  String get groupMembersAndSafetyTooltip => 'Group members & safety numbers';

  @override
  String get groupErrNotMember => 'You are no longer a member of this group.';

  @override
  String get groupErrNoOtherMembers =>
      'There are no other members in this group.';

  @override
  String groupErrAllUninitialized(String peers) {
    return 'Send failed. These members have not initialized keys yet (ask them to sign in once): $peers';
  }

  @override
  String groupNoticePartialUndelivered(String peers) {
    return 'Not delivered to members who have not initialized keys yet: $peers';
  }

  @override
  String get chatInputHint => 'Type a message';

  @override
  String get chatSendTooltip => 'Send';

  @override
  String get chatAttachTooltip => 'Send image / video / file';

  @override
  String get chatSendFailed =>
      'Failed to send message. Please try again later.';

  @override
  String get chatAttachImageTitle => 'Send Image';

  @override
  String get chatAttachImageSub => 'Choose a local image';

  @override
  String get chatAttachVideoTitle => 'Send Video';

  @override
  String get chatAttachVideoSub => 'End-to-end encrypted, up to 50 MB';

  @override
  String get chatAttachFileTitle => 'Send File';

  @override
  String get chatAttachFileSub =>
      'Any document or archive, end-to-end encrypted, up to 50 MB';

  @override
  String get chatPickerLabelImage => 'Images';

  @override
  String get chatPickerLabelVideo => 'Videos';

  @override
  String get chatErrPickImage =>
      'Failed to pick image. Please check file permissions.';

  @override
  String get chatErrProcessImage =>
      'Failed to process image. Please try another image.';

  @override
  String get chatErrPickVideo =>
      'Failed to pick video. Please check file permissions.';

  @override
  String get chatErrReadVideo =>
      'Failed to read video. Please select it again.';

  @override
  String get chatErrPickFile => 'Failed to pick file. Please try again.';

  @override
  String get chatErrReadFile =>
      'Failed to read file. Please check that the file is intact.';

  @override
  String get chatSafetyTitle => 'Safety Number Changed';

  @override
  String chatSafetyBody(String peer) {
    return 'The safety number for \"$peer\" has changed. They may have switched devices, or someone may be attempting a man-in-the-middle attack.';
  }

  @override
  String get chatSafetyVerifyHint =>
      'Verify the 60-digit safety number below with them via a trusted channel (in person or by phone):';

  @override
  String get chatSafetyTrustButton => 'Verified, Trust New Key';

  @override
  String get chatSafetyTrustedSnack => 'New safety number trusted.';

  @override
  String get chatSafetyChangedAgainSnack =>
      'Their safety number changed again. Please re-verify.';

  @override
  String get chatSafetyAcceptFailed =>
      'Failed to confirm new safety number. Please try again.';

  @override
  String get chatSafetyCancelledSnack => 'Cancelled. Message was not sent.';

  @override
  String chatSafetyDialogTitle(String peer) {
    return 'Safety Number with $peer';
  }

  @override
  String get chatSafetyViewFailed =>
      'Unable to view safety number yet. Send a message first to establish a session.';

  @override
  String get chatSafetyViewTooltip => 'View safety number';

  @override
  String get chatSafetyToolbarTooltip => 'Safety number';

  @override
  String get chatCloseTooltip => 'Close chat';

  @override
  String get chatDangerTitle => 'Security Warning';

  @override
  String chatDangerBody(String fileName) {
    return 'The file \"$fileName\" is an executable, script, or potentially dangerous file type that could contain malicious code.\nMake sure you trust the source before downloading. Continue anyway?';
  }

  @override
  String get chatDangerContinue => 'Download Anyway';

  @override
  String get chatAttachmentDownloadFailed =>
      'Failed to download or decrypt file. Please try again.';

  @override
  String get chatEncryptedVideo => 'Encrypted video';

  @override
  String get chatEncryptedFile => 'Encrypted file';

  @override
  String get chatPlay => 'Play';

  @override
  String get chatDownload => 'Download';

  @override
  String get chatDecryptSaveAs => 'Decrypt & Save';

  @override
  String chatPeerStatusE2ee(String status) {
    return '$status · End-to-end encrypted';
  }

  @override
  String get chatBannerDisconnected =>
      'Disconnected — reconnect to send messages (tap to retry)';

  @override
  String chatBannerGroupKeyChanged(String peer) {
    return 'Group member $peer\'s safety number changed — verify to trust';
  }

  @override
  String get chatBannerPeerKeyChanged =>
      'Contact\'s safety number changed — verify to trust';

  @override
  String get chatBannerVerifyButton => 'Verify';

  @override
  String get chatLoadEarlier => 'Load earlier messages';

  @override
  String chatPendingImageSub(String size) {
    return '$size · Tap Send to deliver';
  }

  @override
  String get chatPendingImageCancelTooltip => 'Remove image';

  @override
  String chatPendingAttachmentSub(String kind, String size) {
    return '$kind · $size · Tap Send to encrypt and deliver';
  }

  @override
  String get chatPendingAttachmentCancelTooltip => 'Remove attachment';

  @override
  String get chatKindVideo => 'Video';

  @override
  String get chatKindFile => 'File';

  @override
  String get chatSaveImageTooltip => 'Save image';

  @override
  String chatNoticeGroupIdentityChanged(String peer) {
    return 'Group member $peer\'s safety number has changed. Please verify it before continuing.';
  }

  @override
  String get chatNoticePeerIdentityChanged =>
      'This contact\'s safety number has changed. Please verify it before continuing.';

  @override
  String chatNoticeGroupKeyNotSynced(String peer) {
    return 'Group member $peer\'s device keys are not synced yet. Ask them to sign in again.';
  }

  @override
  String get chatNoticePeerKeyNotSynced =>
      'This contact\'s device keys are not synced yet. Ask them to sign in again.';

  @override
  String get chatNoticeDecryptResync =>
      'Received a message that couldn\'t be decrypted yet. Resyncing encrypted session.';

  @override
  String get chatNoticeDecryptRetry =>
      'Received a message that couldn\'t be decrypted. Please try again later.';

  @override
  String get chatNoticeDecryptTempError =>
      'Temporary error while decrypting a message. Please try again later.';

  @override
  String get chatVideoPlayError =>
      'Unable to play this video. The format may be unsupported or the file may be damaged.';

  @override
  String get chatVideoDownloadTooltip => 'Download video';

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
  String get mediaCorruptOrOversizeImage => '[Corrupted or oversized image]';

  @override
  String get mediaInvalidVideo => '[Invalid video message]';

  @override
  String get mediaInvalidFile => '[Invalid file message]';

  @override
  String get mediaErrImageTooLarge => 'Image exceeds the 50 MB limit.';

  @override
  String get mediaErrVideoEmpty => 'Video file is empty.';

  @override
  String get mediaErrVideoTooLarge =>
      'Video exceeds the 50 MB limit. Please choose a smaller video.';

  @override
  String get mediaErrFileEmpty => 'File is empty.';

  @override
  String get mediaErrFileEmptySend => 'File is empty and cannot be sent.';

  @override
  String get mediaErrFileTooLarge => 'File exceeds the 50 MB limit.';

  @override
  String get mediaErrAttachmentTooLarge =>
      'Attachment exceeds the 50 MB limit.';

  @override
  String get mediaErrUnsupportedImage =>
      'Unsupported image format or corrupted file.';

  @override
  String get mediaErrImageResCorrupt =>
      'Image resolution is too high (over 40 MP safety limit) or the file is corrupted.';

  @override
  String get mediaErrImageResTooHigh =>
      'Image resolution is too high (over 40 MP safety limit). Please compress it before sending.';

  @override
  String get mediaErrImageEmpty => 'Image file is empty.';

  @override
  String get mediaErrImageStillTooLarge =>
      'Image still exceeds the size limit after compression. Please choose a smaller image.';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsSectionAccount => 'Account & Server';

  @override
  String get settingsSectionSecurity => 'Security';

  @override
  String get settingsSectionNotifications => 'Notifications';

  @override
  String get settingsSectionAbout => 'About';

  @override
  String get settingsLanguage => 'Language';

  @override
  String get settingsLanguageDialogTitle => 'Choose Language';

  @override
  String settingsSecuritySummary(String method) {
    return 'Unlock: $method · App lock · Local data';
  }

  @override
  String get settingsMethodPassword => 'Master password';

  @override
  String get settingsMethodPin => 'PIN';

  @override
  String get settingsMethodBiometric => 'Biometrics';

  @override
  String get settingsNotifEnabledSummary => 'New message notifications enabled';

  @override
  String get settingsNotifDisabledSummary =>
      'New message notifications disabled';

  @override
  String get settingsPromptMasterTitle => 'Verify Local Master Password';

  @override
  String get settingsMasterPasswordLabel => 'Local master password';

  @override
  String get settingsSwitchedPassword => 'Switched to master password unlock.';

  @override
  String get settingsSwitchedPin =>
      'Switched to PIN unlock (falls back to master password after 5 wrong attempts).';

  @override
  String get settingsSwitchedBio =>
      'Switched to hardware-bound biometric unlock.';

  @override
  String get settingsBioUnsupportedSnack =>
      'Hardware-bound biometric keys are not supported on this device. Please use Master Password or PIN.';

  @override
  String get settingsErrEnterCurrentMaster =>
      'Please enter your current local master password.';

  @override
  String get settingsErrSetPinFailed => 'Failed to set PIN. Please try again.';

  @override
  String get settingsPinDialogTitleEdit => 'Change PIN';

  @override
  String get settingsPinDialogTitleEnable => 'Enable Quick PIN Unlock';

  @override
  String get settingsPinDialogHint =>
      'Verify your local master password first. PIN must be 6–8 digits and resets to master password after 5 failed attempts.';

  @override
  String get settingsNewPinLabel => 'New PIN (6–8 digits)';

  @override
  String get settingsPinSavedSnack => 'PIN saved.';

  @override
  String get settingsDisablePinTitle => 'Disable & Delete PIN';

  @override
  String get settingsDisablePinBody =>
      'Disable and permanently delete your quick-unlock PIN slot? You will unlock using your master password or biometrics instead.';

  @override
  String get settingsConfirmDelete => 'Delete';

  @override
  String get settingsPinDisabledSnack => 'PIN unlock disabled and deleted.';

  @override
  String get settingsPinDisableFailed =>
      'Failed to delete PIN. Please try again.';

  @override
  String get settingsEnableBioPrompt =>
      'Verify master password to enable biometrics';

  @override
  String get settingsEnableBioFailed =>
      'Failed to enable biometrics. Please try again.';

  @override
  String get settingsDisableBioTitle => 'Disable & Delete Biometrics';

  @override
  String get settingsDisableBioBody =>
      'Disable biometric unlock and remove the hardware key slot? You will unlock using your master password or PIN instead.';

  @override
  String get settingsBioDisabledSnack =>
      'Biometric unlock disabled and deleted.';

  @override
  String get settingsBioDisableFailed =>
      'Failed to disable biometrics. Please try again.';

  @override
  String settingsErrNewMasterMinLen(int min) {
    return 'New password must be at least $min characters.';
  }

  @override
  String get settingsErrNewMasterMismatch => 'New passwords do not match.';

  @override
  String get settingsErrChangeMasterFailed =>
      'Failed to change master password. Please check your current password.';

  @override
  String get settingsChangeMasterTitle => 'Change Local Master Password';

  @override
  String get settingsChangeMasterHint =>
      'Changing your master password only re-wraps the local master key envelope without rewriting chat history or Signal sessions.';

  @override
  String get settingsCurrentMasterLabel => 'Current local master password';

  @override
  String get settingsNewMasterLabel =>
      'New local master password (at least 8 characters)';

  @override
  String get settingsConfirmNewMasterLabel =>
      'Confirm new local master password';

  @override
  String get settingsMasterChangedSnack =>
      'Master password changed. Previous PIN/biometric quick-unlock slots have been reset.';

  @override
  String get settingsAutoLockTitle => 'Auto-Lock Timeout';

  @override
  String get settingsAutoLockImmediate => 'Immediately';

  @override
  String get settingsAutoLockBgImmediate => 'Lock immediately on background';

  @override
  String get settingsAutoLock1m => '1 minute';

  @override
  String get settingsAutoLock5m => '5 minutes';

  @override
  String get settingsAutoLock5mDefault => '5 minutes (default)';

  @override
  String get settingsAutoLock15m => '15 minutes';

  @override
  String get settingsAutoLockNever => 'Never';

  @override
  String get settingsAutoLockNeverWarm =>
      'Never (skip unlock on all warm resumes)';

  @override
  String settingsAutoLockSeconds(int seconds) {
    return '${seconds}s';
  }

  @override
  String get settingsWipeTitle => 'Wipe Local Chat History & Keys';

  @override
  String get settingsWipeBody =>
      'This will permanently delete all local data on this device:\n• Complete chat history database (no previous group or direct chat names kept)\n• Automatically leave all joined groups and clear undelivered server messages\n• Local vault master key and quick-unlock slots\n• All Signal identity and session keys\n\nThis cannot be undone, and contacts will need to re-verify your 60-digit safety number. Continue?';

  @override
  String get settingsWipeConfirmButton => 'Wipe Everything';

  @override
  String get settingsWipePromptMaster =>
      'Enter local master password to confirm wipe';

  @override
  String get settingsWipeMasterFailed =>
      'Master password verification failed. Wipe cancelled.';

  @override
  String get settingsAccountInfoHeader => 'Account Info';

  @override
  String get settingsUsername => 'Username';

  @override
  String get settingsCurrentServer => 'Current Server';

  @override
  String get settingsCopyServerTooltip => 'Copy server address';

  @override
  String get settingsServerCopiedSnack => 'Server address copied.';

  @override
  String get settingsConnectionStatus => 'Connection Status';

  @override
  String get settingsServerPolicy => 'Server Feature Policy';

  @override
  String get settingsServerPolicySyncing => 'Syncing server feature flags…';

  @override
  String get settingsServerPolicyOffline =>
      'Will sync automatically when connected';

  @override
  String settingsServerPolicyDetail(
    String users,
    String online,
    String ss,
    String sr,
  ) {
    return 'Member list: $users · Online status: $online · Force anti-screenshot: $ss · Force anti-recording: $sr (set by server admin)';
  }

  @override
  String get settingsKeyIsolationTitle => 'Local Key Isolation';

  @override
  String get settingsKeyIsolationSub =>
      'Vault, Signal identity keys, and chat history are isolated per \"server + username\" — identical usernames on different servers use completely separate keys.';

  @override
  String get settingsLogout => 'Sign Out';

  @override
  String get settingsLogoutSub =>
      'Sign out and lock in-memory keys while keeping local encrypted history';

  @override
  String get settingsAppLockHeader => 'App Lock';

  @override
  String get settingsWarmStartSubOn =>
      'No re-verification when resuming from background (cold start still requires unlock since keys are never stored in plaintext)';

  @override
  String get settingsWarmStartSubOff =>
      'Verification required on both background resume and cold start';

  @override
  String get settingsAutoLockSubOn =>
      'Fallback auto-lock timeout after staying in the background';

  @override
  String get settingsAutoLockSubOff =>
      'Background lock is already immediate; timeout not needed';

  @override
  String get settingsLockNowTitle => 'Lock Now';

  @override
  String get settingsLockNowSub =>
      'Immediately wipe in-memory keys and caches and close the local database';

  @override
  String get settingsBrowserPrivacyTitle => 'Browser Privacy';

  @override
  String get settingsBrowserPrivacySub =>
      'Hides chat content when switching tabs. Browsers cannot prevent OS-level screenshots or screen recording.';

  @override
  String get settingsUnlockMethodHeader => 'Unlock Method';

  @override
  String get settingsPasswordDefaultTitle =>
      'Local Master Password (Default, Most Secure)';

  @override
  String get settingsPinEnabledSub =>
      'Enabled (6–8 digits; falls back to master password after 5 wrong attempts)';

  @override
  String get settingsPinNotSetSub => 'Not set — tap to enable';

  @override
  String get settingsDisableAndDelete => 'Disable & Delete';

  @override
  String get settingsBioHardwareTitle => 'Biometrics (Hardware-Bound Key)';

  @override
  String get settingsBioWebSub => 'Web supports Master Password and PIN unlock';

  @override
  String get settingsBioEnabledSub =>
      'Enabled (automatically invalidated if system biometrics change)';

  @override
  String get settingsBioAvailableSub =>
      'Available — tap to verify master password and bind hardware key';

  @override
  String get settingsChangeMasterSub =>
      'Re-wraps the master key envelope without rewriting chat history';

  @override
  String get settingsLocalDataHeader => 'Local Data';

  @override
  String get settingsWipeSub =>
      'Danger: Deletes local database and keys, leaves all groups, and clears conversation list';

  @override
  String get settingsNotifWebSub =>
      'Requires browser notification permission with this page open. Sender and message content are hidden.';

  @override
  String get settingsAppInfoHeader => 'App Info';

  @override
  String get settingsAppName => 'App Name';

  @override
  String get settingsAppVersion => 'Version';

  @override
  String get settingsCopyright => 'Copyright';

  @override
  String get settingsAutoUpdateSub =>
      'Automatically check GitHub for the latest stable release on launch and prompt when available';

  @override
  String get settingsAutoUpdateEnabledSnack =>
      'Automatic startup update checks enabled.';

  @override
  String get settingsAutoUpdateDisabledSnack =>
      'Automatic startup update checks disabled.';

  @override
  String get settingsCheckUpdateTitle => 'Check for Updates';

  @override
  String get settingsCheckUpdateDefaultSub =>
      'Checks only GitHub Latest stable releases (excludes drafts)';

  @override
  String get settingsCheckUpdateCheckingSub =>
      'Connecting to GitHub to check for the latest release…';

  @override
  String settingsCheckUpdateFoundSub(String version) {
    return 'New version v$version available — tap for details';
  }

  @override
  String settingsCheckUpdateUpToDate(String version) {
    return 'You are already on the latest version (v$version).';
  }

  @override
  String get updateErrRateLimit =>
      'GitHub API rate limit reached. Please try again later or visit the Releases page directly.';

  @override
  String get updateErrServerUnavailable =>
      'GitHub is temporarily unavailable. Please try again later.';

  @override
  String get updateErrFetchFailed =>
      'Failed to fetch update info. Please try again later.';

  @override
  String get updateErrBadFormat =>
      'Invalid release info format. Please try again later.';

  @override
  String get updateErrTimeout =>
      'Timed out connecting to GitHub. Please try again later.';

  @override
  String get updateErrNetwork =>
      'Cannot reach GitHub to check for updates. Please check your internet connection.';

  @override
  String get updateErrParseFailed =>
      'Failed to parse release info. Please try again later.';

  @override
  String get updateErrGeneric =>
      'Failed to check for updates. Please try again later.';

  @override
  String get updateErrTooFrequent =>
      'Checking for updates too frequently. Please try again later.';

  @override
  String updateDialogTitle(String version) {
    return 'New Version Available: v$version';
  }

  @override
  String updateDialogVersionCompare(
    String current,
    String latest,
    String date,
  ) {
    return 'Current: v$current  ->  Latest: v$latest$date';
  }

  @override
  String updateDialogDateSuffix(String date) {
    return ' ($date)';
  }

  @override
  String get updateDialogEmptyNotes =>
      'Visit the GitHub Release page for details and downloads.';

  @override
  String get updateCopyLink => 'Copy Link';

  @override
  String get updateLinkCopied => 'Download page link copied to clipboard.';

  @override
  String get updateGoDownload => 'Download';

  @override
  String get updateUntrustedUrlBlocked => 'Blocked untrusted download URL.';

  @override
  String get updateBrowserFallbackCopied =>
      'Could not open browser directly. Download link copied to clipboard.';

  @override
  String get updateCheckingSnack => 'Checking for the latest version…';

  @override
  String get updateNotFoundSnack =>
      'No newer stable release detected yet. Visit the Releases page to check manually.';

  @override
  String get updateFailedVisitReleases =>
      'Update check failed. Visit the GitHub Releases page to download manually.';

  @override
  String get updateOpenReleases => 'Open Releases';

  @override
  String get notifNewEncryptedMessage => 'You have a new encrypted message';

  @override
  String get vaultWrongPassword => 'Incorrect local master password.';

  @override
  String vaultRateLimited(int seconds) {
    return 'Too many failed master password attempts. Please wait ${seconds}s.';
  }

  @override
  String vaultWrongPin(int remaining) {
    return 'Incorrect PIN. $remaining attempts remaining.';
  }

  @override
  String get vaultPinLocked =>
      'PIN entered incorrectly 5 times. Quick PIN unlock has been cleared; please unlock with your local master password.';

  @override
  String get vaultBiometricFailed =>
      'Biometric verification failed. Please retry or use your master password.';

  @override
  String get vaultBiometricInvalidated =>
      'Device biometrics changed. Biometric unlock key has been invalidated; please unlock with your local master password.';

  @override
  String get vaultLocked => 'Local vault is locked.';

  @override
  String get vaultBrowserUsePasswordOrPin =>
      'Please use your master password or PIN.';

  @override
  String get vaultAlreadyExists =>
      'A local vault already exists for this account. Please unlock or reset local data.';

  @override
  String get vaultPinNotEnabled =>
      'PIN unlock is not enabled. Please use your local master password.';

  @override
  String get vaultPinMetaCorrupted => 'PIN metadata is corrupted.';

  @override
  String get vaultPinDataError =>
      'PIN unlock data error (no attempt counted). Please use your master password or reset PIN.';

  @override
  String get vaultBioWrapReason =>
      'Authenticate biometrics to enable hardware quick unlock';

  @override
  String get vaultBioUnwrapReason => 'Authenticate to unlock Qivern';

  @override
  String get vaultBioNotEnabled => 'Biometric unlock is not enabled.';

  @override
  String get vaultBioUnavailable =>
      'Hardware biometric unlock is unavailable on this device. Please use your local master password.';

  @override
  String get vaultBioLegacyCleared =>
      'Legacy non-hardware biometric data detected and cleared. Please re-enable with your master password.';

  @override
  String get vaultBioMetaCorrupted =>
      'Biometric metadata corrupted and cleared. Please unlock with your local master password.';

  @override
  String get vaultNotInitialized => 'Local vault is not initialized.';

  @override
  String get vaultMetaFormatCorrupted =>
      'Local vault metadata format is corrupted.';

  @override
  String get vaultDataCorruptedReset =>
      'Local vault data is corrupted and cannot be read. Please reset local data.';

  @override
  String get errWasmInitFailed =>
      'Failed to load the encryption module. Please check that your browser supports WebAssembly and reload the page.';

  @override
  String get errGenericFallback => 'Operation failed. Please try again later.';

  @override
  String get errScreenPolicyWebUnsupported =>
      'This account requires OS-level screen protection. Please sign in using the native client.';

  @override
  String get errServerForceScreenUpgrade =>
      'This server enforces screen protection. Please upgrade Qivern to the latest version.';

  @override
  String get errHttp400 => 'Invalid input. Please check and try again.';

  @override
  String get errHttp401 =>
      'Incorrect username or password, or your session has expired. Please sign in again.';

  @override
  String get errHttp403 => 'You do not have permission to perform this action.';

  @override
  String get errHttp404 => 'Account, group, or file not found.';

  @override
  String get errHttp409 => 'Conflict occurred. Please refresh and try again.';

  @override
  String get errHttp413 => 'File is too large and exceeds the server limit.';

  @override
  String get errHttp429 => 'Too many requests. Please try again later.';

  @override
  String get errHttp5xx =>
      'Server is temporarily unavailable. Please try again later.';

  @override
  String get errTimeout =>
      'Connection to server timed out. Check your network, server address, or network permissions.';

  @override
  String get errHttpClientWeb =>
      'Unable to connect. Check the address, network, certificate, and confirm the server allows CORS for this web app.';

  @override
  String get errWebSocketDisconnected =>
      'Real-time connection to the server was lost. Check your network and try again.';

  @override
  String get errInvalidFormat => 'Invalid data format.';

  @override
  String get errInvalidArgument => 'Invalid input. Please check and try again.';

  @override
  String get errSignalUntrustedIdentity =>
      'Contact\'s safety number has changed. Please verify it first.';

  @override
  String get errSignalInvalidMessage =>
      'Local key or data verification failed. Confirm your password or reset local data.';

  @override
  String get errSignalInvalidSession =>
      'Encrypted session expired. Please try again or reconnect.';

  @override
  String get errSignalGeneric =>
      'Message encryption/decryption failed. Please try again.';

  @override
  String get errCameraDenied =>
      'Camera access denied. Please allow camera access in system settings.';

  @override
  String get errPhotoDenied =>
      'Photo library access denied. Please allow photo access in system settings.';

  @override
  String get errBioCanceled => 'Biometric authentication cancelled.';

  @override
  String get errBioLockout =>
      'Biometrics temporarily locked after too many failed attempts. Try again later or use your local master password.';

  @override
  String get errBioAuthFailed =>
      'Biometric verification failed or was cancelled.';

  @override
  String get errBioKeyInvalidated =>
      'Device biometrics changed. Please unlock with your local master password.';

  @override
  String get errBioUnsupported =>
      'Hardware biometric unlock is not supported on this device. Please use your master password or PIN.';

  @override
  String get errInvalidAttachmentId => 'Invalid attachment ID.';

  @override
  String get errInvalidServerUrl =>
      'Please enter a valid server domain or HTTPS URL without credentials, query parameters, or fragments.';

  @override
  String get errApiLoginFailed => 'Sign-in failed';

  @override
  String get errApiUploadKeysFailed => 'Failed to upload public keys';

  @override
  String get errApiFetchKeysFailed => 'Failed to fetch peer public keys';

  @override
  String get errApiCheckIdentityFailed => 'Failed to check peer identity key';

  @override
  String get errApiPreKeyCountFailed => 'Failed to check pre-key count';

  @override
  String get errApiUploadFileFailed => 'Failed to upload file';

  @override
  String get errApiDownloadFileFailed => 'Failed to download file';

  @override
  String get errApiCreateGroupFailed => 'Failed to create group';

  @override
  String get errApiListGroupsFailed => 'Failed to list groups';

  @override
  String get errApiGetGroupFailed => 'Failed to get group info';

  @override
  String get errApiInviteMemberFailed => 'Failed to invite member';

  @override
  String get errApiLeaveGroupFailed => 'Failed to leave group';

  @override
  String get errApiClearConversationsFailed =>
      'Failed to clear server conversations';

  @override
  String get errApiServerConfigFailed => 'Failed to fetch server config';

  @override
  String get errApiFetchUsersFailed => 'Failed to fetch member list';

  @override
  String get errApiFetchPresenceFailed => 'Failed to fetch online status';

  @override
  String get errChunkHeaderInvalid =>
      'Invalid chunked attachment block size header.';

  @override
  String get errChunkLengthTruncated =>
      'Truncated chunked attachment length field.';

  @override
  String get errChunkCiphertextInvalid =>
      'Invalid or truncated chunked attachment ciphertext.';

  @override
  String get errChunkMissingFinal =>
      'Chunked attachment is missing its final block.';

  @override
  String get errCiphertextLengthInvalid => 'Invalid ciphertext length.';

  @override
  String get errDbLocked => 'Database is locked.';

  @override
  String get errDbUnsupportedFormat => 'Unsupported message storage format.';

  @override
  String get errDbCorruptedCiphertext =>
      'Database ciphertext is invalid or corrupted.';

  @override
  String get errSignalVaultLocked =>
      'Local vault is locked; access to Signal key material denied.';

  @override
  String get errSignalCiphertextInvalid =>
      'Signal ciphertext is invalid or corrupted.';

  @override
  String get errSignalUnknownFormat => 'Unknown Signal storage format.';

  @override
  String get errSignalIdentityNotInit => 'Identity key is not initialized.';

  @override
  String get errSessionLockedOrSwitched => 'Session is locked or switched.';

  @override
  String get errSessionLockedOrClosed => 'Session is locked or closed.';

  @override
  String get errUnlockCancelled => 'Unlock cancelled.';

  @override
  String get errUnlockUnavailable => 'Cannot unlock right now.';

  @override
  String get errAppLocked => 'App is locked. Please unlock first.';

  @override
  String get errSessionExpired => 'Session expired. Please sign in again.';

  @override
  String get errKickedBannerHint =>
      'Signed in on another device. Tap the top banner to take over.';

  @override
  String get errKickedOtherDevice => 'Signed in on another device.';

  @override
  String get errAutoReconnectFailed =>
      'Not connected to server and auto-reconnect failed. Check your network and try again.';

  @override
  String get errConnectionLostRetry => 'Connection lost. Please try again.';

  @override
  String get errConnectionLostOrLocked =>
      'Connection lost or app locked. Please try again.';

  @override
  String get errServerError => 'Server error.';

  @override
  String get errServerNoResponse =>
      'Server did not respond. Please check your network.';

  @override
  String get errAttachmentIncomplete =>
      'File metadata is incomplete and cannot be downloaded.';

  @override
  String get errSafetyNumberNoSession =>
      'No encrypted session with this contact yet. Send a message first to view the safety number.';

  @override
  String get errClientClosed => 'Client is closed.';

  @override
  String get errWipeServerGroupsFailed =>
      'Failed to clear server groups (if offline, you may need to leave them manually later).';

  @override
  String get errWipeLockFailed => 'Failed to lock local session.';

  @override
  String get errWipeDbFailed => 'Failed to delete local chat database.';

  @override
  String get errWipeVaultFailed => 'Failed to delete local vault keys.';

  @override
  String get errWipeSignalKeysFailed => 'Failed to delete Signal keys.';

  @override
  String get errWipeSessionFailed => 'Failed to clear saved session.';
}
