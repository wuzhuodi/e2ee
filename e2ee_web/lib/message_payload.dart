import 'dart:convert';
import 'dart:typed_data';

import 'l10n/app_locale.dart';

/// 消息负载类型。
enum MessageKind { text, image, video, file }

/// 解密后的消息内容：纯文本、内嵌图片、端到端加密视频或通用文件；
/// 同时支持单聊与群聊信封元数据。
class MessagePayload {
  const MessagePayload._(
    this._text, {
    required this.kind,
    this.imageBytes,
    this.imageMime,
    this.imageName,
    this.attachmentId,
    this.attachmentKey,
    this.attachmentNonce,
    this.attachmentEncVersion,
    this.fileSize,
    this.groupId,
    this.groupName,
    this.sender,
  });

  const MessagePayload.text(
    String text, {
    String? groupId,
    String? groupName,
    String? sender,
  }) : this._(
         text,
         kind: MessageKind.text,
         groupId: groupId,
         groupName: groupName,
         sender: sender,
       );

  const MessagePayload.image({
    required Uint8List bytes,
    required String mime,
    String? name,
    String? groupId,
    String? groupName,
    String? sender,
  }) : this._(
         '',
         kind: MessageKind.image,
         imageBytes: bytes,
         imageMime: mime,
         imageName: name,
         groupId: groupId,
         groupName: groupName,
         sender: sender,
       );

  const MessagePayload.video({
    required String attachmentId,
    required String key,
    required String nonce,
    required String mime,
    required String name,
    required int size,
    int? encVersion,
    String? groupId,
    String? groupName,
    String? sender,
  }) : this._(
         '',
         kind: MessageKind.video,
         imageMime: mime,
         imageName: name,
         attachmentId: attachmentId,
         attachmentKey: key,
         attachmentNonce: nonce,
         attachmentEncVersion: encVersion,
         fileSize: size,
         groupId: groupId,
         groupName: groupName,
         sender: sender,
       );

  const MessagePayload.file({
    required String attachmentId,
    required String key,
    required String nonce,
    required String mime,
    required String name,
    required int size,
    int? encVersion,
    String? groupId,
    String? groupName,
    String? sender,
  }) : this._(
         '',
         kind: MessageKind.file,
         imageMime: mime,
         imageName: name,
         attachmentId: attachmentId,
         attachmentKey: key,
         attachmentNonce: nonce,
         attachmentEncVersion: encVersion,
         fileSize: size,
         groupId: groupId,
         groupName: groupName,
         sender: sender,
       );

  static const int version = 1;
  static const String envelopeKey = '__e2ee_v';
  static const int maxImageBytes = 2 * 1024 * 1024;
  static const int maxAttachmentBytes = 50 * 1024 * 1024;

  final MessageKind kind;
  final String _text;
  final Uint8List? imageBytes;
  final String? imageMime;
  final String? imageName;
  final String? attachmentId;
  final String? attachmentKey;
  final String? attachmentNonce;
  final int? attachmentEncVersion;
  final int? fileSize;
  final String? groupId;
  final String? groupName;
  final String? sender;

  /// Dynamically localized display/preview text for media payloads while
  /// returning exact plaintext for text payloads.
  String get text {
    return switch (kind) {
      MessageKind.text => _text,
      MessageKind.image => appL10n.mediaPreviewImage,
      MessageKind.video => appL10n.mediaPreviewVideo(imageName ?? ''),
      MessageKind.file => appL10n.mediaPreviewFile(imageName ?? ''),
    };
  }

  bool get isImage => kind == MessageKind.image;
  bool get isVideo => kind == MessageKind.video;
  bool get isFile => kind == MessageKind.file;
  bool get isAttachment => isVideo || isFile;
  bool get isGroup => groupId != null && groupId!.isNotEmpty;

  /// 将文本序列化为线上传输或本地存储字符串。
  /// 单聊纯文本保持原样兼容；群聊消息使用信封 JSON 携带 group_id / group_name。
  static String encodeText(
    String text, {
    String? groupId,
    String? groupName,
    String? sender,
  }) {
    if (groupId == null && sender == null) {
      return text;
    }
    return jsonEncode({
      envelopeKey: version,
      'type': 'text',
      'text': text,
      'group_id': ?groupId,
      'group_name': ?groupName,
      'sender': ?sender,
    });
  }

  /// 将图片序列化为可加密 / 可落库的信封 JSON 字符串。
  static String encodeImage({
    required Uint8List bytes,
    String mime = 'image/jpeg',
    String? name,
    String? groupId,
    String? groupName,
    String? sender,
  }) {
    return jsonEncode({
      envelopeKey: version,
      'type': 'image',
      'mime': mime,
      if (name != null && name.isNotEmpty) 'name': name,
      'data': base64Encode(bytes),
      'group_id': ?groupId,
      'group_name': ?groupName,
      'sender': ?sender,
    });
  }

  /// 将加密视频或文件指针序列化为可加密 / 可落库的信封 JSON 字符串。
  static String encodeAttachment({
    required bool isVideo,
    required String attachmentId,
    required String key,
    required String nonce,
    required String name,
    required String mime,
    required int size,
    int? encVersion,
    String? groupId,
    String? groupName,
    String? sender,
  }) {
    return jsonEncode({
      envelopeKey: version,
      'type': isVideo ? 'video' : 'file',
      'attachment_id': attachmentId,
      'key': key,
      'nonce': nonce,
      if (encVersion != null && encVersion > 1) 'enc_v': encVersion,
      'name': name,
      'mime': mime,
      'size': size,
      'group_id': ?groupId,
      'group_name': ?groupName,
      'sender': ?sender,
    });
  }

  /// 为落库的群消息信封补全发送者用户名（不影响单聊旧格式）。
  static String attachSender(String raw, String sender) {
    if (!raw.trimLeft().startsWith('{')) return raw;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic> && decoded[envelopeKey] == version) {
        decoded['sender'] = sender;
        return jsonEncode(decoded);
      }
    } catch (_) {}
    return raw;
  }

  /// 解析本地存储或 Signal 解密后的明文字符串。
  static MessagePayload decode(String raw) {
    if (!raw.trimLeft().startsWith('{')) {
      return MessagePayload.text(raw);
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return MessagePayload.text(raw);
      }
      if (decoded[envelopeKey] != version) {
        return MessagePayload.text(raw);
      }
      final type = decoded['type'];
      final groupId = decoded['group_id'] is String
          ? decoded['group_id'] as String
          : null;
      final groupName = decoded['group_name'] is String
          ? decoded['group_name'] as String
          : null;
      final sender = decoded['sender'] is String
          ? decoded['sender'] as String
          : null;

      if (type == 'text') {
        final text = decoded['text'];
        if (text is! String) return MessagePayload.text(raw);
        return MessagePayload.text(
          text,
          groupId: groupId,
          groupName: groupName,
          sender: sender,
        );
      }

      if (type == 'image') {
        final dataStr = decoded['data'];
        if (dataStr is! String || dataStr.isEmpty) {
          return MessagePayload.text(
            appL10n.mediaInvalidImage,
            groupId: groupId,
            groupName: groupName,
            sender: sender,
          );
        }
        // M-7: 解码前先按 Base64 膨胀上限拦截超大载荷，避免无谓的 CPU 与内存峰值
        const maxImageBase64Len = ((maxImageBytes + 2) ~/ 3) * 4 + 4;
        if (dataStr.length > maxImageBase64Len) {
          return MessagePayload.text(
            appL10n.mediaCorruptOrOversizeImage,
            groupId: groupId,
            groupName: groupName,
            sender: sender,
          );
        }
        final bytes = base64Decode(dataStr);
        if (bytes.isEmpty || bytes.length > maxImageBytes) {
          return MessagePayload.text(
            appL10n.mediaCorruptOrOversizeImage,
            groupId: groupId,
            groupName: groupName,
            sender: sender,
          );
        }
        final mime = decoded['mime'] is String
            ? decoded['mime'] as String
            : 'image/jpeg';
        final name = decoded['name'] is String
            ? decoded['name'] as String
            : null;
        return MessagePayload.image(
          bytes: bytes,
          mime: mime,
          name: name,
          groupId: groupId,
          groupName: groupName,
          sender: sender,
        );
      }

      if (type == 'video' || type == 'file') {
        final attId = decoded['attachment_id'];
        final key = decoded['key'];
        final nonce = decoded['nonce'];
        final name = decoded['name'];
        final size = decoded['size'];
        if (attId is! String ||
            attId.isEmpty ||
            key is! String ||
            key.isEmpty ||
            nonce is! String ||
            nonce.isEmpty ||
            name is! String ||
            name.isEmpty) {
          return MessagePayload.text(
            type == 'video' ? appL10n.mediaInvalidVideo : appL10n.mediaInvalidFile,
            groupId: groupId,
            groupName: groupName,
            sender: sender,
          );
        }
        final mime = decoded['mime'] is String
            ? decoded['mime'] as String
            : (type == 'video' ? 'video/mp4' : 'application/octet-stream');
        final fileSize = size is int ? size : 0;
        final encVersion = decoded['enc_v'] is int
            ? decoded['enc_v'] as int
            : null;
        if (type == 'video') {
          return MessagePayload.video(
            attachmentId: attId,
            key: key,
            nonce: nonce,
            mime: mime,
            name: name,
            size: fileSize,
            encVersion: encVersion,
            groupId: groupId,
            groupName: groupName,
            sender: sender,
          );
        }
        return MessagePayload.file(
          attachmentId: attId,
          key: key,
          nonce: nonce,
          mime: mime,
          name: name,
          size: fileSize,
          encVersion: encVersion,
          groupId: groupId,
          groupName: groupName,
          sender: sender,
        );
      }

      return MessagePayload.text(raw);
    } catch (_) {
      return MessagePayload.text(raw);
    }
  }
}
