import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/l10n/app_localizations.dart';
import '../core/theme/app_theme.dart';
import '../models/live_event.dart';
import '../providers/app_providers.dart';
import '../services/currency_service.dart';

/// 艺人统计项模型
class ArtistStatItem {
  final String name;
  final int count;
  final double totalSpentInBase;

  const ArtistStatItem({
    required this.name,
    required this.count,
    required this.totalSpentInBase,
  });
}

/// 场馆统计项模型
class VenueStatItem {
  final String venue;
  final String city;
  final int count;

  const VenueStatItem({
    required this.venue,
    required this.city,
    required this.count,
  });
}

/// 观演数据统计看板与足迹地图模块
class StatsFootprintPage extends ConsumerStatefulWidget {
  final bool embeddedInHome;

  const StatsFootprintPage({super.key, this.embeddedInHome = false});

  @override
  ConsumerState<StatsFootprintPage> createState() => _StatsFootprintPageState();
}

class _StatsFootprintPageState extends ConsumerState<StatsFootprintPage> {
  /// null 表示【全部生涯】，非 null 表示按指定年份筛选（如 2026、2025）
  int? _selectedYear;

  /// 月度柱状图指标切换：false = 月度场次，true = 月度花费
  bool _showMonthlySpendChart = false;

  /// 仅提取当前有观演记录的年份（按年份倒序排列，无记录的年份不在筛选处出现）
  List<int> _extractAvailableYears(List<LiveEvent> allEvents) {
    final yearSet = <int>{};
    for (final e in allEvents) {
      yearSet.add(e.eventDate.year);
    }
    final sorted = yearSet.toList()..sort((a, b) => b.compareTo(a));
    return sorted;
  }

  /// 拆分拼盘/联合演出的艺人名称（支持 / , ， 、 × & 分隔）
  static List<String> splitArtists(String rawArtist) {
    if (rawArtist.trim().isEmpty) return const [];
    return rawArtist
        .split(RegExp(r'[/,，、×&]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }

  /// 点击【生成观演报告卡片】
  Future<void> _onTapGenerateReportPoster({
    required List<LiveEvent> scopedEvents,
    required MultiCurrencySummary currencySummary,
    required List<ArtistStatItem> topArtists,
    required List<VenueStatItem> topVenues,
    required Map<String, List<LiveEvent>> cityMap,
  }) async {
    final strings = ref.read(appStringsProvider);

    if (scopedEvents.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            strings.tr(
              zhHans: '当前筛选范围内暂无演出记录，快去添加一场吧！',
              zhHant: '目前篩選範圍內暫無演出記錄，快去新增一場吧！',
              en: 'No shows in this range yet. Add your first live!',
              ja: '対象期間のライブ記録がまだありません。',
            ),
          ),
        ),
      );
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (_) => _AnnualReportPosterDialog(
        scopeTitle: _selectedYear == null
            ? strings.tr(
                zhHans: '全部生涯观演报告',
                zhHant: '全部生涯觀演報告',
                en: 'All-Time Live Report',
                ja: '通算ライブレポート',
              )
            : strings.tr(
                zhHans: '$_selectedYear 年度观演报告',
                zhHant: '$_selectedYear 年度觀演報告',
                en: '$_selectedYear Live Wrap',
                ja: '$_selectedYear 年間ライブレポート',
              ),
        totalEvents: scopedEvents.length,
        currencySummary: currencySummary,
        topArtists: topArtists.take(3).toList(),
        topVenues: topVenues.take(3).toList(),
        cities: cityMap.keys.toList(),
      ),
    );
  }

  /// 点击城市胶囊弹出该城市观演明细抽屉
  void _showCityEventsBottomSheet(
    BuildContext context,
    String city,
    List<LiveEvent> cityEvents,
  ) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.cardWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFCBD5E1),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppTheme.softBlue,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.location_city_rounded,
                        color: AppTheme.primaryBlue,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      ref.read(appStringsProvider).tr(
                        zhHans: '$city · 观演足迹（共 ${cityEvents.length} 场）',
                        zhHant: '$city · 觀演足跡（共 ${cityEvents.length} 場）',
                        en: '$city · ${cityEvents.length} Shows',
                        ja: '$city · ${cityEvents.length} 公演',
                      ),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: cityEvents.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, idx) {
                      final ev = cityEvents[idx];
                      final dateStr =
                          '${ev.eventDate.year}.${ev.eventDate.month.toString().padLeft(2, '0')}.${ev.eventDate.day.toString().padLeft(2, '0')}';
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          ev.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        subtitle: Text(
                          '$dateStr · ${ev.venue} · ${ev.artist}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                        trailing: Text(
                          ev.price,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                            color: AppTheme.primaryBlue,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// 弹出汇率微调与多源实时汇率 API 同步弹窗
  Future<void> _showExchangeRateSettingsDialog(
    BuildContext context,
    CurrencyState fxState,
  ) async {
    final controllers = <String, TextEditingController>{};
    final effective = fxState.effectiveRatesFromCny;
    for (final meta in CurrencyService.supportedCurrencies) {
      if (meta.code == 'CNY') continue;
      final rate = effective[meta.code] ?? 1.0;
      controllers[meta.code] = TextEditingController(
        text: rate.toStringAsFixed(meta.code == 'JPY' ? 2 : 3),
      );
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        bool isApiRefreshing = false;
        String? statusBanner;

        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final latestFx = ref.read(currencyServiceProvider);
            final lastSyncStr = latestFx.lastUpdatedAt != null
                ? '${latestFx.lastUpdatedAt!.month.toString().padLeft(2, '0')}-${latestFx.lastUpdatedAt!.day.toString().padLeft(2, '0')} '
                      '${latestFx.lastUpdatedAt!.hour.toString().padLeft(2, '0')}:${latestFx.lastUpdatedAt!.minute.toString().padLeft(2, '0')}'
                : '尚未在线同步';

            return AlertDialog(
              backgroundColor: AppTheme.cardWhite,
              surfaceTintColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              title: const Row(
                children: [
                  Icon(
                    Icons.currency_exchange_rounded,
                    color: AppTheme.primaryBlue,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '多币种实时汇率 API 与微调',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 顶部实时汇率 API 同步卡片
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.softBlue.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppTheme.softBlueBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.cloud_sync_rounded,
                                size: 16,
                                color: AppTheme.primaryBlue,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  latestFx.apiSourceName != null
                                      ? 'API 源：${latestFx.apiSourceName} ($lastSyncStr)'
                                      : '支持从全球实时汇率 API 自动更新 ($lastSyncStr)',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.primaryBlue,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (statusBanner != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              statusBanner!,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                          ],
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.tonalIcon(
                              onPressed: isApiRefreshing
                                  ? null
                                  : () async {
                                      setModalState(() {
                                        isApiRefreshing = true;
                                        statusBanner = '正在请求多源实时汇率 API...';
                                      });
                                      await ref
                                          .read(
                                            currencyServiceProvider.notifier,
                                          )
                                          .resetCustomRates();
                                      final ok = await ref
                                          .read(
                                            currencyServiceProvider.notifier,
                                          )
                                          .refreshOnlineRates();
                                      final updatedFx = ref.read(
                                        currencyServiceProvider,
                                      );
                                      final newEffective =
                                          updatedFx.effectiveRatesFromCny;
                                      controllers.forEach((code, ctrl) {
                                        final r = newEffective[code] ?? 1.0;
                                        ctrl.text = r.toStringAsFixed(
                                          code == 'JPY' ? 2 : 3,
                                        );
                                      });
                                      if (ctx.mounted) {
                                        setModalState(() {
                                          isApiRefreshing = false;
                                          statusBanner = ok
                                              ? '已成功从实时汇率 API 拉取最新汇率！'
                                              : '当前网络离线，已恢复内置标准汇率';
                                        });
                                      }
                                    },
                              style: FilledButton.styleFrom(
                                backgroundColor: AppTheme.primaryBlue,
                                foregroundColor: Colors.white,
                                visualDensity: VisualDensity.compact,
                              ),
                              icon: isApiRefreshing
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(Icons.sync_rounded, size: 16),
                              label: Text(
                                isApiRefreshing
                                    ? '正在同步实时汇率...'
                                    : '立即从 API 拉取最新实时汇率',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      '各币种兑换比率（1 CNY 兑换目标外币，支持手动微调）：',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    ...controllers.entries.map((entry) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: TextField(
                          controller: entry.value,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            labelText: '1 CNY ≈ ? ${entry.key}',
                            isDense: true,
                            suffixText: entry.key,
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('关闭'),
                ),
                FilledButton(
                  onPressed: () async {
                    final custom = <String, double>{};
                    controllers.forEach((code, ctrl) {
                      final val = double.tryParse(ctrl.text.trim());
                      if (val != null && val > 0) {
                        custom[code] = val;
                      }
                    });
                    await ref
                        .read(currencyServiceProvider.notifier)
                        .saveCustomRates(custom);
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('保存汇率'),
                ),
              ],
            );
          },
        );
      },
    );
    Future<void>.delayed(const Duration(milliseconds: 300), () {
      for (final c in controllers.values) {
        c.dispose();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final allEvents = ref.watch(liveEventsProvider);
    final fxState = ref.watch(currencyServiceProvider);

    final availableYears = _extractAvailableYears(allEvents);
    final effectiveSelectedYear =
        (_selectedYear != null && availableYears.contains(_selectedYear))
        ? _selectedYear
        : null;
    final scopedEvents = effectiveSelectedYear == null
        ? allEvents
        : allEvents
              .where((e) => e.eventDate.year == effectiveSelectedYear)
              .toList();

    // 1. 多币种花费计算汇总
    final currencySummary = CurrencyService.summarizeEvents(
      events: scopedEvents,
      baseCurrency: fxState.baseCurrency,
      effectiveRatesFromCny: fxState.effectiveRatesFromCny,
    );

    // 2. 统计独立艺人/乐队与投入金额
    final artistCountMap = <String, int>{};
    final artistSpendMap = <String, double>{};
    for (final ev in scopedEvents) {
      final artists = splitArtists(ev.artist);
      final convertedPrice = CurrencyService.convertAmount(
        amount: ev.priceAmount,
        fromCurrency: ev.currency,
        toBaseCurrency: fxState.baseCurrency,
        effectiveRatesFromCny: fxState.effectiveRatesFromCny,
      );
      for (final a in artists) {
        artistCountMap[a] = (artistCountMap[a] ?? 0) + 1;
        artistSpendMap[a] = (artistSpendMap[a] ?? 0.0) + convertedPrice;
      }
    }
    final topArtists = artistCountMap.entries
        .map(
          (e) => ArtistStatItem(
            name: e.key,
            count: e.value,
            totalSpentInBase: artistSpendMap[e.key] ?? 0.0,
          ),
        )
        .toList()
      ..sort((a, b) {
        final cmp = b.count.compareTo(a.count);
        if (cmp != 0) return cmp;
        return b.totalSpentInBase.compareTo(a.totalSpentInBase);
      });

    // 3. 统计城市与场馆
    final cityEventsMap = <String, List<LiveEvent>>{};
    final venueCountMap = <String, int>{};
    final venueCityMap = <String, String>{};
    for (final ev in scopedEvents) {
      final c = ev.city.trim();
      final v = ev.venue.trim();
      if (c.isNotEmpty) {
        cityEventsMap.putIfAbsent(c, () => []).add(ev);
      }
      if (v.isNotEmpty) {
        venueCountMap[v] = (venueCountMap[v] ?? 0) + 1;
        venueCityMap[v] = c;
      }
    }
    final sortedCities = cityEventsMap.entries.toList()
      ..sort((a, b) => b.value.length.compareTo(a.value.length));
    final topVenues = venueCountMap.entries
        .map(
          (e) => VenueStatItem(
            venue: e.key,
            city: venueCityMap[e.key] ?? '',
            count: e.value,
          ),
        )
        .toList()
      ..sort((a, b) => b.count.compareTo(a.count));

    // 4. 统计【近一年 (Rolling 12 Months)】或【指定年份 12 个月】的观演场次与折合花费
    final strings = ref.watch(appStringsProvider);
    const enMonths = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    String formatMonthLabel(int m) => strings.lang == ResolvedLanguage.en
        ? enMonths[(m - 1).clamp(0, 11)]
        : '$m月';

    final monthlyCounts = List<int>.filled(12, 0);
    final monthlySpends = List<double>.filled(12, 0.0);
    final monthLabels = <String>[];

    if (effectiveSelectedYear != null) {
      for (int m = 1; m <= 12; m++) {
        monthLabels.add(formatMonthLabel(m));
      }
      for (final ev in scopedEvents) {
        final mIdx = (ev.eventDate.month - 1).clamp(0, 11);
        monthlyCounts[mIdx]++;
        monthlySpends[mIdx] += CurrencyService.convertAmount(
          amount: ev.priceAmount,
          fromCurrency: ev.currency,
          toBaseCurrency: fxState.baseCurrency,
          effectiveRatesFromCny: fxState.effectiveRatesFromCny,
        );
      }
    } else {
      // 近一年滚动 12 个月窗口（以最新一场演出月份或当前月份为基准往前推 11 个月）
      DateTime anchor = DateTime.now();
      for (final ev in scopedEvents) {
        if (ev.eventDate.isAfter(anchor)) {
          anchor = ev.eventDate;
        }
      }
      final endMonth = DateTime(anchor.year, anchor.month);
      final buckets = <DateTime>[];
      for (int i = 11; i >= 0; i--) {
        buckets.add(DateTime(endMonth.year, endMonth.month - i));
      }
      for (final b in buckets) {
        monthLabels.add(formatMonthLabel(b.month));
      }
      for (final ev in scopedEvents) {
        for (int i = 0; i < 12; i++) {
          if (ev.eventDate.year == buckets[i].year &&
              ev.eventDate.month == buckets[i].month) {
            monthlyCounts[i]++;
            monthlySpends[i] += CurrencyService.convertAmount(
              amount: ev.priceAmount,
              fromCurrency: ev.currency,
              toBaseCurrency: fxState.baseCurrency,
              effectiveRatesFromCny: fxState.effectiveRatesFromCny,
            );
            break;
          }
        }
      }
    }

    // 5. 统计购票平台占比
    final platformCountMap = <String, int>{};
    for (final ev in scopedEvents) {
      platformCountMap[ev.platform] = (platformCountMap[ev.platform] ?? 0) + 1;
    }
    final sortedPlatforms = platformCountMap.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final bodyContent = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 顶部工具栏：年份筛选 Tab + 基准货币切换 + 导出观演报告按钮
        _buildTopControlHeader(
          availableYears: availableYears,
          fxState: fxState,
          scopedEvents: scopedEvents,
          currencySummary: currencySummary,
          topArtists: topArtists,
          topVenues: topVenues,
          cityMap: cityEventsMap,
        ),

        Expanded(
          child: scopedEvents.isEmpty
              ? _buildEmptyState()
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
                  children: [
                    // ==================== 板块 1：核心指标四宫格 ====================
                    _buildBentoMetricsGrid(
                      totalEvents: scopedEvents.length,
                      currencySummary: currencySummary,
                      uniqueArtistCount: artistCountMap.length,
                      uniqueCityCount: cityEventsMap.length,
                      uniqueVenueCount: venueCountMap.length,
                    ),
                    const SizedBox(height: 12),

                    // 双维度账单卡片（折合总花费 + 原币种分类明细）
                    _buildMultiCurrencyBreakdownCard(
                      currencySummary: currencySummary,
                      fxState: fxState,
                    ),
                    const SizedBox(height: 16),

                    // ==================== 板块 2~4：近一年趋势图、足迹榜、本命艺人榜 ====================
                    _buildDeepAnalyticsSection(
                      baseCurrency: fxState.baseCurrency,
                      monthlyCounts: monthlyCounts,
                      monthlySpends: monthlySpends,
                      monthLabels: monthLabels,
                      sortedPlatforms: sortedPlatforms,
                      totalEvents: scopedEvents.length,
                      sortedCities: sortedCities,
                      topVenues: topVenues,
                      topArtists: topArtists,
                    ),
                  ],
                ),
        ),
      ],
    );

    if (widget.embeddedInHome) {
      return bodyContent;
    }

    return Scaffold(
      appBar: AppBar(title: const Text('观演统计与足迹')),
      body: bodyContent,
    );
  }

  /// 顶部控制栏：【全部生涯 / 年份筛选】+【基准货币切换】+【生成观演报告卡片】
  Widget _buildTopControlHeader({
    required List<int> availableYears,
    required CurrencyState fxState,
    required List<LiveEvent> scopedEvents,
    required MultiCurrencySummary currencySummary,
    required List<ArtistStatItem> topArtists,
    required List<VenueStatItem> topVenues,
    required Map<String, List<LiveEvent>> cityMap,
  }) {
    final strings = ref.watch(appStringsProvider);
    final effectiveSelectedYear =
        (_selectedYear != null && availableYears.contains(_selectedYear))
        ? _selectedYear
        : null;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: const BoxDecoration(
        color: AppTheme.cardWhite,
        border: Border(bottom: BorderSide(color: AppTheme.dividerColor)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 第一行：生涯/年份 Tab 切换 + 右侧生成报告按钮
          Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _YearScopeChip(
                        label: strings.tr(
                          zhHans: '全部生涯',
                          zhHant: '全部生涯',
                          en: 'All Time',
                          ja: '全期間',
                        ),
                        selected: effectiveSelectedYear == null,
                        onTap: () => setState(() => _selectedYear = null),
                      ),
                      const SizedBox(width: 8),
                      ...availableYears.map((yr) {
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: _YearScopeChip(
                            label: strings.lang == ResolvedLanguage.en
                                ? '$yr'
                                : '$yr 年',
                            selected: effectiveSelectedYear == yr,
                            onTap: () => setState(() => _selectedYear = yr),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonalIcon(
                onPressed: () => _onTapGenerateReportPoster(
                  scopedEvents: scopedEvents,
                  currencySummary: currencySummary,
                  topArtists: topArtists,
                  topVenues: topVenues,
                  cityMap: cityMap,
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.softBlue,
                  foregroundColor: AppTheme.primaryBlue,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  visualDensity: VisualDensity.compact,
                ),
                icon: const Icon(Icons.ios_share_rounded, size: 16),
                label: Text(
                  strings.tr(
                    zhHans: '生成观演报告',
                    zhHant: '產生觀演報告',
                    en: 'Export Report',
                    ja: 'レポート作成',
                  ),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // 第二行：基准货币一键切换 + 汇率微调入口
          Row(
            children: [
              const Icon(
                Icons.currency_exchange_rounded,
                size: 15,
                color: AppTheme.textSecondary,
              ),
              const SizedBox(width: 6),
              Text(
                strings.tr(
                  zhHans: '基准货币：',
                  zhHant: '基準貨幣：',
                  en: 'Currency:',
                  ja: '基準通貨：',
                ),
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: CurrencyService.primaryBaseCurrencies.map((code) {
                      final isSelected = fxState.baseCurrency == code;
                      final sym = CurrencyService.symbolFor(code);
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: InkWell(
                          onTap: () => ref
                              .read(currencyServiceProvider.notifier)
                              .setBaseCurrency(code),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? AppTheme.primaryBlue
                                  : const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '$code ($sym)',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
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
              ),
              InkWell(
                onTap: () => _showExchangeRateSettingsDialog(context, fxState),
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.tune_rounded,
                        size: 14,
                        color: AppTheme.primaryBlue,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        fxState.isUsingCustomRates ? '自定汇率' : '汇率设置',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppTheme.primaryBlue,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 板块 1：核心指标四宫格（Bento Grid 风格，统一克制墨炭/石板色系，零高饱和亮蓝）
  Widget _buildBentoMetricsGrid({
    required int totalEvents,
    required MultiCurrencySummary currencySummary,
    required int uniqueArtistCount,
    required int uniqueCityCount,
    required int uniqueVenueCount,
  }) {
    final strings = ref.watch(appStringsProvider);
    return Column(
      children: [
        Row(
          children: [
            // 1. 总观演场次
            Expanded(
              child: _BentoMetricTile(
                icon: Icons.confirmation_number_rounded,
                title: strings.tr(
                  zhHans: '总观演场次',
                  zhHant: '總觀演場次',
                  en: 'Total Shows',
                  ja: '総参戦数',
                ),
                mainValue: '$totalEvents',
                unit: strings.tr(zhHans: '场', zhHant: '場', en: '', ja: '回'),
                subtitle: _selectedYear == null
                    ? strings.tr(
                        zhHans: '累计现场打卡记录',
                        zhHant: '累計現場打卡記錄',
                        en: 'All-time live archive',
                        ja: '通算ライブ記録',
                      )
                    : strings.tr(
                        zhHans: '$_selectedYear 年度观演场次',
                        zhHant: '$_selectedYear 年度觀演場次',
                        en: 'Shows in $_selectedYear',
                        ja: '$_selectedYear 年の参戦数',
                      ),
                accentColor: AppTheme.primaryBlue,
              ),
            ),
            const SizedBox(width: 12),
            // 2. 折合总票价（含单场最高与场均）
            Expanded(
              child: _BentoMetricTile(
                icon: Icons.payments_rounded,
                title:
                    '${strings.totalSpentLabel} (${currencySummary.baseCurrency})',
                mainValue: currencySummary.formattedTotalInBase,
                unit: '',
                subtitle: strings.tr(
                  zhHans:
                      '最高 ${currencySummary.formattedMaxSingleInBase} · 场均 ${currencySummary.formattedAverageInBase}',
                  zhHant:
                      '最高 ${currencySummary.formattedMaxSingleInBase} · 場均 ${currencySummary.formattedAverageInBase}',
                  en: 'Max ${currencySummary.formattedMaxSingleInBase} · Avg ${currencySummary.formattedAverageInBase}',
                  ja: '最高 ${currencySummary.formattedMaxSingleInBase} · 平均 ${currencySummary.formattedAverageInBase}',
                ),
                accentColor: const Color(0xFF3F3F46),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            // 3. 累计解锁艺人/乐队
            Expanded(
              child: _BentoMetricTile(
                icon: Icons.mic_external_on_rounded,
                title: strings.tr(
                  zhHans: '累计解锁艺人/乐队',
                  zhHant: '累計解鎖藝人/樂團',
                  en: 'Unique Artists',
                  ja: '観たアーティスト',
                ),
                mainValue: '$uniqueArtistCount',
                unit: strings.tr(zhHans: '组', zhHant: '組', en: '', ja: '組'),
                subtitle: strings.tr(
                  zhHans: '自动拆分拼盘与联合阵容',
                  zhHant: '自動拆分拼盤與聯合陣容',
                  en: 'Auto-split multi-artist bills',
                  ja: '対バン・フェスも自動集計',
                ),
                accentColor: const Color(0xFF52525B),
              ),
            ),
            const SizedBox(width: 12),
            // 4. 点亮城市与场馆
            Expanded(
              child: _BentoMetricTile(
                icon: Icons.stadium_rounded,
                title: strings.tr(
                  zhHans: '点亮城市与场馆',
                  zhHant: '點亮城市與場館',
                  en: 'Cities & Venues',
                  ja: '都市・会場数',
                ),
                mainValue: '$uniqueCityCount',
                unit: strings.tr(
                  zhHans: '城 · $uniqueVenueCount 馆',
                  zhHant: '城 · $uniqueVenueCount 館',
                  en: 'cities',
                  ja: '都市',
                ),
                subtitle: strings.tr(
                  zhHans: '$uniqueCityCount 座城市 · $uniqueVenueCount 个场馆',
                  zhHant: '$uniqueCityCount 座城市 · $uniqueVenueCount 個場館',
                  en: '$uniqueCityCount cities · $uniqueVenueCount venues',
                  ja: '$uniqueCityCount 都市 · $uniqueVenueCount 会場',
                ),
                accentColor: const Color(0xFF0F766E),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// 多币种双维度账单展示卡片（折合总花费 + 各原币种分类明细）
  Widget _buildMultiCurrencyBreakdownCard({
    required MultiCurrencySummary currencySummary,
    required CurrencyState fxState,
  }) {
    final strings = ref.watch(appStringsProvider);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      decoration: BoxDecoration(
        color: AppTheme.cardWhite,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            strings.tr(
              zhHans:
                  '原币种明细 · 折合 ${currencySummary.baseCurrency} ${currencySummary.formattedTotalInBase}',
              zhHant:
                  '原幣種明細 · 折合 ${currencySummary.baseCurrency} ${currencySummary.formattedTotalInBase}',
              en: 'By Currency · Total ${currencySummary.baseCurrency} ${currencySummary.formattedTotalInBase}',
              ja: '通貨別内訳 · 換算計 ${currencySummary.baseCurrency} ${currencySummary.formattedTotalInBase}',
            ),
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            currencySummary.formattedBreakdownText,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  /// 深度图表与排行榜区域
  Widget _buildDeepAnalyticsSection({
    required String baseCurrency,
    required List<int> monthlyCounts,
    required List<double> monthlySpends,
    required List<String> monthLabels,
    required List<MapEntry<String, int>> sortedPlatforms,
    required int totalEvents,
    required List<MapEntry<String, List<LiveEvent>>> sortedCities,
    required List<VenueStatItem> topVenues,
    required List<ArtistStatItem> topArtists,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 板块 2：近一年观演频次与花费趋势柱状图 + 购票平台占比
        _buildTrendAndPlatformSection(
          baseCurrency: baseCurrency,
          monthlyCounts: monthlyCounts,
          monthlySpends: monthlySpends,
          monthLabels: monthLabels,
          sortedPlatforms: sortedPlatforms,
          totalEvents: totalEvents,
        ),
        const SizedBox(height: 16),

        // 板块 3：城市足迹胶囊墙 + 常去场馆 Top 5 排行榜
        _buildFootprintAndVenuesSection(
          sortedCities: sortedCities,
          topVenues: topVenues,
          totalEvents: totalEvents,
        ),
        const SizedBox(height: 16),

        // 板块 4：本命艺人/乐队 Top 5 榜
        _buildTopArtistsSection(
          topArtists: topArtists,
          baseCurrency: baseCurrency,
        ),
      ],
    );
  }

  /// 板块 2：近一年观演频次与消费趋势柱状图 + 购票平台占比条（完整显示全部文字）
  Widget _buildTrendAndPlatformSection({
    required String baseCurrency,
    required List<int> monthlyCounts,
    required List<double> monthlySpends,
    required List<String> monthLabels,
    required List<MapEntry<String, int>> sortedPlatforms,
    required int totalEvents,
  }) {
    int peakCountMonthIndex = 0;
    int maxCount = 0;
    int peakSpendMonthIndex = 0;
    double maxSpend = 0.0;

    for (int i = 0; i < 12; i++) {
      if (monthlyCounts[i] > maxCount) {
        maxCount = monthlyCounts[i];
        peakCountMonthIndex = i;
      }
      if (monthlySpends[i] > maxSpend) {
        maxSpend = monthlySpends[i];
        peakSpendMonthIndex = i;
      }
    }

    final activePeakIndex = _showMonthlySpendChart
        ? peakSpendMonthIndex
        : peakCountMonthIndex;
    final peakCountLabel = monthLabels[peakCountMonthIndex];
    final peakSpendLabel = monthLabels[peakSpendMonthIndex];

    final strings = ref.watch(appStringsProvider);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.cardWhite,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  _selectedYear == null
                      ? strings.tr(
                          zhHans: '近一年观演频次与消费趋势',
                          zhHant: '近一年觀演頻次與消費趨勢',
                          en: '12-Month Activity & Spend Trend',
                          ja: '直近1年の参戦数・支出推移',
                        )
                      : strings.tr(
                          zhHans: '$_selectedYear 年观演频次与消费趋势',
                          zhHant: '$_selectedYear 年觀演頻次與消費趨勢',
                          en: '$_selectedYear Monthly Trend',
                          ja: '$_selectedYear 年の月別推移',
                        ),
                  softWrap: true,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // 自定义稳定分段切换器
              Container(
                padding: const EdgeInsets.all(2.5),
                decoration: BoxDecoration(
                  color: AppTheme.softBlue,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.softBlueBorder),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _TrendModeOptionButton(
                      label: strings.tr(
                        zhHans: '场次',
                        zhHant: '場次',
                        en: 'Shows',
                        ja: '回数',
                      ),
                      icon: Icons.confirmation_number_outlined,
                      selected: !_showMonthlySpendChart,
                      onTap: () {
                        if (_showMonthlySpendChart) {
                          setState(() => _showMonthlySpendChart = false);
                        }
                      },
                    ),
                    const SizedBox(width: 2),
                    _TrendModeOptionButton(
                      label: strings.tr(
                        zhHans: '花费',
                        zhHant: '花費',
                        en: 'Spend',
                        ja: '支出',
                      ),
                      icon: Icons.payments_outlined,
                      selected: _showMonthlySpendChart,
                      onTap: () {
                        if (!_showMonthlySpendChart) {
                          setState(() => _showMonthlySpendChart = true);
                        }
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (maxCount > 0) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 1.5),
                  child: Icon(
                    Icons.trending_up_rounded,
                    size: 15,
                    color: AppTheme.primaryBlue,
                  ),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    _showMonthlySpendChart
                        ? strings.tr(
                            zhHans:
                                '消费峰值月：$peakSpendLabel（累计投入 ${CurrencyService.formatCurrency(maxSpend, baseCurrency)}）',
                            zhHant:
                                '消費峰值月：$peakSpendLabel（累計投入 ${CurrencyService.formatCurrency(maxSpend, baseCurrency)}）',
                            en: 'Peak spend: $peakSpendLabel (${CurrencyService.formatCurrency(maxSpend, baseCurrency)})',
                            ja: '最大支出月：$peakSpendLabel（${CurrencyService.formatCurrency(maxSpend, baseCurrency)}）',
                          )
                        : strings.tr(
                            zhHans: '观演峰值月：$peakCountLabel（累计观演 $maxCount 场）',
                            zhHant: '觀演峰值月：$peakCountLabel（累計觀演 $maxCount 場）',
                            en: 'Most active: $peakCountLabel ($maxCount shows)',
                            ja: '最多参戦月：$peakCountLabel（$maxCount 公演）',
                          ),
                    softWrap: true,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.primaryBlue,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          SizedBox(
            height: 170,
            width: double.infinity,
            child: CustomPaint(
              painter: _MonthlyTrendBarChartPainter(
                values: _showMonthlySpendChart
                    ? List<double>.from(monthlySpends)
                    : monthlyCounts.map((e) => e.toDouble()).toList(),
                monthLabels: monthLabels,
                isCurrency: _showMonthlySpendChart,
                currencySymbol: CurrencyService.symbolFor(baseCurrency),
                peakIndex: activePeakIndex,
              ),
            ),
          ),
          const SizedBox(height: 18),
          const Divider(height: 1),
          const SizedBox(height: 14),
          Row(
            children: [
              const Icon(
                Icons.local_activity_outlined,
                size: 16,
                color: AppTheme.primaryBlue,
              ),
              const SizedBox(width: 6),
              Text(
                strings.tr(
                  zhHans: '购票平台来源占比',
                  zhHant: '購票平台來源佔比',
                  en: 'Platforms Breakdown',
                  ja: 'プレイガイド別内訳',
                ),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...sortedPlatforms.map((entry) {
            final ratio = totalEvents == 0 ? 0.0 : entry.value / totalEvents;
            final pct = (ratio * 100).toStringAsFixed(0);
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        strings.platformLabel(entry.key),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      Text(
                        '${entry.value} ($pct%)',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: ratio,
                      minHeight: 6,
                      backgroundColor: AppTheme.softBlue,
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        AppTheme.primaryBlue,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  /// 板块 3：常去城市胶囊墙与场馆 Top 5 排行榜
  Widget _buildFootprintAndVenuesSection({
    required List<MapEntry<String, List<LiveEvent>>> sortedCities,
    required List<VenueStatItem> topVenues,
    required int totalEvents,
  }) {
    final strings = ref.watch(appStringsProvider);
    final top5Venues = topVenues.take(5).toList();
    final maxVenueCount = top5Venues.isEmpty ? 1 : top5Venues.first.count;

    return Container(
      padding: const EdgeInsets.all(16),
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
              Text(
                strings.tr(
                  zhHans: '去过的城市',
                  zhHant: '去過的城市',
                  en: 'Cities Visited',
                  ja: '遠征した都市',
                ),
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
              const Spacer(),
              Text(
                strings.tr(
                  zhHans: '点击查看明细',
                  zhHant: '點擊查看明細',
                  en: 'Tap for details',
                  ja: 'タップで詳細',
                ),
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppTheme.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: sortedCities.map((entry) {
              return ActionChip(
                backgroundColor: AppTheme.softBlue,
                side: const BorderSide(color: AppTheme.softBlueBorder),
                label: Text(
                  '${entry.key} · ${entry.value.length}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimary,
                  ),
                ),
                onPressed: () => _showCityEventsBottomSheet(
                  context,
                  entry.key,
                  entry.value,
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 18),
          const Divider(height: 1),
          const SizedBox(height: 14),
          Text(
            strings.tr(
              zhHans: '常去场馆',
              zhHant: '常去場館',
              en: 'Top Venues',
              ja: 'よく行く会場',
            ),
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          ...top5Venues.asMap().entries.map((entry) {
            final rank = entry.key + 1;
            final item = entry.value;
            final ratio = item.count / maxVenueCount;
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      SizedBox(
                        width: 20,
                        child: Text(
                          '$rank',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: rank <= 3
                                ? AppTheme.textPrimary
                                : AppTheme.textSecondary,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          '${item.venue}${item.city.isNotEmpty ? ' · ${item.city}' : ''}',
                          softWrap: true,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        strings.tr(
                          zhHans: '${item.count} 场',
                          zhHant: '${item.count} 場',
                          en: '${item.count}×',
                          ja: '${item.count} 回',
                        ),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: ratio,
                      minHeight: 4,
                      backgroundColor: AppTheme.softBlue,
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        AppTheme.primaryBlue,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  /// 板块 4：常看艺人榜（Top 5 艺人及累计票价投入）
  Widget _buildTopArtistsSection({
    required List<ArtistStatItem> topArtists,
    required String baseCurrency,
  }) {
    final strings = ref.watch(appStringsProvider);
    final top5 = topArtists.take(5).toList();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.cardWhite,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            strings.tr(
              zhHans: '常看艺人',
              zhHant: '常看藝人',
              en: 'Top Artists',
              ja: 'よく観たアーティスト',
            ),
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          ...top5.asMap().entries.map((entry) {
            final rank = entry.key + 1;
            final artist = entry.value;
            final spentStr = CurrencyService.formatCurrency(
              artist.totalSpentInBase,
              baseCurrency,
            );
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppTheme.bgPage,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 22,
                    child: Text(
                      '$rank',
                      style: TextStyle(
                        color: rank <= 3
                            ? AppTheme.textPrimary
                            : AppTheme.textSecondary,
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          artist.name,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          strings.tr(
                            zhHans: '累计票面 $spentStr',
                            zhHant: '累計票面 $spentStr',
                            en: 'Total spent $spentStr',
                            ja: '累計 $spentStr',
                          ),
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    strings.tr(
                      zhHans: '${artist.count} 场',
                      zhHant: '${artist.count} 場',
                      en: '${artist.count}×',
                      ja: '${artist.count} 回',
                    ),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  /// 空数据状态优雅占位提示（Empty State）
  Widget _buildEmptyState() {
    final strings = ref.watch(appStringsProvider);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: const BoxDecoration(
                color: AppTheme.softBlue,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.bar_chart_rounded,
                size: 44,
                color: AppTheme.primaryBlue,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              _selectedYear == null
                  ? strings.tr(
                      zhHans: '还没有任何观演记录',
                      zhHant: '還沒有任何觀演記錄',
                      en: 'No Live Records Yet',
                      ja: 'ライブ記録がまだありません',
                    )
                  : strings.tr(
                      zhHans: '$_selectedYear 年暂无观演记录',
                      zhHant: '$_selectedYear 年暫無觀演記錄',
                      en: 'No shows recorded in $_selectedYear',
                      ja: '$_selectedYear 年の記録はありません',
                    ),
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              strings.tr(
                zhHans: '记录你的第一场演出后，这里将自动生成多币种账单、城市足迹与常看艺人排行',
                zhHant: '記錄你的第一場演出後，這裡將自動產生多幣種帳單、城市足跡與常看藝人排行',
                en: 'Log your first live show to see multi-currency analytics, city footprints, and top artists.',
                ja: '最初のライブを記録すると、多通貨集計・遠征マップ・よく行く会場が自動生成されます。',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _YearScopeChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _YearScopeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AppTheme.primaryBlue : AppTheme.softBlue,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : AppTheme.textSecondary,
          ),
        ),
      ),
    );
  }
}

/// 月度趋势图【场次 / 花费】切换胶囊按钮
class _TrendModeOptionButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _TrendModeOptionButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? AppTheme.primaryBlue : Colors.transparent,
          borderRadius: BorderRadius.circular(7.5),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 12.5,
              color: selected ? Colors.white : AppTheme.textSecondary,
            ),
            const SizedBox(width: 3.5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? Colors.white : AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bento Grid 单个指标卡片（去彩虹色块与图标堆砌，采用干净的纸感档案排版）
class _BentoMetricTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String mainValue;
  final String unit;
  final String subtitle;
  final Color accentColor;

  const _BentoMetricTile({
    required this.icon,
    required this.title,
    required this.mainValue,
    required this.unit,
    required this.subtitle,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.cardWhite,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            softWrap: true,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 4,
            children: [
              Text(
                mainValue,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textPrimary,
                  letterSpacing: -0.4,
                ),
              ),
              if (unit.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2.5),
                  child: Text(
                    unit,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            subtitle,
            softWrap: true,
            style: const TextStyle(
              fontSize: 10.5,
              color: AppTheme.textSecondary,
              height: 1.25,
            ),
          ),
        ],
      ),
    );
  }
}

/// 近一年 / 12 个月观演场次与花费柱状图 CustomPainter
class _MonthlyTrendBarChartPainter extends CustomPainter {
  final List<double> values;
  final List<String> monthLabels;
  final bool isCurrency;
  final String currencySymbol;
  final int peakIndex;

  _MonthlyTrendBarChartPainter({
    required this.values,
    required this.monthLabels,
    required this.isCurrency,
    required this.currencySymbol,
    required this.peakIndex,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const double bottomLabelHeight = 24.0;
    const double topValueHeight = 20.0;
    final double chartHeight =
        size.height - bottomLabelHeight - topValueHeight;

    double maxVal = 0;
    for (final v in values) {
      if (v > maxVal) maxVal = v;
    }
    if (maxVal <= 0) maxVal = 1.0;

    // 绘制横向虚线参考网格
    final gridPaint = Paint()
      ..color = const Color(0xFFE2E8F0)
      ..strokeWidth = 1.0;
    for (int i = 0; i <= 3; i++) {
      final y = topValueHeight + chartHeight * (i / 3);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final double slotWidth = size.width / 12;
    final double barWidth = (slotWidth * 0.52).clamp(8.0, 22.0);

    for (int i = 0; i < 12; i++) {
      final val = values[i];
      final ratio = (val / maxVal).clamp(0.0, 1.0);
      final barHeight = val > 0 ? (ratio * chartHeight).clamp(6.0, chartHeight) : 3.0;

      final centerX = slotWidth * i + slotWidth / 2;
      final topY = topValueHeight + chartHeight - barHeight;
      final rect = RRect.fromRectAndCorners(
        Rect.fromLTWH(
          centerX - barWidth / 2,
          topY,
          barWidth,
          barHeight,
        ),
        topLeft: const Radius.circular(5),
        topRight: const Radius.circular(5),
      );

      final isPeak = val > 0 && i == peakIndex;
      final barPaint = Paint()
        ..color = val == 0
            ? AppTheme.softBlue
            : (isPeak ? AppTheme.primaryBlue : const Color(0xFF9CA3AF));

      canvas.drawRRect(rect, barPaint);

      // 柱顶数值标注
      if (val > 0) {
        final labelStr = isCurrency
            ? (val >= 1000
                  ? '${(val / 1000).toStringAsFixed(1)}k'
                  : val.toInt().toString())
            : val.toInt().toString();
        final valPainter = TextPainter(
          text: TextSpan(
            text: labelStr,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: isPeak
                  ? AppTheme.primaryBlue
                  : AppTheme.textSecondary,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        valPainter.paint(
          canvas,
          Offset(centerX - valPainter.width / 2, topY - valPainter.height - 2),
        );
      }

      // 底部月份标签
      final mLabel = i < monthLabels.length ? monthLabels[i] : '${i + 1}月';
      final monthPainter = TextPainter(
        text: TextSpan(
          text: mLabel,
          style: TextStyle(
            fontSize: 10,
            fontWeight: isPeak ? FontWeight.w800 : FontWeight.w500,
            color: isPeak ? AppTheme.primaryBlue : AppTheme.textSecondary,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      monthPainter.paint(
        canvas,
        Offset(
          centerX - monthPainter.width / 2,
          topValueHeight + chartHeight + 6,
        ),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MonthlyTrendBarChartPainter oldDelegate) {
    return oldDelegate.values != values ||
        oldDelegate.isCurrency != isCurrency ||
        oldDelegate.peakIndex != peakIndex;
  }
}

/// 社交分享：黑金/霓虹赛博风格的“我的观演生涯/年度报告”长图弹窗
class _AnnualReportPosterDialog extends StatefulWidget {
  final String scopeTitle;
  final int totalEvents;
  final MultiCurrencySummary currencySummary;
  final List<ArtistStatItem> topArtists;
  final List<VenueStatItem> topVenues;
  final List<String> cities;

  const _AnnualReportPosterDialog({
    required this.scopeTitle,
    required this.totalEvents,
    required this.currencySummary,
    required this.topArtists,
    required this.topVenues,
    required this.cities,
  });

  @override
  State<_AnnualReportPosterDialog> createState() =>
      _AnnualReportPosterDialogState();
}

class _AnnualReportPosterDialogState extends State<_AnnualReportPosterDialog> {
  final GlobalKey _posterKey = GlobalKey();
  bool _isExporting = false;

  Future<Uint8List?> _capturePosterPngBytes() async {
    final boundary =
        _posterKey.currentContext?.findRenderObject()
            as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final image = await boundary.toImage(pixelRatio: 3.0);
    try {
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }

  Future<void> _saveToGallery() async {
    setState(() => _isExporting = true);
    try {
      final hasAccess = await Gal.hasAccess(toAlbum: false);
      if (!hasAccess) {
        final granted = await Gal.requestAccess(toAlbum: false);
        if (!granted) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Gallery permission denied / 未授予相册权限'),
            ),
          );
          return;
        }
      }
      final pngBytes = await _capturePosterPngBytes();
      if (pngBytes == null) return;
      await Gal.putImageBytes(
        pngBytes,
        name: 'inlive_report_${DateTime.now().millisecondsSinceEpoch}',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Report poster saved to gallery! / 观演报告已保存至相册'),
          backgroundColor: AppTheme.primaryBlue,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Save failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _sharePoster() async {
    setState(() => _isExporting = true);
    try {
      final pngBytes = await _capturePosterPngBytes();
      if (pngBytes == null) return;
      final tempDir = await getTemporaryDirectory();
      final file = File(
        '${tempDir.path}/inlive_annual_report_${DateTime.now().millisecondsSinceEpoch}.png',
      );
      await file.writeAsBytes(pngBytes);
      await Share.shareXFiles(
        [XFile(file.path)],
        text: '我的 InLive 观演足迹报告 · 总计在场 ${widget.totalEvents} 场！',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('调用分享失败：$e')),
      );
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 可截图的黑金/霓虹赛博竖版总结海报
          Flexible(
            child: SingleChildScrollView(
              child: RepaintBoundary(
                key: _posterKey,
                child: Container(
                  width: 340,
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color(0xFF141416),
                        Color(0xFF1C1C20),
                        Color(0xFF111113),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: const Color(0xFFD4AF37).withValues(alpha: 0.65),
                      width: 1.5,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFFD4AF37), Color(0xFFF59E0B)],
                              ),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Text(
                              'INLIVE ARCHIVE REPORT',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                color: Colors.black,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ),
                          const Icon(
                            Icons.confirmation_number_rounded,
                            color: Color(0xFFD4AF37),
                            size: 20,
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(
                        widget.scopeTitle,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 16),
                      // 核心数据黑金框
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: const Color(0xFFD4AF37).withValues(alpha: 0.3),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'TOTAL SHOWS',
                                      style: TextStyle(
                                        fontSize: 10,
                                        letterSpacing: 0.6,
                                        color: Colors.white60,
                                      ),
                                    ),
                                    Text(
                                      '${widget.totalEvents}',
                                      style: const TextStyle(
                                        fontSize: 24,
                                        fontWeight: FontWeight.w900,
                                        color: Color(0xFFD4AF37),
                                      ),
                                    ),
                                  ],
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      'TOTAL SPENT (${widget.currencySummary.baseCurrency})',
                                      style: const TextStyle(
                                        fontSize: 10,
                                        letterSpacing: 0.6,
                                        color: Colors.white60,
                                      ),
                                    ),
                                    Text(
                                      widget.currencySummary.formattedTotalInBase,
                                      style: const TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.w900,
                                        color: Color(0xFFE4E4E7),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              widget.currencySummary.formattedBreakdownText,
                              style: const TextStyle(
                                fontSize: 10.5,
                                color: Colors.white70,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      // Top 3 艺人
                      const Text(
                        'TOP ARTISTS',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFD4AF37),
                          letterSpacing: 0.8,
                        ),
                      ),
                      const SizedBox(height: 6),
                      ...widget.topArtists.asMap().entries.map((e) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  '${e.key + 1}. ${e.value.name}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${e.value.count}×',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFFD4AF37),
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                      const SizedBox(height: 12),
                      // Top 3 场馆
                      const Text(
                        'TOP VENUES',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFE4E4E7),
                          letterSpacing: 0.8,
                        ),
                      ),
                      const SizedBox(height: 6),
                      ...widget.topVenues.asMap().entries.map((e) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  '${e.key + 1}. ${e.value.venue}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${e.value.count}×',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFFE4E4E7),
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                      const SizedBox(height: 12),
                      Text(
                        'CITIES · ${widget.cities.join(' · ')}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Colors.white70,
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Divider(color: Colors.white24, height: 1),
                      const SizedBox(height: 10),
                      const Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'InLive · 在场',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFFD4AF37),
                              letterSpacing: 0.5,
                            ),
                          ),
                          Text(
                            'Every Live Moment Counts',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: Colors.white54,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          // 底部操作栏：保存到相册 / 社交分享 / 关闭
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: _isExporting ? null : _saveToGallery,
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: AppTheme.textPrimary,
                ),
                icon: const Icon(Icons.download_rounded, size: 18),
                label: const Text('Save'),
              ),
              const SizedBox(width: 12),
              FilledButton.icon(
                onPressed: _isExporting ? null : _sharePoster,
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.primaryBlue,
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.share_rounded, size: 18),
                label: const Text('Share'),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
