import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/l10n/app_localizations.dart';
import '../core/theme/app_theme.dart';
import '../services/webdav_sync_service.dart';

/// 自建 WebDAV 云同步配置与管理页（支持坚果云 / Nextcloud / InfiniCLOUD / Alist / NAS 等标准 WebDAV）
class WebDavSyncPage extends ConsumerStatefulWidget {
  const WebDavSyncPage({super.key});

  @override
  ConsumerState<WebDavSyncPage> createState() => _WebDavSyncPageState();
}

class _WebDavSyncPageState extends ConsumerState<WebDavSyncPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _serverUrlCtrl;
  late final TextEditingController _usernameCtrl;
  late final TextEditingController _passwordCtrl;
  late final TextEditingController _remoteDirCtrl;

  bool _obscurePassword = true;
  bool _autoSync = true;
  bool _syncMedia = true;
  bool _isTesting = false;
  String? _activePresetHint;
  String? _testFeedback;
  bool? _testSucceeded;

  @override
  void initState() {
    super.initState();
    final cfg = ref.read(webDavSyncProvider).config;
    _serverUrlCtrl = TextEditingController(text: cfg.serverUrl);
    _usernameCtrl = TextEditingController(text: cfg.username);
    _passwordCtrl = TextEditingController(text: cfg.password);
    _remoteDirCtrl = TextEditingController(
      text: cfg.remoteDir.isEmpty ? 'InLive' : cfg.remoteDir,
    );
    _autoSync = cfg.autoSync;
    _syncMedia = cfg.syncMedia;
  }

  @override
  void dispose() {
    _serverUrlCtrl.dispose();
    _usernameCtrl.dispose();
    _passwordCtrl.dispose();
    _remoteDirCtrl.dispose();
    super.dispose();
  }

  WebDavConfig _buildDraftConfig() {
    return WebDavConfig(
      serverUrl: _serverUrlCtrl.text.trim(),
      username: _usernameCtrl.text.trim(),
      password: _passwordCtrl.text,
      remoteDir: _remoteDirCtrl.text.trim().isEmpty
          ? 'InLive'
          : _remoteDirCtrl.text.trim(),
      autoSync: _autoSync,
      syncMedia: _syncMedia,
    );
  }

  String _formatSyncResult(WebDavSyncResult res, AppStrings strings) {
    if (res.success) {
      switch (res.code) {
        case 'connected':
          return strings.tr(
            zhHans: 'WebDAV 服务器连接成功，认证有效！',
            zhHant: 'WebDAV 伺服器連線成功，認證有效！',
            en: 'Connected to WebDAV server successfully!',
            ja: 'WebDAV サーバーへの接続に成功しました！',
          );
        case 'pushed':
          return strings.tr(
            zhHans:
                '已上传覆盖远端：共 ${res.totalCount} 场${res.uploadedMediaCount > 0 ? "（上传 ${res.uploadedMediaCount} 张图片）" : ""}',
            zhHant:
                '已上傳覆蓋遠端：共 ${res.totalCount} 場${res.uploadedMediaCount > 0 ? "（上傳 ${res.uploadedMediaCount} 張圖片）" : ""}',
            en: 'Pushed ${res.totalCount} shows to WebDAV${res.uploadedMediaCount > 0 ? " (+${res.uploadedMediaCount} media)" : ""}',
            ja: 'WebDAV へ ${res.totalCount} 件をアップロードしました',
          );
        case 'pulled':
          return strings.tr(
            zhHans:
                '已从远端恢复：共 ${res.totalCount} 场${res.downloadedMediaCount > 0 ? "（下载 ${res.downloadedMediaCount} 张图片）" : ""}',
            zhHant:
                '已從遠端恢復：共 ${res.totalCount} 場${res.downloadedMediaCount > 0 ? "（下載 ${res.downloadedMediaCount} 張圖片）" : ""}',
            en: 'Restored ${res.totalCount} shows from WebDAV${res.downloadedMediaCount > 0 ? " (+${res.downloadedMediaCount} media)" : ""}',
            ja: 'WebDAV から ${res.totalCount} 件を復元しました',
          );
        default:
          final mediaNote =
              (res.uploadedMediaCount > 0 || res.downloadedMediaCount > 0)
              ? strings.tr(
                  zhHans:
                      '，图片 ↑${res.uploadedMediaCount}/↓${res.downloadedMediaCount}',
                  zhHant:
                      '，圖片 ↑${res.uploadedMediaCount}/↓${res.downloadedMediaCount}',
                  en: ', media ↑${res.uploadedMediaCount}/↓${res.downloadedMediaCount}',
                  ja: '、画像 ↑${res.uploadedMediaCount}/↓${res.downloadedMediaCount}',
                )
              : '';
          return strings.tr(
            zhHans: '双向同步完成：共 ${res.totalCount} 场记录$mediaNote',
            zhHant: '雙向同步完成：共 ${res.totalCount} 場記錄$mediaNote',
            en: 'Sync complete: ${res.totalCount} total shows$mediaNote',
            ja: '双方向同期完了：合計 ${res.totalCount} 件$mediaNote',
          );
      }
    }

    switch (res.code) {
      case 'invalid_url':
        return strings.tr(
          zhHans: '请输入合法的 http:// 或 https:// WebDAV 地址',
          zhHant: '請輸入合法的 http:// 或 https:// WebDAV 位址',
          en: 'Please enter a valid http:// or https:// WebDAV URL',
          ja: '有効な http:// または https:// の URL を入力してください',
        );
      case 'missing_credentials':
        return strings.tr(
          zhHans: '请填写用户名与应用密码',
          zhHant: '請填寫使用者名稱與應用程式密碼',
          en: 'Please enter your username and app password',
          ja: 'ユーザー名とアプリパスワードを入力してください',
        );
      case 'auth_failed':
        return strings.tr(
          zhHans: '身份认证失败（${res.message}），请检查用户名或应用专用密码',
          zhHant: '身份認證失敗（${res.message}），請檢查使用者名稱或應用程式專用密碼',
          en: 'Authentication failed (${res.message}). Check username or App Password.',
          ja: '認証に失敗しました（${res.message}）。アプリパスワードを確認してください。',
        );
      case 'not_found':
        return strings.tr(
          zhHans: '服务器地址返回 404，请检查 WebDAV 根路径是否正确',
          zhHant: '伺服器位址回傳 404，請檢查 WebDAV 根路徑是否正確',
          en: 'Server returned 404. Please verify the WebDAV base URL path.',
          ja: 'サーバーが 404 を返しました。WebDAV URL パスを確認してください。',
        );
      case 'not_webdav':
        return strings.tr(
          zhHans: '目标地址不支持 WebDAV 协议（HTTP 405）',
          zhHant: '目標位址不支援 WebDAV 協定（HTTP 405）',
          en: 'Target URL does not support WebDAV (HTTP 405).',
          ja: '指定された URL は WebDAV 非対応です（HTTP 405）。',
        );
      default:
        if (res.message.contains('REMOTE_FILE_NOT_FOUND')) {
          return strings.tr(
            zhHans: '远端目录中尚未找到同步文件，请先点击「双向同步」或「上传覆盖远端」',
            zhHant: '遠端目錄中尚未找到同步檔案，請先點擊「雙向同步」或「上傳覆蓋遠端」',
            en: 'No sync file found on server yet. Run Sync or Push first.',
            ja: 'サーバーに同期ファイルがまだありません。先に同期またはアップロードを実行してください。',
          );
        }
        return strings.tr(
          zhHans: '同步失败：${res.message}',
          zhHant: '同步失敗：${res.message}',
          en: 'Sync failed: ${res.message}',
          ja: '同期に失敗しました：${res.message}',
        );
    }
  }

  Future<void> _onTestConnection() async {
    if (_isTesting) return;
    final strings = ref.read(appStringsProvider);
    setState(() {
      _isTesting = true;
      _testFeedback = null;
    });
    final res = await ref
        .read(webDavSyncProvider.notifier)
        .testConnection(_buildDraftConfig());
    if (!mounted) return;
    setState(() {
      _isTesting = false;
      _testSucceeded = res.success;
      _testFeedback = _formatSyncResult(res, strings);
    });
  }

  Future<void> _onSaveConfig({bool syncAfterSave = false}) async {
    final strings = ref.read(appStringsProvider);
    final draft = _buildDraftConfig();
    if (!draft.isConfigured) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            strings.tr(
              zhHans: '请填写完整的 WebDAV 地址、用户名和密码',
              zhHant: '請填寫完整的 WebDAV 位址、使用者名稱和密碼',
              en: 'Please fill in Server URL, Username and Password',
              ja: 'サーバーURL・ユーザー名・パスワードを入力してください',
            ),
          ),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    await ref.read(webDavSyncProvider.notifier).saveConfig(draft);
    if (!mounted) return;

    if (syncAfterSave) {
      final res = await ref.read(webDavSyncProvider.notifier).syncNow();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_formatSyncResult(res, strings)),
          backgroundColor: res.success ? AppTheme.primaryBlue : Colors.redAccent,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            strings.tr(
              zhHans: '已保存 WebDAV 同步配置',
              zhHant: '已儲存 WebDAV 同步設定',
              en: 'WebDAV configuration saved',
              ja: 'WebDAV 設定を保存しました',
            ),
          ),
          backgroundColor: AppTheme.primaryBlue,
        ),
      );
    }
  }

  Future<void> _onConfirmManualOverwrite({required bool isPush}) async {
    final strings = ref.read(appStringsProvider);
    final draft = _buildDraftConfig();
    if (!draft.isConfigured) {
      await _onSaveConfig();
      return;
    }
    await ref.read(webDavSyncProvider.notifier).saveConfig(draft);
    if (!mounted) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.cardWhite,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          isPush
              ? strings.tr(
                  zhHans: '确认上传并覆盖远端？',
                  zhHant: '確認上傳並覆蓋遠端？',
                  en: 'Push & Overwrite Remote?',
                  ja: 'サーバーを上書きアップロードしますか？',
                )
              : strings.tr(
                  zhHans: '确认从远端拉取并覆盖本机？',
                  zhHant: '確認從遠端拉取並覆蓋本機？',
                  en: 'Pull & Overwrite Local?',
                  ja: 'サーバーから上書き復元しますか？',
                ),
          style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
        ),
        content: Text(
          isPush
              ? strings.tr(
                  zhHans: '将使用当前设备上的演出数据直接覆盖远端 WebDAV 中的同步文件。',
                  zhHant: '將使用目前裝置上的演出資料直接覆蓋遠端 WebDAV 中的同步檔案。',
                  en: 'This replaces the remote WebDAV sync file with your current device records.',
                  ja: '現在の端末のデータで WebDAV サーバーのファイルを上書きします。',
                )
              : strings.tr(
                  zhHans: '将下载远端 WebDAV 中的最新记录并替换当前设备上的本地数据。',
                  zhHant: '將下載遠端 WebDAV 中的最新記錄並取代目前裝置上的本機資料。',
                  en: 'This replaces all local records on this device with the data from WebDAV.',
                  ja: 'WebDAV サーバーのデータで端末内の記録をすべて上書きします。',
                ),
          style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(strings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(strings.confirm),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    final notifier = ref.read(webDavSyncProvider.notifier);
    final res = isPush
        ? await notifier.pushLocalOverwriteRemote()
        : await notifier.pullRemoteOverwriteLocal();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(_formatSyncResult(res, strings)),
        backgroundColor: res.success ? AppTheme.primaryBlue : Colors.redAccent,
      ),
    );
  }

  Future<void> _onConfirmDisconnect() async {
    final strings = ref.read(appStringsProvider);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.cardWhite,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          strings.tr(
            zhHans: '清除 WebDAV 同步配置？',
            zhHant: '清除 WebDAV 同步設定？',
            en: 'Disconnect WebDAV?',
            ja: 'WebDAV 連携を解除しますか？',
          ),
          style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
        ),
        content: Text(
          strings.tr(
            zhHans: '仅清除本机保存的 WebDAV 服务器地址与凭据，不会删除你的本地演出记录或远端文件。',
            zhHant: '僅清除本機儲存的 WebDAV 伺服器位址與憑證，不會刪除你的本機演出記錄或遠端檔案。',
            en: 'Only removes saved WebDAV credentials on this device. Your local shows and remote files remain untouched.',
            ja: '端末に保存された WebDAV 接続情報のみを削除します。ローカルおよびサーバーの記録は削除されません。',
          ),
          style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(strings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            child: Text(strings.confirm),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await ref.read(webDavSyncProvider.notifier).clearConfig();
    if (!mounted) return;
    setState(() {
      _serverUrlCtrl.clear();
      _usernameCtrl.clear();
      _passwordCtrl.clear();
      _remoteDirCtrl.text = 'InLive';
      _autoSync = true;
      _syncMedia = true;
      _testFeedback = null;
      _testSucceeded = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(appStringsProvider);
    final syncState = ref.watch(webDavSyncProvider);
    final lastSyncedStr = syncState.lastSyncedAt != null
        ? '${syncState.lastSyncedAt!.year}-${syncState.lastSyncedAt!.month.toString().padLeft(2, '0')}-${syncState.lastSyncedAt!.day.toString().padLeft(2, '0')} '
              '${syncState.lastSyncedAt!.hour.toString().padLeft(2, '0')}:${syncState.lastSyncedAt!.minute.toString().padLeft(2, '0')}'
        : strings.tr(
            zhHans: '尚未同步',
            zhHant: '尚未同步',
            en: 'Never synced',
            ja: '未同期',
          );

    return Scaffold(
      appBar: AppBar(title: Text(strings.webDavTitle)),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
          children: [
            // ==================== 1. 同步状态概览卡片 ====================
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.cardWhite,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.dividerColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: AppTheme.softBlue,
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: syncState.isSyncing
                            ? const Padding(
                                padding: EdgeInsets.all(10),
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppTheme.primaryBlue,
                                ),
                              )
                            : Icon(
                                syncState.config.isConfigured
                                    ? Icons.cloud_done_outlined
                                    : Icons.cloud_outlined,
                                color: AppTheme.primaryBlue,
                                size: 21,
                              ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              syncState.config.isConfigured
                                  ? strings.tr(
                                      zhHans: '已配置自建 WebDAV',
                                      zhHant: '已設定自建 WebDAV',
                                      en: 'WebDAV Configured',
                                      ja: 'WebDAV 設定済み',
                                    )
                                  : strings.tr(
                                      zhHans: '尚未配置 WebDAV',
                                      zhHant: '尚未設定 WebDAV',
                                      en: 'WebDAV Not Configured',
                                      ja: 'WebDAV 未設定',
                                    ),
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              syncState.config.isConfigured
                                  ? '${syncState.config.displayHost} · $lastSyncedStr'
                                  : strings.tr(
                                      zhHans: '将数据直接同步至你自己的网盘或 NAS，随时跨设备恢复',
                                      zhHant: '將資料直接同步至你自己的雲端硬碟或 NAS，隨時跨裝置恢復',
                                      en: 'Sync directly with your own Nextcloud, Nutstore, Alist or NAS.',
                                      ja: 'Nextcloud・NAS・WebDAV 対応ストレージへ直接同期できます。',
                                    ),
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppTheme.textSecondary,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (syncState.config.isConfigured) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: syncState.isSyncing
                            ? null
                            : () => _onSaveConfig(syncAfterSave: true),
                        icon: const Icon(Icons.sync_rounded, size: 17),
                        label: Text(
                          syncState.isSyncing
                              ? strings.tr(
                                  zhHans: '正在同步…',
                                  zhHant: '正在同步…',
                                  en: 'Syncing…',
                                  ja: '同期中…',
                                )
                              : strings.tr(
                                  zhHans: '立即双向同步',
                                  zhHant: '立即雙向同步',
                                  en: 'Sync Now (Bi-directional)',
                                  ja: '今すぐ双方向同期',
                                ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),

            // ==================== 2. 常用服务快捷模板 ====================
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Text(
                strings.tr(
                  zhHans: '常用 WebDAV 服务快捷预设',
                  zhHant: '常用 WebDAV 服務快捷預設',
                  en: 'Quick Server Presets',
                  ja: '定番 WebDAV プリセット',
                ),
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textSecondary,
                ),
              ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: WebDavPreset.presets.map((preset) {
                return ActionChip(
                  backgroundColor: AppTheme.cardWhite,
                  side: const BorderSide(color: AppTheme.dividerColor),
                  label: Text(
                    preset.name,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onPressed: () {
                    setState(() {
                      _serverUrlCtrl.text = preset.serverUrl;
                      if (_remoteDirCtrl.text.trim().isEmpty) {
                        _remoteDirCtrl.text = preset.defaultRemoteDir;
                      }
                      _activePresetHint = strings.lang == ResolvedLanguage.en
                          ? preset.hintEn
                          : preset.hintZh;
                      _testFeedback = null;
                    });
                  },
                );
              }).toList(),
            ),
            if (_activePresetHint != null) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.softBlue,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.softBlueBorder),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      size: 16,
                      color: AppTheme.primaryBlue,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _activePresetHint!,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppTheme.textPrimary,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),

            // ==================== 3. 服务器连接表单 ====================
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.cardWhite,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.dividerColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    strings.tr(
                      zhHans: '服务器连接参数',
                      zhHant: '伺服器連線參數',
                      en: 'Server Connection',
                      ja: 'サーバー接続設定',
                    ),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _serverUrlCtrl,
                    keyboardType: TextInputType.url,
                    decoration: InputDecoration(
                      labelText: strings.tr(
                        zhHans: 'WebDAV 服务器地址 (URL)',
                        zhHant: 'WebDAV 伺服器位址 (URL)',
                        en: 'WebDAV Server URL',
                        ja: 'WebDAV サーバー URL',
                      ),
                      hintText: 'https://dav.jianguoyun.com/dav/',
                      prefixIcon: const Icon(Icons.dns_outlined),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _usernameCtrl,
                    decoration: InputDecoration(
                      labelText: strings.tr(
                        zhHans: '用户名 / 邮箱',
                        zhHant: '使用者名稱 / 信箱',
                        en: 'Username / Email',
                        ja: 'ユーザー名 / メールアドレス',
                      ),
                      prefixIcon: const Icon(Icons.person_outline_rounded),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _passwordCtrl,
                    obscureText: _obscurePassword,
                    decoration: InputDecoration(
                      labelText: strings.tr(
                        zhHans: '应用密码 / 授权码',
                        zhHant: '應用程式密碼 / 授權碼',
                        en: 'Password / App Password',
                        ja: 'アプリパスワード',
                      ),
                      prefixIcon: const Icon(Icons.key_outlined),
                      suffixIcon: IconButton(
                        onPressed: () => setState(
                          () => _obscurePassword = !_obscurePassword,
                        ),
                        icon: Icon(
                          _obscurePassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          size: 19,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _remoteDirCtrl,
                    decoration: InputDecoration(
                      labelText: strings.tr(
                        zhHans: '远端同步子目录（默认 InLive）',
                        zhHant: '遠端同步子目錄（預設 InLive）',
                        en: 'Remote Folder (default: InLive)',
                        ja: 'リモート保存フォルダ（既定: InLive）',
                      ),
                      hintText: 'InLive',
                      prefixIcon: const Icon(Icons.folder_outlined),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    activeThumbColor: AppTheme.primaryBlue,
                    title: Text(
                      strings.tr(
                        zhHans: '变更后自动双向同步',
                        zhHant: '變更後自動雙向同步',
                        en: 'Auto-sync on changes & launch',
                        ja: '変更時および起動時に自動同期',
                      ),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    subtitle: Text(
                      strings.tr(
                        zhHans: '新增、修改或删除演出后自动静默同步至 WebDAV',
                        zhHant: '新增、修改或刪除演出後自動靜默同步至 WebDAV',
                        en: 'Automatically sync in background after edits',
                        ja: '記録の追加・編集・削除後に自動でバックグラウンド同期',
                      ),
                      style: const TextStyle(fontSize: 11),
                    ),
                    value: _autoSync,
                    onChanged: (v) => setState(() => _autoSync = v),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    activeThumbColor: AppTheme.primaryBlue,
                    title: Text(
                      strings.tr(
                        zhHans: '同步海报与现场实拍照片',
                        zhHant: '同步海報與現場實拍照片',
                        en: 'Sync posters & live photos',
                        ja: 'ポスター・ライブ写真も同期する',
                      ),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    subtitle: Text(
                      strings.tr(
                        zhHans: '增量上传/下载本地图片到 <目录>/media/，跨设备完整还原',
                        zhHant: '增量上傳/下載本機圖片到 <目錄>/media/，跨裝置完整還原',
                        en: 'Incrementally sync local images under <folder>/media/',
                        ja: '画像を <フォルダ>/media/ へ差分同期して別端末にも復元',
                      ),
                      style: const TextStyle(fontSize: 11),
                    ),
                    value: _syncMedia,
                    onChanged: (v) => setState(() => _syncMedia = v),
                  ),
                  if (_testFeedback != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: (_testSucceeded == true
                                ? Colors.green
                                : Colors.redAccent)
                            .withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: (_testSucceeded == true
                                  ? Colors.green
                                  : Colors.redAccent)
                              .withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _testSucceeded == true
                                ? Icons.check_circle_outline_rounded
                                : Icons.error_outline_rounded,
                            size: 16,
                            color: _testSucceeded == true
                                ? Colors.green.shade700
                                : Colors.redAccent,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _testFeedback!,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: _testSucceeded == true
                                    ? Colors.green.shade800
                                    : Colors.redAccent,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _isTesting ? null : _onTestConnection,
                          icon: _isTesting
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.wifi_tethering_rounded, size: 16),
                          label: Text(
                            strings.tr(
                              zhHans: '测试连接',
                              zhHant: '測試連線',
                              en: 'Test',
                              ja: '接続テスト',
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: syncState.isSyncing
                              ? null
                              : () => _onSaveConfig(syncAfterSave: false),
                          icon: const Icon(Icons.save_outlined, size: 16),
                          label: Text(strings.save),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // ==================== 4. 高级手动覆盖操作 ====================
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Text(
                strings.tr(
                  zhHans: '高级手动同步控制',
                  zhHant: '進階手動同步控制',
                  en: 'Manual Overwrite Actions',
                  ja: '手動上書き操作',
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
                        Icons.cloud_upload_outlined,
                        color: AppTheme.primaryBlue,
                        size: 20,
                      ),
                      title: Text(
                        strings.tr(
                          zhHans: '仅上传覆盖远端 (Push)',
                          zhHant: '僅上傳覆蓋遠端 (Push)',
                          en: 'Force Push Local to WebDAV',
                          ja: 'ローカルでサーバーを上書き (Push)',
                        ),
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        strings.tr(
                          zhHans: '以当前设备为准写入远端 inlive_sync_v1.json',
                          zhHant: '以目前裝置為準寫入遠端 inlive_sync_v1.json',
                          en: 'Overwrite remote inlive_sync_v1.json with local data',
                          ja: '端末のデータでサーバーの同期ファイルを上書き',
                        ),
                        style: const TextStyle(fontSize: 11),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded, size: 18),
                      onTap: syncState.isSyncing
                          ? null
                          : () => _onConfirmManualOverwrite(isPush: true),
                    ),
                    const Divider(height: 1, indent: 14, endIndent: 14),
                    ListTile(
                      dense: true,
                      leading: const Icon(
                        Icons.cloud_download_outlined,
                        color: AppTheme.primaryBlue,
                        size: 20,
                      ),
                      title: Text(
                        strings.tr(
                          zhHans: '仅从远端拉取覆盖本机 (Pull)',
                          zhHant: '僅從遠端拉取覆蓋本機 (Pull)',
                          en: 'Force Pull WebDAV to Local',
                          ja: 'サーバーから端末へ上書き復元 (Pull)',
                        ),
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        strings.tr(
                          zhHans: '适用于新设备换机恢复全部记录与图片',
                          zhHant: '適用於新裝置換機恢復全部記錄與圖片',
                          en: 'Great for restoring all shows & photos on a new device',
                          ja: '機種変更時にすべての記録と写真を復元',
                        ),
                        style: const TextStyle(fontSize: 11),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded, size: 18),
                      onTap: syncState.isSyncing
                          ? null
                          : () => _onConfirmManualOverwrite(isPush: false),
                    ),
                    if (syncState.config.isConfigured) ...[
                      const Divider(height: 1, indent: 14, endIndent: 14),
                      ListTile(
                        dense: true,
                        leading: const Icon(
                          Icons.link_off_rounded,
                          color: Colors.redAccent,
                          size: 20,
                        ),
                        title: Text(
                          strings.tr(
                            zhHans: '断开并清除 WebDAV 配置',
                            zhHant: '中斷並清除 WebDAV 設定',
                            en: 'Disconnect & Clear WebDAV Config',
                            ja: 'WebDAV 接続情報を削除',
                          ),
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.redAccent,
                          ),
                        ),
                        onTap: _onConfirmDisconnect,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
