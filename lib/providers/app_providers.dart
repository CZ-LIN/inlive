import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/live_event.dart';
import '../services/currency_service.dart';
import '../services/local_backup_service.dart';
import '../services/webdav_sync_service.dart';

/// 主页 6 大视图模式
/// - timeline: 经典紧凑时间轴
/// - posterWall: 三列演出海报墙
/// - ticketStubs: 仿真纪念票根夹
/// - byArtist: 按演出艺人/乐队组合归档
/// - waterfall: 双列紧凑卡片
/// - worldMap: 全球/亚太场馆足迹地图
enum EventViewMode {
  timeline('时间轴'),
  posterWall('海报'),
  ticketStubs('纪念票根'),
  byArtist('艺人/组合'),
  waterfall('双列'),
  worldMap('足迹地图');

  final String label;
  const EventViewMode(this.label);
}

final eventViewModeProvider = StateProvider<EventViewMode>(
  (ref) => EventViewMode.timeline,
);

/// 演出状态筛选枚举：全部 / 已开演 / 待开演 / 待开票
enum EventStatusFilter {
  all('全部'),
  attended('已开演'),
  upcoming('待开演'),
  pendingTicket('待开票');

  final String label;
  const EventStatusFilter(this.label);
}

final eventStatusFilterProvider = StateProvider<EventStatusFilter>(
  (ref) => EventStatusFilter.all,
);

/// 演出排序方式枚举
enum EventSortOrder {
  dateDesc,
  dateAsc,
  priceDesc,
  ratingDesc,
}

final eventSortOrderProvider = StateProvider<EventSortOrder>(
  (ref) => EventSortOrder.dateDesc,
);

/// 首页实时搜索关键词
final eventSearchQueryProvider = StateProvider<String>((ref) => '');

/// 底部导航栏当前选中 Tab 索引 (0: 票根列表, 1: 观演统计, 2: 同步与设置)
final bottomNavIndexProvider = StateProvider<int>((ref) => 0);

/// 主页购票平台筛选条件 (null 表示全部平台)
final platformFilterProvider = StateProvider<String?>((ref) => null);

/// 演出记录列表状态管理（本地优先存储 + WebDAV 双向同步）
class LiveEventsNotifier extends StateNotifier<List<LiveEvent>> {
  final Ref _ref;

  LiveEventsNotifier(this._ref) : super(const []) {
    _initFromLocalStorage();
  }

  /// 启动时从本地存储加载演出记录；首次安装默认为空列表
  Future<void> _initFromLocalStorage() async {
    final cached = await LocalBackupService.loadEventsFromLocal();
    if (cached != null) {
      final sorted = [...cached]
        ..sort((a, b) => b.eventDate.compareTo(a.eventDate));
      state = sorted;
    } else {
      await LocalBackupService.saveEventsToLocal(const []);
    }
  }

  /// 可选：当用户主动点击空态页“加载示例票根体验”时，写入 3 场跨国示例记录
  Future<void> loadSampleEvents() async {
    final ts = DateTime.now().millisecondsSinceEpoch;
    final samples = _buildOptionalSampleEvents(ts);
    final updated = [...samples, ...state]
      ..sort((a, b) => b.eventDate.compareTo(a.eventDate));
    state = updated;
    await LocalBackupService.saveEventsToLocal(updated);
    _scheduleWebDavSync();
  }

  /// 由 WebDAV 同步完成后直接应用合并结果（不再次触发自动同步循环）
  Future<void> applySyncedEvents(
    List<LiveEvent> events, {
    Map<String, DateTime>? tombstones,
  }) async {
    final sorted = [...events]
      ..sort((a, b) => b.eventDate.compareTo(a.eventDate));
    state = sorted;
    await LocalBackupService.saveEventsToLocal(sorted);
    if (tombstones != null) {
      await LocalBackupService.saveDeletedTombstones(tombstones);
    }
  }

  /// 全量替换本地演出列表并持久化到本地
  Future<void> setEvents(List<LiveEvent> events) async {
    final sorted = [...events]
      ..sort((a, b) => b.eventDate.compareTo(a.eventDate));
    state = sorted;
    await LocalBackupService.saveEventsToLocal(sorted);
    _scheduleWebDavSync();
  }

  /// 新增演出记录：立即写入本地并触发 WebDAV 防抖同步
  Future<void> addEvent(LiveEvent event) async {
    final stamped = event.copyWith(updatedAt: DateTime.now());
    final updated = [
      stamped,
      ...state.where((e) => e.id != stamped.id),
    ]..sort((a, b) => b.eventDate.compareTo(a.eventDate));
    state = updated;
    await LocalBackupService.saveEventsToLocal(updated);
    await _removeTombstone(stamped.id);
    _scheduleWebDavSync();
  }

  /// 编辑更新演出记录：立即更新本地并触发 WebDAV 防抖同步
  Future<void> updateEvent(LiveEvent event) async {
    final stamped = event.copyWith(updatedAt: DateTime.now());
    final exists = state.any((e) => e.id == stamped.id);
    final updated = [
      for (final e in state)
        if (e.id == stamped.id) stamped else e,
      if (!exists) stamped,
    ]..sort((a, b) => b.eventDate.compareTo(a.eventDate));
    state = updated;
    await LocalBackupService.saveEventsToLocal(updated);
    await _removeTombstone(stamped.id);
    _scheduleWebDavSync();
  }

  /// 删除演出记录：写入删除墓碑表以支持多设备 WebDAV 同步删除
  Future<void> removeEvent(String id) async {
    final updated = state.where((e) => e.id != id).toList();
    state = updated;
    await LocalBackupService.saveEventsToLocal(updated);
    final tombstones = await LocalBackupService.loadDeletedTombstones();
    tombstones[id] = DateTime.now().toUtc();
    await LocalBackupService.saveDeletedTombstones(tombstones);
    _scheduleWebDavSync();
  }

  /// 清空本机所有演出记录
  Future<void> clearAllLocalEvents() async {
    state = const [];
    await LocalBackupService.clearAllLocalEvents();
  }

  /// 从 JSON 字符串导入本地备份（自动持久化并触发 WebDAV 同步）
  Future<LocalImportResult> importLocalBackup({
    required String rawJson,
    required bool overwriteAll,
  }) async {
    final result = LocalBackupService.importFromJsonString(
      rawJson: rawJson,
      currentEvents: state,
      overwriteAll: overwriteAll,
    );
    if (!result.success) return result;

    state = result.events;
    await LocalBackupService.saveEventsToLocal(result.events);

    // 清除已被重新导入记录的旧删除墓碑
    final tombstones = await LocalBackupService.loadDeletedTombstones();
    bool tombstoneChanged = false;
    for (final ev in result.events) {
      if (tombstones.remove(ev.id) != null) {
        tombstoneChanged = true;
      }
    }
    if (tombstoneChanged) {
      await LocalBackupService.saveDeletedTombstones(tombstones);
    }

    _scheduleWebDavSync();
    return result;
  }

  Future<void> _removeTombstone(String id) async {
    final tombstones = await LocalBackupService.loadDeletedTombstones();
    if (tombstones.remove(id) != null) {
      await LocalBackupService.saveDeletedTombstones(tombstones);
    }
  }

  void _scheduleWebDavSync() {
    _ref.read(webDavSyncProvider.notifier).scheduleAutoSync();
  }
}

final liveEventsProvider =
    StateNotifierProvider<LiveEventsNotifier, List<LiveEvent>>((ref) {
      return LiveEventsNotifier(ref);
    });

/// 根据【搜索词】+【演出状态】+【购票平台】三重筛选，并按【排序方式】排序后的演出列表
final filteredLiveEventsProvider = Provider<List<LiveEvent>>((ref) {
  final events = ref.watch(liveEventsProvider);
  final statusFilter = ref.watch(eventStatusFilterProvider);
  final platform = ref.watch(platformFilterProvider);
  final rawQuery = ref.watch(eventSearchQueryProvider).trim().toLowerCase();
  final sortOrder = ref.watch(eventSortOrderProvider);
  final fxState = ref.watch(currencyServiceProvider);

  final filtered = events.where((e) {
    // 1. 状态过滤
    if (statusFilter != EventStatusFilter.all) {
      final st = e.effectiveStatus;
      if (statusFilter == EventStatusFilter.attended &&
          st != EventTicketStatus.attended) {
        return false;
      }
      if (statusFilter == EventStatusFilter.upcoming &&
          st != EventTicketStatus.upcoming) {
        return false;
      }
      if (statusFilter == EventStatusFilter.pendingTicket &&
          st != EventTicketStatus.pendingTicket) {
        return false;
      }
    }
    // 2. 平台过滤
    if (platform != null && platform.isNotEmpty && e.platform != platform) {
      return false;
    }
    // 3. 关键词搜索（标题、艺人、场馆、城市、座位、感想、歌单）
    if (rawQuery.isNotEmpty) {
      final haystack = [
        e.title,
        e.artist,
        e.venue,
        e.city,
        e.seatInfo,
        e.notes,
        e.platform,
        ...e.setlist,
      ].join(' ').toLowerCase();
      if (!haystack.contains(rawQuery)) return false;
    }
    return true;
  }).toList();

  switch (sortOrder) {
    case EventSortOrder.dateDesc:
      filtered.sort((a, b) => b.eventDate.compareTo(a.eventDate));
    case EventSortOrder.dateAsc:
      filtered.sort((a, b) => a.eventDate.compareTo(b.eventDate));
    case EventSortOrder.priceDesc:
      filtered.sort((a, b) {
        final pa = CurrencyService.convertAmount(
          amount: a.priceAmount,
          fromCurrency: a.currency,
          toBaseCurrency: fxState.baseCurrency,
          effectiveRatesFromCny: fxState.effectiveRatesFromCny,
        );
        final pb = CurrencyService.convertAmount(
          amount: b.priceAmount,
          fromCurrency: b.currency,
          toBaseCurrency: fxState.baseCurrency,
          effectiveRatesFromCny: fxState.effectiveRatesFromCny,
        );
        return pb.compareTo(pa);
      });
    case EventSortOrder.ratingDesc:
      filtered.sort((a, b) {
        final cmp = b.rating.compareTo(a.rating);
        return cmp != 0 ? cmp : b.eventDate.compareTo(a.eventDate);
      });
  }
  return filtered;
});

/// 顶部观演数据统计看板模型
class LiveStats {
  final int totalCount; // 总场次
  final int attendedCount; // 已开演场次
  final int upcomingCount; // 待开演场次
  final int pendingTicketCount; // 待开票场次
  final String baseCurrency; // 当前统计基准货币
  final double totalSpentInBase; // 按基准货币折合的总花费
  final String formattedTotalSpent; // 带符号格式化的总花费字符串
  final String topVenue; // 常去场馆名称
  final int topVenueCount; // 常去场馆打卡次数
  final int totalCities; // 解锁城市数

  double get totalSpentCny => totalSpentInBase;

  const LiveStats({
    required this.totalCount,
    required this.attendedCount,
    required this.upcomingCount,
    required this.pendingTicketCount,
    required this.baseCurrency,
    required this.totalSpentInBase,
    required this.formattedTotalSpent,
    required this.topVenue,
    required this.topVenueCount,
    required this.totalCities,
  });
}

/// 顶部观演数据统计 Provider（自动联动用户选择的基准货币）
final liveStatsProvider = Provider<LiveStats>((ref) {
  final events = ref.watch(liveEventsProvider);
  final fxState = ref.watch(currencyServiceProvider);
  final baseCurrency = fxState.baseCurrency;

  if (events.isEmpty) {
    return LiveStats(
      totalCount: 0,
      attendedCount: 0,
      upcomingCount: 0,
      pendingTicketCount: 0,
      baseCurrency: baseCurrency,
      totalSpentInBase: 0,
      formattedTotalSpent: CurrencyService.formatCurrency(0, baseCurrency),
      topVenue: '—',
      topVenueCount: 0,
      totalCities: 0,
    );
  }

  final summary = CurrencyService.summarizeEvents(
    events: events,
    baseCurrency: baseCurrency,
    effectiveRatesFromCny: fxState.effectiveRatesFromCny,
  );

  final Map<String, int> venueCounter = {};
  final Set<String> citySet = {};
  int attended = 0;
  int upcoming = 0;
  int pendingTicket = 0;

  for (final event in events) {
    final st = event.effectiveStatus;
    if (st == EventTicketStatus.attended) {
      attended++;
    } else if (st == EventTicketStatus.upcoming) {
      upcoming++;
    } else {
      pendingTicket++;
    }

    final venueKey = event.venue.trim();
    if (venueKey.isNotEmpty) {
      venueCounter[venueKey] = (venueCounter[venueKey] ?? 0) + 1;
    }
    if (event.city.trim().isNotEmpty) {
      citySet.add(event.city.trim());
    }
  }

  String topVenue = '—';
  int topVenueCount = 0;
  venueCounter.forEach((venue, count) {
    if (count > topVenueCount) {
      topVenue = venue;
      topVenueCount = count;
    }
  });

  return LiveStats(
    totalCount: events.length,
    attendedCount: attended,
    upcomingCount: upcoming,
    pendingTicketCount: pendingTicket,
    baseCurrency: baseCurrency,
    totalSpentInBase: summary.totalInBase,
    formattedTotalSpent: summary.formattedTotalInBase,
    topVenue: topVenue,
    topVenueCount: topVenueCount,
    totalCities: citySet.length,
  );
});

/// 可选的演示数据工厂（仅当用户主动点击空态页“体验示例票根”时生成）
List<LiveEvent> _buildOptionalSampleEvents(int ts) => [
  LiveEvent(
    id: 'evt_sample_${ts}_1',
    userId: 'local_device',
    title: 'YOASOBI ASIA TOUR — Tokyo Dome',
    artist: 'YOASOBI',
    venue: 'Tokyo Dome',
    city: 'Tokyo',
    eventDate: DateTime(2026, 8, 22, 18, 30),
    priceAmount: 12500.0,
    currency: 'JPY',
    seatInfo: 'Arena B3 Block · #42',
    platform: 'eplus',
    ticketStatus: 'attended',
    rating: 5.0,
    notes: 'Incredible atmosphere across 50,000 fans singing along.',
    setlist: const ['Seventeen', 'Shukufuku', 'Kaibutsu', 'Idol', 'Gunjou'],
  ),
  LiveEvent(
    id: 'evt_sample_${ts}_2',
    userId: 'local_device',
    title: 'Fujii Kaze Live — O2 Arena London',
    artist: 'Fujii Kaze',
    venue: 'The O2 Arena',
    city: 'London',
    eventDate: DateTime(2026, 12, 19, 19, 30),
    priceAmount: 95.0,
    currency: 'GBP',
    seatInfo: 'Floor Standing · Gate B',
    platform: 'Ticketmaster',
    ticketStatus: 'upcoming',
    rating: 5.0,
    notes: 'Countdown to London live night!',
    setlist: const ['Matsuri', 'Shinunoga E-Wa', 'Kirari', 'Michi Teyu Ku'],
  ),
  LiveEvent(
    id: 'evt_sample_${ts}_3',
    userId: 'local_device',
    title: 'No Party For Cao Dong — Taipei Arena',
    artist: '草东没有派对',
    venue: '台北小巨蛋',
    city: '台北',
    eventDate: DateTime(2025, 11, 16, 19, 30),
    priceAmount: 3200.0,
    currency: 'TWD',
    seatInfo: '紫2B区 5排 12号',
    platform: 'KKTIX',
    ticketStatus: 'attended',
    rating: 5.0,
    notes: 'Unforgettable live energy from the very first guitar riff.',
    setlist: const ['大风吹', '烂泥', '山海', '但'],
  ),
];
