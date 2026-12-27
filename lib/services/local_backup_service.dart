import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/app_constants.dart';
import '../models/live_event.dart';

/// 本地导入导出结果模型
class LocalImportResult {
  final bool success;
  final int importedCount;
  final int totalCount;
  final String message;
  final List<LiveEvent> events;

  const LocalImportResult({
    required this.success,
    required this.importedCount,
    required this.totalCount,
    required this.message,
    this.events = const [],
  });
}

/// 本地持久化与标准 JSON 备份导入/导出服务
/// 所有演出记录默认保存在设备本地，并支持随时自由导入/导出标准 JSON 备份
class LocalBackupService {
  LocalBackupService._();

  static const String _prefsEventsKey = 'inlive_local_events_v3';
  static const String _prefsLastSavedAtKey = 'inlive_local_events_saved_at_v3';
  static const String _prefsDeletedTombstonesKey =
      'inlive_deleted_tombstones_v1';
  static const String _backupFileName = 'inlive_events_backup.json';

  /// 从本地 SharedPreferences 加载已保存的演出记录列表
  static Future<List<LiveEvent>?> loadEventsFromLocal() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!prefs.containsKey(_prefsEventsKey)) {
        return null;
      }
      final rawJson = prefs.getString(_prefsEventsKey);
      if (rawJson == null || rawJson.trim().isEmpty) {
        return const <LiveEvent>[];
      }
      final parsed = parseBackupJson(rawJson);
      return parsed;
    } catch (_) {
      return null;
    }
  }

  /// 读取本地删除墓碑表（eventId -> deletedAt UTC），用于 WebDAV 多端同步删除传播
  static Future<Map<String, DateTime>> loadDeletedTombstones() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsDeletedTombstonesKey);
      if (raw == null || raw.trim().isEmpty) return {};
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      final result = <String, DateTime>{};
      decoded.forEach((k, v) {
        final dt = DateTime.tryParse(v.toString());
        if (dt != null) {
          result[k.toString()] = dt.toUtc();
        }
      });
      return result;
    } catch (_) {
      return {};
    }
  }

  /// 保存删除墓碑表到本地（自动保留最近 500 条防止无限膨胀）
  static Future<void> saveDeletedTombstones(
    Map<String, DateTime> tombstones,
  ) async {
    try {
      final entries = tombstones.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      final trimmed = Map<String, String>.fromEntries(
        entries.take(500).map((e) => MapEntry(e.key, e.value.toUtc().toIso8601String())),
      );
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsDeletedTombstonesKey, jsonEncode(trimmed));
    } catch (_) {}
  }

  /// 彻底清除本地所有演出记录与默认备份文件
  static Future<void> clearAllLocalEvents() async {
    try {
      await saveEventsToLocal(const []);
      await saveDeletedTombstones(const {});
    } catch (_) {}
  }

  /// 将当前演出记录列表自动持久化到 SharedPreferences 与本地应用文档目录备份文件
  static Future<void> saveEventsToLocal(List<LiveEvent> events) async {
    try {
      final jsonStr = exportEventsToJsonString(events);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsEventsKey, jsonStr);
      await prefs.setString(
        _prefsLastSavedAtKey,
        DateTime.now().toIso8601String(),
      );

      // 同步写入应用本地文档目录中的默认备份文件
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/$_backupFileName');
      await file.writeAsString(jsonStr, flush: true);
    } catch (_) {
      // 忽略沙盒或桌面无权限环境的写入异常
    }
  }

  /// 获取本地备份文件路径
  static Future<String> getLocalBackupFilePath() async {
    final dir = await getApplicationDocumentsDirectory();
    return '${dir.path}/$_backupFileName';
  }

  /// 将相册选取或相机拍摄的临时缓存图片拷贝至应用专属持久化目录（inlive_media）
  /// 防止 Android / iOS 系统清理临时缓存目录导致本地海报或实拍照片丢失
  static Future<String> persistPickedMediaFile(String sourcePath) async {
    final trimmed = sourcePath.trim();
    if (trimmed.isEmpty ||
        trimmed.startsWith('http://') ||
        trimmed.startsWith('https://')) {
      return trimmed;
    }
    try {
      final srcFile = File(trimmed);
      if (!await srcFile.exists()) return trimmed;

      final docDir = await getApplicationDocumentsDirectory();
      final mediaDir = Directory('${docDir.path}/inlive_media');
      if (trimmed.replaceAll('\\', '/').contains('/inlive_media/')) {
        return trimmed;
      }
      if (!await mediaDir.exists()) {
        await mediaDir.create(recursive: true);
      }

      final rawName = trimmed.replaceAll('\\', '/').split('/').last;
      final safeName = rawName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final targetPath =
          '${mediaDir.path}/media_${DateTime.now().microsecondsSinceEpoch}_$safeName';
      final copied = await srcFile.copy(targetPath);
      return copied.path;
    } catch (_) {
      return trimmed;
    }
  }

  /// 将演出记录列表序列化为带元数据的格式化 JSON 字符串
  static String exportEventsToJsonString(List<LiveEvent> events) {
    final payload = {
      'app': 'InLive',
      'version': AppConstants.appVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'count': events.length,
      'events': events.map((e) => e.toJson()).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// 导出本地 JSON 文件并调用系统分享面板（可发送至微信、网盘、文件管理或保存到本地文件夹）
  static Future<String> exportAndShareBackupFile(List<LiveEvent> events) async {
    final jsonStr = exportEventsToJsonString(events);
    final dir = await getApplicationDocumentsDirectory();
    final timestamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '-')
        .split('.')
        .first;
    final exportFile = File('${dir.path}/inlive_backup_$timestamp.json');
    await exportFile.writeAsString(jsonStr, flush: true);

    // 同时更新默认备份文件
    final defaultFile = File('${dir.path}/$_backupFileName');
    await defaultFile.writeAsString(jsonStr, flush: true);

    try {
      await Share.shareXFiles(
        [XFile(exportFile.path)],
        subject: 'InLive 在场演出记录本地备份 (${events.length}场)',
        text: '这是来自 InLive（在场）v${AppConstants.appVersion} 的本地演出记录备份文件。',
      );
    } catch (_) {
      // 若桌面平台不支持系统分享面板，仍保留导出的本地文件并返回路径
    }
    return exportFile.path;
  }

  /// 从本地默认备份文件读取 JSON 字符串
  static Future<String?> readDefaultBackupFileContent() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/$_backupFileName');
      if (await file.exists()) {
        return await file.readAsString();
      }
    } catch (_) {}
    return null;
  }

  /// 解析备份 JSON 字符串（兼容包含 `events` 包装对象的格式或直接为 JSON 数组的格式）
  static List<LiveEvent> parseBackupJson(String rawJson) {
    final decoded = jsonDecode(rawJson.trim());
    List<dynamic> rawList;

    if (decoded is Map<String, dynamic>) {
      if (decoded['events'] is List) {
        rawList = decoded['events'] as List<dynamic>;
      } else {
        throw const FormatException('JSON 对象中未找到 events 列表字段');
      }
    } else if (decoded is List<dynamic>) {
      rawList = decoded;
    } else {
      throw const FormatException('不支持的 JSON 备份结构');
    }

    final result = <LiveEvent>[];
    for (final item in rawList) {
      if (item is Map) {
        final map = Map<String, dynamic>.from(item);
        result.add(LiveEvent.fromJson(map));
      }
    }
    return result;
  }

  /// 执行本地导入（支持合并去重或全量覆盖）
  static LocalImportResult importFromJsonString({
    required String rawJson,
    required List<LiveEvent> currentEvents,
    required bool overwriteAll,
  }) {
    try {
      final parsedEvents = parseBackupJson(rawJson);
      if (parsedEvents.isEmpty) {
        return const LocalImportResult(
          success: false,
          importedCount: 0,
          totalCount: 0,
          message: '未在备份内容中解析到有效的演出记录',
        );
      }

      if (overwriteAll) {
        final sorted = [...parsedEvents]
          ..sort((a, b) => b.eventDate.compareTo(a.eventDate));
        return LocalImportResult(
          success: true,
          importedCount: sorted.length,
          totalCount: sorted.length,
          message: '成功覆盖导入 ${sorted.length} 条本地演出记录',
          events: sorted,
        );
      } else {
        // 按 id 进行合并更新（若存在相同 id 则以导入数据为准，否则新增）
        final Map<String, LiveEvent> mergedMap = {
          for (final e in currentEvents) e.id: e,
        };
        int newOrUpdated = 0;
        for (final imported in parsedEvents) {
          mergedMap[imported.id] = imported;
          newOrUpdated++;
        }
        final mergedList = mergedMap.values.toList()
          ..sort((a, b) => b.eventDate.compareTo(a.eventDate));
        return LocalImportResult(
          success: true,
          importedCount: newOrUpdated,
          totalCount: mergedList.length,
          message: '成功合并导入 $newOrUpdated 条记录（当前共 ${mergedList.length} 场）',
          events: mergedList,
        );
      }
    } catch (e) {
      return LocalImportResult(
        success: false,
        importedCount: 0,
        totalCount: currentEvents.length,
        message: '备份 JSON 格式解析失败，请检查粘贴内容是否完整',
      );
    }
  }
}
