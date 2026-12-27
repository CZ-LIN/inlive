import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_constants.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/theme/app_theme.dart';
import '../../models/live_event.dart';
import '../../pages/event_detail_page.dart';
import '../../pages/settings_page.dart';
import '../../pages/stats_footprint_page.dart';
import '../../pages/webdav_sync_page.dart';
import '../../providers/app_providers.dart';
import '../../services/local_backup_service.dart';
import '../../services/webdav_sync_service.dart';
import '../../widgets/home_event_views.dart';
import '../../widgets/world_map_footprint_view.dart';
import 'add_event_screen.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  /// 防止连点“添加”按钮同时打开两个新增页面
  static bool _isOpeningAddPage = false;

  Future<void> _onTapAddEvent(BuildContext context, WidgetRef ref) async {
    if (_isOpeningAddPage) return;
    _isOpeningAddPage = true;
    try {
      await Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const AddEventScreen()));
    } finally {
      _isOpeningAddPage = false;
    }
  }

  /// 仅返回当前用户的演出记录中真实存在过的购票平台（有记录才展示筛选选项）
  List<String> _buildHomeFilterPlatforms(List<LiveEvent> allEvents) {
    final counts = <String, int>{};
    for (final e in allEvents) {
      final p = e.platform.trim();
      if (p.isNotEmpty) {
        counts[p] = (counts[p] ?? 0) + 1;
      }
    }
    final sorted = counts.keys.toList()
      ..sort((a, b) => (counts[b] ?? 0).compareTo(counts[a] ?? 0));
    return sorted;
  }

  IconData _viewModeIcon(EventViewMode mode) {
    switch (mode) {
      case EventViewMode.timeline:
        return Icons.view_timeline_outlined;
      case EventViewMode.posterWall:
        return Icons.collections_bookmark_outlined;
      case EventViewMode.ticketStubs:
        return Icons.confirmation_number_outlined;
      case EventViewMode.byArtist:
        return Icons.people_alt_outlined;
      case EventViewMode.waterfall:
        return Icons.grid_view_rounded;
      case EventViewMode.worldMap:
        return Icons.public_rounded;
    }
  }

  String _viewModeLabel(EventViewMode mode, AppStrings strings) {
    switch (mode) {
      case EventViewMode.timeline:
        return strings.viewTimeline;
      case EventViewMode.posterWall:
        return strings.viewPoster;
      case EventViewMode.ticketStubs:
        return strings.viewStubs;
      case EventViewMode.byArtist:
        return strings.viewByArtist;
      case EventViewMode.waterfall:
        return strings.viewWaterfall;
      case EventViewMode.worldMap:
        return strings.viewWorldMap;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(appStringsProvider);
    final webDavState = ref.watch(webDavSyncProvider);
    final allEvents = ref.watch(liveEventsProvider);
    final filteredEvents = ref.watch(filteredLiveEventsProvider);
    final stats = ref.watch(liveStatsProvider);
    final viewMode = ref.watch(eventViewModeProvider);
    final statusFilter = ref.watch(eventStatusFilterProvider);
    final currentTab = ref.watch(bottomNavIndexProvider);
    final selectedPlatform = ref.watch(platformFilterProvider);
    final searchQuery = ref.watch(eventSearchQueryProvider);
    final sortOrder = ref.watch(eventSortOrderProvider);

    final titles = [strings.appTitle, strings.tabStats, strings.tabProfile];
    final filterPlatforms = _buildHomeFilterPlatforms(allEvents);
    final effectivePlatform =
        (selectedPlatform != null && filterPlatforms.contains(selectedPlatform))
        ? selectedPlatform
        : null;
    if (selectedPlatform != null && effectivePlatform == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(platformFilterProvider.notifier).state = null;
      });
    }

    return Scaffold(
      drawer: _InLiveSideDrawer(allEvents: allEvents),
      appBar: AppBar(
        title: Text(titles[currentTab]),
        actions: [
          if (webDavState.config.isConfigured)
            IconButton(
              tooltip: strings.webDavTitle,
              onPressed: webDavState.isSyncing
                  ? null
                  : () async {
                      final res = await ref
                          .read(webDavSyncProvider.notifier)
                          .syncNow();
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            res.success
                                ? strings.tr(
                                    zhHans:
                                        'WebDAV 同步完成（共 ${res.totalCount} 场）',
                                    zhHant:
                                        'WebDAV 同步完成（共 ${res.totalCount} 場）',
                                    en: 'WebDAV synced (${res.totalCount} shows)',
                                    ja: 'WebDAV 同期完了（${res.totalCount} 件）',
                                  )
                                : strings.tr(
                                    zhHans: 'WebDAV 同步失败：${res.message}',
                                    zhHant: 'WebDAV 同步失敗：${res.message}',
                                    en: 'WebDAV sync failed: ${res.message}',
                                    ja: 'WebDAV 同期失敗：${res.message}',
                                  ),
                          ),
                          backgroundColor: res.success
                              ? AppTheme.primaryBlue
                              : Colors.redAccent,
                        ),
                      );
                    },
              icon: webDavState.isSyncing
                  ? const SizedBox(
                      width: 17,
                      height: 17,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppTheme.primaryBlue,
                      ),
                    )
                  : const Icon(
                      Icons.cloud_sync_outlined,
                      size: 20,
                      color: AppTheme.primaryBlue,
                    ),
            ),
          if (currentTab == 0)
            PopupMenuButton<EventViewMode>(
              tooltip: '切换展示视图',
              padding: EdgeInsets.zero,
              color: AppTheme.cardWhite,
              surfaceTintColor: Colors.transparent,
              offset: const Offset(0, 40),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              onSelected: (mode) {
                ref.read(eventViewModeProvider.notifier).state = mode;
              },
              child: Container(
                margin: const EdgeInsets.only(left: 8),
                padding: const EdgeInsets.fromLTRB(10, 5, 6, 5),
                decoration: BoxDecoration(
                  color: AppTheme.softBlue,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppTheme.softBlueBorder),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _viewModeIcon(viewMode),
                      size: 14,
                      color: AppTheme.primaryBlue,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _viewModeLabel(viewMode, strings),
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.primaryBlue,
                      ),
                    ),
                    const SizedBox(width: 1),
                    Icon(
                      Icons.expand_more_rounded,
                      size: 15,
                      color: AppTheme.primaryBlue.withValues(alpha: 0.7),
                    ),
                  ],
                ),
              ),
              itemBuilder: (_) => EventViewMode.values.map((m) {
                final selected = m == viewMode;
                return PopupMenuItem<EventViewMode>(
                  value: m,
                  height: 38,
                  child: Row(
                    children: [
                      Icon(
                        _viewModeIcon(m),
                        size: 16,
                        color: selected
                            ? AppTheme.primaryBlue
                            : AppTheme.textSecondary,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _viewModeLabel(m, strings),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: selected
                              ? FontWeight.w800
                              : FontWeight.w500,
                          color: selected
                              ? AppTheme.primaryBlue
                              : AppTheme.textPrimary,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          const SizedBox(width: 12),
        ],
      ),
      body: IndexedStack(
        index: currentTab,
        children: [
          _TicketListTab(
            strings: strings,
            stats: stats,
            allEventsCount: allEvents.length,
            events: filteredEvents,
            viewMode: viewMode,
            onChangeViewMode: (mode) =>
                ref.read(eventViewModeProvider.notifier).state = mode,
            statusFilter: statusFilter,
            onChangeStatusFilter: (st) =>
                ref.read(eventStatusFilterProvider.notifier).state = st,
            platforms: filterPlatforms,
            selectedPlatform: effectivePlatform,
            onSelectPlatform: (p) =>
                ref.read(platformFilterProvider.notifier).state = p,
            searchQuery: searchQuery,
            onSearchChanged: (q) =>
                ref.read(eventSearchQueryProvider.notifier).state = q,
            sortOrder: sortOrder,
            onChangeSortOrder: (o) =>
                ref.read(eventSortOrderProvider.notifier).state = o,
            onTapAddFirstEvent: () => _onTapAddEvent(context, ref),
            onLoadSampleEvents: () =>
                ref.read(liveEventsProvider.notifier).loadSampleEvents(),
            onResetFilters: () {
              ref.read(eventSearchQueryProvider.notifier).state = '';
              ref.read(eventStatusFilterProvider.notifier).state =
                  EventStatusFilter.all;
              ref.read(platformFilterProvider.notifier).state = null;
            },
          ),
          const StatsFootprintPage(embeddedInHome: true),
          _SyncAndToolsTab(strings: strings, allEvents: allEvents),
        ],
      ),
      floatingActionButton: currentTab == 0
          ? SizedBox(
              height: 40,
              child: FloatingActionButton.extended(
                onPressed: () => _onTapAddEvent(context, ref),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(
                  strings.addEventBtn,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: currentTab,
        onDestinationSelected: (index) {
          ref.read(bottomNavIndexProvider.notifier).state = index;
        },
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.confirmation_number_outlined),
            selectedIcon: const Icon(Icons.confirmation_number_rounded),
            label: strings.tabTickets,
          ),
          NavigationDestination(
            icon: const Icon(Icons.bar_chart_outlined),
            selectedIcon: const Icon(Icons.bar_chart_rounded),
            label: strings.tabStats,
          ),
          NavigationDestination(
            icon: const Icon(Icons.cloud_sync_outlined),
            selectedIcon: const Icon(Icons.cloud_sync_rounded),
            label: strings.tabProfile,
          ),
        ],
      ),
    );
  }
}

/// 左侧边栏：本地数据、WebDAV 同步与快捷入口
class _InLiveSideDrawer extends ConsumerWidget {
  final List<LiveEvent> allEvents;

  const _InLiveSideDrawer({required this.allEvents});

  static Future<void> showExportBackupDialog(
    BuildContext context,
    WidgetRef ref,
    List<LiveEvent> allEvents,
  ) async {
    final strings = ref.read(appStringsProvider);
    final jsonPreview = LocalBackupService.exportEventsToJsonString(allEvents);
    final backupPath = await LocalBackupService.getLocalBackupFilePath();
    if (!context.mounted) return;

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.cardWhite,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            const Icon(
              Icons.upload_file_rounded,
              color: AppTheme.primaryBlue,
              size: 19,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                strings.tr(
                  zhHans: '导出本地演出备份',
                  zhHant: '匯出本機演出備份',
                  en: 'Export Local Backup',
                  ja: 'ローカルバックアップ出力',
                ),
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 380,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.softBlue,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.softBlueBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        strings.tr(
                          zhHans: '共 ${allEvents.length} 条记录已自动保存在设备本地',
                          zhHant: '共 ${allEvents.length} 條記錄已自動儲存在裝置本機',
                          en: '${allEvents.length} shows saved locally on this device',
                          ja: '${allEvents.length} 件の記録が端末内に保存されています',
                        ),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.primaryBlue,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        strings.tr(
                          zhHans: '默认备份路径：$backupPath',
                          zhHant: '預設備份路徑：$backupPath',
                          en: 'Backup path: $backupPath',
                          ja: '保存先パス：$backupPath',
                        ),
                        style: const TextStyle(
                          fontSize: 10,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  height: 120,
                  width: double.infinity,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppTheme.scaffoldBg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      jsonPreview,
                      style: const TextStyle(
                        fontSize: 10,
                        fontFamily: 'monospace',
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(strings.close, style: const TextStyle(fontSize: 12.5)),
          ),
          OutlinedButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: jsonPreview));
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    strings.tr(
                      zhHans: '已复制 ${allEvents.length} 条记录的 JSON 备份到剪贴板',
                      zhHant: '已複製 ${allEvents.length} 條記錄的 JSON 備份至剪貼簿',
                      en: 'Copied JSON backup (${allEvents.length} shows) to clipboard',
                      ja: '${allEvents.length} 件の JSON バックアップをコピーしました',
                    ),
                  ),
                  backgroundColor: AppTheme.primaryBlue,
                ),
              );
            },
            icon: const Icon(Icons.copy_rounded, size: 14),
            label: Text(
              strings.tr(
                zhHans: '复制文本',
                zhHant: '複製文字',
                en: 'Copy JSON',
                ja: 'コピー',
              ),
              style: const TextStyle(fontSize: 12),
            ),
          ),
          FilledButton.icon(
            onPressed: () async {
              Navigator.pop(ctx);
              final path = await LocalBackupService.exportAndShareBackupFile(
                allEvents,
              );
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    strings.tr(
                      zhHans: '已生成并导出本地备份文件：$path',
                      zhHant: '已產生並匯出本機備份檔案：$path',
                      en: 'Backup exported: $path',
                      ja: 'バックアップファイルを書き出しました：$path',
                    ),
                  ),
                  backgroundColor: AppTheme.primaryBlue,
                ),
              );
            },
            icon: const Icon(Icons.ios_share_rounded, size: 14),
            label: Text(
              strings.tr(
                zhHans: '导出 .json',
                zhHant: '匯出 .json',
                en: 'Export .json',
                ja: '.json 出力',
              ),
              style: const TextStyle(fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  static Future<void> showImportBackupDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final strings = ref.read(appStringsProvider);
    final textController = TextEditingController();
    bool overwriteAll = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          return AlertDialog(
            backgroundColor: AppTheme.cardWhite,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            title: Row(
              children: [
                const Icon(
                  Icons.download_rounded,
                  color: AppTheme.primaryBlue,
                  size: 19,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    strings.tr(
                      zhHans: '导入本地演出备份',
                      zhHant: '匯入本機演出備份',
                      en: 'Import Local Backup',
                      ja: 'ローカルバックアップ読込',
                    ),
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 380,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final content =
                                  await LocalBackupService.readDefaultBackupFileContent();
                              if (content != null && content.isNotEmpty) {
                                textController.text = content;
                              } else if (ctx.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      strings.tr(
                                        zhHans: '未找到本机默认备份文件，请先导出或粘贴 JSON',
                                        zhHant: '找不到本機預設備份檔案，請先匯出或貼上 JSON',
                                        en: 'No default backup file found. Export first or paste JSON.',
                                        ja: 'バックアップファイルが見つかりません。先に書き出すかJSONを貼り付けてください。',
                                      ),
                                    ),
                                  ),
                                );
                              }
                            },
                            icon: const Icon(
                              Icons.folder_open_rounded,
                              size: 14,
                            ),
                            label: Text(
                              strings.tr(
                                zhHans: '读取本机文件',
                                zhHant: '讀取本機檔案',
                                en: 'Load File',
                                ja: 'ファイル読込',
                              ),
                              style: const TextStyle(fontSize: 11.5),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final data = await Clipboard.getData(
                                Clipboard.kTextPlain,
                              );
                              if (data?.text != null &&
                                  data!.text!.trim().isNotEmpty) {
                                textController.text = data.text!.trim();
                              }
                            },
                            icon: const Icon(
                              Icons.content_paste_rounded,
                              size: 14,
                            ),
                            label: Text(
                              strings.tr(
                                zhHans: '从剪贴板粘贴',
                                zhHant: '從剪貼簿貼上',
                                en: 'Paste',
                                ja: '貼り付け',
                              ),
                              style: const TextStyle(fontSize: 11.5),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: textController,
                      maxLines: 5,
                      style: const TextStyle(
                        fontSize: 11,
                        fontFamily: 'monospace',
                      ),
                      decoration: InputDecoration(
                        hintText: strings.tr(
                          zhHans: '在此粘贴 InLive 导出的 JSON 备份内容...',
                          zhHant: '在此貼上 InLive 匯出的 JSON 備份內容...',
                          en: 'Paste JSON backup exported from InLive...',
                          ja: 'InLive で書き出した JSON バックアップを貼り付け...',
                        ),
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      activeThumbColor: AppTheme.primaryBlue,
                      title: Text(
                        strings.tr(
                          zhHans: '覆盖当前本地全部记录',
                          zhHant: '覆蓋目前本機全部記錄',
                          en: 'Overwrite all local records',
                          ja: '端末内の全記録を上書き',
                        ),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: Text(
                        overwriteAll
                            ? strings.tr(
                                zhHans: '清空现有记录并完全替换',
                                zhHant: '清空現有記錄並完全取代',
                                en: 'Clear current records and replace all',
                                ja: '現在の記録を消去して完全に置換',
                              )
                            : strings.tr(
                                zhHans: '默认智能合并去重',
                                zhHant: '預設智慧合併去重',
                                en: 'Smart merge & deduplicate by default',
                                ja: 'デフォルトで重複を除いて統合',
                              ),
                        style: const TextStyle(fontSize: 10.5),
                      ),
                      value: overwriteAll,
                      onChanged: (val) {
                        setModalState(() => overwriteAll = val);
                      },
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(
                  strings.cancel,
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
              FilledButton.icon(
                onPressed: () async {
                  final raw = textController.text.trim();
                  if (raw.isEmpty) return;
                  final res = await ref
                      .read(liveEventsProvider.notifier)
                      .importLocalBackup(
                        rawJson: raw,
                        overwriteAll: overwriteAll,
                      );
                  if (!ctx.mounted) return;
                  if (res.success) {
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          overwriteAll
                              ? strings.tr(
                                  zhHans: '成功覆盖导入 ${res.totalCount} 条本地演出记录',
                                  zhHant: '成功覆蓋匯入 ${res.totalCount} 條本機演出記錄',
                                  en: 'Replaced with ${res.totalCount} imported shows',
                                  ja: '${res.totalCount} 件のライブ記録で上書きしました',
                                )
                              : strings.tr(
                                  zhHans:
                                      '成功合并导入 ${res.importedCount} 条记录（当前共 ${res.totalCount} 场）',
                                  zhHant:
                                      '成功合併匯入 ${res.importedCount} 條記錄（目前共 ${res.totalCount} 場）',
                                  en: 'Imported ${res.importedCount} shows (${res.totalCount} total)',
                                  ja: '${res.importedCount} 件を取り込みました（合計 ${res.totalCount} 件）',
                                ),
                        ),
                        backgroundColor: AppTheme.primaryBlue,
                      ),
                    );
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          strings.tr(
                            zhHans: '备份 JSON 格式解析失败，请检查粘贴内容是否完整',
                            zhHant: '備份 JSON 格式解析失敗，請檢查貼上內容是否完整',
                            en: 'Invalid backup JSON. Please check that the full text was pasted.',
                            ja: 'JSON バックアップの解析に失敗しました。内容を確認してください。',
                          ),
                        ),
                        backgroundColor: Colors.redAccent,
                      ),
                    );
                  }
                },
                icon: const Icon(Icons.check_circle_outline_rounded, size: 14),
                label: Text(
                  ref.read(appStringsProvider).confirm,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ],
          );
        },
      ),
    );
    Future<void>.delayed(
      const Duration(milliseconds: 300),
      textController.dispose,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(appStringsProvider);
    final webDavState = ref.watch(webDavSyncProvider);
    final totalCount = allEvents.length;

    return Drawer(
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 顶部紧凑状态卡片
            Container(
              margin: const EdgeInsets.fromLTRB(14, 12, 14, 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.softBlue.withValues(alpha: 0.75),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.softBlueBorder),
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppTheme.primaryBlue,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.confirmation_number_rounded,
                      color: Colors.white,
                      size: 19,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          strings.appTitleHome,
                          softWrap: true,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          strings.tr(
                            zhHans: '本地已保存 $totalCount 场记录',
                            zhHant: '本機已儲存 $totalCount 場記錄',
                            en: '$totalCount shows saved locally',
                            ja: '端末内に $totalCount 件保存済',
                          ),
                          softWrap: true,
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
                    child: Text(
                      strings.tr(
                        zhHans: '自建同步与本地备份',
                        zhHant: '自建同步與本機備份',
                        en: 'WebDAV Sync & Local Backup',
                        ja: 'WebDAV 同期・ローカルバックアップ',
                      ),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ),
                  Container(
                    decoration: BoxDecoration(
                      color: AppTheme.scaffoldBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppTheme.dividerColor),
                    ),
                    child: Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          ListTile(
                            dense: true,
                            leading: Icon(
                              webDavState.config.isConfigured
                                  ? Icons.cloud_done_outlined
                                  : Icons.cloud_sync_outlined,
                              color: AppTheme.primaryBlue,
                              size: 19,
                            ),
                            title: Text(
                              strings.webDavTitle,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            subtitle: Text(
                              webDavState.config.isConfigured
                                  ? webDavState.config.displayHost
                                  : strings.webDavSubtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11),
                            ),
                            trailing: const Icon(
                              Icons.chevron_right_rounded,
                              size: 16,
                            ),
                            onTap: () {
                              Navigator.pop(context);
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const WebDavSyncPage(),
                                ),
                              );
                            },
                          ),
                          const Divider(height: 1, indent: 12, endIndent: 12),
                          ListTile(
                            dense: true,
                            leading: const Icon(
                              Icons.upload_file_rounded,
                              color: AppTheme.primaryBlue,
                              size: 19,
                            ),
                            title: Text(
                              strings.tr(
                                zhHans: '导出本地备份',
                                zhHant: '匯出本機備份',
                                en: 'Export JSON Backup',
                                ja: 'バックアップを書き出す',
                              ),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            subtitle: Text(
                              strings.tr(
                                zhHans: '导出 .json 文件或复制备份文本',
                                zhHant: '匯出 .json 檔案或複製備份文字',
                                en: 'Export .json file or copy text',
                                ja: '.jsonファイル出力・テキストコピー',
                              ),
                              style: const TextStyle(fontSize: 11),
                            ),
                            trailing: const Icon(
                              Icons.chevron_right_rounded,
                              size: 16,
                            ),
                            onTap: () {
                              Navigator.pop(context);
                              showExportBackupDialog(context, ref, allEvents);
                            },
                          ),
                          const Divider(height: 1, indent: 12, endIndent: 12),
                          ListTile(
                            dense: true,
                            leading: const Icon(
                              Icons.download_for_offline_outlined,
                              color: AppTheme.primaryBlue,
                              size: 19,
                            ),
                            title: Text(
                              strings.tr(
                                zhHans: '导入本地备份',
                                zhHant: '匯入本機備份',
                                en: 'Import JSON Backup',
                                ja: 'バックアップを読み込む',
                              ),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            subtitle: Text(
                              strings.tr(
                                zhHans: '从本机备份文件或剪贴板恢复',
                                zhHant: '從本機備份檔案或剪貼簿恢復',
                                en: 'Restore from file or clipboard',
                                ja: 'ローカルファイル・クリップボードから復元',
                              ),
                              style: const TextStyle(fontSize: 11),
                            ),
                            trailing: const Icon(
                              Icons.chevron_right_rounded,
                              size: 16,
                            ),
                            onTap: () {
                              Navigator.pop(context);
                              showImportBackupDialog(context, ref);
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
                    child: Text(
                      strings.tr(
                        zhHans: '更多工具',
                        zhHant: '更多工具',
                        en: 'More',
                        ja: 'その他',
                      ),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ),
                  Container(
                    decoration: BoxDecoration(
                      color: AppTheme.scaffoldBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppTheme.dividerColor),
                    ),
                    child: Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          ListTile(
                            dense: true,
                            leading: const Icon(
                              Icons.bar_chart_rounded,
                              color: AppTheme.primaryBlue,
                              size: 18,
                            ),
                            title: Text(
                              strings.navStats,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 12.5,
                              ),
                            ),
                            subtitle: Text(
                              strings.tr(
                                zhHans: '多币种花费明细与年度观演报告',
                                zhHant: '多幣種花費明細與年度觀演報告',
                                en: 'Multi-currency spend & annual concert wrap',
                                ja: '多通貨集計・年間ライブレポート',
                              ),
                              style: const TextStyle(fontSize: 10.5),
                            ),
                            trailing: const Icon(
                              Icons.chevron_right_rounded,
                              size: 16,
                            ),
                            onTap: () {
                              Navigator.pop(context);
                              ref.read(bottomNavIndexProvider.notifier).state = 1;
                            },
                          ),
                          const Divider(height: 1, indent: 12, endIndent: 12),
                          ListTile(
                            dense: true,
                            leading: const Icon(
                              Icons.settings_outlined,
                              color: AppTheme.primaryBlue,
                              size: 18,
                            ),
                            title: Text(
                              strings.settingsTitle,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 12.5,
                              ),
                            ),
                            subtitle: Text(
                              strings.settingsSubtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 10.5),
                            ),
                            trailing: const Icon(
                              Icons.chevron_right_rounded,
                              size: 16,
                            ),
                            onTap: () {
                              Navigator.pop(context);
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const SettingsPage(),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                '${strings.appTitleHome} · v${AppConstants.appVersion}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 10.5,
                  color: AppTheme.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tab 0: 演出票夹主页（支持实时搜索、4维排序、状态/平台筛选、全多语言与首次空态引导）
class _TicketListTab extends StatelessWidget {
  final AppStrings strings;
  final LiveStats stats;
  final int allEventsCount;
  final List<LiveEvent> events;
  final EventViewMode viewMode;
  final ValueChanged<EventViewMode> onChangeViewMode;
  final EventStatusFilter statusFilter;
  final ValueChanged<EventStatusFilter> onChangeStatusFilter;
  final List<String> platforms;
  final String? selectedPlatform;
  final ValueChanged<String?> onSelectPlatform;
  final String searchQuery;
  final ValueChanged<String> onSearchChanged;
  final EventSortOrder sortOrder;
  final ValueChanged<EventSortOrder> onChangeSortOrder;
  final VoidCallback onTapAddFirstEvent;
  final VoidCallback onLoadSampleEvents;
  final VoidCallback onResetFilters;

  const _TicketListTab({
    required this.strings,
    required this.stats,
    required this.allEventsCount,
    required this.events,
    required this.viewMode,
    required this.onChangeViewMode,
    required this.statusFilter,
    required this.onChangeStatusFilter,
    required this.platforms,
    required this.selectedPlatform,
    required this.onSelectPlatform,
    required this.searchQuery,
    required this.onSearchChanged,
    required this.sortOrder,
    required this.onChangeSortOrder,
    required this.onTapAddFirstEvent,
    required this.onLoadSampleEvents,
    required this.onResetFilters,
  });

  int _statusCount(EventStatusFilter filter) {
    switch (filter) {
      case EventStatusFilter.all:
        return stats.totalCount;
      case EventStatusFilter.attended:
        return stats.attendedCount;
      case EventStatusFilter.upcoming:
        return stats.upcomingCount;
      case EventStatusFilter.pendingTicket:
        return stats.pendingTicketCount;
    }
  }

  String _statusLabel(EventStatusFilter filter) {
    switch (filter) {
      case EventStatusFilter.all:
        return strings.statusAll;
      case EventStatusFilter.attended:
        return strings.statusAttended;
      case EventStatusFilter.upcoming:
        return strings.statusUpcoming;
      case EventStatusFilter.pendingTicket:
        return strings.statusPendingTicket;
    }
  }

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      slivers: [
        // 1. 顶部数据概览条（常去场馆完整展示，不被截断）
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
            child: _CompactTopStatsBar(stats: stats, strings: strings),
          ),
        ),

        // 2. 第一层筛选：按演出状态筛选（全部 / 已开演 / 待开演 / 待开票）—— 极简分段控制器风格
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: const Color(0xFFEBEBE8),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: EventStatusFilter.values.map((st) {
                  final isSelected = statusFilter == st;
                  final count = _statusCount(st);
                  return Expanded(
                    child: GestureDetector(
                      onTap: () => onChangeStatusFilter(st),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? AppTheme.cardWhite
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(7.5),
                          boxShadow: isSelected
                              ? [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.06),
                                    blurRadius: 4,
                                    offset: const Offset(0, 1),
                                  ),
                                ]
                              : null,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Flexible(
                              child: Text(
                                _statusLabel(st),
                                softWrap: true,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: isSelected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: isSelected
                                      ? AppTheme.textPrimary
                                      : AppTheme.textSecondary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 3),
                            Text(
                              '$count',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: isSelected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: isSelected
                                    ? AppTheme.textPrimary
                                    : AppTheme.textSecondary.withValues(
                                        alpha: 0.75,
                                      ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
        ),

        // 2.5 搜索框与排序切换栏（当有记录时显示）
        if (allEventsCount > 0)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
              child: _HomeSearchAndSortRow(
                strings: strings,
                searchQuery: searchQuery,
                onSearchChanged: onSearchChanged,
                sortOrder: sortOrder,
                onChangeSortOrder: onChangeSortOrder,
              ),
            ),
          ),

        // 3. 第二层筛选：仅展示有记录的购票平台胶囊栏（有记录才出现平台选项）
        if (platforms.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SizedBox(
                height: 27,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  scrollDirection: Axis.horizontal,
                  itemCount: platforms.length + 1,
                  separatorBuilder: (_, _) => const SizedBox(width: 6),
                  itemBuilder: (context, index) {
                    final isAll = index == 0;
                    final platformName = isAll ? null : platforms[index - 1];
                    final isSelected = selectedPlatform == platformName;

                    return GestureDetector(
                      onTap: () => onSelectPlatform(platformName),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? AppTheme.softBlue
                              : AppTheme.cardWhite,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isSelected
                                ? AppTheme.primaryBlue
                                : AppTheme.dividerColor,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          isAll ? strings.allPlatforms : platformName!,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: isSelected
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: isSelected
                                ? AppTheme.primaryBlue
                                : AppTheme.textSecondary,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),

        // 4. 视图主体内容区（首次安装零记录时展示优雅空态引导，筛选无结果时展示重置按钮）
        if (events.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 28,
                  vertical: 24,
                ),
                child: allEventsCount == 0
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 60,
                            height: 60,
                            decoration: BoxDecoration(
                              color: AppTheme.softBlue,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: AppTheme.softBlueBorder,
                              ),
                            ),
                            child: const Icon(
                              Icons.confirmation_number_outlined,
                              size: 28,
                              color: AppTheme.primaryBlue,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            strings.tr(
                              zhHans: '开始你的第一张现场票根档案',
                              zhHant: '開始你的第一張現場票根檔案',
                              en: 'Start Your Live Stub Archive',
                              ja: '最初のライブ記録を残そう',
                            ),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            strings.tr(
                              zhHans: '粘贴购票链接/口令即可自动识别，或手动记录演出时间、场馆、歌单与现场照片。',
                              zhHant: '貼上購票連結/文案即可自動識別，或手動記錄演出時間、場館、歌單與現場照片。',
                              en: 'Paste a ticket link to auto-fill, or log shows, venues, setlists & memories manually.',
                              ja: 'チケットURLを貼って自動入力するか、公演・会場・セトリ・写真を自由に記録できます。',
                            ),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppTheme.textSecondary,
                              height: 1.45,
                            ),
                          ),
                          const SizedBox(height: 20),
                          FilledButton.icon(
                            onPressed: onTapAddFirstEvent,
                            style: FilledButton.styleFrom(
                              backgroundColor: AppTheme.primaryBlue,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 12,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            icon: const Icon(Icons.add_rounded, size: 18),
                            label: Text(
                              strings.tr(
                                zhHans: '记下第一场演出',
                                zhHant: '記下第一場演出',
                                en: 'Add Your First Live',
                                ja: '最初のライブを記録する',
                              ),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: onLoadSampleEvents,
                            child: Text(
                              strings.tr(
                                zhHans: '载入 3 场示例票根抢先体验',
                                zhHant: '載入 3 場範例票根搶先體驗',
                                en: 'Load 3 sample shows to preview',
                                ja: 'サンプル3件を読み込んで試す',
                              ),
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTheme.textSecondary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.search_off_rounded,
                            size: 36,
                            color: AppTheme.textSecondary,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            strings.tr(
                              zhHans: '当前筛选或搜索条件下暂无匹配记录',
                              zhHant: '目前篩選或搜尋條件下暫無相符記錄',
                              en: 'No matching live events found',
                              ja: '条件に一致するライブ記録がありません',
                            ),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton(
                            onPressed: onResetFilters,
                            child: Text(
                              strings.tr(
                                zhHans: '重置筛选与搜索',
                                zhHant: '重設篩選與搜尋',
                                en: 'Reset Filters',
                                ja: '絞り込みをリセット',
                              ),
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          )
        else if (viewMode == EventViewMode.worldMap)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 88),
            sliver: SliverToBoxAdapter(
              child: WorldMapFootprintView(events: events),
            ),
          )
        else if (viewMode == EventViewMode.posterWall)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 88),
            sliver: PosterWallSliverGrid(events: events),
          )
        else if (viewMode == EventViewMode.ticketStubs)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 88),
            sliver: TicketStubsSliverList(events: events),
          )
        else if (viewMode == EventViewMode.byArtist)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 88),
            sliver: SliverToBoxAdapter(
              child: ArtistGroupedArchiveView(events: events),
            ),
          )
        else if (viewMode == EventViewMode.timeline)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 88),
            sliver: SliverList.builder(
              itemCount: events.length,
              itemBuilder: (context, index) {
                final current = events[index].eventDate;
                final prev = index > 0 ? events[index - 1].eventDate : null;
                final sameMonthAsPrev =
                    prev != null &&
                    prev.year == current.year &&
                    prev.month == current.month;
                return _CompactTimelineEventCard(
                  event: events[index],
                  isLast: index == events.length - 1,
                  showMonthLabel: !sameMonthAsPrev,
                );
              },
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 88),
            sliver: SliverList.builder(
              itemCount: (events.length + 1) ~/ 2,
              itemBuilder: (context, rowIndex) {
                final leftIdx = rowIndex * 2;
                final rightIdx = leftIdx + 1;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: _CompactGridEventCard(event: events[leftIdx]),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: rightIdx < events.length
                              ? _CompactGridEventCard(event: events[rightIdx])
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

/// 首页搜索栏 + 排序下拉菜单（克制极简纸感）
class _HomeSearchAndSortRow extends StatefulWidget {
  final AppStrings strings;
  final String searchQuery;
  final ValueChanged<String> onSearchChanged;
  final EventSortOrder sortOrder;
  final ValueChanged<EventSortOrder> onChangeSortOrder;

  const _HomeSearchAndSortRow({
    required this.strings,
    required this.searchQuery,
    required this.onSearchChanged,
    required this.sortOrder,
    required this.onChangeSortOrder,
  });

  @override
  State<_HomeSearchAndSortRow> createState() => _HomeSearchAndSortRowState();
}

class _HomeSearchAndSortRowState extends State<_HomeSearchAndSortRow> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.searchQuery);
  }

  @override
  void didUpdateWidget(covariant _HomeSearchAndSortRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.searchQuery != _ctrl.text) {
      _ctrl.text = widget.searchQuery;
      _ctrl.selection = TextSelection.collapsed(offset: _ctrl.text.length);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  String _sortLabel(EventSortOrder order) {
    final s = widget.strings;
    switch (order) {
      case EventSortOrder.dateDesc:
        return s.tr(
          zhHans: '时间最新',
          zhHant: '時間最新',
          en: 'Newest',
          ja: '新しい順',
        );
      case EventSortOrder.dateAsc:
        return s.tr(
          zhHans: '时间最早',
          zhHant: '時間最早',
          en: 'Oldest',
          ja: '古い順',
        );
      case EventSortOrder.priceDesc:
        return s.tr(
          zhHans: '票价最高',
          zhHant: '票價最高',
          en: 'Price ↓',
          ja: '価格順',
        );
      case EventSortOrder.ratingDesc:
        return s.tr(
          zhHans: '评分最高',
          zhHant: '評分最高',
          en: 'Rating ↓',
          ja: '評価順',
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 36,
            child: TextField(
              controller: _ctrl,
              onChanged: widget.onSearchChanged,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppTheme.textPrimary,
              ),
              decoration: InputDecoration(
                hintText: widget.strings.searchHint,
                hintStyle: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.textSecondary,
                ),
                filled: true,
                fillColor: AppTheme.cardWhite,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  size: 16,
                  color: AppTheme.textSecondary,
                ),
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 34,
                  minHeight: 34,
                ),
                suffixIcon: widget.searchQuery.isNotEmpty
                    ? IconButton(
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 30,
                          minHeight: 30,
                        ),
                        onPressed: () {
                          _ctrl.clear();
                          widget.onSearchChanged('');
                        },
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 15,
                          color: AppTheme.textSecondary,
                        ),
                      )
                    : null,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: AppTheme.dividerColor),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: AppTheme.dividerColor),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: AppTheme.primaryBlue),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        PopupMenuButton<EventSortOrder>(
          onSelected: widget.onChangeSortOrder,
          color: AppTheme.cardWhite,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          itemBuilder: (_) => EventSortOrder.values.map((o) {
            final selected = o == widget.sortOrder;
            return PopupMenuItem<EventSortOrder>(
              value: o,
              height: 36,
              child: Row(
                children: [
                  Icon(
                    selected ? Icons.check_rounded : Icons.sort_rounded,
                    size: 15,
                    color: selected
                        ? AppTheme.primaryBlue
                        : AppTheme.textSecondary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _sortLabel(o),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected
                          ? AppTheme.primaryBlue
                          : AppTheme.textPrimary,
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
          child: Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: AppTheme.cardWhite,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.dividerColor),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.swap_vert_rounded,
                  size: 15,
                  color: AppTheme.textSecondary,
                ),
                const SizedBox(width: 4),
                Text(
                  _sortLabel(widget.sortOrder),
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// 顶部精致紧凑的观演统计概览横条（自动联动统计页基准货币）
class _CompactTopStatsBar extends StatelessWidget {
  final LiveStats stats;
  final AppStrings strings;

  const _CompactTopStatsBar({required this.stats, required this.strings});

  @override
  Widget build(BuildContext context) {
    final unitShows = strings.tr(
      zhHans: '场',
      zhHant: '場',
      en: '',
      ja: '回',
    );
    final topVenueSuffix = strings.tr(
      zhHans: '${stats.topVenueCount}次',
      zhHant: '${stats.topVenueCount}次',
      en: '${stats.topVenueCount}×',
      ja: '${stats.topVenueCount}回',
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: AppTheme.cardWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.dividerColor),
      ),
      child: Row(
        children: [
          _CompactMetricItem(
            label: strings.totalEventsLabel,
            value: '${stats.totalCount}',
            unit: unitShows,
            valueColor: AppTheme.textPrimary,
          ),
          Container(
            width: 1,
            height: 26,
            margin: const EdgeInsets.symmetric(horizontal: 14),
            color: AppTheme.dividerColor,
          ),
          _CompactMetricItem(
            label: '${strings.totalSpentLabel} (${stats.baseCurrency})',
            value: stats.formattedTotalSpent,
            unit: '',
            valueColor: AppTheme.textPrimary,
          ),
          Container(
            width: 1,
            height: 26,
            margin: const EdgeInsets.symmetric(horizontal: 14),
            color: AppTheme.dividerColor,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  strings.topVenueHeader(stats.totalCities),
                  softWrap: true,
                  style: const TextStyle(
                    fontSize: 10,
                    color: AppTheme.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  stats.topVenueCount > 0
                      ? '${stats.topVenue} · $topVenueSuffix'
                      : '—',
                  softWrap: true,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                    height: 1.22,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactMetricItem extends StatelessWidget {
  final String label;
  final String value;
  final String unit;
  final Color valueColor;

  const _CompactMetricItem({
    required this.label,
    required this.value,
    required this.unit,
    required this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 10, color: AppTheme.textSecondary),
        ),
        const SizedBox(height: 1),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w900,
                color: valueColor,
              ),
            ),
            if (unit.isNotEmpty) ...[
              const SizedBox(width: 2),
              Text(
                unit,
                style: const TextStyle(
                  fontSize: 10,
                  color: AppTheme.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

/// ==================== 视图 1：时间轴卡片（不点进去即可完整看到全部演出名称、艺人、城市·场馆、时间与座位，无截断） ====================
class _CompactTimelineEventCard extends ConsumerWidget {
  final LiveEvent event;
  final bool isLast;

  /// 是否展示左侧年月刻度（同一个月的连续记录只在第一条展示一次）
  final bool showMonthLabel;

  const _CompactTimelineEventCard({
    required this.event,
    required this.isLast,
    this.showMonthLabel = true,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(appStringsProvider);
    final yearMonthStr = '${event.eventDate.year}.${event.eventDate.month}';
    final hhmm =
        '${event.eventDate.hour.toString().padLeft(2, '0')}:${event.eventDate.minute.toString().padLeft(2, '0')}';
    final monthDayTimeStr = strings.lang == ResolvedLanguage.en
        ? '${event.eventDate.month.toString().padLeft(2, '0')}/${event.eventDate.day.toString().padLeft(2, '0')} $hhmm'
        : '${event.eventDate.month}月${event.eventDate.day}日 $hhmm';

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 左侧精致日期刻度与轴线（仅展示 2026.8，同月只显示一次）
          SizedBox(
            width: 48,
            child: Column(
              children: [
                if (showMonthLabel) ...[
                  const SizedBox(height: 8),
                  Text(
                    yearMonthStr,
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      color: AppTheme.primaryBlue,
                      height: 1.15,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Container(
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(
                      color: AppTheme.primaryBlue,
                      shape: BoxShape.circle,
                    ),
                  ),
                ] else
                  Container(
                    width: 1.4,
                    height: 14,
                    color: AppTheme.softBlueBorder,
                  ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 1.4,
                      margin: EdgeInsets.only(top: showMonthLabel ? 2 : 0),
                      color: AppTheme.softBlueBorder,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          // 右侧卡片（演出名称、艺人、场馆、时间座位全部自适应完整展示；支持长按修改/删除）
          Expanded(
            child: GestureDetector(
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => EventDetailPage(eventId: event.id),
                  ),
                );
              },
              onLongPress: () => showEventLongPressMenu(context, ref, event),
              child: Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.cardWhite,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.dividerColor),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 演出海报（原比例展示，带极细内描边）
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(
                          color: Colors.black.withValues(alpha: 0.05),
                          width: 0.5,
                        ),
                      ),
                      child: EventPosterThumbnail(
                        event: event,
                        width: 82,
                        height: 116,
                        borderRadius: 7,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // 第一行：状态标签 + 平台文字 + 右侧票价（克制排版，不堆砌色块）
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                child: Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    EventStatusBadge(event: event, compact: true),
                                    Text(
                                      event.platform,
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w500,
                                        color: AppTheme.textSecondary,
                                      ),
                                    ),
                                    if (event.photoUrls.isNotEmpty)
                                      Text(
                                        strings.tr(
                                          zhHans: '· ${event.photoUrls.length}图',
                                          zhHant: '· ${event.photoUrls.length}圖',
                                          en: '· ${event.photoUrls.length} pics',
                                          ja: '· ${event.photoUrls.length}枚',
                                        ),
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          color: AppTheme.textSecondary,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                event.price,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),

                          // 第二行：演出名称（完整展示，字重扎实）
                          Text(
                            event.title,
                            softWrap: true,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textPrimary,
                              height: 1.3,
                            ),
                          ),
                          const SizedBox(height: 4),

                          // 第三行：艺人/乐队阵容（无需冗余麦克风图标，靠字重与字色区分层级）
                          Text(
                            event.artist,
                            softWrap: true,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF374151),
                              height: 1.25,
                            ),
                          ),
                          const SizedBox(height: 4),

                          // 第四行：城市与场馆名称
                          Text(
                            '${event.city} · ${event.venue}',
                            softWrap: true,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppTheme.textSecondary,
                              height: 1.25,
                            ),
                          ),
                          const SizedBox(height: 4),

                          // 第五行：开演时间 + 座位/区域信息 + 评分
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                child: Text(
                                  event.seatInfo.trim().isNotEmpty
                                      ? '$monthDayTimeStr · ${event.seatInfo}'
                                      : monthDayTimeStr,
                                  softWrap: true,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppTheme.textSecondary,
                                    height: 1.24,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              const Icon(
                                Icons.star_rounded,
                                size: 12,
                                color: AppTheme.starAmber,
                              ),
                              const SizedBox(width: 2),
                              Text(
                                event.rating.toStringAsFixed(1),
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// ==================== 视图 5：双列卡片视图（自适应行高，完整展示演出名称、艺人、场馆与座位） ====================
class _CompactGridEventCard extends ConsumerWidget {
  final LiveEvent event;

  const _CompactGridEventCard({required this.event});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dateStr =
        '${event.eventDate.year}.${event.eventDate.month.toString().padLeft(2, '0')}.${event.eventDate.day.toString().padLeft(2, '0')}';

    return GestureDetector(
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => EventDetailPage(eventId: event.id),
          ),
        );
      },
      onLongPress: () => showEventLongPressMenu(context, ref, event),
      child: Container(
        decoration: BoxDecoration(
          color: AppTheme.cardWhite,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: AppTheme.dividerColor),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.02),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 顶部：标准演出海报比例 (0.71，与时间轴、票根保持一致) 封面大图，海报原汁原味展示不被裁切
                Stack(
                  children: [
                    AspectRatio(
                      aspectRatio: 0.71,
                      child: EventPosterThumbnail(
                        event: event,
                        borderRadius: 0,
                        showTextOverlayWhenGenerated: true,
                      ),
                    ),
                    Positioned(
                      top: 7,
                      left: 7,
                      child: EventStatusBadge(event: event, compact: true),
                    ),
                    Positioned(
                      top: 7,
                      right: 7,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          event.city,
                          style: const TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 日期 + 平台
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            dateStr,
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.softBlue,
                              borderRadius: BorderRadius.circular(3),
                            ),
                            child: Text(
                              event.platform,
                              style: const TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.primaryBlue,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),

                      // 演出艺人：完整展示
                      Text(
                        event.artist,
                        softWrap: true,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppTheme.primaryBlue,
                          fontWeight: FontWeight.w700,
                          height: 1.22,
                        ),
                      ),
                      const SizedBox(height: 3),

                      // 演出名称：完整展示，无省略号截断
                      Text(
                        event.title,
                        softWrap: true,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textPrimary,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 4),

                      // 场馆名称：完整展示
                      Text(
                        event.venue,
                        softWrap: true,
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: AppTheme.textSecondary,
                          height: 1.22,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 9),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 座位信息：完整展示
                  Text(
                    event.seatInfo,
                    softWrap: true,
                    style: const TextStyle(
                      fontSize: 10,
                      color: AppTheme.textSecondary,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 5),

                  // 底部票价与评分
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          event.price,
                          softWrap: true,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.primaryBlue,
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          const Icon(
                            Icons.star_rounded,
                            size: 12,
                            color: AppTheme.starAmber,
                          ),
                          const SizedBox(width: 1),
                          Text(
                            event.rating.toStringAsFixed(1),
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tab 2: WebDAV 同步、本地 JSON 备份与设置中心
class _SyncAndToolsTab extends ConsumerWidget {
  final AppStrings strings;
  final List<LiveEvent> allEvents;

  const _SyncAndToolsTab({
    required this.strings,
    required this.allEvents,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final webDavState = ref.watch(webDavSyncProvider);
    final isConfigured = webDavState.config.isConfigured;
    final totalEvents = allEvents.length;

    final lastSyncLabel = webDavState.lastSyncedAt != null
        ? '${webDavState.lastSyncedAt!.year}-${webDavState.lastSyncedAt!.month.toString().padLeft(2, '0')}-${webDavState.lastSyncedAt!.day.toString().padLeft(2, '0')} '
              '${webDavState.lastSyncedAt!.hour.toString().padLeft(2, '0')}:${webDavState.lastSyncedAt!.minute.toString().padLeft(2, '0')}'
        : null;

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        // 顶部存储与 WebDAV 状态卡片
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppTheme.cardWhite,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.dividerColor),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: AppTheme.softBlue,
                child: webDavState.isSyncing
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppTheme.primaryBlue,
                        ),
                      )
                    : Icon(
                        isConfigured
                            ? Icons.cloud_done_outlined
                            : Icons.cloud_sync_outlined,
                        color: AppTheme.primaryBlue,
                        size: 22,
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      strings.appTitleHome,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isConfigured
                          ? 'WebDAV: ${webDavState.config.displayHost}${lastSyncLabel != null ? " · $lastSyncLabel" : ""}'
                          : strings.tr(
                              zhHans: '本地数据存储 · 支持 WebDAV 多设备同步',
                              zhHant: '本機資料儲存 · 支援 WebDAV 多裝置同步',
                              en: 'Local storage · Multi-device sync via WebDAV',
                              ja: '端末内保存 · WebDAV でマルチデバイス同期に対応',
                            ),
                      softWrap: true,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppTheme.textSecondary,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      strings.tr(
                        zhHans: '本地已存档 $totalEvents 场演出记录',
                        zhHant: '本機已存檔 $totalEvents 場演出記錄',
                        en: '$totalEvents live shows archived on this device',
                        ja: '端末内に $totalEvents 件のライブ記録を保存済',
                      ),
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppTheme.primaryBlue,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (isConfigured)
                FilledButton(
                  onPressed: webDavState.isSyncing
                      ? null
                      : () async {
                          final res = await ref
                              .read(webDavSyncProvider.notifier)
                              .syncNow();
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                res.success
                                    ? strings.tr(
                                        zhHans:
                                            'WebDAV 同步完成（共 ${res.totalCount} 场）',
                                        zhHant:
                                            'WebDAV 同步完成（共 ${res.totalCount} 場）',
                                        en: 'WebDAV synced (${res.totalCount} shows)',
                                        ja: 'WebDAV 同期完了（${res.totalCount} 件）',
                                      )
                                    : strings.tr(
                                        zhHans: 'WebDAV 同步失败：${res.message}',
                                        zhHant: 'WebDAV 同步失敗：${res.message}',
                                        en: 'WebDAV sync failed: ${res.message}',
                                        ja: 'WebDAV 同期失敗：${res.message}',
                                      ),
                              ),
                              backgroundColor: res.success
                                  ? AppTheme.primaryBlue
                                  : Colors.redAccent,
                            ),
                          );
                        },
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.primaryBlue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    minimumSize: Size.zero,
                  ),
                  child: Text(
                    strings.tr(
                      zhHans: '同步',
                      zhHant: '同步',
                      en: 'Sync',
                      ja: '同期',
                    ),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                )
              else
                FilledButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const WebDavSyncPage()),
                    );
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.primaryBlue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    minimumSize: Size.zero,
                  ),
                  child: Text(
                    strings.tr(
                      zhHans: '配置',
                      zhHant: '設定',
                      en: 'Setup',
                      ja: '設定',
                    ),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 核心功能列表：WebDAV 同步、本地 JSON 导出/导入、应用设置
        Container(
          decoration: BoxDecoration(
            color: AppTheme.cardWhite,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.dividerColor),
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                ListTile(
                  dense: true,
                  leading: const Icon(
                    Icons.cloud_sync_outlined,
                    color: AppTheme.primaryBlue,
                    size: 20,
                  ),
                  title: Text(
                    strings.webDavTitle,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  subtitle: Text(
                    isConfigured
                        ? webDavState.config.displayHost
                        : strings.webDavSubtitle,
                    style: const TextStyle(fontSize: 11.5),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded, size: 18),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const WebDavSyncPage()),
                    );
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  dense: true,
                  leading: const Icon(
                    Icons.upload_file_rounded,
                    color: AppTheme.primaryBlue,
                    size: 20,
                  ),
                  title: Text(
                    strings.tr(
                      zhHans: '导出本地 JSON 备份',
                      zhHant: '匯出本機 JSON 備份',
                      en: 'Export Local JSON Backup',
                      ja: 'JSON バックアップを書き出す',
                    ),
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    strings.tr(
                      zhHans: '随时将全部记录导出为标准 .json 文件或复制文本',
                      zhHant: '隨時將全部記錄匯出為標準 .json 檔案或複製文字',
                      en: 'Export all shows as standard .json file or clipboard text',
                      ja: 'すべての記録を .json ファイルまたはテキストとして書き出し',
                    ),
                    style: const TextStyle(fontSize: 11.5),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded, size: 18),
                  onTap: () => _InLiveSideDrawer.showExportBackupDialog(
                    context,
                    ref,
                    allEvents,
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  dense: true,
                  leading: const Icon(
                    Icons.download_for_offline_outlined,
                    color: AppTheme.primaryBlue,
                    size: 20,
                  ),
                  title: Text(
                    strings.tr(
                      zhHans: '导入本地 JSON 备份',
                      zhHant: '匯入本機 JSON 備份',
                      en: 'Import Local JSON Backup',
                      ja: 'JSON バックアップを読み込む',
                    ),
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    strings.tr(
                      zhHans: '合并或恢复本机备份文件与剪贴板 JSON',
                      zhHant: '合併或恢復本機備份檔案與剪貼簿 JSON',
                      en: 'Merge or restore shows from file or clipboard',
                      ja: 'ファイルやクリップボードから復元・統合',
                    ),
                    style: const TextStyle(fontSize: 11.5),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded, size: 18),
                  onTap: () =>
                      _InLiveSideDrawer.showImportBackupDialog(context, ref),
                ),
                const Divider(height: 1),
                ListTile(
                  dense: true,
                  leading: const Icon(
                    Icons.settings_outlined,
                    color: AppTheme.primaryBlue,
                    size: 20,
                  ),
                  title: Text(
                    strings.settingsEntryTitle,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  subtitle: Text(
                    strings.settingsEntrySubtitle,
                    style: const TextStyle(fontSize: 11.5),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded, size: 18),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const SettingsPage()),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          '${strings.appTitleHome} · v${AppConstants.appVersion}',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 11,
            color: AppTheme.textSecondary,
          ),
        ),
      ],
    );
  }
}
