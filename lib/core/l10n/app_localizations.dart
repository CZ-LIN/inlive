import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 应用语言模式枚举：默认跟随系统，支持切换简体中文、繁体中文、English、日本語
enum AppLanguageMode {
  system('system', '跟随系统 (System)'),
  zhHans('zh_Hans', '简体中文'),
  zhHant('zh_Hant', '繁體中文'),
  en('en', 'English'),
  ja('ja', '日本語');

  final String code;
  final String displayName;
  const AppLanguageMode(this.code, this.displayName);

  static AppLanguageMode fromCode(String? code) {
    for (final m in AppLanguageMode.values) {
      if (m.code == code) return m;
    }
    return AppLanguageMode.system;
  }
}

/// 解析后的实际生效语言枚举
enum ResolvedLanguage { zhHans, zhHant, en, ja }

/// 语言状态管理 Notifier（持久化至本地 SharedPreferences）
class AppLanguageNotifier extends StateNotifier<AppLanguageMode> {
  static const String _prefsKey = 'inlive_app_language_v1';

  AppLanguageNotifier() : super(AppLanguageMode.system) {
    _loadSavedLanguage();
  }

  Future<void> _loadSavedLanguage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefsKey);
      if (saved != null) {
        state = AppLanguageMode.fromCode(saved);
      }
    } catch (_) {}
  }

  Future<void> setLanguageMode(AppLanguageMode mode) async {
    state = mode;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, mode.code);
    } catch (_) {}
  }
}

final appLanguageProvider =
    StateNotifierProvider<AppLanguageNotifier, AppLanguageMode>((ref) {
      return AppLanguageNotifier();
    });

/// 根据用户选择的 AppLanguageMode 与系统 Locale 计算实际生效的语言
ResolvedLanguage resolveAppLanguage(AppLanguageMode mode) {
  switch (mode) {
    case AppLanguageMode.zhHans:
      return ResolvedLanguage.zhHans;
    case AppLanguageMode.zhHant:
      return ResolvedLanguage.zhHant;
    case AppLanguageMode.en:
      return ResolvedLanguage.en;
    case AppLanguageMode.ja:
      return ResolvedLanguage.ja;
    case AppLanguageMode.system:
      final sysLocale = ui.PlatformDispatcher.instance.locale;
      final lang = sysLocale.languageCode.toLowerCase();
      final script = (sysLocale.scriptCode ?? '').toLowerCase();
      final country = (sysLocale.countryCode ?? '').toUpperCase();
      if (lang == 'ja') return ResolvedLanguage.ja;
      if (lang == 'en') return ResolvedLanguage.en;
      if (lang == 'zh') {
        if (script == 'hant' ||
            country == 'TW' ||
            country == 'HK' ||
            country == 'MO') {
          return ResolvedLanguage.zhHant;
        }
        return ResolvedLanguage.zhHans;
      }
      // 海外版本默认兜底为 English，便于全球用户开箱即用
      return ResolvedLanguage.en;
  }
}

/// 全局多语言文案字典提供者
final appStringsProvider = Provider<AppStrings>((ref) {
  final mode = ref.watch(appLanguageProvider);
  return AppStrings(resolveAppLanguage(mode), mode);
});

class AppStrings {
  final ResolvedLanguage lang;
  final AppLanguageMode mode;

  const AppStrings(this.lang, this.mode);

  Locale? get materialLocale {
    switch (lang) {
      case ResolvedLanguage.zhHans:
        return const Locale('zh', 'CN');
      case ResolvedLanguage.zhHant:
        return const Locale('zh', 'TW');
      case ResolvedLanguage.en:
        return const Locale('en', 'US');
      case ResolvedLanguage.ja:
        return const Locale('ja', 'JP');
    }
  }

  String tr({
    required String zhHans,
    required String zhHant,
    required String en,
    required String ja,
  }) {
    switch (lang) {
      case ResolvedLanguage.zhHans:
        return zhHans;
      case ResolvedLanguage.zhHant:
        return zhHant;
      case ResolvedLanguage.en:
        return en;
      case ResolvedLanguage.ja:
        return ja;
    }
  }

  // ================= 顶部与底部导航 =================
  String get appTitleHome => tr(
    zhHans: 'InLive 在场',
    zhHant: 'InLive 在場',
    en: 'InLive Archive',
    ja: 'InLive ライブ記録',
  );

  String get navTickets => tr(
    zhHans: '演出票夹',
    zhHant: '演出票夾',
    en: 'Tickets',
    ja: 'チケット',
  );

  String get navStats => tr(
    zhHans: '观演统计',
    zhHant: '觀演統計',
    en: 'Analytics',
    ja: 'ライブ統計',
  );

  String get navProfile => tr(
    zhHans: '同步与设置',
    zhHant: '同步與設定',
    en: 'Sync',
    ja: '同期・設定',
  );

  String get fabAddEvent => tr(
    zhHans: '记一场',
    zhHant: '記一場',
    en: 'Add Live',
    ja: '記録する',
  );

  // ================= 状态与平台筛选 =================
  String get statusAll => tr(
    zhHans: '全部',
    zhHant: '全部',
    en: 'All',
    ja: 'すべて',
  );

  String get statusAttended => tr(
    zhHans: '已开演',
    zhHant: '已開演',
    en: 'Attended',
    ja: '参戦済',
  );

  String get statusUpcoming => tr(
    zhHans: '待开演',
    zhHant: '待開演',
    en: 'Upcoming',
    ja: '公演前',
  );

  String get statusPendingTicket => tr(
    zhHans: '待开票',
    zhHant: '待開票',
    en: 'Ticketing',
    ja: '発券待ち',
  );

  String get allPlatforms => tr(
    zhHans: '全部平台',
    zhHant: '全部平台',
    en: 'All Platforms',
    ja: '全プレイガイド',
  );

  // ================= 6 大视图模式 =================
  String get viewTimeline => tr(
    zhHans: '时间轴',
    zhHant: '時間軸',
    en: 'Timeline',
    ja: 'タイムライン',
  );

  String get viewPoster => tr(
    zhHans: '海报',
    zhHant: '海報',
    en: 'Posters',
    ja: 'ポスター',
  );

  String get viewStubs => tr(
    zhHans: '纪念票根',
    zhHant: '紀念票根',
    en: 'Ticket Stubs',
    ja: '記念半券',
  );

  String get viewByArtist => tr(
    zhHans: '艺人/组合',
    zhHant: '藝人/組合',
    en: 'By Artist',
    ja: 'アーティスト別',
  );

  String get viewWaterfall => tr(
    zhHans: '双列',
    zhHant: '雙列',
    en: 'Grid',
    ja: '2列カード',
  );

  String get viewWorldMap => tr(
    zhHans: '足迹地图',
    zhHant: '足跡地圖',
    en: 'World Map',
    ja: '遠征マップ',
  );

  // ================= 顶部统计条 =================
  String get totalEventsLabel => tr(
    zhHans: '总场次',
    zhHant: '總場次',
    en: 'Total Shows',
    ja: '総参戦数',
  );

  String get totalSpentLabel => tr(
    zhHans: '折合花费',
    zhHant: '折合花費',
    en: 'Total Spent',
    ja: '累計チケット代',
  );

  String topVenueHeader(int cities) => tr(
    zhHans: '常去场馆 · 已解锁 $cities 城',
    zhHant: '常去場館 · 已解鎖 $cities 城',
    en: 'Top Venue · $cities Cities',
    ja: 'よく行く会場 · $cities 都市',
  );

  // ================= 个人中心与设置 =================
  String get settingsTitle => tr(
    zhHans: '设置',
    zhHant: '設定',
    en: 'Settings',
    ja: '設定',
  );

  String get settingsSubtitle => tr(
    zhHans: '多语言切换（简体/繁體/EN/日本語）、汇率更新与隐私设置',
    zhHant: '多語言切換（簡體/繁體/EN/日本語）、匯率更新與隱私設定',
    en: 'Language (ZH/EN/JA), live FX sync & privacy',
    ja: '言語設定（中/英/日）、為替レート同期、プライバシー',
  );

  String get languageSettingTitle => tr(
    zhHans: '界面语言 (Language)',
    zhHant: '介面語言 (Language)',
    en: 'App Language',
    ja: '表示言語 (Language)',
  );

  String get webDavTitle => tr(
    zhHans: 'WebDAV 自建云同步',
    zhHant: 'WebDAV 自建雲端同步',
    en: 'WebDAV Cloud Sync',
    ja: 'WebDAV クラウド同期',
  );

  String get webDavSubtitle => tr(
    zhHans: '使用你自己的坚果云 / Nextcloud / Alist / NAS 多端同步',
    zhHant: '使用你自己的堅果雲 / Nextcloud / Alist / NAS 多端同步',
    en: 'Sync with your own Nextcloud, Nutstore, Alist or NAS',
    ja: 'Nextcloud・NAS 等の独自 WebDAV でマルチデバイス同期',
  );

  // ================= 首页与通用别名词条 =================
  String get appTitle => appTitleHome;
  String get tabTickets => navTickets;
  String get tabStats => navStats;
  String get tabProfile => navProfile;
  String get addEventBtn => fabAddEvent;
  String get viewTicketStubs => viewStubs;
  String get viewGrid => viewWaterfall;
  String get viewMap => viewWorldMap;
  String get settingsEntryTitle => settingsTitle;
  String get settingsEntrySubtitle => settingsSubtitle;

  // ================= 地区化默认币种与常用平台排序 =================
  String get defaultCurrencySymbol {
    switch (lang) {
      case ResolvedLanguage.en:
        return '\$';
      case ResolvedLanguage.ja:
        return 'JP¥';
      case ResolvedLanguage.zhHant:
        return 'NT\$';
      case ResolvedLanguage.zhHans:
        return '¥';
    }
  }

  String get defaultTicketPlatform {
    switch (lang) {
      case ResolvedLanguage.en:
        return 'Ticketmaster';
      case ResolvedLanguage.ja:
        return 'eplus';
      case ResolvedLanguage.zhHant:
        return 'KKTIX';
      case ResolvedLanguage.zhHans:
        return '秀动';
    }
  }

  /// 按当前界面语言优先排序购票平台列表，海外用户无需滑到底部
  List<String> orderedPlatforms(List<String> allPlatforms) {
    final List<String> priority;
    switch (lang) {
      case ResolvedLanguage.en:
        priority = const [
          'Ticketmaster',
          'AXS',
          'DICE',
          'Eventbrite',
          'StubHub',
          'SeatGeek',
          'Eventim',
          'See Tickets',
          'RA',
          'Interpark',
          'eplus',
          'KKTIX',
          'Cityline',
          '手动录入',
        ];
      case ResolvedLanguage.ja:
        priority = const [
          'eplus',
          'Ticket Pia',
          'Lawson Ticket',
          'Rakuten Ticket',
          'LivePocket',
          'TIGET',
          'ZAIKO',
          'Ticketmaster',
          '手动录入',
        ];
      case ResolvedLanguage.zhHant:
        priority = const [
          'KKTIX',
          '拓元售票',
          'ibon',
          'Cityline',
          '快达票',
          '城市售票网',
          'eplus',
          'Ticketmaster',
          '大麦',
          '手动录入',
        ];
      case ResolvedLanguage.zhHans:
        return allPlatforms;
    }
    final result = <String>[];
    for (final p in priority) {
      if (allPlatforms.contains(p) && !result.contains(p)) {
        result.add(p);
      }
    }
    for (final p in allPlatforms) {
      if (!result.contains(p)) {
        result.add(p);
      }
    }
    return result;
  }

  String platformLabel(String raw) {
    if (raw == '手动录入') {
      return tr(
        zhHans: '手动录入',
        zhHant: '手動輸入',
        en: 'Manual',
        ja: '手動入力',
      );
    }
    return raw;
  }

  String get cancel => tr(
    zhHans: '取消',
    zhHant: '取消',
    en: 'Cancel',
    ja: 'キャンセル',
  );

  String get confirm => tr(
    zhHans: '确认',
    zhHant: '確認',
    en: 'Confirm',
    ja: '確認',
  );

  String get save => tr(
    zhHans: '保存',
    zhHant: '儲存',
    en: 'Save',
    ja: '保存',
  );

  String get delete => tr(
    zhHans: '删除',
    zhHant: '刪除',
    en: 'Delete',
    ja: '削除',
  );

  String get close => tr(
    zhHans: '关闭',
    zhHant: '關閉',
    en: 'Close',
    ja: '閉じる',
  );

  String get searchHint => tr(
    zhHans: '搜索艺人、演出名、场馆、城市或歌单...',
    zhHant: '搜尋藝人、演出名、場館、城市或歌單...',
    en: 'Search artists, shows, venues, cities, setlists...',
    ja: 'アーティスト・公演名・会場・都市・セトリを検索...',
  );
}

