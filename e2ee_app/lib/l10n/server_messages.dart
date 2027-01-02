import 'app_locale.dart';

/// Translates known Chinese business error messages returned by the Qivern
/// backend (`server/app/`) into the active client language without requiring
/// breaking server protocol changes.
///
/// Returns `null` when the message is not recognized in non-Chinese locales so
/// the caller can safely fall back to a localized HTTP status / generic message.
String? translateServerMessage(String? raw, {AppLanguage? language}) {
  final msg = raw?.trim();
  if (msg == null || msg.isEmpty) return null;
  final lang = language ?? AppLocaleController.instance.language;
  if (lang == AppLanguage.zh) return msg;

  final exact = _zhToEnExact[msg];
  if (exact != null) return exact;

  for (final rule in _zhToEnPatterns) {
    final match = rule.pattern.firstMatch(msg);
    if (match != null) {
      return rule.format(match);
    }
  }
  return null;
}

const Map<String, String> _zhToEnExact = {
  '缺少令牌': 'Missing session token. Please sign in again.',
  '无效或已过期的令牌': 'Session expired or invalid. Please sign in again.',
  '用户名格式无效': 'Invalid username format.',
  '用户名不能为空': 'Username cannot be empty.',
  '尝试次数过多，请稍后再试': 'Too many attempts. Please try again later.',
  '用户名或密码错误': 'Invalid username or password.',
  '无效的会话 ID': 'Invalid session ID.',
  '会话不存在': 'Session not found.',
  '服务器管理员已关闭成员列表显示': 'The server administrator has disabled the member list.',
  '查询在线状态过于频繁，请稍后再试': 'Presence checks are too frequent. Please try again later.',
  '上传公钥过于频繁，请稍后再试': 'Key upload rate limit exceeded. Please try again later.',
  '单次上传预钥数量超出上限': 'Too many pre-keys in a single upload.',
  'device_id 必须为正整数': 'Invalid device ID.',
  '一次性预钥 ID 必须为正整数': 'Invalid one-time pre-key ID.',
  '一次性 Kyber 预钥 ID 必须为正整数': 'Invalid one-time Kyber pre-key ID.',
  '查询身份公钥过于频繁，请稍后再试': 'Identity key lookups are too frequent. Please try again later.',
  '未找到该用户的公钥包': 'Key bundle not found for this user.',
  '获取公钥过于频繁，请稍后再试': 'Key bundle requests are too frequent. Please try again later.',
  '不能同时指定 X-Attachment-Target-User 与 X-Attachment-Target-Group':
      'Invalid attachment target specification.',
  '无权向目标群组上传附件（群组不存在或非群成员）':
      'You do not have permission to upload attachments to this group.',
  '目标接收用户不存在，拒绝上传附件': 'Recipient user does not exist. Attachment upload rejected.',
  '附件目标标识过长（上限 64 字符）': 'Attachment target identifier is too long.',
  '附件上传请求过于频繁，请稍后再试': 'Attachment uploads are too frequent. Please try again later.',
  '上传附件过于频繁，请稍后再试': 'Attachment uploads are too frequent. Please try again later.',
  '上传字节数超出声明大小': 'Uploaded size exceeded the declared content length.',
  '附件为空': 'Attachment is empty.',
  '上传附件失败': 'Failed to upload attachment.',
  '下载附件过于频繁，请稍后再试': 'Attachment downloads are too frequent. Please try again later.',
  '无效的附件 ID': 'Invalid attachment ID.',
  '附件不存在或已过期': 'Attachment not found or expired.',
  '无权访问该附件': 'You do not have permission to access this attachment.',
  '群组至少需要 2 名成员': 'A group requires at least 2 members.',
  '群名称长度需在 1~64 字符之间': 'Group name must be between 1 and 64 characters.',
  '群组操作过于频繁，请稍后再试': 'Too many group operations. Please try again later.',
  '群组不存在或无权访问': 'Group not found or access denied.',
  '群组不存在': 'Group not found.',
  '非群成员无法邀请': 'Only group members can invite users.',
  '仅群主可以邀请新成员': 'Only the group owner can invite new members.',
  '仅群主可以修改群名称': 'Only the group owner can rename the group.',
  '仅群主可以移除成员': 'Only the group owner can remove members.',
  '仅群主可以解散群组': 'Only the group owner can dissolve the group.',
  '群主不能退出群组，请解散群组': 'The group owner cannot leave the group; dissolve it instead.',
  '不能移除群主': 'Cannot remove the group owner.',
  '目标用户不在群组中': 'Target user is not in the group.',
  '当前服务器已开启强制屏幕保护，请升级至最新版本后再登录':
      'This server enforces screen protection. Please upgrade Qivern to the latest version.',
  '该服务器要求升级客户端后才能继续使用':
      'This server requires a newer version of Qivern. Please upgrade.',
  '发送消息过于频繁，请稍后再试': 'Sending messages too quickly. Please slow down.',
  '接收用户不存在': 'Recipient user does not exist.',
  '非群成员无法发送群消息': 'You are not a member of this group.',
  '请求过于频繁，请稍后再试': 'Too many requests. Please try again later.',
  '消息体过大': 'Message payload is too large.',
  '消息格式无效': 'Invalid message format.',
  '已在其他设备登录': 'Signed in on another device.',
};

class _ServerMessageRule {
  const _ServerMessageRule(this.pattern, this.format);
  final RegExp pattern;
  final String Function(RegExpMatch match) format;
}

final List<_ServerMessageRule> _zhToEnPatterns = [
  _ServerMessageRule(
    RegExp(r'^附件过大，上限\s*(\d+)\s*MB$'),
    (m) => 'Attachment is too large (limit: ${m.group(1)} MB).',
  ),
  _ServerMessageRule(
    RegExp(r'^您的加密附件暂存空间已达上限（(\d+)\s*MB），请稍后再试$'),
    (m) =>
        'Your encrypted attachment staging quota (${m.group(1)} MB) is full. Please try again later.',
  ),
  _ServerMessageRule(
    RegExp(r'^群组成员数量不能超过\s*(\d+)\s*人$'),
    (m) => 'A group cannot exceed ${m.group(1)} members.',
  ),
  _ServerMessageRule(
    RegExp(r'^群组成员数量已达上限（(\d+)\s*人）$'),
    (m) => 'Group member limit reached (${m.group(1)} members).',
  ),
  _ServerMessageRule(
    RegExp(r'^未找到用户[：:]\s*(.+)$'),
    (m) => 'User not found: ${m.group(1)}.',
  ),
  _ServerMessageRule(
    RegExp(r'^用户\s*(.+?)\s*不存在$'),
    (m) => 'User ${m.group(1)} does not exist.',
  ),
  _ServerMessageRule(
    RegExp(r'^密钥字段\s+(\S+)\s+不能为空$'),
    (m) => 'Key field ${m.group(1)} cannot be empty.',
  ),
  _ServerMessageRule(
    RegExp(r'^密钥字段\s+(\S+)\s+Base64\s*格式无效$'),
    (m) => 'Key field ${m.group(1)} has invalid Base64 format.',
  ),
  _ServerMessageRule(
    RegExp(r'^密钥字段\s+(\S+)\s+长度超出合法范围$'),
    (m) => 'Key field ${m.group(1)} length is out of valid range.',
  ),
  _ServerMessageRule(
    RegExp(r'^密钥 ID\s+(\S+)\s+超出合法范围$'),
    (m) => 'Key ID ${m.group(1)} is out of valid range.',
  ),
  _ServerMessageRule(
    RegExp(r'^当前服务器已开启强制屏幕保护'),
    (_) =>
        'This server enforces screen protection. Please upgrade Qivern to the latest version.',
  ),
];
