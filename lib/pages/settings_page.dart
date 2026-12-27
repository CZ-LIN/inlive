import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/constants/app_constants.dart';
import '../core/l10n/app_localizations.dart';
import '../core/theme/app_theme.dart';
import '../providers/app_providers.dart';
import '../services/currency_service.dart';
import '../services/webdav_sync_service.dart';
import 'webdav_sync_page.dart';

/// 应用设置页（多语言切换、WebDAV 同步、实时汇率 API、隐私说明与本地数据清空）
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  Future<void> _copyLinkWithToast(
    BuildContext context,
    AppStrings strings,
    String url,
  ) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          strings.tr(
            zhHans: '已复制链接：$url',
            zhHant: '已複製連結：$url',
            en: 'Copied link: $url',
            ja: 'リンクをコピーしました：$url',
          ),
        ),
        backgroundColor: AppTheme.primaryBlue,
      ),
    );
  }

  Future<void> _showLicenseSummaryDialog(
    BuildContext context,
    AppStrings strings,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.cardWhite,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          '${strings.appTitleHome} v${AppConstants.appVersion}',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        content: SingleChildScrollView(
          child: SelectableText(
            '${AppConstants.copyrightHolder}\n'
            '${AppConstants.licenseName} (GNU General Public License v3.0)\n'
            '${AppConstants.repoUrl}\n\n'
            'This program is free software: you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation, either version 3 of the License, or (at your option) any later version.\n\n'
            'This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License for more details.',
            style: const TextStyle(
              fontSize: 12.5,
              color: AppTheme.textPrimary,
              height: 1.45,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _copyLinkWithToast(context, strings, AppConstants.repoUrl);
            },
            child: Text(
              strings.tr(
                zhHans: '复制仓库地址',
                zhHant: '複製倉庫位址',
                en: 'Copy Repo URL',
                ja: 'URLをコピー',
              ),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(strings.close),
          ),
        ],
      ),
    );
  }

  Future<void> _showPrivacyDialog(
    BuildContext context,
    AppStrings strings,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.cardWhite,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          strings.tr(
            zhHans: '隐私与数据说明',
            zhHant: '隱私與資料說明',
            en: 'Privacy & Data',
            ja: 'プライバシーとデータ',
          ),
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        content: SingleChildScrollView(
          child: SelectableText(
            strings.tr(
              zhHans:
                  'InLive 采用本地优先的数据架构：\n\n'
                  '1. 所有演出记录、票根与照片默认均仅保存在您的本机设备中，可随时导出标准 JSON 备份。\n'
                  '2. 配置 WebDAV 后，应用仅与您指定的个人 WebDAV 服务器直连同步，不经过任何第三方中转。\n'
                  '3. 您可随时在下方一键清空本机数据。',
              zhHant:
                  'InLive 採用本機優先的資料架構：\n\n'
                  '1. 所有演出記錄、票根與照片預設均僅儲存在您的本機裝置中，可隨時匯出標準 JSON 備份。\n'
                  '2. 設定 WebDAV 後，應用僅與您指定的個人 WebDAV 伺服器直連同步，不經過任何第三方中轉。\n'
                  '3. 您可隨時於下方一鍵清空本機資料。',
              en:
                  'InLive is designed with a local-first data architecture:\n\n'
                  '1. All live event records, ticket stubs, and photos are stored locally on your device, with standard JSON export anytime.\n'
                  '2. When WebDAV sync is configured, the app connects directly to your own WebDAV server with no intermediary relay.\n'
                  '3. You can clear all local records anytime from Settings.',
              ja:
                  'InLive はローカル優先のデータ設計を採用しています：\n\n'
                  '1. すべてのライブ記録・写真はお使いの端末内に保存され、いつでも標準 JSON 形式で書き出せます。\n'
                  '2. WebDAV 同期を設定した場合、指定した個人の WebDAV サーバーと直接通信します。\n'
                  '3. 設定画面からいつでも端末内のデータを消去できます。',
            ),
            style: const TextStyle(
              fontSize: 13,
              color: AppTheme.textPrimary,
              height: 1.5,
            ),
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(strings.close),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmClearLocalData(
    BuildContext context,
    WidgetRef ref,
    AppStrings strings,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.cardWhite,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            const Icon(
              Icons.warning_amber_rounded,
              color: Colors.redAccent,
              size: 20,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                strings.tr(
                  zhHans: '确认清空本机所有演出记录？',
                  zhHant: '確認清空本機所有演出記錄？',
                  en: 'Clear All Local Shows?',
                  ja: '端末内のすべてのライブ記録を削除しますか？',
                ),
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          strings.tr(
            zhHans: '此操作将清除当前设备上的全部演出记录（不会删除远端 WebDAV 文件或您已导出的备份）。建议先导出 JSON 备份。',
            zhHant: '此操作將清除目前裝置上的全部演出記錄（不會刪除遠端 WebDAV 檔案或您已匯出的備份）。建議先匯出 JSON 備份。',
            en: 'This clears all live event records on this device (your remote WebDAV files and exported JSON backups remain untouched).',
            ja: 'この端末内のライブ記録をすべて削除します（WebDAV サーバーや書き出し済みバックアップは削除されません）。',
          ),
          style: const TextStyle(
            fontSize: 12.5,
            color: AppTheme.textSecondary,
            height: 1.45,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(strings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            child: Text(
              strings.tr(
                zhHans: '确认清空',
                zhHant: '確認清空',
                en: 'Clear All',
                ja: 'すべて削除',
              ),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;
    await ref.read(liveEventsProvider.notifier).clearAllLocalEvents();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          strings.tr(
            zhHans: '已清空本机演出记录',
            zhHant: '已清空本機演出記錄',
            en: 'All local shows cleared',
            ja: '端末内のライブ記録を削除しました',
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentLangMode = ref.watch(appLanguageProvider);
    final strings = ref.watch(appStringsProvider);
    final fxState = ref.watch(currencyServiceProvider);
    final webDavState = ref.watch(webDavSyncProvider);

    final lastSyncText = fxState.lastUpdatedAt != null
        ? '${fxState.lastUpdatedAt!.year}-${fxState.lastUpdatedAt!.month.toString().padLeft(2, '0')}-${fxState.lastUpdatedAt!.day.toString().padLeft(2, '0')} '
              '${fxState.lastUpdatedAt!.hour.toString().padLeft(2, '0')}:${fxState.lastUpdatedAt!.minute.toString().padLeft(2, '0')}'
              '${fxState.apiSourceName != null ? " (${fxState.apiSourceName})" : ""}'
        : strings.tr(
            zhHans: '尚未同步在线汇率（当前使用内置基准汇率）',
            zhHant: '尚未同步線上匯率（目前使用內建基準匯率）',
            en: 'Not synced yet (using built-in fallback rates)',
            ja: '未同期（内蔵の基準レートを使用中）',
          );

    return Scaffold(
      appBar: AppBar(title: Text(strings.settingsTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
        children: [
          // ==================== 1. WebDAV 自建云同步 ====================
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              strings.webDavTitle,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: AppTheme.textSecondary,
              ),
            ),
          ),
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
              child: ListTile(
                leading: CircleAvatar(
                  radius: 18,
                  backgroundColor: AppTheme.softBlue,
                  child: Icon(
                    webDavState.config.isConfigured
                        ? Icons.cloud_done_outlined
                        : Icons.cloud_sync_outlined,
                    color: AppTheme.primaryBlue,
                    size: 18,
                  ),
                ),
                title: Text(
                  webDavState.config.isConfigured
                      ? strings.tr(
                          zhHans: 'WebDAV 已配置',
                          zhHant: 'WebDAV 已設定',
                          en: 'WebDAV Configured',
                          ja: 'WebDAV 設定済み',
                        )
                      : strings.tr(
                          zhHans: '配置自建 WebDAV 同步',
                          zhHant: '設定自建 WebDAV 同步',
                          en: 'Set Up WebDAV Sync',
                          ja: 'WebDAV 同期を設定',
                        ),
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(
                  webDavState.config.isConfigured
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
            ),
          ),
          const SizedBox(height: 18),

          // ==================== 2. 多语言切换设置 ====================
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              strings.languageSettingTitle,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: AppTheme.textSecondary,
              ),
            ),
          ),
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
                children: AppLanguageMode.values.asMap().entries.map((entry) {
                  final idx = entry.key;
                  final mode = entry.value;
                  final selected = currentLangMode == mode;
                  return Column(
                    children: [
                      if (idx > 0)
                        const Divider(height: 1, indent: 14, endIndent: 14),
                      ListTile(
                        dense: true,
                        leading: Icon(
                          mode == AppLanguageMode.system
                              ? Icons.brightness_auto_outlined
                              : Icons.language_rounded,
                          size: 19,
                          color: selected
                              ? AppTheme.primaryBlue
                              : AppTheme.textSecondary,
                        ),
                        title: Text(
                          mode.displayName,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: selected
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: selected
                                ? AppTheme.primaryBlue
                                : AppTheme.textPrimary,
                          ),
                        ),
                        trailing: selected
                            ? const Icon(
                                Icons.check_circle_rounded,
                                color: AppTheme.primaryBlue,
                                size: 19,
                              )
                            : null,
                        onTap: () {
                          ref
                              .read(appLanguageProvider.notifier)
                              .setLanguageMode(mode);
                        },
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
          ),
          const SizedBox(height: 18),

          // ==================== 3. 实时汇率 API 与多币种同步 ====================
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              strings.tr(
                zhHans: '多币种与实时汇率 API',
                zhHant: '多幣種與即時匯率 API',
                en: 'Multi-Currency & Live FX API',
                ja: '多通貨・リアルタイム為替 API',
              ),
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: AppTheme.textSecondary,
              ),
            ),
          ),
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
              child: ListTile(
                leading: const CircleAvatar(
                  radius: 18,
                  backgroundColor: AppTheme.softBlue,
                  child: Icon(
                    Icons.currency_exchange_rounded,
                    color: AppTheme.primaryBlue,
                    size: 18,
                  ),
                ),
                title: Text(
                  strings.tr(
                    zhHans: '立即从实时汇率 API 更新',
                    zhHant: '立即從即時匯率 API 更新',
                    en: 'Fetch Latest FX Rates from API',
                    ja: '為替レート API から最新レートを取得',
                  ),
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(
                  lastSyncText,
                  style: const TextStyle(fontSize: 11.5),
                ),
                trailing: fxState.isSyncing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(
                        Icons.sync_rounded,
                        color: AppTheme.primaryBlue,
                      ),
                onTap: fxState.isSyncing
                    ? null
                    : () async {
                        final ok = await ref
                            .read(currencyServiceProvider.notifier)
                            .refreshOnlineRates();
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              ok
                                  ? strings.tr(
                                      zhHans: '已成功从实时汇率 API 更新多币种汇率',
                                      zhHant: '已成功從即時匯率 API 更新多幣種匯率',
                                      en: 'Live exchange rates updated successfully',
                                      ja: '最新の為替レートを取得しました',
                                    )
                                  : strings.tr(
                                      zhHans: '实时汇率请求超时，已保留本地缓存汇率',
                                      zhHant: '即時匯率請求逾時，已保留本機快取匯率',
                                      en: 'FX sync timed out; keeping cached rates',
                                      ja: '為替取得がタイムアウトしました（キャッシュを保持）',
                                    ),
                            ),
                            backgroundColor: AppTheme.primaryBlue,
                          ),
                        );
                      },
              ),
            ),
          ),
          const SizedBox(height: 18),

          // ==================== 4. 关于应用 ====================
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              strings.tr(
                zhHans: '关于应用',
                zhHant: '關於應用',
                en: 'About',
                ja: 'アプリについて',
              ),
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: AppTheme.textSecondary,
              ),
            ),
          ),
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
                      Icons.confirmation_number_outlined,
                      color: AppTheme.primaryBlue,
                      size: 20,
                    ),
                    title: Text(
                      strings.appTitleHome,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    subtitle: Text(
                      'v${AppConstants.appVersion} · ${AppConstants.licenseName}',
                      style: const TextStyle(fontSize: 11),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded, size: 18),
                    onTap: () => _showLicenseSummaryDialog(context, strings),
                  ),
                  const Divider(height: 1, indent: 14, endIndent: 14),
                  ListTile(
                    dense: true,
                    leading: const Icon(
                      Icons.code_rounded,
                      color: AppTheme.primaryBlue,
                      size: 20,
                    ),
                    title: Text(
                      strings.tr(
                        zhHans: 'GitHub 项目仓库',
                        zhHant: 'GitHub 專案倉庫',
                        en: 'GitHub Repository',
                        ja: 'GitHub リポジトリ',
                      ),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: const Text(
                      'github.com/CZ-LIN/inlive',
                      style: TextStyle(fontSize: 11),
                    ),
                    trailing: const Icon(Icons.copy_rounded, size: 16),
                    onTap: () =>
                        _copyLinkWithToast(context, strings, AppConstants.repoUrl),
                  ),
                  const Divider(height: 1, indent: 14, endIndent: 14),
                  ListTile(
                    dense: true,
                    leading: const Icon(
                      Icons.bug_report_outlined,
                      color: AppTheme.primaryBlue,
                      size: 20,
                    ),
                    title: Text(
                      strings.tr(
                        zhHans: '问题反馈与版本更新',
                        zhHant: '問題回報與版本更新',
                        en: 'Issues & Releases',
                        ja: '不具合報告・アップデート',
                      ),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      strings.tr(
                        zhHans: '复制 GitHub Issues 地址提交反馈或新平台适配',
                        zhHant: '複製 GitHub Issues 位址提交回饋或新平台適配',
                        en: 'Copy GitHub Issues URL to report bugs or request parsers',
                        ja: 'GitHub Issues の URL をコピーして要望・不具合を報告',
                      ),
                      style: const TextStyle(fontSize: 11),
                    ),
                    trailing: const Icon(Icons.copy_rounded, size: 16),
                    onTap: () => _copyLinkWithToast(
                      context,
                      strings,
                      AppConstants.issuesUrl,
                    ),
                  ),
                  const Divider(height: 1, indent: 14, endIndent: 14),
                  ListTile(
                    dense: true,
                    leading: const Icon(
                      Icons.description_outlined,
                      color: AppTheme.primaryBlue,
                      size: 20,
                    ),
                    title: Text(
                      strings.tr(
                        zhHans: '第三方开源组件许可',
                        zhHant: '第三方開源元件授權',
                        en: 'Third-Party Licenses',
                        ja: 'サードパーティライセンス',
                      ),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      strings.tr(
                        zhHans: '查看 Flutter 与所有依赖库的开源协议声明',
                        zhHant: '檢視 Flutter 與所有相依套件的開源協議聲明',
                        en: 'View licenses for Flutter and all third-party packages',
                        ja: 'Flutter および依存パッケージのライセンス一覧を表示',
                      ),
                      style: const TextStyle(fontSize: 11),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded, size: 18),
                    onTap: () {
                      showLicensePage(
                        context: context,
                        applicationName: strings.appTitleHome,
                        applicationVersion: 'v${AppConstants.appVersion}',
                        applicationLegalese:
                            '${AppConstants.copyrightHolder} · ${AppConstants.licenseName}',
                      );
                    },
                  ),
                  const Divider(height: 1, indent: 14, endIndent: 14),
                  ListTile(
                    dense: true,
                    leading: const Icon(
                      Icons.privacy_tip_outlined,
                      color: AppTheme.primaryBlue,
                      size: 20,
                    ),
                    title: Text(
                      strings.tr(
                        zhHans: '隐私与数据说明',
                        zhHant: '隱私與資料說明',
                        en: 'Privacy & Data',
                        ja: 'プライバシーとデータ',
                      ),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded, size: 18),
                    onTap: () => _showPrivacyDialog(context, strings),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 22),

          // ==================== 5. 本地数据清理 ====================
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              strings.tr(
                zhHans: '本地数据管理',
                zhHant: '本機資料管理',
                en: 'Local Data Management',
                ja: 'ローカルデータ管理',
              ),
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: Colors.redAccent,
              ),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: AppTheme.cardWhite,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: Colors.redAccent.withValues(alpha: 0.28),
              ),
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(14),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                leading: CircleAvatar(
                  radius: 18,
                  backgroundColor: Colors.redAccent.withValues(alpha: 0.12),
                  child: const Icon(
                    Icons.delete_sweep_rounded,
                    color: Colors.redAccent,
                    size: 20,
                  ),
                ),
                title: Text(
                  strings.tr(
                    zhHans: '清空本机所有演出记录',
                    zhHant: '清空本機所有演出記錄',
                    en: 'Clear All Local Shows',
                    ja: '端末内の全記録を消去',
                  ),
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: Colors.redAccent,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                subtitle: Text(
                  strings.tr(
                    zhHans: '仅清除当前设备上的本地记录，不影响远端 WebDAV 文件',
                    zhHant: '僅清除目前裝置上的本機記錄，不影響遠端 WebDAV 檔案',
                    en: 'Clears local records on this device only; remote WebDAV stays safe',
                    ja: '端末内の記録のみ削除します（WebDAV サーバーには影響しません）',
                  ),
                  style: const TextStyle(fontSize: 11),
                ),
                trailing: const Icon(
                  Icons.chevron_right_rounded,
                  color: Colors.redAccent,
                  size: 18,
                ),
                onTap: () => _confirmClearLocalData(context, ref, strings),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
