import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../api.dart';
import '../browser.dart' as browser;
import '../chat_client.dart';
import '../crypto.dart';
import '../error_utils.dart';
import '../file_safety.dart';
import '../image_utils.dart';
import '../l10n/app_locale.dart';
import '../message_payload.dart';
import '../notifications.dart';
import '../update_checker.dart';
import 'login_page.dart';
import 'video_player_page.dart';

class _PendingAttachment {
  const _PendingAttachment({
    required this.bytes,
    required this.size,
    required this.name,
    required this.mime,
    required this.isVideo,
  });

  final Uint8List bytes;
  final int size;
  final String name;
  final String mime;
  final bool isVideo;
}

class ChatPage extends StatefulWidget {
  const ChatPage({
    super.key,
    required this.client,
    required this.peer,
    this.onClose,
    this.promoteToWideBreakpoint,
  });
  final VoidCallback? onClose;
  final double? promoteToWideBreakpoint;

  final ChatClient client;
  final String peer;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final _input = TextEditingController();
  PreparedImage? _pendingImage;
  _PendingAttachment? _pendingAttachment;
  final Set<String> _downloadingAttachments = {};
  bool _preparingMedia = false;
  bool _sending = false;
  bool _loadingMore = false;
  bool _promotedToWide = false;

  bool get _isGroup => ChatClient.isGroupConversation(widget.peer);

  @override
  void initState() {
    super.initState();
    NotificationService.instance.activeConversationId = widget.peer;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.client.markConversationRead(widget.peer);
      widget.client.ensureMessagesLoaded(widget.peer);
    });
  }

  @override
  void dispose() {
    if (!_promotedToWide &&
        NotificationService.instance.activeConversationId == widget.peer) {
      NotificationService.instance.activeConversationId = null;
    }
    _input.dispose();
    super.dispose();
  }

  Future<void> _loadMore() async {
    if (_loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      await widget.client.loadMoreMessages(widget.peer);
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _send() async {
    if (_sending || _preparingMedia) return;
    final pendingImg = _pendingImage;
    final pendingAtt = _pendingAttachment;
    final text = _input.text.trim();
    if (pendingImg == null && pendingAtt == null && text.isEmpty) return;

    setState(() => _sending = true);
    try {
      if (pendingImg != null) {
        final sent = await _sendPendingImage(pendingImg);
        if (!sent) return;
      }

      if (pendingAtt != null) {
        final sent = await _sendPendingAttachment(pendingAtt);
        if (!sent) return;
      }

      if (text.isNotEmpty) {
        try {
          await widget.client.send(widget.peer, text);
          _input.clear();
        } on IdentityChangedException catch (e) {
          if (!mounted) return;
          await _showIdentityChangeDialog(
            targetPeer: e.peer,
            retrySend: () => widget.client.send(widget.peer, text),
            onSuccess: _input.clear,
          );
        }
      }
    } catch (e) {
      debugPrint('发送消息失败: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(e, fallback: context.l10n.chatSendFailed),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<bool> _sendPendingImage(PreparedImage prepared) async {
    try {
      await widget.client.sendImage(
        widget.peer,
        prepared.bytes,
        mime: prepared.mime,
        name: prepared.name,
      );
      if (mounted) setState(() => _pendingImage = null);
      return true;
    } on IdentityChangedException catch (e) {
      if (!mounted) return false;
      var sent = false;
      await _showIdentityChangeDialog(
        targetPeer: e.peer,
        retrySend: () => widget.client.sendImage(
          widget.peer,
          prepared.bytes,
          mime: prepared.mime,
          name: prepared.name,
        ),
        onSuccess: () {
          sent = true;
          if (mounted) setState(() => _pendingImage = null);
        },
      );
      return sent;
    }
  }

  Future<bool> _sendPendingAttachment(_PendingAttachment att) async {
    Future<void> doSend() {
      final rawBytes = att.bytes;
      if (att.isVideo) {
        return widget.client.sendVideo(
          widget.peer,
          rawBytes,
          name: att.name,
          mime: att.mime,
        );
      }
      return widget.client.sendFile(
        widget.peer,
        rawBytes,
        name: att.name,
        mime: att.mime,
      );
    }

    try {
      await doSend();
      if (mounted) setState(() => _pendingAttachment = null);
      return true;
    } on IdentityChangedException catch (e) {
      if (!mounted) return false;
      var sent = false;
      await _showIdentityChangeDialog(
        targetPeer: e.peer,
        retrySend: doSend,
        onSuccess: () {
          sent = true;
          if (mounted) setState(() => _pendingAttachment = null);
        },
      );
      return sent;
    }
  }

  Future<void> _showAttachMenu() async {
    if (_preparingMedia || _sending) return;
    final l10n = context.l10n;
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.image_outlined),
              title: Text(l10n.chatAttachImageTitle),
              subtitle: Text(l10n.chatAttachImageSub),
              onTap: () => Navigator.pop(ctx, 'image'),
            ),
            ListTile(
              leading: const Icon(Icons.videocam_outlined),
              title: Text(l10n.chatAttachVideoTitle),
              subtitle: Text(l10n.chatAttachVideoSub),
              onTap: () => Navigator.pop(ctx, 'video'),
            ),
            ListTile(
              leading: const Icon(Icons.attach_file),
              title: Text(l10n.chatAttachFileTitle),
              subtitle: Text(l10n.chatAttachFileSub),
              onTap: () => Navigator.pop(ctx, 'file'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'image') {
      await _pickImage();
    } else if (choice == 'video') {
      await _pickVideo();
    } else if (choice == 'file') {
      await _pickFile();
    }
  }

  Future<void> _pickImage() async {
    if (_preparingMedia || _sending) return;
    final l10n = context.l10n;
    XFile? picked;
    try {
      picked = await openFile(
        acceptedTypeGroups: [
          XTypeGroup(
            label: l10n.chatPickerLabelImage,
            extensions: const ['jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp'],
          ),
        ],
      );
    } catch (e) {
      debugPrint('选择图片失败: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(e, fallback: context.l10n.chatErrPickImage),
          ),
        ),
      );
      return;
    }
    if (picked == null || !mounted) return;

    setState(() => _preparingMedia = true);
    try {
      if (await picked.length() > MessagePayload.maxAttachmentBytes) {
        throw FormatException(appL10n.mediaErrImageTooLarge);
      }
      final rawBytes = await picked.readAsBytes();
      final prepared = await prepareImageForSending(
        rawBytes,
        filename: picked.name,
      );
      if (!mounted) return;
      setState(() {
        _pendingAttachment = null;
        _pendingImage = prepared;
      });
    } catch (e) {
      debugPrint('处理图片失败: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(
              e,
              fallback: context.l10n.chatErrProcessImage,
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _preparingMedia = false);
    }
  }

  Future<void> _pickVideo() async {
    if (_preparingMedia || _sending) return;
    final l10n = context.l10n;
    XFile? picked;
    try {
      final videoGroup = XTypeGroup(
        label: l10n.chatPickerLabelVideo,
        extensions: const ['mp4', 'mov', 'm4v', 'mkv', 'webm', 'avi'],
      );
      picked = await openFile(acceptedTypeGroups: [videoGroup]);
    } catch (e) {
      debugPrint('选择视频失败: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(e, fallback: context.l10n.chatErrPickVideo),
          ),
        ),
      );
      return;
    }
    if (picked == null || !mounted) return;

    setState(() => _preparingMedia = true);
    try {
      final fileSize = await picked.length();
      if (fileSize <= 0) {
        throw FormatException(appL10n.mediaErrVideoEmpty);
      }
      if (fileSize > MessagePayload.maxAttachmentBytes) {
        throw FormatException(appL10n.mediaErrVideoTooLarge);
      }
      final name = picked.name.isNotEmpty
          ? picked.name
          : 'video_${DateTime.now().millisecondsSinceEpoch}.mp4';
      final fallbackBytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() {
        _pendingImage = null;
        _pendingAttachment = _PendingAttachment(
          bytes: fallbackBytes,
          size: fileSize,
          name: name,
          mime: _guessMime(name, isVideo: true),
          isVideo: true,
        );
      });
    } catch (e) {
      debugPrint('读取视频失败: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(e, fallback: context.l10n.chatErrReadVideo),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _preparingMedia = false);
    }
  }

  Future<void> _pickFile() async {
    if (_preparingMedia || _sending) return;
    XFile? picked;
    try {
      picked = await openFile();
    } catch (e) {
      debugPrint('选择文件失败: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(e, fallback: context.l10n.chatErrPickFile),
          ),
        ),
      );
      return;
    }
    if (picked == null || !mounted) return;

    setState(() => _preparingMedia = true);
    try {
      final fileSize = await picked.length();
      if (fileSize <= 0) {
        throw FormatException(appL10n.mediaErrFileEmpty);
      }
      if (fileSize > MessagePayload.maxAttachmentBytes) {
        throw FormatException(appL10n.mediaErrFileTooLarge);
      }
      final name = picked.name.isNotEmpty
          ? picked.name
          : 'file_${DateTime.now().millisecondsSinceEpoch}';
      final lowerExt = p.extension(name).toLowerCase();
      final isVideo = const {
        '.mp4',
        '.mov',
        '.m4v',
        '.mkv',
        '.webm',
        '.avi',
      }.contains(lowerExt);
      final fallbackBytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() {
        _pendingImage = null;
        _pendingAttachment = _PendingAttachment(
          bytes: fallbackBytes,
          size: fileSize,
          name: name,
          mime: _guessMime(name, isVideo: isVideo),
          isVideo: isVideo,
        );
      });
    } catch (e) {
      debugPrint('读取文件失败: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(e, fallback: context.l10n.chatErrReadFile),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _preparingMedia = false);
    }
  }

  String _guessMime(String name, {required bool isVideo}) {
    final ext = p.extension(name).toLowerCase();
    return switch (ext) {
      '.mp4' || '.m4v' => 'video/mp4',
      '.mov' => 'video/quicktime',
      '.webm' => 'video/webm',
      '.mkv' => 'video/x-matroska',
      '.avi' => 'video/x-msvideo',
      '.pdf' => 'application/pdf',
      '.zip' => 'application/zip',
      '.txt' => 'text/plain',
      '.json' => 'application/json',
      _ => isVideo ? 'video/mp4' : 'application/octet-stream',
    };
  }

  /// 身份钥变化：提示核对安全码，确认后接受并重发。
  Future<void> _showIdentityChangeDialog({
    required String targetPeer,
    required Future<void> Function() retrySend,
    VoidCallback? onSuccess,
  }) async {
    final sn = widget.client.pendingSafetyNumber(targetPeer) ?? '';
    if (!mounted) return;
    final l10n = context.l10n;
    final accept = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.warning_amber, color: Colors.orange),
            const SizedBox(width: 8),
            Expanded(child: Text(l10n.chatSafetyTitle)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.chatSafetyBody(targetPeer)),
            const SizedBox(height: 12),
            Text(l10n.chatSafetyVerifyHint),
            const SizedBox(height: 12),
            SelectableText(
              _format(sn),
              textAlign: TextAlign.center,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 14),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.chatSafetyTrustButton),
          ),
        ],
      ),
    );

    if (!mounted) return;
    if (accept == true) {
      try {
        await widget.client.acceptIdentityChange(targetPeer);
        await retrySend();
        onSuccess?.call();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.chatSafetyTrustedSnack)),
        );
      } on IdentityChangedException catch (next) {
        if (!mounted) return;
        if (next.peer == targetPeer) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(context.l10n.chatSafetyChangedAgainSnack)),
          );
          return;
        }
        // M-3: 群聊多名成员同时变更身份钥时，顺次继续弹窗核对下一位成员
        await _showIdentityChangeDialog(
          targetPeer: next.peer,
          retrySend: retrySend,
          onSuccess: onSuccess,
        );
      } catch (e) {
        debugPrint('确认新安全码失败: $e');
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(
                e,
                fallback: context.l10n.chatSafetyAcceptFailed,
              ),
            ),
          ),
        );
      }
    } else {
      widget.client.rejectIdentityChange(targetPeer);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.chatSafetyCancelledSnack)),
      );
    }
  }

  Future<void> _showSafetyNumber(String peer) async {
    try {
      final sn = await widget.client.safetyNumber(peer);
      if (!mounted) return;
      final l10n = context.l10n;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l10n.chatSafetyDialogTitle(peer)),
          content: SelectableText(
            _format(sn),
            textAlign: TextAlign.center,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 15),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(l10n.commonClose),
            ),
          ],
        ),
      );
    } catch (e) {
      debugPrint('查看安全码失败: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(
              e,
              fallback: context.l10n.chatSafetyViewFailed,
            ),
          ),
        ),
      );
    }
  }

  Widget _buildPresenceDot(
    BuildContext context,
    bool online, {
    double size = 8,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: online ? Colors.green : cs.outline,
        shape: BoxShape.circle,
      ),
    );
  }

  Future<void> _showGroupInfo() async {
    final initialGroup = widget.client.groupOf(widget.peer);
    if (initialGroup == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => ListenableBuilder(
        listenable: widget.client,
        builder: (ctx, _) {
          final cs = Theme.of(ctx).colorScheme;
          final l10n = ctx.l10n;
          final group = widget.client.groupOf(widget.peer) ?? initialGroup;
          final showOnline =
              widget.client.canShowOnlineStatus && widget.client.connected;
          final onlineCount = showOnline
              ? group.members
                    .where((m) => widget.client.isPeerOnline(m) == true)
                    .length
              : 0;
          final titleText = showOnline
              ? l10n.groupInfoTitleOnline(
                  group.name,
                  group.members.length,
                  onlineCount,
                )
              : l10n.groupInfoTitle(group.name, group.members.length);

          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.72,
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.group),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            titleText,
                            style: Theme.of(ctx).textTheme.titleMedium,
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () async {
                            Navigator.pop(ctx);
                            await _inviteMember(group.id);
                          },
                          icon: const Icon(Icons.person_add_outlined, size: 18),
                          label: Text(l10n.commonInvite),
                        ),
                      ],
                    ),
                    const Divider(),
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        children: group.members.map((m) {
                          final isMe = m == widget.client.username;
                          final memberOnline = widget.client.isPeerOnline(m);
                          return ListTile(
                            dense: true,
                            leading: const Icon(Icons.person_outline),
                            title: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    isMe ? l10n.commonMeSuffix(m) : m,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (memberOnline != null) ...[
                                  const SizedBox(width: 8),
                                  _buildPresenceDot(ctx, memberOnline, size: 8),
                                  const SizedBox(width: 4),
                                  Text(
                                    memberOnline
                                        ? l10n.commonOnline
                                        : l10n.commonOffline,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: memberOnline
                                          ? Colors.green
                                          : cs.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            trailing: isMe
                                ? null
                                : IconButton(
                                    icon: const Icon(
                                      Icons.verified_user_outlined,
                                      size: 20,
                                    ),
                                    tooltip: l10n.chatSafetyViewTooltip,
                                    onPressed: () {
                                      Navigator.pop(ctx);
                                      _showSafetyNumber(m);
                                    },
                                  ),
                          );
                        }).toList(),
                      ),
                    ),
                    const Divider(),
                    SizedBox(
                      width: double.infinity,
                      child: TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.red,
                        ),
                        icon: const Icon(Icons.exit_to_app),
                        label: Text(l10n.groupLeave),
                        onPressed: () async {
                          Navigator.pop(ctx);
                          try {
                            await widget.client.leaveGroup(group.id);
                            if (mounted) {
                              if (widget.onClose != null) {
                                widget.onClose!();
                              } else {
                                Navigator.pop(context);
                              }
                            }
                          } catch (e) {
                            debugPrint('退出群聊失败: $e');
                            if (!mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  friendlyErrorMessage(
                                    e,
                                    fallback: context.l10n.groupLeaveFailed,
                                  ),
                                ),
                              ),
                            );
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _inviteMember(String groupId) async {
    final ctrl = TextEditingController();
    final l10n = context.l10n;
    final existingMembers =
        widget.client.groupOf(widget.peer)?.members.toSet() ?? const <String>{};
    final candidates = widget.client.canShowServerUsers
        ? widget.client.serverUsers
              .where((u) => !existingMembers.contains(u.username))
              .toList()
        : const <ServerUser>[];

    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.groupInviteTitle),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: ctrl,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: l10n.homePeerUsernameLabel,
                  border: const OutlineInputBorder(),
                ),
                onSubmitted: (_) => Navigator.pop(ctx, ctrl.text.trim()),
              ),
              if (candidates.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  l10n.homeSelectFromServerMembers,
                  style: Theme.of(ctx).textTheme.labelMedium,
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: candidates.map((u) {
                    final online = widget.client.isPeerOnline(u.username);
                    return ActionChip(
                      avatar: online == null
                          ? null
                          : _buildPresenceDot(ctx, online, size: 8),
                      label: Text(u.username),
                      onPressed: () => Navigator.pop(ctx, u.username),
                    );
                  }).toList(),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: Text(l10n.commonInvite),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (name == null || name.isEmpty || !mounted) return;
    try {
      await widget.client.addGroupMember(groupId, name);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.groupInviteSuccess(name))),
      );
    } catch (e) {
      debugPrint('邀请成员失败: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(e, fallback: context.l10n.groupInviteFailed),
          ),
        ),
      );
    }
  }

  Future<bool> _confirmDownloadIfDangerous(
    BuildContext dialogContext,
    String fileName,
  ) async {
    if (!isDangerousExecutableFileName(fileName)) return true;
    final l10n = dialogContext.l10n;
    final proceed = await showDialog<bool>(
      context: dialogContext,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.chatDangerTitle),
        content: Text(l10n.chatDangerBody(fileName)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.chatDangerContinue),
          ),
        ],
      ),
    );
    return proceed == true;
  }

  Future<void> _handleAttachmentAction(
    Message m, {
    required bool openDirectly,
  }) async {
    final attId = m.attachmentId;
    if (attId == null || _downloadingAttachments.contains(attId)) return;

    final fileName = sanitizeAttachmentFileName(
      m.imageName,
      fallbackExt: m.isVideo ? '.mp4' : '.bin',
    );

    if (!(openDirectly && m.isVideo)) {
      if (!await _confirmDownloadIfDangerous(context, fileName)) return;
      if (!mounted) return;
    }

    setState(() => _downloadingAttachments.add(attId));
    try {
      final bytes = await widget.client.downloadAndDecryptAttachment(m);
      if (!mounted || widget.client.isLocked) return;
      if (openDirectly && m.isVideo) {
        final url = browser.videoUrl(bytes, m.imageMime);
        try {
          await Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) => VideoPlayerPage(
                url: url,
                title: fileName,
                client: widget.client,
                onSave: (playerCtx) async {
                  if (!await _confirmDownloadIfDangerous(playerCtx, fileName)) {
                    return;
                  }
                  if (widget.client.isLocked) return;
                  browser.download(bytes, fileName);
                },
              ),
            ),
          );
        } finally {
          browser.releaseUrl(url);
        }
      } else {
        browser.download(bytes, fileName);
      }
    } catch (e) {
      debugPrint('下载/解密附件失败: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(
              e,
              fallback: context.l10n.chatAttachmentDownloadFailed,
            ),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _downloadingAttachments.remove(attId));
      }
    }
  }

  String _format(String s) {
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i += 5) {
      if (i > 0) buf.write(' ');
      final end = (i + 5) < s.length ? (i + 5) : s.length;
      buf.write(s.substring(i, end));
    }
    return buf.toString();
  }

  String _formatTime(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  String _formatSize(int? bytes) {
    if (bytes == null || bytes <= 0) return '';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  String _sanitizeFileName(String? name, {required String fallbackExt}) {
    return sanitizeAttachmentFileName(name, fallbackExt: fallbackExt);
  }

  Widget _buildAttachmentBubble(BuildContext context, Message m) {
    final l10n = context.l10n;
    final attId = m.attachmentId ?? '';
    final busy = _downloadingAttachments.contains(attId);
    final fg = m.outgoing
        ? Theme.of(context).colorScheme.onPrimary
        : Theme.of(context).colorScheme.onSurface;
    final kindLabel = m.isVideo
        ? l10n.chatEncryptedVideo
        : l10n.chatEncryptedFile;

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: busy
          ? null
          : () => _handleAttachmentAction(m, openDirectly: m.isVideo),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                busy
                    ? SizedBox(
                        width: 28,
                        height: 28,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: fg,
                        ),
                      )
                    : Icon(
                        m.isVideo
                            ? Icons.play_circle_filled
                            : Icons.insert_drive_file_outlined,
                        size: 32,
                        color: fg,
                      ),
                const SizedBox(width: 10),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        m.imageName ?? kindLabel,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: fg,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$kindLabel · ${_formatSize(m.fileSize)}',
                        style: TextStyle(
                          color: fg.withValues(alpha: 0.8),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (m.isVideo) ...[
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: fg,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 30),
                    ),
                    onPressed: busy
                        ? null
                        : () => _handleAttachmentAction(m, openDirectly: true),
                    icon: const Icon(Icons.play_arrow, size: 16),
                    label: Text(l10n.chatPlay),
                  ),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: fg,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 30),
                    ),
                    onPressed: busy
                        ? null
                        : () => _handleAttachmentAction(m, openDirectly: false),
                    icon: const Icon(Icons.download_outlined, size: 16),
                    label: Text(l10n.chatDownload),
                  ),
                ] else
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: fg,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 30),
                    ),
                    onPressed: busy
                        ? null
                        : () => _handleAttachmentAction(m, openDirectly: false),
                    icon: const Icon(Icons.download_outlined, size: 16),
                    label: Text(l10n.chatDecryptSaveAs),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _maybePromoteToWide(BuildContext context) {
    final breakpoint = widget.promoteToWideBreakpoint;
    if (_promotedToWide || widget.onClose != null || breakpoint == null) return;
    if (MediaQuery.sizeOf(context).width < breakpoint) return;
    final route = ModalRoute.of(context);
    if (route == null || !route.isCurrent) return;
    _promotedToWide = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!route.isCurrent || MediaQuery.sizeOf(context).width < breakpoint) {
        _promotedToWide = false;
        return;
      }
      final nav = Navigator.of(context);
      if (nav.canPop()) {
        nav.pop(true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    _maybePromoteToWide(context);
    return ListenableBuilder(
      listenable: widget.client,
      builder: (context, _) {
        if (widget.client.isLocked) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted &&
                widget.onClose == null &&
                Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            }
          });
          return const Scaffold(
            body: Center(child: Icon(Icons.lock_outline, size: 48)),
          );
        }
        final l10n = context.l10n;
        final group = widget.client.groupOf(widget.peer);
        final title = widget.client.conversationTitle(widget.peer);
        final pendingKeyPeers = _isGroup
            ? (group?.members ?? const <String>[])
                  .where(
                    (m) =>
                        m != widget.client.username &&
                        widget.client.pendingSafetyNumber(m) != null,
                  )
                  .toList()
            : [
                if (widget.client.pendingSafetyNumber(widget.peer) != null)
                  widget.peer,
              ];
        final hasPendingKey = pendingKeyPeers.isNotEmpty;
        final connected = widget.client.connected;
        final showOnline = widget.client.canShowOnlineStatus && connected;
        final peerOnline = _isGroup
            ? null
            : widget.client.isPeerOnline(widget.peer);
        final groupOnlineCount = (_isGroup && group != null && showOnline)
            ? group.members
                  .where((m) => widget.client.isPeerOnline(m) == true)
                  .length
            : null;
        final msgs = widget.client.messagesOf(widget.peer);
        final hasMore = widget.client.hasMoreHistory(widget.peer);
        final totalCount = msgs.length + (hasMore ? 1 : 0);

        return Scaffold(
          appBar: AppBar(
            automaticallyImplyLeading: widget.onClose == null,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title),
                if (_isGroup && group != null)
                  Text(
                    groupOnlineCount != null
                        ? l10n.groupSubtitleOnline(
                            group.members.length,
                            groupOnlineCount,
                          )
                        : l10n.groupSubtitle(group.members.length),
                    style: Theme.of(context).textTheme.bodySmall,
                  )
                else if (!_isGroup && peerOnline != null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildPresenceDot(context, peerOnline, size: 7),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          l10n.chatPeerStatusE2ee(
                            peerOnline ? l10n.commonOnline : l10n.commonOffline,
                          ),
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            actions: [
              if (_isGroup)
                IconButton(
                  icon: const Icon(Icons.group_outlined),
                  tooltip: l10n.groupMembersAndSafetyTooltip,
                  onPressed: _showGroupInfo,
                )
              else
                IconButton(
                  icon: const Icon(Icons.verified_user_outlined),
                  tooltip: l10n.chatSafetyToolbarTooltip,
                  onPressed: () => _showSafetyNumber(widget.peer),
                ),
              if (widget.onClose != null)
                IconButton(
                  tooltip: l10n.chatCloseTooltip,
                  icon: const Icon(Icons.close),
                  onPressed: widget.onClose,
                ),
            ],
          ),
          body: Column(
            children: [
              if (widget.client.upgradeRequired)
                Material(
                  color: Theme.of(context).colorScheme.errorContainer,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.system_update,
                          size: 16,
                          color: Theme.of(context).colorScheme.onErrorContainer,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            l10n.errScreenPolicyWebUnsupported,
                            style: TextStyle(
                              fontSize: 12,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onErrorContainer,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        TextButton(
                          onPressed: () =>
                              UpdateChecker.promptUpgradeCheck(context),
                          style: TextButton.styleFrom(
                            foregroundColor: Theme.of(context)
                                .colorScheme
                                .onErrorContainer,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            minimumSize: const Size(0, 28),
                          ),
                          child: Text(
                            l10n.homeBannerCheckUpdate,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else if (widget.client.authExpired)
                Material(
                  color: Theme.of(context).colorScheme.errorContainer,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.lock_reset,
                          size: 16,
                          color: Theme.of(context).colorScheme.onErrorContainer,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            l10n.errSessionExpired,
                            style: TextStyle(
                              fontSize: 12,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onErrorContainer,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        TextButton(
                          onPressed: () async {
                            final client = widget.client;
                            await client.logout();
                            if (!context.mounted) return;
                            Navigator.of(context).pushAndRemoveUntil(
                              MaterialPageRoute(
                                builder: (_) => const LoginPage(),
                              ),
                              (route) => false,
                            );
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              client.dispose();
                            });
                          },
                          style: TextButton.styleFrom(
                            foregroundColor: Theme.of(context)
                                .colorScheme
                                .onErrorContainer,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            minimumSize: const Size(0, 28),
                          ),
                          child: Text(
                            l10n.homeBannerRelogin,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else if (!connected)
                Material(
                  color: Theme.of(context).colorScheme.errorContainer,
                  child: InkWell(
                    onTap: () => widget.client.reconnectNow(),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.cloud_off,
                            size: 15,
                            color: Theme.of(context)
                                .colorScheme
                                .onErrorContainer,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              widget.client.kickedByOtherDevice
                                  ? l10n.homeBannerKicked
                                  : l10n.chatBannerDisconnected,
                              style: TextStyle(
                                fontSize: 12,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onErrorContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (hasPendingKey)
                Material(
                  color: Colors.orange.withValues(alpha: 0.15),
                  child: ListTile(
                    dense: true,
                    leading: const Icon(
                      Icons.warning_amber,
                      color: Colors.orange,
                    ),
                    title: Text(
                      _isGroup
                          ? l10n.chatBannerGroupKeyChanged(
                              pendingKeyPeers.first,
                            )
                          : l10n.chatBannerPeerKeyChanged,
                    ),
                    trailing: TextButton(
                      onPressed: () => _showIdentityChangeDialog(
                        targetPeer: pendingKeyPeers.first,
                        retrySend: () async {},
                      ),
                      child: Text(l10n.chatBannerVerifyButton),
                    ),
                  ),
                ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final bubbleMaxWidth =
                        (constraints.maxWidth * 0.72).clamp(0.0, 560.0);
                    return ListView.builder(
                      reverse: true,
                      padding: const EdgeInsets.all(8),
                      itemCount: totalCount,
                      itemBuilder: (context, i) {
                        if (hasMore && i == msgs.length) {
                          return Center(
                            child: TextButton(
                              onPressed: _loadingMore ? null : _loadMore,
                              child: _loadingMore
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Text(l10n.chatLoadEarlier),
                            ),
                          );
                        }
                        final m = msgs[msgs.length - 1 - i];
                        return Align(
                          alignment: m.outgoing
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: Column(
                            crossAxisAlignment: m.outgoing
                                ? CrossAxisAlignment.end
                                : CrossAxisAlignment.start,
                            children: [
                              if (_isGroup && !m.outgoing && m.sender != null)
                                Padding(
                                  padding: const EdgeInsets.only(left: 6, top: 4),
                                  child: Text(
                                    m.sender!,
                                    style: Theme.of(context).textTheme.labelSmall
                                        ?.copyWith(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .primary,
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                ),
                              Container(
                                margin: const EdgeInsets.only(top: 4),
                                constraints: BoxConstraints(
                                  maxWidth: bubbleMaxWidth,
                                ),
                            decoration: BoxDecoration(
                              color: m.isImage
                                  ? Colors.transparent
                                  : m.outgoing
                                  ? Theme.of(context).colorScheme.primary
                                  : Theme.of(context)
                                        .colorScheme
                                        .surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            padding: (m.isImage || m.isAttachment)
                                ? EdgeInsets.zero
                                : const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                            child: m.isImage
                                ? GestureDetector(
                                    onTap: () => _showImagePreview(
                                      m.imageBytes!,
                                      name: m.imageName,
                                      mime: m.imageMime,
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(12),
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxWidth: 240,
                                          maxHeight: 300,
                                        ),
                                        child: Image.memory(
                                          m.imageBytes!,
                                          fit: BoxFit.cover,
                                          gaplessPlayback: true,
                                        ),
                                      ),
                                    ),
                                  )
                                : m.isAttachment
                                ? _buildAttachmentBubble(context, m)
                                : Text(
                                    m.text,
                                    style: TextStyle(
                                      color: m.outgoing
                                          ? Theme.of(context)
                                                .colorScheme
                                                .onPrimary
                                          : null,
                                    ),
                                  ),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(
                              top: 2,
                              left: 4,
                              right: 4,
                              bottom: 2,
                            ),
                            child: Text(
                              _formatTime(m.time),
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .outline,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    );
                      },
                    );
                  },
                ),
              ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_pendingImage != null)
                        Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              GestureDetector(
                                onTap: () => _showImagePreview(
                                  _pendingImage!.bytes,
                                  name: _pendingImage!.name,
                                  mime: _pendingImage!.mime,
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: Image.memory(
                                    _pendingImage!.bytes,
                                    width: 48,
                                    height: 48,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      _pendingImage!.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium,
                                    ),
                                    Text(
                                      l10n.chatPendingImageSub(
                                        _formatSize(_pendingImage!.bytes.length),
                                      ),
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.close, size: 20),
                                tooltip: l10n.chatPendingImageCancelTooltip,
                                onPressed: _sending
                                    ? null
                                    : () =>
                                          setState(() => _pendingImage = null),
                              ),
                            ],
                          ),
                        ),
                      if (_pendingAttachment != null)
                        Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                _pendingAttachment!.isVideo
                                    ? Icons.videocam
                                    : Icons.insert_drive_file,
                                size: 32,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      _pendingAttachment!.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium,
                                    ),
                                    Text(
                                      l10n.chatPendingAttachmentSub(
                                        _pendingAttachment!.isVideo
                                            ? l10n.chatKindVideo
                                            : l10n.chatKindFile,
                                        _formatSize(_pendingAttachment!.size),
                                      ),
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.close, size: 20),
                                tooltip:
                                    l10n.chatPendingAttachmentCancelTooltip,
                                onPressed: _sending
                                    ? null
                                    : () => setState(
                                        () => _pendingAttachment = null,
                                      ),
                              ),
                            ],
                          ),
                        ),
                      Row(
                        children: [
                          IconButton(
                            icon: _preparingMedia
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.add_circle_outline),
                            tooltip: l10n.chatAttachTooltip,
                            onPressed: (_preparingMedia || _sending)
                                ? null
                                : _showAttachMenu,
                          ),
                          Expanded(
                            child: TextField(
                              controller: _input,
                              decoration: InputDecoration(
                                hintText: l10n.chatInputHint,
                                border: const OutlineInputBorder(),
                              ),
                              onSubmitted: (_) => _send(),
                            ),
                          ),
                          IconButton(
                            icon: _sending
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.send),
                            tooltip: l10n.chatSendTooltip,
                            onPressed: (_sending || _preparingMedia)
                                ? null
                                : _send,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showImagePreview(Uint8List bytes, {String? name, String? mime}) {
    final l10n = context.l10n;
    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: Builder(
            builder: (scaffoldCtx) => Stack(
              children: [
                Center(
                  child: InteractiveViewer(
                    minScale: 0.5,
                    maxScale: 4.0,
                    child: Image.memory(bytes),
                  ),
                ),
                Positioned(
                  top: 16,
                  right: 16,
                  child: SafeArea(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(
                            Icons.download_outlined,
                            color: Colors.white,
                            size: 28,
                          ),
                          tooltip: l10n.chatSaveImageTooltip,
                          onPressed: () => _saveImage(
                            bytes,
                            name: name,
                            mime: mime,
                            feedbackContext: scaffoldCtx,
                          ),
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          icon: const Icon(
                            Icons.close,
                            color: Colors.white,
                            size: 28,
                          ),
                          tooltip: l10n.commonClose,
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _saveImage(
    Uint8List bytes, {
    String? name,
    String? mime,
    required BuildContext feedbackContext,
  }) async {
    final fileName = _buildImageFileName(name: name, mime: mime);
    if (!await _confirmDownloadIfDangerous(feedbackContext, fileName)) return;
    if (!mounted || widget.client.isLocked) return;
    browser.download(bytes, fileName);
  }

  String _buildImageFileName({String? name, String? mime}) {
    final fallbackExt = switch (mime) {
      'image/png' => '.png',
      'image/gif' => '.gif',
      'image/webp' => '.webp',
      _ => '.jpg',
    };
    return _sanitizeFileName(name, fallbackExt: fallbackExt);
  }
}
