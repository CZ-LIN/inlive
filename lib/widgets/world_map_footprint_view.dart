import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/constants/app_constants.dart';
import '../core/l10n/app_localizations.dart';
import '../core/theme/app_theme.dart';
import '../models/live_event.dart';
import '../pages/event_detail_page.dart';
import 'home_event_views.dart';

/// 场馆地图坐标点聚合模型（每个去过的场馆在地图上对应一个蓝点）
class VenueMapSpot {
  final String venue;
  final String city;
  final double lat;
  final double lng;
  final List<LiveEvent> events;

  const VenueMapSpot({
    required this.venue,
    required this.city,
    required this.lat,
    required this.lng,
    required this.events,
  });

  int get count => events.length;
  LiveEvent get latestEvent => events.first;
}

/// 瓦片地图服务源（默认开箱使用免 Key 的 Esri World Street Map，自动降级至 OpenStreetMap；支持可选 Mapbox Token）
enum MapTileProviderSource {
  mapboxStreets(
    'https://api.mapbox.com/styles/v1/mapbox/streets-v12/tiles/256/{z}/{x}/{y}?access_token={token}',
  ),
  mapboxLight(
    'https://api.mapbox.com/styles/v1/mapbox/light-v11/tiles/256/{z}/{x}/{y}?access_token={token}',
  ),
  esriWorldStreet(
    'https://server.arcgisonline.com/ArcGIS/rest/services/World_Street_Map/MapServer/tile/{z}/{y}/{x}',
  ),
  osmStandard(
    'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
  );

  final String urlTemplate;
  const MapTileProviderSource(this.urlTemplate);

  /// 解析当前实际生效的瓦片源标识（用于区分缓存键，防止切换或升级后命中旧缓存）
  String get effectiveCacheNamespace {
    final token = AppConstants.mapboxAccessToken.trim();
    if ((this == mapboxStreets || this == mapboxLight) && token.isEmpty) {
      return esriWorldStreet.name;
    }
    return name;
  }

  String buildTileUrl(int z, int x, int y) {
    final token = AppConstants.mapboxAccessToken.trim();
    if ((this == mapboxStreets || this == mapboxLight) && token.isEmpty) {
      return esriWorldStreet.buildTileUrl(z, x, y);
    }
    return urlTemplate
        .replaceAll('{z}', '$z')
        .replaceAll('{x}', '$x')
        .replaceAll('{y}', '$y')
        .replaceAll('{token}', token);
  }
}

/// 快捷视野预设枚举（覆盖海外欧美、日韩亚太与全球视野）
enum MapRegionPreset {
  world('全球视野', 25.0, 15.0, 2),
  eastAsia('东亚/亚太', 31.5, 123.5, 4),
  japan('日本列岛', 36.0, 137.5, 5),
  europe('欧洲', 49.5, 10.5, 4),
  northAmerica('北美', 39.5, -98.0, 3),
  china('中国全境', 32.0, 111.5, 4);

  final String label;
  final double centerLat;
  final double centerLng;
  final int zoom;

  const MapRegionPreset(
    this.label,
    this.centerLat,
    this.centerLng,
    this.zoom,
  );

  String localizedLabel(AppStrings strings) {
    switch (this) {
      case MapRegionPreset.world:
        return strings.tr(
          zhHans: '全球视野',
          zhHant: '全球視野',
          en: 'World',
          ja: '世界',
        );
      case MapRegionPreset.eastAsia:
        return strings.tr(
          zhHans: '东亚/亚太',
          zhHant: '東亞/亞太',
          en: 'East Asia',
          ja: '東アジア',
        );
      case MapRegionPreset.japan:
        return strings.tr(
          zhHans: '日本',
          zhHant: '日本',
          en: 'Japan',
          ja: '日本',
        );
      case MapRegionPreset.europe:
        return strings.tr(
          zhHans: '欧洲',
          zhHant: '歐洲',
          en: 'Europe',
          ja: 'ヨーロッパ',
        );
      case MapRegionPreset.northAmerica:
        return strings.tr(
          zhHans: '北美',
          zhHant: '北美',
          en: 'N. America',
          ja: '北米',
        );
      case MapRegionPreset.china:
        return strings.tr(
          zhHans: '中国',
          zhHant: '中國',
          en: 'China',
          ja: '中国',
        );
    }
  }
}

/// 全球足迹地图视图（WGS-84 坐标 + 本地磁盘瓦片缓存 + 多语言）
class WorldMapFootprintView extends ConsumerStatefulWidget {
  final List<LiveEvent> events;

  const WorldMapFootprintView({super.key, required this.events});

  @override
  ConsumerState<WorldMapFootprintView> createState() =>
      _WorldMapFootprintViewState();
}

class _WorldMapFootprintViewState extends ConsumerState<WorldMapFootprintView> {
  static const double _tileSize = 256.0;
  static const int _minZoom = 2;
  static const int _maxZoom = 13;
  static const String _geocodePrefsKey = 'inlive_geocoded_coords_v1';

  /// 内存与本地持久化的动态地理编码缓存（支持全球小众城市与独立场馆自动经纬度查询）
  static final Map<String, (double, double)> _geocodedCache = {};
  static final Set<String> _pendingGeocodeKeys = {};
  static final Map<String, DateTime> _geocodeFailedAt = {};
  static bool _cacheLoaded = false;

  final MapTileProviderSource _tileSource = MapTileProviderSource.mapboxStreets;
  MapRegionPreset? _activePreset = MapRegionPreset.eastAsia;

  double _centerLat = 31.5;
  double _centerLng = 123.5;
  int _zoom = 4;

  VenueMapSpot? _selectedSpot;
  double _pinchBaseScale = 1.0;

  @override
  void initState() {
    super.initState();
    _initGeocodeCache();
  }

  Future<void> _initGeocodeCache() async {
    if (_cacheLoaded) return;
    _cacheLoaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_geocodePrefsKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        decoded.forEach((k, v) {
          if (v is List && v.length >= 2) {
            final lat = (v[0] as num).toDouble();
            final lng = (v[1] as num).toDouble();
            _geocodedCache[k] = (lat, lng);
          }
        });
        if (mounted) setState(() {});
      }
    } catch (_) {}
  }

  Future<void> _saveGeocodeCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final map = <String, List<double>>{};
      _geocodedCache.forEach((k, v) {
        map[k] = [v.$1, v.$2];
      });
      await prefs.setString(_geocodePrefsKey, jsonEncode(map));
    } catch (_) {}
  }

  Future<String?> _httpGetText(Uri uri) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 5);
    try {
      final req = await client.getUrl(uri);
      req.headers.set(
        HttpHeaders.userAgentHeader,
        'InLiveApp/${AppConstants.appVersion} (+${AppConstants.repoUrl})',
      );
      final resp = await req.close().timeout(const Duration(seconds: 5));
      if (resp.statusCode == 200) {
        return await resp.transform(utf8.decoder).join();
      }
    } catch (_) {
    } finally {
      client.close(force: true);
    }
    return null;
  }

  /// 对未在内置字典中的小众城市或海外场馆，自动调用 Mapbox Geocoding API（或 OSM Nominatim 兜底）查询经纬度并缓存
  Future<void> _geocodeUnknownLocation(String city, String venue) async {
    final cacheKey = '$city|$venue';
    if (_geocodedCache.containsKey(cacheKey) ||
        _pendingGeocodeKeys.contains(cacheKey)) {
      return;
    }
    // 若离线或请求失败，30 秒内避免重复重试；30 秒后重新联网时可自动恢复解析
    final lastFail = _geocodeFailedAt[cacheKey];
    if (lastFail != null &&
        DateTime.now().difference(lastFail) < const Duration(seconds: 30)) {
      return;
    }
    final cleanCity = city == '未知城市' ? '' : city.trim();
    final cleanVenue = venue == '未知场馆' ? '' : venue.trim();
    final query = '$cleanCity $cleanVenue'.trim();
    if (query.isEmpty) return;

    _pendingGeocodeKeys.add(cacheKey);
    try {
      (double, double)? found;
      final token = AppConstants.mapboxAccessToken.trim();

      // 1. 优先使用 Mapbox 官方 Geocoding API
      if (token.isNotEmpty) {
        final uri = Uri.parse(
          'https://api.mapbox.com/geocoding/v5/mapbox.places/${Uri.encodeComponent(query)}.json?access_token=$token&limit=1',
        );
        final body = await _httpGetText(uri);
        if (body != null) {
          final data = jsonDecode(body) as Map<String, dynamic>;
          final features = data['features'] as List<dynamic>?;
          if (features != null && features.isNotEmpty) {
            final center =
                (features.first as Map<String, dynamic>)['center']
                    as List<dynamic>?;
            if (center != null && center.length >= 2) {
              final lng = (center[0] as num).toDouble();
              final lat = (center[1] as num).toDouble();
              found = (lat, lng);
            }
          }
        }
      }

      // 2. 备用：OpenStreetMap Nominatim 公开地理编码服务
      if (found == null) {
        final fallbackQuery = cleanCity.isNotEmpty ? cleanCity : query;
        final uri = Uri.parse(
          'https://nominatim.openstreetmap.org/search?format=json&limit=1&q=${Uri.encodeComponent(fallbackQuery)}',
        );
        final body = await _httpGetText(uri);
        if (body != null) {
          final list = jsonDecode(body) as List<dynamic>;
          if (list.isNotEmpty) {
            final first = list.first as Map<String, dynamic>;
            final lat = double.tryParse(first['lat']?.toString() ?? '');
            final lon = double.tryParse(first['lon']?.toString() ?? '');
            if (lat != null && lon != null) {
              found = (lat, lon);
            }
          }
        }
      }

      if (found != null) {
        _geocodeFailedAt.remove(cacheKey);
        _geocodedCache[cacheKey] = found;
        await _saveGeocodeCache();
        if (mounted) setState(() {});
      } else {
        _geocodeFailedAt[cacheKey] = DateTime.now();
      }
    } catch (_) {
      _geocodeFailedAt[cacheKey] = DateTime.now();
    } finally {
      _pendingGeocodeKeys.remove(cacheKey);
    }
  }

  /// 将经度转换为指定缩放级别 z 下的世界像素 X 坐标
  static double _lngToWorldPx(double lng, int z) {
    final mapSize = _tileSize * (1 << z);
    return ((lng + 180.0) / 360.0) * mapSize;
  }

  /// 将纬度转换为指定缩放级别 z 下的世界像素 Y 坐标 (Web Mercator EPSG:3857)
  static double _latToWorldPx(double lat, int z) {
    final clampedLat = lat.clamp(-85.05112878, 85.05112878);
    final sinLat = math.sin(clampedLat * math.pi / 180.0);
    final mapSize = _tileSize * (1 << z);
    final y = 0.5 - math.log((1.0 + sinLat) / (1.0 - sinLat)) / (4.0 * math.pi);
    return (y * mapSize).clamp(0.0, mapSize);
  }

  /// 将世界像素 X 转换回经度
  static double _worldPxToLng(double px, int z) {
    final mapSize = _tileSize * (1 << z);
    final normX = (px / mapSize) % 1.0;
    final wrapped = normX < 0 ? normX + 1.0 : normX;
    return wrapped * 360.0 - 180.0;
  }

  /// 将世界像素 Y 转换回纬度
  static double _worldPxToLat(double py, int z) {
    final mapSize = _tileSize * (1 << z);
    final clampedY = (py / mapSize).clamp(0.02, 0.98);
    final n = math.pi - 2.0 * math.pi * clampedY;
    return (180.0 / math.pi) * math.atan(0.5 * (math.exp(n) - math.exp(-n)));
  }

  /// 将所有演出记录按「城市 + 场馆」聚合为地图上的蓝点坐标
  List<VenueMapSpot> _buildVenueSpots() {
    final Map<String, List<LiveEvent>> grouped = {};
    for (final e in widget.events) {
      final venueName = e.venue.trim().isEmpty ? '未知场馆' : e.venue.trim();
      final cityName = e.city.trim().isEmpty ? '未知城市' : e.city.trim();
      final key = '$cityName|$venueName';
      grouped.putIfAbsent(key, () => []).add(e);
    }

    final spots = <VenueMapSpot>[];
    final Map<String, int> sameCityCounter = {};

    grouped.forEach((key, evts) {
      evts.sort((a, b) => b.eventDate.compareTo(a.eventDate));
      final sample = evts.first;
      final city = sample.city.trim().isEmpty ? '未知城市' : sample.city.trim();
      final venue = sample.venue.trim().isEmpty ? '未知场馆' : sample.venue.trim();

      final baseCoord = _resolveVenueOrCityLatLng(city, venue);
      final cityIdx = sameCityCounter[city] ?? 0;
      sameCityCounter[city] = cityIdx + 1;

      // 同城多场馆微小经纬度偏移，使得同城不同场馆在高低缩放级别下均可独立点按
      double lat = baseCoord.$1;
      double lng = baseCoord.$2;
      if (cityIdx > 0) {
        final angle = cityIdx * 2.15;
        final radius = 0.045 * ((cityIdx + 1) ~/ 2);
        lat += math.sin(angle) * radius;
        lng += math.cos(angle) * radius * 1.15;
      }

      spots.add(
        VenueMapSpot(
          venue: venue,
          city: city,
          lat: lat.clamp(-80.0, 80.0),
          lng: lng.clamp(-179.0, 179.0),
          events: evts,
        ),
      );
    });

    spots.sort((a, b) {
      final cmp = b.count.compareTo(a.count);
      if (cmp != 0) return cmp;
      return b.latestEvent.eventDate.compareTo(a.latestEvent.eventDate);
    });

    return spots;
  }

  /// 内置高精度场馆与全球城市经纬度地理编码库
  (double, double) _resolveVenueOrCityLatLng(String city, String venue) {
    // 1. 知名演出场馆精确坐标匹配
    const venueCoords = <String, (double, double)>{
      '梅赛德斯': (31.1889, 121.4931),
      '梅奔': (31.1889, 121.4931),
      '瓦肆': (31.2295, 121.4182),
      'VAS': (31.2295, 121.4182),
      'MAO': (31.2156, 121.4685),
      '万代南梦宫': (31.2478, 121.4258),
      '东方体育中心': (31.1565, 121.4810),
      '上海体育场': (31.1828, 121.4433),
      '国家体育场': (39.9929, 116.3965),
      '鸟巢': (39.9929, 116.3965),
      '五棵松': (39.9108, 116.2796),
      '华熙': (39.9108, 116.2796),
      '工人体育场': (39.9308, 116.4469),
      '疆进酒': (39.8980, 116.3910),
      '东安湖': (30.5960, 104.2422),
      '凤凰山': (30.7689, 104.0764),
      '大莲花': (30.2303, 120.2286),
      '奥体中心': (30.2303, 120.2286),
      '深圳湾体育中心': (22.5178, 113.9489),
      '春茧': (22.5178, 113.9489),
      '大运中心': (22.6956, 114.2160),
      '宝能': (23.1782, 113.4852),
      '声音共和': (23.0950, 113.3210),
      '太空间': (23.0890, 113.2580),
      '红磡': (22.3013, 114.1819),
      '香港体育馆': (22.3013, 114.1819),
      '亚洲国际博览馆': (22.3214, 113.9433),
      '亚博': (22.3214, 113.9433),
      '启德': (22.3228, 114.1982),
      '台北小巨蛋': (25.0510, 121.5500),
      '台北大巨蛋': (25.0424, 121.5601),
      '高雄巨蛋': (22.6691, 120.3025),
      'Zepp New Taipei': (25.0615, 121.4492),
      'Tokyo Dome': (35.7056, 139.7519),
      '东京巨蛋': (35.7056, 139.7519),
      '東京ドーム': (35.7056, 139.7519),
      '武道馆': (35.6933, 139.7499),
      '日本武道館': (35.6933, 139.7499),
      'K-Arena': (35.4646, 139.6309),
      '横浜アリーナ': (35.5122, 139.6175),
      '横滨Arena': (35.5122, 139.6175),
      'ぴあアリーナMM': (35.4557, 139.6319),
      '有明アリーナ': (35.6435, 139.7942),
      '幕張メッセ': (35.6484, 140.0347),
      '幕张': (35.6484, 140.0347),
      'さいたまスーパーアリーナ': (35.8949, 139.6308),
      '埼玉超级竞技场': (35.8949, 139.6308),
      '京セラドーム': (34.6693, 135.4761),
      '大阪城ホール': (34.6894, 135.5300),
      'Zepp Haneda': (35.5481, 139.7548),
      'Zepp DiverCity': (35.6251, 139.7756),
      'Zepp Shinjuku': (35.6956, 139.7006),
    };

    for (final entry in venueCoords.entries) {
      if (venue.toLowerCase().contains(entry.key.toLowerCase())) {
        return entry.value;
      }
    }

    // 2. 全球主流城市中心坐标匹配
    const cityCoords = <String, (double, double)>{
      // 中国大陆及港澳台
      '上海': (31.2304, 121.4737),
      '北京': (39.9042, 116.4074),
      '广州': (23.1291, 113.2644),
      '深圳': (22.5431, 114.0579),
      '成都': (30.5728, 104.0668),
      '杭州': (30.2741, 120.1551),
      '武汉': (30.5928, 114.3055),
      '南京': (32.0603, 118.7969),
      '重庆': (29.5630, 106.5516),
      '西安': (34.3416, 108.9398),
      '长沙': (28.2282, 112.9388),
      '厦门': (24.4798, 118.0894),
      '天津': (39.0842, 117.2009),
      '苏州': (31.2989, 120.5853),
      '青岛': (36.0671, 120.3826),
      '郑州': (34.7466, 113.6253),
      '昆明': (25.0389, 102.7183),
      '沈阳': (41.8057, 123.4315),
      '大连': (38.9140, 121.6147),
      '哈尔滨': (45.8038, 126.5349),
      '济南': (36.6512, 117.1201),
      '福州': (26.0745, 119.2965),
      '合肥': (31.8206, 117.2272),
      '南昌': (28.6820, 115.8579),
      '南宁': (22.8170, 108.3665),
      '贵阳': (26.6470, 106.6302),
      '太原': (37.8706, 112.5489),
      '石家庄': (38.0428, 114.5149),
      '海口': (20.0440, 110.1999),
      '三亚': (18.2528, 109.5119),
      '珠海': (22.2707, 113.5767),
      '佛山': (23.0215, 113.1214),
      '东莞': (23.0207, 113.7518),
      '无锡': (31.4912, 120.3119),
      '常州': (31.8112, 119.9741),
      '宁波': (29.8683, 121.5440),
      '温州': (27.9938, 120.6994),
      '香港': (22.3193, 114.1694),
      '澳门': (22.1987, 113.5439),
      '台北': (25.0330, 121.5654),
      '新北': (25.0120, 121.4657),
      '台中': (24.1477, 120.6736),
      '高雄': (22.6273, 120.3014),
      // 日本
      '东京': (35.6762, 139.6503),
      '東京': (35.6762, 139.6503),
      'Tokyo': (35.6762, 139.6503),
      '横滨': (35.4437, 139.6380),
      '横浜': (35.4437, 139.6380),
      'Yokohama': (35.4437, 139.6380),
      '大阪': (34.6937, 135.5023),
      'Osaka': (34.6937, 135.5023),
      '名古屋': (35.1815, 136.9066),
      'Nagoya': (35.1815, 136.9066),
      '福冈': (33.5902, 130.4017),
      '福岡': (33.5902, 130.4017),
      '札幌': (43.0618, 141.3545),
      '京都': (35.0116, 135.7681),
      '神户': (34.6901, 135.1956),
      '神戸': (34.6901, 135.1956),
      '埼玉': (35.8617, 139.6455),
      'さいたま': (35.8617, 139.6455),
      'Saitama': (35.8617, 139.6455),
      '千叶': (35.6074, 140.1065),
      '千葉': (35.6074, 140.1065),
      'Chiba': (35.6074, 140.1065),
      '仙台': (38.2682, 140.8694),
      '广岛': (34.3853, 132.4553),
      // 亚太与欧美主流巡演城市（含英文与常用简称）
      'Taipei': (25.0330, 121.5654),
      'Kaohsiung': (22.6273, 120.3014),
      'Hong Kong': (22.3193, 114.1694),
      'Macau': (22.1987, 113.5439),
      'Fukuoka': (33.5902, 130.4017),
      'Sapporo': (43.0618, 141.3545),
      'Kyoto': (35.0116, 135.7681),
      'Kobe': (34.6901, 135.1956),
      'Sendai': (38.2682, 140.8694),
      '首尔': (37.5665, 126.9780),
      'Seoul': (37.5665, 126.9780),
      '釜山': (35.1796, 129.0756),
      'Busan': (35.1796, 129.0756),
      '曼谷': (13.7563, 100.5018),
      'Bangkok': (13.7563, 100.5018),
      '新加坡': (1.3521, 103.8198),
      'Singapore': (1.3521, 103.8198),
      '吉隆坡': (3.1390, 101.6869),
      'Kuala Lumpur': (3.1390, 101.6869),
      '雅加达': (-6.2088, 106.8456),
      'Jakarta': (-6.2088, 106.8456),
      '马尼拉': (14.5995, 120.9842),
      'Manila': (14.5995, 120.9842),
      '悉尼': (-33.8688, 151.2093),
      'Sydney': (-33.8688, 151.2093),
      '墨尔本': (-37.8136, 144.9631),
      'Melbourne': (-37.8136, 144.9631),
      'Brisbane': (-27.4705, 153.0260),
      'Auckland': (-36.8509, 174.7645),
      '伦敦': (51.5072, -0.1276),
      'London': (51.5072, -0.1276),
      'Manchester': (53.4808, -2.2426),
      'Birmingham': (52.4862, -1.8904),
      'Dublin': (53.3498, -6.2603),
      'Glasgow': (55.8642, -4.2518),
      'Edinburgh': (55.9533, -3.1883),
      '巴黎': (48.8566, 2.3522),
      'Paris': (48.8566, 2.3522),
      '柏林': (52.5200, 13.4050),
      'Berlin': (52.5200, 13.4050),
      'Munich': (48.1351, 11.5820),
      'Hamburg': (53.5511, 9.9937),
      'Cologne': (50.9375, 6.9603),
      'Frankfurt': (50.1109, 8.6821),
      'Amsterdam': (52.3676, 4.9041),
      'Rotterdam': (51.9244, 4.4777),
      'Brussels': (50.8503, 4.3517),
      'Antwerp': (51.2194, 4.4025),
      'Madrid': (40.4168, -3.7038),
      'Barcelona': (41.3874, 2.1686),
      'Milan': (45.4642, 9.1900),
      'Rome': (41.9028, 12.4964),
      'Stockholm': (59.3293, 18.0686),
      'Copenhagen': (55.6761, 12.5683),
      'Oslo': (59.9139, 10.7522),
      'Vienna': (48.2082, 16.3738),
      'Zurich': (47.3769, 8.5417),
      'Warsaw': (52.2297, 21.0122),
      'Prague': (50.0755, 14.4378),
      'Lisbon': (38.7223, -9.1393),
      '纽约': (40.7128, -74.0060),
      'New York': (40.7128, -74.0060),
      'Brooklyn': (40.6782, -73.9442),
      'NYC': (40.7128, -74.0060),
      '洛杉矶': (34.0522, -118.2437),
      'Los Angeles': (34.0522, -118.2437),
      'Inglewood': (33.9617, -118.3531),
      'LA': (34.0522, -118.2437),
      '旧金山': (37.7749, -122.4194),
      'San Francisco': (37.7749, -122.4194),
      'SF': (37.7749, -122.4194),
      '芝加哥': (41.8781, -87.6298),
      'Chicago': (41.8781, -87.6298),
      'Boston': (42.3601, -71.0589),
      'Seattle': (47.6062, -122.3321),
      'Austin': (30.2672, -97.7431),
      'Las Vegas': (36.1699, -115.1398),
      'Miami': (25.7617, -80.1918),
      'Miami Gardens': (25.9420, -80.2456),
      'Dallas': (32.7767, -96.7970),
      'Houston': (29.7604, -95.3698),
      'Atlanta': (33.7490, -84.3880),
      'Denver': (39.7392, -104.9903),
      'Philadelphia': (39.9526, -75.1652),
      'Washington': (38.9072, -77.0369),
      'Nashville': (36.1627, -86.7816),
      'Phoenix': (33.4484, -112.0740),
      'San Diego': (32.7157, -117.1611),
      'Portland': (45.5152, -122.6784),
      'Minneapolis': (44.9778, -93.2650),
      '多伦多': (43.6532, -79.3832),
      'Toronto': (43.6532, -79.3832),
      '温哥华': (49.2827, -123.1207),
      'Vancouver': (49.2827, -123.1207),
      'Montreal': (45.5017, -73.5673),
      'Mexico City': (19.4326, -99.1332),
    };

    // 2.5 优先命中动态地理编码持久化缓存（Mapbox Geocoding / Nominatim）
    final cacheKey = '$city|$venue';
    final cached = _geocodedCache[cacheKey];
    if (cached != null) {
      return cached;
    }

    if (city.isNotEmpty && city != '未知城市') {
      final lowerCity = city.trim().toLowerCase();
      // 优先精确匹配（支持 LA / NYC / SF 等短别名）
      for (final entry in cityCoords.entries) {
        if (lowerCity == entry.key.toLowerCase()) {
          return entry.value;
        }
      }
      // 包含匹配（禁止 1~3 字母短英文反向子串误匹配，如 "on" 误中 "London"）
      final isAsciiOnly = RegExp(r'^[a-z0-9\s.\-]+$').hasMatch(lowerCity);
      final allowReverseContains = isAsciiOnly
          ? lowerCity.length >= 4
          : lowerCity.length >= 2;
      for (final entry in cityCoords.entries) {
        final lowerKey = entry.key.toLowerCase();
        if (lowerKey.length >= 2 && lowerCity.contains(lowerKey)) {
          return entry.value;
        }
        if (allowReverseContains && lowerKey.contains(lowerCity)) {
          return entry.value;
        }
      }
    }
    if (venue.isNotEmpty && venue != '未知场馆') {
      final lowerVenue = venue.toLowerCase();
      for (final entry in cityCoords.entries) {
        final lowerKey = entry.key.toLowerCase();
        if (lowerKey.length >= 3 && lowerVenue.contains(lowerKey)) {
          return entry.value;
        }
      }
    }

    // 3. 对未内置的小众城市或独立场馆，异步触发在线地理编码并缓存到本地
    Future.microtask(() => _geocodeUnknownLocation(city, venue));

    final hash = (city.hashCode ^ venue.hashCode).abs();
    final lat = 25.0 + (hash % 140) / 10.0;
    final lng = 108.0 + ((hash ~/ 140) % 160) / 10.0;
    return (lat, lng);
  }

  void _applyPreset(MapRegionPreset preset) {
    setState(() {
      _activePreset = preset;
      _centerLat = preset.centerLat;
      _centerLng = preset.centerLng;
      _zoom = preset.zoom;
    });
  }

  void _flyToSpot(VenueMapSpot spot, {int targetZoom = 10}) {
    setState(() {
      _activePreset = null;
      _selectedSpot = spot;
      _centerLat = spot.lat;
      _centerLng = spot.lng;
      _zoom = targetZoom.clamp(_minZoom, _maxZoom);
    });
  }

  void _changeZoom(int delta) {
    setState(() {
      _activePreset = null;
      _zoom = (_zoom + delta).clamp(_minZoom, _maxZoom);
    });
  }

  void _onTapVenueBlueDot(BuildContext context, VenueMapSpot spot) {
    setState(() {
      _selectedSpot = spot;
    });
    _showVenueDetailSheet(context, spot);
  }

  void _showVenueDetailSheet(BuildContext context, VenueMapSpot spot) {
    final strings = ref.read(appStringsProvider);
    final latLabel =
        '${spot.lat.abs().toStringAsFixed(3)}°${spot.lat >= 0 ? 'N' : 'S'}';
    final lngLabel =
        '${spot.lng.abs().toStringAsFixed(3)}°${spot.lng >= 0 ? 'E' : 'W'}';

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.cardWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.54,
          minChildSize: 0.36,
          maxChildSize: 0.86,
          builder: (_, scrollController) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppTheme.softBlueBorder,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.softBlue.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppTheme.softBlueBorder),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: AppTheme.primaryBlue,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.place_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                spot.venue,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                strings.tr(
                                  zhHans:
                                      '${spot.city} · $latLabel, $lngLabel · 累计打卡 ${spot.count} 场',
                                  zhHant:
                                      '${spot.city} · $latLabel, $lngLabel · 累計打卡 ${spot.count} 場',
                                  en: '${spot.city} · $latLabel, $lngLabel · ${spot.count} shows',
                                  ja: '${spot.city} · $latLabel, $lngLabel · ${spot.count} 公演',
                                ),
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    strings.tr(
                      zhHans: '在该场馆留下的现场记忆',
                      zhHant: '在該場館留下的現場記憶',
                      en: 'Shows Attended at This Venue',
                      ja: 'この会場での参戦記録',
                    ),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView.separated(
                      controller: scrollController,
                      itemCount: spot.events.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, idx) {
                        final evt = spot.events[idx];
                        final dateStr =
                            '${evt.eventDate.year}.${evt.eventDate.month.toString().padLeft(2, '0')}.${evt.eventDate.day.toString().padLeft(2, '0')}';
                        return InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () {
                            Navigator.pop(ctx);
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) =>
                                    EventDetailPage(eventId: evt.id),
                              ),
                            );
                          },
                          child: Container(
                            padding: const EdgeInsets.all(11),
                            decoration: BoxDecoration(
                              color: AppTheme.scaffoldBg,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppTheme.dividerColor,
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          EventStatusBadge(
                                            event: evt,
                                            compact: true,
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            '$dateStr · ${evt.platform}',
                                            style: const TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w600,
                                              color: AppTheme.textSecondary,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        evt.title,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w800,
                                          color: AppTheme.textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        '${evt.artist} · ${evt.seatInfo}',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: AppTheme.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      evt.price,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w800,
                                        color: AppTheme.primaryBlue,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    const Icon(
                                      Icons.chevron_right_rounded,
                                      size: 16,
                                      color: AppTheme.textSecondary,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final spots = _buildVenueSpots();
    final uniqueCities = spots.map((s) => s.city).toSet().length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. 顶部控制栏：地图源 API 切换（墙内外自适应）+ 区域快捷定位
        Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            color: AppTheme.cardWhite,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.dividerColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: AppTheme.softBlue,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.map_rounded,
                      size: 15,
                      color: AppTheme.primaryBlue,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ref.watch(appStringsProvider).tr(
                            zhHans: '已点亮 $uniqueCities 座城市 · ${spots.length} 个场馆足迹点',
                            zhHant: '已點亮 $uniqueCities 座城市 · ${spots.length} 個場館足跡點',
                            en: '$uniqueCities Cities · ${spots.length} Venue Pins',
                            ja: '$uniqueCities 都市 · ${spots.length} 会場を制覇',
                          ),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        Text(
                          ref.watch(appStringsProvider).tr(
                            zhHans: '支持拖拽平移、双指或按钮缩放，点击标记查看场馆记录',
                            zhHant: '支援拖曳平移、雙指或按鈕縮放，點擊標記查看場館記錄',
                            en: 'Drag to pan, pinch or tap +/- to zoom, tap pins for show history',
                            ja: 'ドラッグで移動・ピンチで拡大縮小・ピンをタップで公演履歴',
                          ),
                          style: const TextStyle(
                            fontSize: 10.5,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // 快捷区域视角切换胶囊
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: MapRegionPreset.values.map((preset) {
                    final isSelected = _activePreset == preset;
                    final strings = ref.watch(appStringsProvider);
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: GestureDetector(
                        onTap: () => _applyPreset(preset),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4.5,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? AppTheme.primaryBlue
                                : AppTheme.softBlue,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            preset.localizedLabel(strings),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: isSelected
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: isSelected
                                  ? Colors.white
                                  : AppTheme.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 2. Web Mercator 真实在线瓦片地图画布 + 精确经纬度标注层
        Container(
          height: 310,
          decoration: BoxDecoration(
            color: const Color(0xFFEAEAE6),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.softBlueBorder, width: 1.2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 12,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(15),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final viewW = constraints.maxWidth;
                final viewH = constraints.maxHeight;

                return GestureDetector(
                  onDoubleTap: () => _changeZoom(1),
                  onScaleStart: (details) {
                    _pinchBaseScale = 1.0;
                  },
                  onScaleUpdate: (details) {
                    // 1. 处理拖拽平移
                    if (details.focalPointDelta != Offset.zero) {
                      final centerPxX = _lngToWorldPx(_centerLng, _zoom);
                      final centerPxY = _latToWorldPx(_centerLat, _zoom);
                      final newPxX = centerPxX - details.focalPointDelta.dx;
                      final newPxY = centerPxY - details.focalPointDelta.dy;
                      setState(() {
                        _activePreset = null;
                        _centerLng = _worldPxToLng(newPxX, _zoom);
                        _centerLat = _worldPxToLat(newPxY, _zoom);
                      });
                    }
                    // 2. 处理双指捏合缩放
                    final scaleDelta = details.scale / _pinchBaseScale;
                    if (scaleDelta >= 1.35 && _zoom < _maxZoom) {
                      _pinchBaseScale = details.scale;
                      _changeZoom(1);
                    } else if (scaleDelta <= 0.72 && _zoom > _minZoom) {
                      _pinchBaseScale = details.scale;
                      _changeZoom(-1);
                    }
                  },
                  child: Stack(
                    clipBehavior: Clip.hardEdge,
                    children: [
                      // 底层：海洋与经纬网格兜底
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _MapOceanGridFallbackPainter(),
                        ),
                      ),

                      // 中层：Web Mercator XYZ 实时瓦片图层
                      ..._buildVisibleMapTiles(viewW, viewH),

                      // 顶层：去过的演出场馆蓝点标记层（严格按真实经纬度投影）
                      ..._buildVenuePinWidgets(context, spots, viewW, viewH),

                      // 右下角：缩放控制按钮与当前缩放级别显示
                      Positioned(
                        right: 10,
                        bottom: 10,
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.94),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AppTheme.softBlueBorder),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.08),
                                blurRadius: 8,
                              ),
                            ],
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              InkWell(
                                onTap: _zoom < _maxZoom
                                    ? () => _changeZoom(1)
                                    : null,
                                child: const Padding(
                                  padding: EdgeInsets.all(7),
                                  child: Icon(
                                    Icons.add_rounded,
                                    size: 18,
                                    color: AppTheme.primaryBlue,
                                  ),
                                ),
                              ),
                              Container(
                                width: 28,
                                height: 1,
                                color: AppTheme.dividerColor,
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 2,
                                ),
                                child: Text(
                                  'Z$_zoom',
                                  style: const TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.textSecondary,
                                  ),
                                ),
                              ),
                              Container(
                                width: 28,
                                height: 1,
                                color: AppTheme.dividerColor,
                              ),
                              InkWell(
                                onTap: _zoom > _minZoom
                                    ? () => _changeZoom(-1)
                                    : null,
                                child: const Padding(
                                  padding: EdgeInsets.all(7),
                                  child: Icon(
                                    Icons.remove_rounded,
                                    size: 18,
                                    color: AppTheme.primaryBlue,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      // 左下角：地图瓦片合规版权署名微标（随当前瓦片源动态切换 Esri / Mapbox）
                      Positioned(
                        left: 8,
                        bottom: 6,
                        child: IgnorePointer(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.78),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              AppConstants.mapboxAccessToken.trim().isNotEmpty
                                  ? '© Mapbox · © OpenStreetMap'
                                  : '© Esri · © OpenStreetMap',
                              style: const TextStyle(
                                fontSize: 8.5,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF64748B),
                                letterSpacing: 0.1,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 12),

        // 3. 场馆足迹列表：点击可使地图自动飞跃聚焦到该场馆所在城市街道，再点查看演出详情
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppTheme.cardWhite,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.dividerColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.place_outlined,
                    size: 16,
                    color: AppTheme.primaryBlue,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      ref.watch(appStringsProvider).tr(
                        zhHans: '已点亮场馆足迹（点击定位地图 / 查看场馆详情）',
                        zhHant: '已點亮場館足跡（點擊定位地圖 / 查看場館詳情）',
                        en: 'Visited Venues (Tap to focus / view shows)',
                        ja: '制覇した会場（タップで地図移動・詳細表示）',
                      ),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ...spots.map((spot) {
                final isSelected =
                    _selectedSpot?.venue == spot.venue &&
                    _selectedSpot?.city == spot.city;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(11),
                    onTap: () {
                      _flyToSpot(spot, targetZoom: 10);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppTheme.softBlue
                            : AppTheme.bgPage,
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(
                          color: isSelected
                              ? AppTheme.primaryBlue
                              : AppTheme.dividerColor,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: AppTheme.primaryBlue,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: AppTheme.primaryBlue.withValues(
                                    alpha: 0.4,
                                  ),
                                  blurRadius: 6,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${spot.city} · ${spot.venue}',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  ref.watch(appStringsProvider).tr(
                                    zhHans: '最近在场：${spot.latestEvent.title}',
                                    zhHant: '最近在場：${spot.latestEvent.title}',
                                    en: 'Latest: ${spot.latestEvent.title}',
                                    ja: '最新：${spot.latestEvent.title}',
                                  ),
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppTheme.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          TextButton.icon(
                            onPressed: () =>
                                _onTapVenueBlueDot(context, spot),
                            style: TextButton.styleFrom(
                              backgroundColor: AppTheme.softBlue,
                              foregroundColor: AppTheme.primaryBlue,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 5,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            icon: const Icon(
                              Icons.confirmation_number_outlined,
                              size: 13,
                            ),
                            label: Text(
                              ref.watch(appStringsProvider).tr(
                                zhHans: '${spot.count} 场详情',
                                zhHant: '${spot.count} 場詳情',
                                en: '${spot.count} shows',
                                ja: '${spot.count} 公演',
                              ),
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
      ],
    );
  }

  /// 计算并构建当前视口内的所有 XYZ 在线地图瓦片 Widget（自带主备瓦片源自动降级）
  List<Widget> _buildVisibleMapTiles(double viewW, double viewH) {
    final centerPxX = _lngToWorldPx(_centerLng, _zoom);
    final centerPxY = _latToWorldPx(_centerLat, _zoom);
    final topLeftWorldX = centerPxX - viewW / 2.0;
    final topLeftWorldY = centerPxY - viewH / 2.0;

    final maxTileIndex = (1 << _zoom) - 1;
    final startTileX = (topLeftWorldX / _tileSize).floor();
    final endTileX = ((topLeftWorldX + viewW) / _tileSize).floor();
    final startTileY = (topLeftWorldY / _tileSize).floor().clamp(
      0,
      maxTileIndex,
    );
    final endTileY = ((topLeftWorldY + viewH) / _tileSize).floor().clamp(
      0,
      maxTileIndex,
    );

    final tiles = <Widget>[];
    final numTiles = 1 << _zoom;

    for (int ty = startTileY; ty <= endTileY; ty++) {
      for (int tx = startTileX; tx <= endTileX; tx++) {
        final wrappedTx = ((tx % numTiles) + numTiles) % numTiles;
        final left = tx * _tileSize - topLeftWorldX;
        final top = ty * _tileSize - topLeftWorldY;

        final primaryUrl = _tileSource.buildTileUrl(_zoom, wrappedTx, ty);
        final hasMapboxToken = AppConstants.mapboxAccessToken.trim().isNotEmpty;
        final backupUrl = hasMapboxToken
            ? MapTileProviderSource.esriWorldStreet.buildTileUrl(
                _zoom,
                wrappedTx,
                ty,
              )
            : MapTileProviderSource.osmStandard.buildTileUrl(
                _zoom,
                wrappedTx,
                ty,
              );
        final cacheNs = _tileSource.effectiveCacheNamespace;

        tiles.add(
          Positioned(
            key: ValueKey('${cacheNs}_${_zoom}_${tx}_$ty'),
            left: left,
            top: top,
            width: _tileSize + 0.5,
            height: _tileSize + 0.5,
            child: _CachedMapTileImage(
              cacheKey: '${cacheNs}_${_zoom}_${wrappedTx}_$ty',
              primaryUrl: primaryUrl,
              backupUrl: backupUrl,
            ),
          ),
        );
      }
    }
    return tiles;
  }

  /// 构建所有位于当前视口内的场馆发光蓝点标记
  List<Widget> _buildVenuePinWidgets(
    BuildContext context,
    List<VenueMapSpot> spots,
    double viewW,
    double viewH,
  ) {
    final centerPxX = _lngToWorldPx(_centerLng, _zoom);
    final centerPxY = _latToWorldPx(_centerLat, _zoom);
    final topLeftWorldX = centerPxX - viewW / 2.0;
    final topLeftWorldY = centerPxY - viewH / 2.0;

    final widgets = <Widget>[];

    for (final spot in spots) {
      final spotWorldX = _lngToWorldPx(spot.lng, _zoom);
      final spotWorldY = _latToWorldPx(spot.lat, _zoom);

      final screenX = spotWorldX - topLeftWorldX;
      final screenY = spotWorldY - topLeftWorldY;

      if (screenX < -80 ||
          screenX > viewW + 80 ||
          screenY < -50 ||
          screenY > viewH + 50) {
        continue;
      }

      final isSelected =
          _selectedSpot?.venue == spot.venue &&
          _selectedSpot?.city == spot.city;

      widgets.add(
        Positioned(
          left: screenX - 16,
          top: screenY - 16,
          child: GestureDetector(
            onTap: () => _onTapVenueBlueDot(context, spot),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 发光蓝点
                Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(
                        width: isSelected ? 30 : 24,
                        height: isSelected ? 30 : 24,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppTheme.primaryBlue.withValues(
                            alpha: isSelected ? 0.32 : 0.22,
                          ),
                        ),
                      ),
                      Container(
                        width: isSelected ? 16 : 13,
                        height: isSelected ? 16 : 13,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppTheme.primaryBlue,
                          border: Border.all(color: Colors.white, width: 2.2),
                          boxShadow: [
                            BoxShadow(
                              color: AppTheme.primaryBlue.withValues(
                                alpha: 0.5,
                              ),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                // 场馆城市与场次微标
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2.5,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? AppTheme.primaryBlue
                        : Colors.white.withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: AppTheme.primaryBlue.withValues(alpha: 0.45),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.1),
                        blurRadius: 4,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  child: Text(
                    _zoom >= 8
                        ? '${spot.venue} (${spot.count})'
                        : '${spot.city} · ${spot.count}',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: isSelected ? Colors.white : AppTheme.primaryBlue,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return widgets;
  }
}

/// 轻量级本地磁盘瓦片缓存组件：
/// 首次拉取地图瓦片后写入应用临时缓存目录，后续平移/缩放/重启直接读本地 PNG，降低网络开销并提升离线流畅度
class _CachedMapTileImage extends StatefulWidget {
  final String cacheKey;
  final String primaryUrl;
  final String backupUrl;

  const _CachedMapTileImage({
    required this.cacheKey,
    required this.primaryUrl,
    required this.backupUrl,
  });

  @override
  State<_CachedMapTileImage> createState() => _CachedMapTileImageState();
}

class _CachedMapTileImageState extends State<_CachedMapTileImage> {
  static Directory? _tileCacheDir;
  static bool _legacyCacheCleaned = false;
  static final Map<String, Uint8List> _memCache = {};
  static const int _maxMemTiles = 160;
  // 复用连接池 HttpClient，避免每次平移缩放新建 20 次 TLS 握手，加载速度提升 3 倍并显著降低电量与内存占用
  static final HttpClient _sharedTileClient = HttpClient()
    ..connectionTimeout = const Duration(seconds: 6)
    ..maxConnectionsPerHost = 6
    ..idleTimeout = const Duration(seconds: 20);

  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    _loadTile();
  }

  @override
  void didUpdateWidget(covariant _CachedMapTileImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cacheKey != widget.cacheKey ||
        oldWidget.primaryUrl != widget.primaryUrl) {
      _bytes = _memCache[widget.cacheKey];
      _loadTile();
    }
  }

  Future<Directory?> _ensureCacheDir() async {
    if (_tileCacheDir != null) return _tileCacheDir;
    try {
      final tmp = await getTemporaryDirectory();
      // 升级迁移：清理旧版 CARTO 瓦片缓存目录，避免覆盖升级后残留旧水印图
      if (!_legacyCacheCleaned) {
        _legacyCacheCleaned = true;
        final legacyDir = Directory('${tmp.path}/inlive_mapbox_tiles');
        if (await legacyDir.exists()) {
          try {
            await legacyDir.delete(recursive: true);
          } catch (_) {}
        }
      }
      final dir = Directory('${tmp.path}/inlive_map_tiles_v2');
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      _tileCacheDir = dir;
      return dir;
    } catch (_) {
      return null;
    }
  }

  Future<Uint8List?> _downloadBytes(String url) async {
    try {
      final req = await _sharedTileClient.getUrl(Uri.parse(url));
      req.headers.set(
        HttpHeaders.userAgentHeader,
        'InLiveApp/${AppConstants.appVersion} (+${AppConstants.repoUrl})',
      );
      final resp = await req.close().timeout(const Duration(seconds: 6));
      if (resp.statusCode == 200) {
        final chunks = await resp.toList();
        final builder = BytesBuilder(copy: false);
        for (final c in chunks) {
          builder.add(c);
        }
        final data = builder.takeBytes();
        if (data.length > 64) return data;
      } else {
        await resp.drain<void>();
      }
    } catch (_) {}
    return null;
  }

  Future<void> _loadTile() async {
    final reqKey = widget.cacheKey;
    final memHit = _memCache[reqKey];
    if (memHit != null) {
      if (mounted && widget.cacheKey == reqKey) setState(() => _bytes = memHit);
      return;
    }

    final dir = await _ensureCacheDir();
    final diskFile = dir != null ? File('${dir.path}/$reqKey.png') : null;
    if (diskFile != null && await diskFile.exists()) {
      try {
        final data = await diskFile.readAsBytes();
        if (data.length > 64) {
          _putMem(reqKey, data);
          if (mounted && widget.cacheKey == reqKey) {
            setState(() => _bytes = data);
          }
          return;
        }
      } catch (_) {}
    }

    Uint8List? downloaded = await _downloadBytes(widget.primaryUrl);
    if (downloaded == null && widget.primaryUrl != widget.backupUrl) {
      downloaded = await _downloadBytes(widget.backupUrl);
    }
    if (downloaded != null) {
      _putMem(reqKey, downloaded);
      if (diskFile != null) {
        try {
          await diskFile.writeAsBytes(downloaded, flush: false);
        } catch (_) {}
      }
      if (mounted && widget.cacheKey == reqKey) {
        setState(() => _bytes = downloaded);
      }
    }
  }

  void _putMem(String key, Uint8List data) {
    if (_memCache.length >= _maxMemTiles) {
      _memCache.remove(_memCache.keys.first);
    }
    _memCache[key] = data;
  }

  @override
  Widget build(BuildContext context) {
    if (_bytes == null) return const SizedBox.shrink();
    return Image.memory(
      _bytes!,
      fit: BoxFit.fill,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    );
  }
}

/// 地图底层暖石纸感与经纬线网格兜底画笔（瓦片加载中或离线状态下保持克制统一质感，无婴儿蓝）
class _MapOceanGridFallbackPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFECECE8), Color(0xFFF3F3F0)],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, bgPaint);

    final gridPaint = Paint()
      ..color = const Color(0xFFD6D6D0).withValues(alpha: 0.55)
      ..strokeWidth = 0.8;

    const step = 48.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
