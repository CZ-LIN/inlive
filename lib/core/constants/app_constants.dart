class AppConstants {
  AppConstants._();

  /// 应用名称、版本号与项目开源元数据
  static const String appName = 'InLive';
  static const String appVersion = '1.2.1';
  static const String licenseName = 'GNU GPLv3';
  static const String copyrightHolder = '© 2026 CZ-LIN (pamusi)';
  static const String repoUrl = 'https://github.com/CZ-LIN/inlive';
  static const String issuesUrl = 'https://github.com/CZ-LIN/inlive/issues';
  static const String releasesUrl = 'https://github.com/CZ-LIN/inlive/releases';

  /// 可选：Mapbox Access Token（留空时自动使用免 Key 的 Esri World Street Map / OpenStreetMap 瓦片与 Nominatim 地理编码）
  /// 如需使用 Mapbox 地图瓦片，构建时传入：--dart-define=MAPBOX_ACCESS_TOKEN=pk.xxx
  static const String mapboxAccessToken = String.fromEnvironment(
    'MAPBOX_ACCESS_TOKEN',
    defaultValue: '',
  );

  /// 支持的主流购票平台列表（用于快速筛选与展示）
  static const List<String> ticketPlatforms = [
    '大麦',
    '猫眼演出',
    '秀动',
    'B站会员购',
    '票星球',
    '摩天轮票务',
    '纷玩岛',
    '保利票务',
    'CPP同人站',
    '喵特',
    'eplus',
    'Ticket Pia',
    'Lawson Ticket',
    'Rakuten Ticket',
    'LivePocket',
    'TIGET',
    'ZAIKO',
    'KKTIX',
    '拓元售票',
    'Cityline',
    '快达票',
    '城市售票网',
    'ibon',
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
    '手动录入',
  ];

  /// 常用币种符号
  static const List<String> currencies = [
    '¥',
    'JP¥',
    'HK\$',
    'NT\$',
    '\$',
    '€',
    '£',
  ];
}
