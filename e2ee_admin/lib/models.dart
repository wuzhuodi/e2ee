enum SshAuthMode { password, privateKey }

class ServerProfile {
  const ServerProfile({
    required this.id,
    required this.name,
    required this.host,
    this.port = 22,
    this.username = 'root',
    this.appDir = '/opt/chat',
    this.serviceName = 'chat',
    this.authMode = SshAuthMode.password,
    this.privateKeyPath = '',
    this.rememberSecret = false,
  });

  factory ServerProfile.fromJson(Map<String, dynamic> j) {
    return ServerProfile(
      id: j['id'] as String,
      name: (j['name'] as String? ?? '').trim(),
      host: (j['host'] as String? ?? '').trim(),
      port: (j['port'] as num?)?.toInt() ?? 22,
      username: (j['username'] as String? ?? 'root').trim(),
      appDir: (j['app_dir'] as String? ?? '/opt/chat').trim(),
      serviceName: (j['service_name'] as String? ?? 'chat').trim(),
      authMode: j['auth_mode'] == 'privateKey'
          ? SshAuthMode.privateKey
          : SshAuthMode.password,
      privateKeyPath: (j['private_key_path'] as String? ?? '').trim(),
      rememberSecret: j['remember_secret'] == true,
    );
  }

  final String id;
  final String name;
  final String host;
  final int port;
  final String username;
  final String appDir;
  final String serviceName;
  final SshAuthMode authMode;
  final String privateKeyPath;
  final bool rememberSecret;

  String get displayTitle =>
      name.isNotEmpty ? name : '$username@$host${port == 22 ? "" : ":$port"}';

  String get hostPortKey => '${host.toLowerCase()}:$port';

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'host': host,
        'port': port,
        'username': username,
        'app_dir': appDir,
        'service_name': serviceName,
        'auth_mode': authMode == SshAuthMode.privateKey
            ? 'privateKey'
            : 'password',
        'private_key_path': privateKeyPath,
        'remember_secret': rememberSecret,
      };

  ServerProfile copyWith({
    String? id,
    String? name,
    String? host,
    int? port,
    String? username,
    String? appDir,
    String? serviceName,
    SshAuthMode? authMode,
    String? privateKeyPath,
    bool? rememberSecret,
  }) {
    return ServerProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      host: host ?? this.host,
      port: port ?? this.port,
      username: username ?? this.username,
      appDir: appDir ?? this.appDir,
      serviceName: serviceName ?? this.serviceName,
      authMode: authMode ?? this.authMode,
      privateKeyPath: privateKeyPath ?? this.privateKeyPath,
      rememberSecret: rememberSecret ?? this.rememberSecret,
    );
  }
}

class HostKeyPromptInfo {
  const HostKeyPromptInfo({
    required this.host,
    required this.port,
    required this.keyType,
    required this.fingerprint,
    this.previousKeyType,
    this.previousFingerprint,
  });

  final String host;
  final int port;
  final String keyType;
  final String fingerprint;
  final String? previousKeyType;
  final String? previousFingerprint;

  bool get isChanged =>
      (previousFingerprint != null && previousFingerprint != fingerprint) ||
      (previousKeyType != null && previousKeyType != keyType);
}

class ServerOverview {
  const ServerOverview({
    required this.hostname,
    required this.osPrettyName,
    required this.uptimeText,
    required this.loadAvg,
    required this.memoryUsedBytes,
    required this.memoryTotalBytes,
    required this.diskUsedBytes,
    required this.diskTotalBytes,
    required this.chatServiceActive,
    required this.chatServiceStatus,
    required this.chatServiceSince,
    required this.nginxServiceActive,
    required this.nginxServiceStatus,
    required this.liveFeaturesSupported,
  });

  factory ServerOverview.fromJson(Map<String, dynamic> j) {
    return ServerOverview(
      hostname: j['hostname'] as String? ?? '-',
      osPrettyName: j['os_pretty_name'] as String? ?? 'Linux',
      uptimeText: j['uptime_text'] as String? ?? '-',
      loadAvg: j['load_avg'] as String? ?? '-',
      memoryUsedBytes: (j['mem_used'] as num?)?.toInt() ?? 0,
      memoryTotalBytes: (j['mem_total'] as num?)?.toInt() ?? 0,
      diskUsedBytes: (j['disk_used'] as num?)?.toInt() ?? 0,
      diskTotalBytes: (j['disk_total'] as num?)?.toInt() ?? 0,
      chatServiceActive: j['chat_active'] == true,
      chatServiceStatus: j['chat_status'] as String? ?? 'unknown',
      chatServiceSince: j['chat_since'] as String? ?? '',
      nginxServiceActive: j['nginx_active'] == true,
      nginxServiceStatus: j['nginx_status'] as String? ?? 'unknown',
      liveFeaturesSupported: j['live_features_supported'] == true,
    );
  }

  final String hostname;
  final String osPrettyName;
  final String uptimeText;
  final String loadAvg;
  final int memoryUsedBytes;
  final int memoryTotalBytes;
  final int diskUsedBytes;
  final int diskTotalBytes;
  final bool chatServiceActive;
  final String chatServiceStatus;
  final String chatServiceSince;
  final bool nginxServiceActive;
  final String nginxServiceStatus;
  final bool liveFeaturesSupported;
}

class ServerFeaturesState {
  const ServerFeaturesState({
    required this.showUsers,
    required this.showOnline,
    this.forcePreventScreenshot = false,
    this.forcePreventScreenRecording = false,
  });

  factory ServerFeaturesState.fromJson(Map<String, dynamic> j) {
    final legacy = j['force_screen_security'] == true;
    final forceSs = j.containsKey('force_prevent_screenshot')
        ? j['force_prevent_screenshot'] == true
        : legacy;
    final forceSr = j.containsKey('force_prevent_screen_recording')
        ? j['force_prevent_screen_recording'] == true
        : legacy;
    return ServerFeaturesState(
      showUsers: j['show_users'] != false,
      showOnline: j['show_online'] != false,
      forcePreventScreenshot: forceSs,
      forcePreventScreenRecording: forceSr,
    );
  }

  final bool showUsers;
  final bool showOnline;
  final bool forcePreventScreenshot;
  final bool forcePreventScreenRecording;

  bool get forceScreenSecurity =>
      forcePreventScreenshot && forcePreventScreenRecording;
}

class AdminUserItem {
  const AdminUserItem({
    required this.id,
    required this.username,
    required this.createdAt,
    required this.online,
    required this.onlineSince,
    required this.activeSessions,
    required this.pendingCount,
    required this.hasKeyBundle,
    this.forcePreventScreenshot = false,
    this.forcePreventScreenRecording = false,
  });

  factory AdminUserItem.fromJson(Map<String, dynamic> j) {
    return AdminUserItem(
      id: (j['id'] as num).toInt(),
      username: j['username'] as String,
      createdAt: j['created_at'] as String? ?? '',
      online: j['online'] == true,
      onlineSince: j['online_since'] as String?,
      activeSessions: (j['active_sessions'] as num?)?.toInt() ?? 0,
      pendingCount: (j['pending_count'] as num?)?.toInt() ?? 0,
      hasKeyBundle: j['has_keys'] == true,
      forcePreventScreenshot: j['force_prevent_screenshot'] == true,
      forcePreventScreenRecording: j['force_prevent_screen_recording'] == true,
    );
  }

  final int id;
  final String username;
  final String createdAt;
  final bool online;
  final String? onlineSince;
  final int activeSessions;
  final int pendingCount;
  final bool hasKeyBundle;
  final bool forcePreventScreenshot;
  final bool forcePreventScreenRecording;
}

class AdminGroupItem {
  const AdminGroupItem({
    required this.id,
    required this.name,
    required this.createdBy,
    required this.createdAt,
    required this.members,
    required this.pendingCount,
  });

  factory AdminGroupItem.fromJson(Map<String, dynamic> j) {
    return AdminGroupItem(
      id: j['id'] as String,
      name: j['name'] as String? ?? '',
      createdBy: j['created_by'] as String? ?? '',
      createdAt: j['created_at'] as String? ?? '',
      members: (j['members'] as List<dynamic>? ?? const []).cast<String>(),
      pendingCount: (j['pending_count'] as num?)?.toInt() ?? 0,
    );
  }

  final String id;
  final String name;
  final String createdBy;
  final String createdAt;
  final List<String> members;
  final int pendingCount;
}

class StorageStats {
  const StorageStats({
    required this.dbPath,
    required this.dbBytes,
    required this.sessionCount,
    required this.expiredSessionCount,
    required this.pendingCount,
    required this.pendingBytes,
    required this.attachmentCount,
    required this.attachmentDbBytes,
    required this.attachmentDiskFiles,
    required this.attachmentDiskBytes,
  });

  factory StorageStats.fromJson(Map<String, dynamic> j) {
    return StorageStats(
      dbPath: j['db_path'] as String? ?? '',
      dbBytes: (j['db_bytes'] as num?)?.toInt() ?? 0,
      sessionCount: (j['session_count'] as num?)?.toInt() ?? 0,
      expiredSessionCount: (j['expired_session_count'] as num?)?.toInt() ?? 0,
      pendingCount: (j['pending_count'] as num?)?.toInt() ?? 0,
      pendingBytes: (j['pending_bytes'] as num?)?.toInt() ?? 0,
      attachmentCount: (j['attachment_count'] as num?)?.toInt() ?? 0,
      attachmentDbBytes: (j['attachment_db_bytes'] as num?)?.toInt() ?? 0,
      attachmentDiskFiles: (j['attachment_disk_files'] as num?)?.toInt() ?? 0,
      attachmentDiskBytes: (j['attachment_disk_bytes'] as num?)?.toInt() ?? 0,
    );
  }

  final String dbPath;
  final int dbBytes;
  final int sessionCount;
  final int expiredSessionCount;
  final int pendingCount;
  final int pendingBytes;
  final int attachmentCount;
  final int attachmentDbBytes;
  final int attachmentDiskFiles;
  final int attachmentDiskBytes;
}

class DashboardSnapshot {
  const DashboardSnapshot({
    required this.overview,
    required this.features,
    required this.users,
    required this.groups,
    required this.storage,
    required this.fetchedAt,
  });

  factory DashboardSnapshot.fromJson(Map<String, dynamic> j) {
    return DashboardSnapshot(
      overview: ServerOverview.fromJson(
        (j['overview'] as Map<String, dynamic>?) ?? const {},
      ),
      features: ServerFeaturesState.fromJson(
        (j['features'] as Map<String, dynamic>?) ?? const {},
      ),
      users: ((j['users'] as List<dynamic>?) ?? const [])
          .map((e) => AdminUserItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      groups: ((j['groups'] as List<dynamic>?) ?? const [])
          .map((e) => AdminGroupItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      storage: StorageStats.fromJson(
        (j['storage'] as Map<String, dynamic>?) ?? const {},
      ),
      fetchedAt: DateTime.now(),
    );
  }

  final ServerOverview overview;
  final ServerFeaturesState features;
  final List<AdminUserItem> users;
  final List<AdminGroupItem> groups;
  final StorageStats storage;
  final DateTime fetchedAt;
}
