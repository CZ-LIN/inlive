import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/app_constants.dart';
import '../models/live_event.dart';
import '../providers/app_providers.dart';
import 'local_backup_service.dart';

/// 常见自建/托管 WebDAV 服务快捷预设
class WebDavPreset {
  final String name;
  final String serverUrl;
  final String defaultRemoteDir;
  final String hintZh;
  final String hintEn;

  const WebDavPreset({
    required this.name,
    required this.serverUrl,
    required this.defaultRemoteDir,
    required this.hintZh,
    required this.hintEn,
  });

  static const List<WebDavPreset> presets = [
    WebDavPreset(
      name: '坚果云 (Nutstore)',
      serverUrl: 'https://dav.jianguoyun.com/dav/',
      defaultRemoteDir: 'InLive',
      hintZh: '请在坚果云网页端「安全选项 → 第三方应用管理」添加应用密码（非登录密码）',
      hintEn: 'Generate a dedicated App Password in Nutstore Security Settings',
    ),
    WebDavPreset(
      name: 'Nextcloud',
      serverUrl: 'https://your-domain.com/remote.php/dav/files/USERNAME/',
      defaultRemoteDir: 'InLive',
      hintZh: '请将 your-domain.com 与 USERNAME 替换为你的 Nextcloud 地址和用户名',
      hintEn: 'Replace your-domain.com and USERNAME with your Nextcloud server',
    ),
    WebDavPreset(
      name: 'InfiniCLOUD',
      serverUrl: 'https://YOUR-HOST.teracloud.jp/dav/',
      defaultRemoteDir: 'InLive',
      hintZh: '请在 InfiniCLOUD My Page 开启 Apps Connection 获取服务器与密码',
      hintEn: 'Enable Apps Connection in InfiniCLOUD My Page to get credentials',
    ),
    WebDavPreset(
      name: 'Alist / NAS',
      serverUrl: 'https://your-nas-domain.com/dav/',
      defaultRemoteDir: 'InLive',
      hintZh: '支持 Alist、群晖 Synology、威联通 QNAP、OwnCloud、Koofr 等标准 WebDAV',
      hintEn: 'Works with Alist, Synology, QNAP, OwnCloud, Koofr & any WebDAV',
    ),
  ];
}

/// 用户自建 WebDAV 配置模型（仅保存在用户本机 SharedPreferences）
class WebDavConfig {
  final String serverUrl;
  final String username;
  final String password;
  final String remoteDir;
  final bool autoSync;
  final bool syncMedia;

  const WebDavConfig({
    this.serverUrl = '',
    this.username = '',
    this.password = '',
    this.remoteDir = 'InLive',
    this.autoSync = true,
    this.syncMedia = true,
  });

  bool get isConfigured {
    final u = serverUrl.trim();
    return (u.startsWith('http://') || u.startsWith('https://')) &&
        u.length > 8 &&
        username.trim().isNotEmpty &&
        password.isNotEmpty;
  }

  /// 清理目录路径首尾斜杠（允许空字符串表示根目录，也支持嵌套目录如 `apps/InLive`）
  String get normalizedRemoteDir {
    return remoteDir
        .trim()
        .replaceAll('\\', '/')
        .replaceAll(RegExp(r'^/+|/+$'), '');
  }

  String get displayHost {
    final uri = Uri.tryParse(serverUrl.trim());
    if (uri == null || uri.host.isEmpty) return serverUrl.trim();
    final dir = normalizedRemoteDir;
    return dir.isEmpty ? uri.host : '${uri.host}/$dir';
  }

  factory WebDavConfig.fromJson(Map<String, dynamic> json) {
    return WebDavConfig(
      serverUrl: (json['serverUrl'] as String? ?? '').trim(),
      username: (json['username'] as String? ?? '').trim(),
      password: json['password'] as String? ?? '',
      remoteDir: (json['remoteDir'] as String? ?? 'InLive').trim(),
      autoSync: json['autoSync'] as bool? ?? true,
      syncMedia: json['syncMedia'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() => {
    'serverUrl': serverUrl.trim(),
    'username': username.trim(),
    'password': password,
    'remoteDir': remoteDir.trim(),
    'autoSync': autoSync,
    'syncMedia': syncMedia,
  };

  WebDavConfig copyWith({
    String? serverUrl,
    String? username,
    String? password,
    String? remoteDir,
    bool? autoSync,
    bool? syncMedia,
  }) {
    return WebDavConfig(
      serverUrl: serverUrl ?? this.serverUrl,
      username: username ?? this.username,
      password: password ?? this.password,
      remoteDir: remoteDir ?? this.remoteDir,
      autoSync: autoSync ?? this.autoSync,
      syncMedia: syncMedia ?? this.syncMedia,
    );
  }
}

/// WebDAV 同步操作结果
class WebDavSyncResult {
  final bool success;
  final String code;
  final String message;
  final int totalCount;
  final int pulledCount;
  final int pushedCount;
  final int uploadedMediaCount;
  final int downloadedMediaCount;

  const WebDavSyncResult({
    required this.success,
    this.code = 'ok',
    required this.message,
    this.totalCount = 0,
    this.pulledCount = 0,
    this.pushedCount = 0,
    this.uploadedMediaCount = 0,
    this.downloadedMediaCount = 0,
  });
}

/// 双向合并快照模型（纯数据，便于跨设备冲突裁决与单元测试）
class WebDavSyncSnapshot {
  final List<LiveEvent> events;
  final Map<String, DateTime> deletedIds;

  const WebDavSyncSnapshot({
    required this.events,
    this.deletedIds = const {},
  });
}

/// WebDAV 同步全局状态
class WebDavSyncState {
  final WebDavConfig config;
  final bool isSyncing;
  final DateTime? lastSyncedAt;
  final bool? lastSyncSuccess;
  final String? lastSyncMessage;

  const WebDavSyncState({
    this.config = const WebDavConfig(),
    this.isSyncing = false,
    this.lastSyncedAt,
    this.lastSyncSuccess,
    this.lastSyncMessage,
  });

  WebDavSyncState copyWith({
    WebDavConfig? config,
    bool? isSyncing,
    DateTime? lastSyncedAt,
    bool clearLastSyncedAt = false,
    bool? lastSyncSuccess,
    String? lastSyncMessage,
    bool clearLastSyncMessage = false,
  }) {
    return WebDavSyncState(
      config: config ?? this.config,
      isSyncing: isSyncing ?? this.isSyncing,
      lastSyncedAt: clearLastSyncedAt
          ? null
          : (lastSyncedAt ?? this.lastSyncedAt),
      lastSyncSuccess: lastSyncSuccess ?? this.lastSyncSuccess,
      lastSyncMessage: clearLastSyncMessage
          ? null
          : (lastSyncMessage ?? this.lastSyncMessage),
    );
  }
}

/// InLive WebDAV 同步核心服务
/// - 协议标准：HTTP Basic Auth + PROPFIND / MKCOL / HEAD / GET / PUT
/// - 直连用户自己的坚果云 / Nextcloud / Alist / NAS
/// - 支持双向智能合并（按 event.id + updatedAt + 删除墓碑表防覆盖）与海报/现场照片增量同步
class WebDavSyncNotifier extends StateNotifier<WebDavSyncState> {
  static const String _prefsConfigKey = 'inlive_webdav_config_v1';
  static const String _prefsLastSyncAtKey = 'inlive_webdav_last_sync_at_v1';
  static const String syncFileName = 'inlive_sync_v1.json';
  static const String mediaSchemePrefix = 'webdav://media/';

  final Ref _ref;
  final Dio _dio;
  Timer? _autoSyncDebounce;

  WebDavSyncNotifier(this._ref, {Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 12),
              receiveTimeout: const Duration(seconds: 30),
              sendTimeout: const Duration(seconds: 30),
              followRedirects: true,
              maxRedirects: 5,
              validateStatus: (status) => status != null && status < 600,
            ),
          ),
      super(const WebDavSyncState()) {
    _loadSavedConfig();
  }

  @override
  void dispose() {
    _autoSyncDebounce?.cancel();
    super.dispose();
  }

  Future<void> _loadSavedConfig() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsConfigKey);
      final lastSyncRaw = prefs.getString(_prefsLastSyncAtKey);
      final lastSyncedAt =
          lastSyncRaw != null ? DateTime.tryParse(lastSyncRaw) : null;

      if (raw != null && raw.trim().isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          final cfg = WebDavConfig.fromJson(decoded);
          if (!mounted) return;
          state = state.copyWith(config: cfg, lastSyncedAt: lastSyncedAt);
          if (cfg.isConfigured && cfg.autoSync) {
            // 启动时静默后台同步一次，拉取其他设备上的更新
            Future<void>.delayed(const Duration(seconds: 2), () {
              if (mounted && state.config.isConfigured && state.config.autoSync) {
                syncNow(silent: true);
              }
            });
          }
        }
      }
    } catch (_) {}
  }

  /// 保存 WebDAV 配置到本地 SharedPreferences
  Future<void> saveConfig(WebDavConfig config) async {
    state = state.copyWith(config: config);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsConfigKey, jsonEncode(config.toJson()));
    } catch (_) {}
  }

  /// 断开并清除 WebDAV 配置（不影响本机演出数据）
  Future<void> clearConfig() async {
    _autoSyncDebounce?.cancel();
    state = const WebDavSyncState();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefsConfigKey);
      await prefs.remove(_prefsLastSyncAtKey);
    } catch (_) {}
  }

  /// 业务数据变更后触发防抖自动同步（仅在已配置且开启 autoSync 时运行）
  void scheduleAutoSync() {
    if (!state.config.isConfigured || !state.config.autoSync) return;
    _autoSyncDebounce?.cancel();
    _autoSyncDebounce = Timer(const Duration(milliseconds: 2200), () {
      if (mounted && state.config.isConfigured && !state.isSyncing) {
        syncNow(silent: true);
      }
    });
  }

  /// 构造标准化 WebDAV 远端路径（确保无重复斜杠、正确编码子路径）
  static String buildRemoteUrl(
    WebDavConfig config, {
    String? relativePath,
    bool includeRemoteDir = true,
  }) {
    var base = config.serverUrl.trim();
    while (base.endsWith('/')) {
      base = base.substring(0, base.length - 1);
    }

    final segments = <String>[];
    if (includeRemoteDir) {
      final dir = config.normalizedRemoteDir;
      if (dir.isNotEmpty) {
        segments.addAll(
          dir.split('/').where((s) => s.isNotEmpty).map(Uri.encodeComponent),
        );
      }
    }
    if (relativePath != null && relativePath.trim().isNotEmpty) {
      final cleanRel = relativePath.trim().replaceAll(RegExp(r'^/+'), '');
      segments.addAll(
        cleanRel.split('/').where((s) => s.isNotEmpty).map(Uri.encodeComponent),
      );
    }

    if (segments.isEmpty) return '$base/';
    return '$base/${segments.join('/')}';
  }

  /// 生成 HTTP Basic Auth 请求头
  static Map<String, String> buildAuthHeaders(
    WebDavConfig config, {
    Map<String, String>? extra,
  }) {
    final token = base64Encode(
      utf8.encode('${config.username.trim()}:${config.password}'),
    );
    return {
      'Authorization': 'Basic $token',
      'User-Agent': 'InLive/${AppConstants.appVersion}',
      ...?extra,
    };
  }

  /// 测试 WebDAV 服务器连通性与鉴权（使用 PROPFIND Depth: 0）
  Future<WebDavSyncResult> testConnection(WebDavConfig config) async {
    final rawUrl = config.serverUrl.trim();
    final uri = Uri.tryParse(rawUrl);
    if (uri == null ||
        !(uri.scheme == 'http' || uri.scheme == 'https') ||
        uri.host.isEmpty) {
      return const WebDavSyncResult(
        success: false,
        code: 'invalid_url',
        message: 'INVALID_URL',
      );
    }
    if (config.username.trim().isEmpty || config.password.isEmpty) {
      return const WebDavSyncResult(
        success: false,
        code: 'missing_credentials',
        message: 'MISSING_CREDENTIALS',
      );
    }

    try {
      final rootUrl = buildRemoteUrl(config, includeRemoteDir: false);
      final res = await _dio.request<dynamic>(
        rootUrl,
        options: Options(
          method: 'PROPFIND',
          headers: buildAuthHeaders(config, extra: const {'Depth': '0'}),
          responseType: ResponseType.plain,
        ),
      );

      final status = res.statusCode ?? 0;
      if (status == 207 || status == 200 || status == 204) {
        return const WebDavSyncResult(
          success: true,
          code: 'connected',
          message: 'CONNECTED',
        );
      }
      if (status == 401 || status == 403) {
        return WebDavSyncResult(
          success: false,
          code: 'auth_failed',
          message: 'HTTP $status',
        );
      }
      if (status == 404) {
        return const WebDavSyncResult(
          success: false,
          code: 'not_found',
          message: 'HTTP 404',
        );
      }
      if (status == 405) {
        return const WebDavSyncResult(
          success: false,
          code: 'not_webdav',
          message: 'HTTP 405',
        );
      }
      return WebDavSyncResult(
        success: false,
        code: 'http_error',
        message: 'HTTP $status',
      );
    } on DioException catch (e) {
      return WebDavSyncResult(
        success: false,
        code: 'network_error',
        message: e.message ?? e.type.name,
      );
    } catch (e) {
      return WebDavSyncResult(
        success: false,
        code: 'unknown_error',
        message: e.toString(),
      );
    }
  }

  /// 逐级确保远端目录与 media 子目录存在（使用 MKCOL，兼容坚果云/Nextcloud/Alist）
  Future<void> _ensureRemoteDirectories(WebDavConfig config) async {
    final dir = config.normalizedRemoteDir;
    final parts = dir.isEmpty
        ? <String>[]
        : dir.split('/').where((s) => s.isNotEmpty).toList();

    var prefix = '';
    for (final seg in parts) {
      prefix = prefix.isEmpty ? seg : '$prefix/$seg';
      final dirUrl =
          '${buildRemoteUrl(config, relativePath: prefix, includeRemoteDir: false)}/';
      await _mkcolSafe(config, dirUrl);
    }

    if (config.syncMedia) {
      final mediaUrl = '${buildRemoteUrl(config, relativePath: 'media')}/';
      await _mkcolSafe(config, mediaUrl);
    }
  }

  Future<void> _mkcolSafe(WebDavConfig config, String url) async {
    final res = await _dio.request<dynamic>(
      url,
      options: Options(
        method: 'MKCOL',
        headers: buildAuthHeaders(config),
        responseType: ResponseType.plain,
      ),
    );
    final code = res.statusCode ?? 0;
    // 201 Created、405 Method Not Allowed（目录已存在）、301/409 均视为安全放行；401/403 抛出鉴权异常
    if (code == 401 || code == 403) {
      throw Exception('HTTP $code');
    }
  }

  /// 双向智能同步（推荐默认模式：拉取远端 → 按 updatedAt 与墓碑表无损合并 → 增量同步媒体 → 推送合并结果）
  Future<WebDavSyncResult> syncNow({bool silent = false}) async {
    final config = state.config;
    if (!config.isConfigured) {
      return const WebDavSyncResult(
        success: false,
        code: 'not_configured',
        message: 'NOT_CONFIGURED',
      );
    }
    if (state.isSyncing) {
      return const WebDavSyncResult(
        success: false,
        code: 'busy',
        message: 'SYNC_IN_PROGRESS',
      );
    }

    state = state.copyWith(isSyncing: true);
    try {
      await _ensureRemoteDirectories(config);

      final localEvents = _ref.read(liveEventsProvider);
      final localTombstones = await LocalBackupService.loadDeletedTombstones();

      // 1. 拉取远端快照（若 404 表示首次同步，视为空快照）
      final remoteSnapshot = await _downloadRemoteSnapshot(config);

      // 2. 双向无损合并
      final merged = mergeSyncSnapshots(
        localEvents: localEvents,
        localDeletedIds: localTombstones,
        remoteEvents: remoteSnapshot.events,
        remoteDeletedIds: remoteSnapshot.deletedIds,
      );

      // 3. 媒体双向增量同步
      int downloadedMedia = 0;
      int uploadedMedia = 0;
      List<LiveEvent> localReadyEvents = merged.snapshot.events;
      List<LiveEvent> remoteReadyEvents = merged.snapshot.events;

      if (config.syncMedia) {
        final dlRes = await _downloadMissingMedia(config, localReadyEvents);
        localReadyEvents = dlRes.$1;
        downloadedMedia = dlRes.$2;

        final ulRes = await _uploadLocalMediaAndRewrite(
          config,
          localReadyEvents,
        );
        remoteReadyEvents = ulRes.$1;
        uploadedMedia = ulRes.$2;
      }

      // 4. 上传合并后的 JSON 快照到远端 WebDAV
      await _uploadRemoteSnapshot(
        config,
        WebDavSyncSnapshot(
          events: remoteReadyEvents,
          deletedIds: merged.snapshot.deletedIds,
        ),
      );

      // 5. 更新本地状态与墓碑表（不触发二次自动同步）
      await _ref
          .read(liveEventsProvider.notifier)
          .applySyncedEvents(
            localReadyEvents,
            tombstones: merged.snapshot.deletedIds,
          );

      final now = DateTime.now();
      await _saveLastSyncTime(now);
      final result = WebDavSyncResult(
        success: true,
        code: 'synced',
        message: 'SYNCED',
        totalCount: localReadyEvents.length,
        pulledCount: merged.pulledCount,
        pushedCount: merged.pushedCount,
        uploadedMediaCount: uploadedMedia,
        downloadedMediaCount: downloadedMedia,
      );
      if (mounted) {
        state = state.copyWith(
          isSyncing: false,
          lastSyncedAt: now,
          lastSyncSuccess: true,
          lastSyncMessage: 'OK (${localReadyEvents.length})',
        );
      }
      return result;
    } catch (e) {
      if (mounted) {
        state = state.copyWith(
          isSyncing: false,
          lastSyncSuccess: false,
          lastSyncMessage: e.toString(),
        );
      }
      return WebDavSyncResult(
        success: false,
        code: 'sync_failed',
        message: e.toString(),
      );
    }
  }

  /// 强制以本机数据上传覆盖远端 WebDAV（适用于手动备份覆盖）
  Future<WebDavSyncResult> pushLocalOverwriteRemote() async {
    final config = state.config;
    if (!config.isConfigured || state.isSyncing) {
      return const WebDavSyncResult(
        success: false,
        code: 'not_ready',
        message: 'NOT_READY',
      );
    }

    state = state.copyWith(isSyncing: true);
    try {
      await _ensureRemoteDirectories(config);
      final localEvents = _ref.read(liveEventsProvider);
      final localTombstones = await LocalBackupService.loadDeletedTombstones();

      int uploadedMedia = 0;
      List<LiveEvent> remoteEvents = localEvents;
      if (config.syncMedia) {
        final ul = await _uploadLocalMediaAndRewrite(config, localEvents);
        remoteEvents = ul.$1;
        uploadedMedia = ul.$2;
      }

      await _uploadRemoteSnapshot(
        config,
        WebDavSyncSnapshot(events: remoteEvents, deletedIds: localTombstones),
      );

      final now = DateTime.now();
      await _saveLastSyncTime(now);
      if (mounted) {
        state = state.copyWith(
          isSyncing: false,
          lastSyncedAt: now,
          lastSyncSuccess: true,
          lastSyncMessage: 'PUSHED (${localEvents.length})',
        );
      }
      return WebDavSyncResult(
        success: true,
        code: 'pushed',
        message: 'PUSHED',
        totalCount: localEvents.length,
        pushedCount: localEvents.length,
        uploadedMediaCount: uploadedMedia,
      );
    } catch (e) {
      if (mounted) {
        state = state.copyWith(
          isSyncing: false,
          lastSyncSuccess: false,
          lastSyncMessage: e.toString(),
        );
      }
      return WebDavSyncResult(
        success: false,
        code: 'push_failed',
        message: e.toString(),
      );
    }
  }

  /// 强制从远端 WebDAV 拉取并覆盖本机数据（适用于换机恢复）
  Future<WebDavSyncResult> pullRemoteOverwriteLocal() async {
    final config = state.config;
    if (!config.isConfigured || state.isSyncing) {
      return const WebDavSyncResult(
        success: false,
        code: 'not_ready',
        message: 'NOT_READY',
      );
    }

    state = state.copyWith(isSyncing: true);
    try {
      final remote = await _downloadRemoteSnapshot(config, throwIfMissing: true);
      int downloadedMedia = 0;
      List<LiveEvent> localEvents = remote.events;
      if (config.syncMedia) {
        final dl = await _downloadMissingMedia(config, remote.events);
        localEvents = dl.$1;
        downloadedMedia = dl.$2;
      }

      await _ref
          .read(liveEventsProvider.notifier)
          .applySyncedEvents(localEvents, tombstones: remote.deletedIds);

      final now = DateTime.now();
      await _saveLastSyncTime(now);
      if (mounted) {
        state = state.copyWith(
          isSyncing: false,
          lastSyncedAt: now,
          lastSyncSuccess: true,
          lastSyncMessage: 'PULLED (${localEvents.length})',
        );
      }
      return WebDavSyncResult(
        success: true,
        code: 'pulled',
        message: 'PULLED',
        totalCount: localEvents.length,
        pulledCount: localEvents.length,
        downloadedMediaCount: downloadedMedia,
      );
    } catch (e) {
      if (mounted) {
        state = state.copyWith(
          isSyncing: false,
          lastSyncSuccess: false,
          lastSyncMessage: e.toString(),
        );
      }
      return WebDavSyncResult(
        success: false,
        code: 'pull_failed',
        message: e.toString(),
      );
    }
  }

  Future<WebDavSyncSnapshot> _downloadRemoteSnapshot(
    WebDavConfig config, {
    bool throwIfMissing = false,
  }) async {
    final fileUrl = buildRemoteUrl(config, relativePath: syncFileName);
    final res = await _dio.get<List<int>>(
      fileUrl,
      options: Options(
        headers: buildAuthHeaders(config),
        responseType: ResponseType.bytes,
      ),
    );

    final status = res.statusCode ?? 0;
    if (status == 404) {
      if (throwIfMissing) {
        throw Exception('REMOTE_FILE_NOT_FOUND');
      }
      return const WebDavSyncSnapshot(events: [], deletedIds: {});
    }
    if (status < 200 || status >= 300) {
      throw Exception('HTTP $status');
    }

    final bytes = res.data;
    if (bytes == null || bytes.isEmpty) {
      return const WebDavSyncSnapshot(events: [], deletedIds: {});
    }

    final rawStr = utf8.decode(bytes, allowMalformed: true);
    return parseSnapshotJson(rawStr);
  }

  Future<void> _uploadRemoteSnapshot(
    WebDavConfig config,
    WebDavSyncSnapshot snapshot,
  ) async {
    final fileUrl = buildRemoteUrl(config, relativePath: syncFileName);
    final payload = encodeSnapshotJson(snapshot);
    final bytes = utf8.encode(payload);

    final res = await _dio.put<dynamic>(
      fileUrl,
      data: bytes,
      options: Options(
        headers: buildAuthHeaders(
          config,
          extra: const {'Content-Type': 'application/json; charset=utf-8'},
        ),
        responseType: ResponseType.plain,
      ),
    );
    final status = res.statusCode ?? 0;
    if (status < 200 || status >= 300) {
      throw Exception('HTTP $status');
    }
  }

  /// 将事件中的本地海报与照片增量上传到 `<remoteDir>/media/`，并在远端 JSON 中转换为便携式 `webdav://media/<name>`
  Future<(List<LiveEvent>, int)> _uploadLocalMediaAndRewrite(
    WebDavConfig config,
    List<LiveEvent> events,
  ) async {
    int uploaded = 0;
    final uploadedNames = <String>{};

    Future<String?> uploadIfLocal(String? rawPath) async {
      if (rawPath == null || rawPath.trim().isEmpty) return rawPath;
      final p = rawPath.trim();
      if (p.startsWith('http://') ||
          p.startsWith('https://') ||
          p.startsWith(mediaSchemePrefix)) {
        return p;
      }
      final file = File(p);
      if (!await file.exists()) return p;

      final fileName = _safeMediaFileName(p);
      final remoteRef = '$mediaSchemePrefix$fileName';
      if (uploadedNames.contains(fileName)) return remoteRef;

      final remoteUrl = buildRemoteUrl(
        config,
        relativePath: 'media/$fileName',
      );
      try {
        // 先发送 HEAD 检查远端是否已存在该图片，存在则跳过上传
        final headRes = await _dio.head<dynamic>(
          remoteUrl,
          options: Options(headers: buildAuthHeaders(config)),
        );
        if ((headRes.statusCode ?? 0) >= 200 &&
            (headRes.statusCode ?? 0) < 300) {
          uploadedNames.add(fileName);
          return remoteRef;
        }
      } catch (_) {}

      try {
        final bytes = await file.readAsBytes();
        final putRes = await _dio.put<dynamic>(
          remoteUrl,
          data: bytes,
          options: Options(
            headers: buildAuthHeaders(
              config,
              extra: const {'Content-Type': 'application/octet-stream'},
            ),
            responseType: ResponseType.plain,
          ),
        );
        final status = putRes.statusCode ?? 0;
        if (status >= 200 && status < 300) {
          uploaded++;
          uploadedNames.add(fileName);
          return remoteRef;
        }
      } catch (_) {}
      return p;
    }

    final rewritten = <LiveEvent>[];
    for (final ev in events) {
      final newPoster = await uploadIfLocal(ev.posterUrl);
      final newPhotos = <String>[];
      for (final photo in ev.photoUrls) {
        final res = await uploadIfLocal(photo);
        if (res != null && res.isNotEmpty) newPhotos.add(res);
      }
      rewritten.add(
        ev.copyWith(
          posterUrl: newPoster,
          photoUrls: newPhotos,
          updatedAt: ev.updatedAt,
        ),
      );
    }
    return (rewritten, uploaded);
  }

  /// 将远端拉取的 `webdav://media/<name>` 引用下载到本地 `inlive_media` 目录并还原为本地文件路径
  Future<(List<LiveEvent>, int)> _downloadMissingMedia(
    WebDavConfig config,
    List<LiveEvent> events,
  ) async {
    int downloaded = 0;
    Directory? mediaDir;

    Future<Directory?> getMediaDir() async {
      if (mediaDir != null) return mediaDir;
      try {
        final docDir = await getApplicationDocumentsDirectory();
        final dir = Directory('${docDir.path}/inlive_media');
        if (!await dir.exists()) {
          await dir.create(recursive: true);
        }
        mediaDir = dir;
        return dir;
      } catch (_) {
        return null;
      }
    }

    Future<String?> downloadIfWebDavRef(String? rawPath) async {
      if (rawPath == null || !rawPath.startsWith(mediaSchemePrefix)) {
        return rawPath;
      }
      final fileName = _safeMediaFileName(
        rawPath.substring(mediaSchemePrefix.length),
      );
      if (fileName.isEmpty) return rawPath;

      final dir = await getMediaDir();
      if (dir == null) return rawPath;

      final localFile = File('${dir.path}/$fileName');
      if (await localFile.exists()) {
        return localFile.path;
      }

      final remoteUrl = buildRemoteUrl(
        config,
        relativePath: 'media/$fileName',
      );
      try {
        final res = await _dio.get<List<int>>(
          remoteUrl,
          options: Options(
            headers: buildAuthHeaders(config),
            responseType: ResponseType.bytes,
          ),
        );
        final status = res.statusCode ?? 0;
        if (status >= 200 &&
            status < 300 &&
            res.data != null &&
            res.data!.isNotEmpty) {
          await localFile.writeAsBytes(res.data!, flush: true);
          downloaded++;
          return localFile.path;
        }
      } catch (_) {}
      return rawPath;
    }

    final resolved = <LiveEvent>[];
    for (final ev in events) {
      final newPoster = await downloadIfWebDavRef(ev.posterUrl);
      final newPhotos = <String>[];
      for (final photo in ev.photoUrls) {
        final r = await downloadIfWebDavRef(photo);
        if (r != null && r.isNotEmpty) newPhotos.add(r);
      }
      resolved.add(
        ev.copyWith(
          posterUrl: newPoster,
          photoUrls: newPhotos,
          updatedAt: ev.updatedAt,
        ),
      );
    }
    return (resolved, downloaded);
  }

  static String _safeMediaFileName(String rawPath) {
    final base = rawPath.replaceAll('\\', '/').split('/').last.trim();
    return base.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
  }

  /// 序列化同步快照为带 schemaVersion 与墓碑表的格式化 JSON
  static String encodeSnapshotJson(WebDavSyncSnapshot snapshot) {
    final payload = {
      'app': 'InLive',
      'schemaVersion': 1,
      'appVersion': AppConstants.appVersion,
      'updatedAt': DateTime.now().toUtc().toIso8601String(),
      'count': snapshot.events.length,
      'events': snapshot.events.map((e) => e.toJson()).toList(),
      'deletedIds': snapshot.deletedIds.map(
        (k, v) => MapEntry(k, v.toUtc().toIso8601String()),
      ),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// 解析远端 WebDAV JSON 快照（同时向下兼容普通本地导出 JSON）
  static WebDavSyncSnapshot parseSnapshotJson(String rawJson) {
    final decoded = jsonDecode(rawJson.trim());
    final events = LocalBackupService.parseBackupJson(rawJson);
    final deletedIds = <String, DateTime>{};
    if (decoded is Map<String, dynamic> && decoded['deletedIds'] is Map) {
      (decoded['deletedIds'] as Map).forEach((k, v) {
        final dt = DateTime.tryParse(v.toString());
        if (dt != null) deletedIds[k.toString()] = dt.toUtc();
      });
    }
    return WebDavSyncSnapshot(events: events, deletedIds: deletedIds);
  }

  /// 双向无损合并算法（按 id + updatedAt + deletedIds 墓碑表裁决冲突）
  static ({
    WebDavSyncSnapshot snapshot,
    int pulledCount,
    int pushedCount,
  }) mergeSyncSnapshots({
    required List<LiveEvent> localEvents,
    required Map<String, DateTime> localDeletedIds,
    required List<LiveEvent> remoteEvents,
    required Map<String, DateTime> remoteDeletedIds,
  }) {
    // 1. 合并删除墓碑表（相同 id 取较晚的删除时间）
    final mergedDeleted = <String, DateTime>{...localDeletedIds};
    remoteDeletedIds.forEach((id, remoteDelTime) {
      final existing = mergedDeleted[id];
      if (existing == null || remoteDelTime.isAfter(existing)) {
        mergedDeleted[id] = remoteDelTime;
      }
    });

    final localMap = {for (final e in localEvents) e.id: e};
    final remoteMap = {for (final e in remoteEvents) e.id: e};
    final allIds = <String>{...localMap.keys, ...remoteMap.keys};

    final mergedEvents = <LiveEvent>[];
    int pulledCount = 0;
    int pushedCount = 0;

    for (final id in allIds) {
      final local = localMap[id];
      final remote = remoteMap[id];
      final deletedAt = mergedDeleted[id];

      LiveEvent? winner;
      bool cameFromRemote = false;

      if (local != null && remote != null) {
        if (remote.updatedAt.toUtc().isAfter(local.updatedAt.toUtc())) {
          winner = remote;
          cameFromRemote = true;
        } else {
          winner = local;
        }
      } else if (remote != null) {
        winner = remote;
        cameFromRemote = true;
      } else if (local != null) {
        winner = local;
      }

      if (winner == null) continue;

      // 若存在删除墓碑，且删除时间晚于等于最后更新时间，则该记录被视为已删除
      if (deletedAt != null &&
          !winner.updatedAt.toUtc().isAfter(deletedAt.toUtc())) {
        continue;
      }

      // 若记录更新晚于墓碑（重新编辑/重新导入），清除过期墓碑
      if (deletedAt != null &&
          winner.updatedAt.toUtc().isAfter(deletedAt.toUtc())) {
        mergedDeleted.remove(id);
      }

      mergedEvents.add(winner);
      if (cameFromRemote) {
        pulledCount++;
      } else if (remote == null ||
          local!.updatedAt.toUtc().isAfter(remote.updatedAt.toUtc())) {
        pushedCount++;
      }
    }

    mergedEvents.sort((a, b) => b.eventDate.compareTo(a.eventDate));

    return (
      snapshot: WebDavSyncSnapshot(
        events: mergedEvents,
        deletedIds: mergedDeleted,
      ),
      pulledCount: pulledCount,
      pushedCount: pushedCount,
    );
  }

  Future<void> _saveLastSyncTime(DateTime dt) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsLastSyncAtKey, dt.toIso8601String());
    } catch (_) {}
  }
}

final webDavSyncProvider =
    StateNotifierProvider<WebDavSyncNotifier, WebDavSyncState>((ref) {
      return WebDavSyncNotifier(ref);
    });
