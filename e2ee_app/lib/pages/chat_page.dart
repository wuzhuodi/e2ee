import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;

import '../chat_client.dart';
import '../crypto.dart';
import '../image_utils.dart';

class ChatPage extends StatefulWidget {
  const ChatPage({super.key, required this.client, required this.peer});

  final ChatClient client;
  final String peer;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final _input = TextEditingController();
  final _picker = ImagePicker();
  PreparedImage? _pendingImage;
  bool _preparingImage = false;
  bool _sending = false;
  bool _loadingMore = false;

  @override
  void initState() {
    super.initState();
    widget.client.ensureMessagesLoaded(widget.peer);
  }

  @override
  void dispose() {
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
    if (_sending || _preparingImage) return;
    final pending = _pendingImage;
    final text = _input.text.trim();
    if (pending == null && text.isEmpty) return;

    setState(() => _sending = true);
    try {
      if (pending != null) {
        final imageSent = await _sendPendingImage(pending);
        if (!imageSent) return;
      }

      if (text.isNotEmpty) {
        try {
          await widget.client.send(widget.peer, text);
          _input.clear();
        } on IdentityChangedException {
          // 身份钥变化 -> 弹安全码核对
          if (!mounted) return;
          await _showIdentityChangeDialog(
            retrySend: () => widget.client.send(widget.peer, text),
            onSuccess: _input.clear,
          );
        }
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('发送失败: $e')));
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
    } on IdentityChangedException {
      if (!mounted) return false;
      var sent = false;
      await _showIdentityChangeDialog(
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

  Future<ImageSource?> _chooseImageSource() async {
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      return showModalBottomSheet<ImageSource>(
        context: context,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('从相册选择'),
                onTap: () => Navigator.pop(ctx, ImageSource.gallery),
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined),
                title: const Text('拍照'),
                onTap: () => Navigator.pop(ctx, ImageSource.camera),
              ),
            ],
          ),
        ),
      );
    }
    return ImageSource.gallery;
  }

  Future<void> _pickImage() async {
    if (_preparingImage || _sending) return;
    final source = await _chooseImageSource();
    if (source == null || !mounted) return;

    XFile? picked;
    try {
      picked = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('选择图片失败: $e')));
      return;
    }
    if (picked == null || !mounted) return;

    setState(() => _preparingImage = true);
    try {
      final rawBytes = await picked.readAsBytes();
      final prepared = await prepareImageForSending(
        rawBytes,
        filename: picked.name,
      );
      if (!mounted) return;
      setState(() => _pendingImage = prepared);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('处理图片失败: $e')));
    } finally {
      if (mounted) setState(() => _preparingImage = false);
    }
  }

  /// 身份钥变化：提示核对安全码，确认后接受并重发。
  Future<void> _showIdentityChangeDialog({
    required Future<void> Function() retrySend,
    VoidCallback? onSuccess,
  }) async {
    final sn = widget.client.pendingSafetyNumber(widget.peer) ?? '';
    if (!mounted) return;
    final accept = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber, color: Colors.orange),
            SizedBox(width: 8),
            Text('安全码已变更'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '对方的安全码发生了变更。这可能是对方更换了设备，'
              '也可能是有人试图冒充（中间人攻击）。',
            ),
            const SizedBox(height: 12),
            const Text(
              '请通过当面、电话等可信渠道，与对方核对下面的 60 位安全码：',
            ),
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
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('已核对，信任新钥'),
          ),
        ],
      ),
    );

    if (!mounted) return;
    if (accept == true) {
      try {
        await widget.client.acceptIdentityChange(widget.peer);
        // 重发原消息
        await retrySend();
        onSuccess?.call();
        if (!mounted) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('已信任新安全码')));
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('接受失败: $e')));
      }
    } else {
      widget.client.rejectIdentityChange(widget.peer);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('已取消，未发送消息')));
    }
  }

  Future<void> _showSafetyNumber() async {
    try {
      final sn = await widget.client.safetyNumber(widget.peer);
      if (!mounted) return;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('安全码'),
          content: SelectableText(
            _format(sn),
            textAlign: TextAlign.center,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 15),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('关闭'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$e')));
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.peer),
        actions: [
          IconButton(
            icon: const Icon(Icons.verified_user_outlined),
            tooltip: '安全码',
            onPressed: _showSafetyNumber,
          ),
        ],
      ),
      body: Column(
        children: [
          ListenableBuilder(
            listenable: widget.client,
            builder: (context, _) {
              final hasPendingKey =
                  widget.client.pendingSafetyNumber(widget.peer) != null;
              final connected = widget.client.connected;
              if (connected && !hasPendingKey) return const SizedBox.shrink();
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!connected)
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
                                      ? '该账号已在其他设备登录（点此重新接管）'
                                      : '当前已断线，重连后才能发送消息（点此重试）',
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
                        title: const Text('对方安全码已变更，需核对后信任'),
                        trailing: TextButton(
                          onPressed: () => _showIdentityChangeDialog(
                            retrySend: () async {},
                          ),
                          child: const Text('核对'),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: widget.client,
              builder: (context, _) {
                final msgs = widget.client.messagesOf(widget.peer);
                final hasMore = widget.client.hasMoreHistory(widget.peer);
                final totalCount = msgs.length + (hasMore ? 1 : 0);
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
                              : const Text('加载更早消息'),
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
                          Container(
                            margin: const EdgeInsets.only(top: 4),
                            constraints: BoxConstraints(
                              maxWidth:
                                  MediaQuery.of(context).size.width * 0.7,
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
                            padding: m.isImage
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
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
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
                        color: Theme.of(context).colorScheme.surfaceContainerHighest,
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
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                                Text(
                                  '${(_pendingImage!.bytes.length / 1024).toStringAsFixed(0)} KB · 点击发送按钮发送',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close, size: 20),
                            tooltip: '取消图片',
                            onPressed: _sending
                                ? null
                                : () => setState(() => _pendingImage = null),
                          ),
                        ],
                      ),
                    ),
                  Row(
                    children: [
                      IconButton(
                        icon: _preparingImage
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.image_outlined),
                        tooltip: '选择图片',
                        onPressed:
                            (_preparingImage || _sending) ? null : _pickImage,
                      ),
                      Expanded(
                        child: TextField(
                          controller: _input,
                          decoration: const InputDecoration(
                            hintText: '输入消息',
                            border: OutlineInputBorder(),
                          ),
                          onSubmitted: (_) => _send(),
                        ),
                      ),
                      IconButton(
                        icon: _sending
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.send),
                        tooltip: '发送',
                        onPressed:
                            (_sending || _preparingImage) ? null : _send,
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
  }

  void _showImagePreview(
    Uint8List bytes, {
    String? name,
    String? mime,
  }) {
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
                          tooltip: '保存图片',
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
                          tooltip: '关闭',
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
    try {
      if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
        final hasAccess = await Gal.hasAccess(toAlbum: false);
        if (!hasAccess) {
          final granted = await Gal.requestAccess(toAlbum: false);
          if (!granted) {
            if (!feedbackContext.mounted) return;
            ScaffoldMessenger.of(feedbackContext).showSnackBar(
              const SnackBar(content: Text('未获得相册写入权限，无法保存图片')),
            );
            return;
          }
        }
        await Gal.putImageBytes(
          bytes,
          name: p.basenameWithoutExtension(fileName),
        );
        if (!feedbackContext.mounted) return;
        ScaffoldMessenger.of(feedbackContext).showSnackBar(
          const SnackBar(content: Text('已保存到系统相册')),
        );
        return;
      }

      if (!kIsWeb &&
          (Platform.isWindows || Platform.isMacOS || Platform.isLinux)) {
        final ext = p.extension(fileName).replaceFirst('.', '').toLowerCase();
        final typeGroup = XTypeGroup(
          label: '图片',
          extensions: [if (ext.isNotEmpty) ext, 'jpg', 'jpeg', 'png', 'gif', 'webp'],
        );
        final location = await getSaveLocation(
          suggestedName: fileName,
          acceptedTypeGroups: [typeGroup],
        );
        if (location == null) return; // 用户取消了保存
        await File(location.path).writeAsBytes(bytes, flush: true);
        if (!feedbackContext.mounted) return;
        ScaffoldMessenger.of(feedbackContext).showSnackBar(
          SnackBar(content: Text('已保存到: ${location.path}')),
        );
        return;
      }

      if (!feedbackContext.mounted) return;
      ScaffoldMessenger.of(feedbackContext).showSnackBar(
        const SnackBar(content: Text('当前平台暂不支持保存图片')),
      );
    } on GalException catch (e) {
      if (!feedbackContext.mounted) return;
      ScaffoldMessenger.of(feedbackContext).showSnackBar(
        SnackBar(content: Text('保存到相册失败: ${e.type.message}')),
      );
    } catch (e) {
      if (!feedbackContext.mounted) return;
      ScaffoldMessenger.of(feedbackContext).showSnackBar(
        SnackBar(content: Text('保存图片失败: $e')),
      );
    }
  }

  String _buildImageFileName({String? name, String? mime}) {
    final fallbackExt = switch (mime) {
      'image/png' => '.png',
      'image/gif' => '.gif',
      'image/webp' => '.webp',
      _ => '.jpg',
    };
    final sanitized = (name ?? '')
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
        .trim();
    if (sanitized.isEmpty) {
      return 'e2ee_${DateTime.now().millisecondsSinceEpoch}$fallbackExt';
    }
    if (p.extension(sanitized).isEmpty) {
      return '$sanitized$fallbackExt';
    }
    return sanitized;
  }
}
