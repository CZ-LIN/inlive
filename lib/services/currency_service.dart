import 'dart:convert';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/live_event.dart';

/// 支持的标准 ISO 货币元数据
class CurrencyMeta {
  final String code; // ISO 代码，如 CNY / JPY / HKD / TWD / USD / EUR / GBP
  final String symbol; // 符号，如 ¥ / JP¥ / HK$ / NT$ / $ / € / £
  final String name; // 中文名

  const CurrencyMeta({
    required this.code,
    required this.symbol,
    required this.name,
  });
}

/// 多币种账单双维度汇总结果
class MultiCurrencySummary {
  final String baseCurrency;
  final double totalInBase;
  final double maxSingleInBase;
  final LiveEvent? maxSingleEvent;
  final double averageInBase;
  final Map<String, double> originalBreakdown;

  const MultiCurrencySummary({
    required this.baseCurrency,
    required this.totalInBase,
    required this.maxSingleInBase,
    this.maxSingleEvent,
    required this.averageInBase,
    required this.originalBreakdown,
  });

  /// 格式化折合总花费（如 "¥18,420.00" 或 "JP¥396,030"）
  String get formattedTotalInBase =>
      CurrencyService.formatCurrency(totalInBase, baseCurrency);

  /// 格式化单场最高票价
  String get formattedMaxSingleInBase =>
      CurrencyService.formatCurrency(maxSingleInBase, baseCurrency);

  /// 格式化场均票价
  String get formattedAverageInBase =>
      CurrencyService.formatCurrency(averageInBase, baseCurrency);

  /// 原币种分类明细文本（如 "CNY ¥6,800 · JPY ¥180,000 · HKD $2,400"）
  String get formattedBreakdownText {
    if (originalBreakdown.isEmpty) return '暂无票价记录';
    final parts = <String>[];
    originalBreakdown.forEach((code, sum) {
      final sym = CurrencyService.symbolFor(code);
      final isZeroDecimal = code == 'JPY' || code == 'TWD' || sum == sum.roundToDouble();
      final fmt = NumberFormat(isZeroDecimal ? '#,##0' : '#,##0.00');
      parts.add('$code $sym${fmt.format(sum)}');
    });
    return parts.join(' · ');
  }
}

/// 汇率状态模型
class CurrencyState {
  final String baseCurrency; // 当前统计基准货币（默认 CNY，可切换 JPY / HKD / USD 等）
  final Map<String, double> ratesFromCny; // 1 CNY 兑换各币种汇率
  final Map<String, double> customOverrides; // 用户手动微调的自定义汇率
  final DateTime? lastUpdatedAt; // 最近一次在线汇率更新时间
  final String? apiSourceName; // 最近一次成功的实时汇率 API 来源名称
  final bool isSyncing; // 是否正在请求在线汇率
  final bool isUsingCustomRates; // 是否存在用户自定义汇率

  const CurrencyState({
    this.baseCurrency = 'CNY',
    required this.ratesFromCny,
    this.customOverrides = const {},
    this.lastUpdatedAt,
    this.apiSourceName,
    this.isSyncing = false,
    this.isUsingCustomRates = false,
  });

  /// 获取合并自定义微调后的有效汇率表 (以 1 CNY 为基准)
  Map<String, double> get effectiveRatesFromCny {
    return {
      ...ratesFromCny,
      ...customOverrides,
      'CNY': 1.0,
    };
  }

  CurrencyState copyWith({
    String? baseCurrency,
    Map<String, double>? ratesFromCny,
    Map<String, double>? customOverrides,
    DateTime? lastUpdatedAt,
    String? apiSourceName,
    bool? isSyncing,
    bool? isUsingCustomRates,
  }) {
    return CurrencyState(
      baseCurrency: baseCurrency ?? this.baseCurrency,
      ratesFromCny: ratesFromCny ?? this.ratesFromCny,
      customOverrides: customOverrides ?? this.customOverrides,
      lastUpdatedAt: lastUpdatedAt ?? this.lastUpdatedAt,
      apiSourceName: apiSourceName ?? this.apiSourceName,
      isSyncing: isSyncing ?? this.isSyncing,
      isUsingCustomRates: isUsingCustomRates ?? this.isUsingCustomRates,
    );
  }
}

/// 多币种花费计算与双模汇率换算引擎（在线 API + 24h 本地缓存 + 离线兜底 + 手动微调）
class CurrencyService extends StateNotifier<CurrencyState> {
  static const String _prefKeyCachedRates = 'inlive_fx_rates_cny_v1';
  static const String _prefKeyCachedTimestamp = 'inlive_fx_rates_ts_v1';
  static const String _prefKeyCustomRates = 'inlive_fx_custom_rates_v1';
  static const String _prefKeyBaseCurrency = 'inlive_fx_base_currency_v1';

  /// 多源免费公开汇率 API 端点（兼顾中国大陆境内直连与全球海外网络）
  static const List<(String, String)> _onlineExchangeApis = [
    ('ExchangeRate-API (v4 CDN)', 'https://api.exchangerate-api.com/v4/latest/CNY'),
    ('Open ER-API (v6)', 'https://open.er-api.com/v6/latest/CNY'),
    (
      'jsDelivr Global FX API',
      'https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@latest/v1/currencies/cny.json',
    ),
    (
      'Cloudflare FX Mirror',
      'https://latest.currency-api.pages.dev/v1/currencies/cny.json',
    ),
  ];

  /// 缓存有效期：24 小时
  static const Duration _cacheTtl = Duration(hours: 24);

  /// 离线兜底默认汇率常量（1 CNY 兑换各目标币种）
  static const Map<String, double> defaultFallbackRatesFromCny = {
    'CNY': 1.0,
    'JPY': 21.5,
    'HKD': 1.09,
    'TWD': 4.5,
    'USD': 0.14,
    'EUR': 0.13,
    'GBP': 0.11,
  };

  /// 支持的全部货币元数据列表
  static const List<CurrencyMeta> supportedCurrencies = [
    CurrencyMeta(code: 'CNY', symbol: '¥', name: '人民币'),
    CurrencyMeta(code: 'JPY', symbol: 'JP¥', name: '日元'),
    CurrencyMeta(code: 'HKD', symbol: 'HK\$', name: '港币'),
    CurrencyMeta(code: 'TWD', symbol: 'NT\$', name: '新台币'),
    CurrencyMeta(code: 'USD', symbol: '\$', name: '美元'),
    CurrencyMeta(code: 'EUR', symbol: '€', name: '欧元'),
    CurrencyMeta(code: 'GBP', symbol: '£', name: '英镑'),
  ];

  /// 统计页顶部快捷切换的基准货币列表
  static const List<String> primaryBaseCurrencies = [
    'USD',
    'JPY',
    'CNY',
    'HKD',
    'TWD',
    'EUR',
    'GBP',
  ];

  final Dio _dio;

  CurrencyService({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 5),
              receiveTimeout: const Duration(seconds: 5),
            ),
          ),
      super(const CurrencyState(ratesFromCny: defaultFallbackRatesFromCny)) {
    _initAndLoadRates();
  }

  /// 根据设备系统地区自动推断首次安装时的默认基准货币（海外默认 USD / JPY / HKD / TWD / EUR / GBP）
  static String detectDefaultBaseCurrency() {
    final locale = ui.PlatformDispatcher.instance.locale;
    final lang = locale.languageCode.toLowerCase();
    final country = (locale.countryCode ?? '').toUpperCase();
    if (country == 'JP' || lang == 'ja') return 'JPY';
    if (country == 'HK' || country == 'MO') return 'HKD';
    if (country == 'TW') return 'TWD';
    if (country == 'GB' || country == 'UK') return 'GBP';
    if (const {
      'DE', 'FR', 'IT', 'ES', 'NL', 'BE', 'AT', 'IE', 'PT', 'FI', 'GR',
    }.contains(country)) {
      return 'EUR';
    }
    if (country == 'CN') return 'CNY';
    return 'USD';
  }

  /// 初始化：读取本地 SharedPreferences 缓存与自定义汇率，若过期则静默拉取在线汇率
  Future<void> _initAndLoadRates() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedBase =
          prefs.getString(_prefKeyBaseCurrency) ?? detectDefaultBaseCurrency();
      final cachedJson = prefs.getString(_prefKeyCachedRates);
      final cachedTsMs = prefs.getInt(_prefKeyCachedTimestamp);
      final customJson = prefs.getString(_prefKeyCustomRates);

      Map<String, double> loadedRates = Map.from(defaultFallbackRatesFromCny);
      DateTime? lastUpdated;

      if (cachedJson != null && cachedJson.isNotEmpty) {
        final decoded = jsonDecode(cachedJson) as Map<String, dynamic>;
        decoded.forEach((k, v) {
          if (v is num) loadedRates[k] = v.toDouble();
        });
      }
      if (cachedTsMs != null) {
        lastUpdated = DateTime.fromMillisecondsSinceEpoch(cachedTsMs);
      }

      Map<String, double> customMap = {};
      if (customJson != null && customJson.isNotEmpty) {
        final decodedCustom = jsonDecode(customJson) as Map<String, dynamic>;
        decodedCustom.forEach((k, v) {
          if (v is num) customMap[k] = v.toDouble();
        });
      }

      state = state.copyWith(
        baseCurrency: savedBase,
        ratesFromCny: loadedRates,
        customOverrides: customMap,
        lastUpdatedAt: lastUpdated,
        isUsingCustomRates: customMap.isNotEmpty,
      );

      // 判断是否超过 24 小时缓存有效期
      final now = DateTime.now();
      final isExpired =
          lastUpdated == null || now.difference(lastUpdated) > _cacheTtl;
      if (isExpired) {
        await refreshOnlineRates();
      }
    } catch (_) {
      // SharedPreferences 不可用或解析失败时保持离线兜底汇率
    }
  }

  /// 从多源实时汇率 API 在线拉取最新汇率并写入本地缓存（墙内外自适应切换）
  Future<bool> refreshOnlineRates() async {
    if (state.isSyncing) return false;
    state = state.copyWith(isSyncing: true);

    for (final (sourceName, url) in _onlineExchangeApis) {
      try {
        final response = await _dio.get<dynamic>(url);
        final rawData = response.data;
        final Map<String, dynamic>? data = rawData is String
            ? jsonDecode(rawData) as Map<String, dynamic>
            : (rawData is Map ? Map<String, dynamic>.from(rawData) : null);

        if (data == null) continue;

        Map<String, dynamic>? rawRates;
        if (data['rates'] is Map) {
          rawRates = Map<String, dynamic>.from(data['rates'] as Map);
        } else if (data['cny'] is Map) {
          rawRates = Map<String, dynamic>.from(data['cny'] as Map);
        }

        if (rawRates != null && rawRates.isNotEmpty) {
          final updatedRates = Map<String, double>.from(
            defaultFallbackRatesFromCny,
          );
          int matchedCount = 0;
          for (final meta in supportedCurrencies) {
            final val =
                rawRates[meta.code] ?? rawRates[meta.code.toLowerCase()];
            if (val is num && val > 0) {
              updatedRates[meta.code] = val.toDouble();
              matchedCount++;
            }
          }

          if (matchedCount >= 3) {
            final now = DateTime.now();
            state = state.copyWith(
              ratesFromCny: updatedRates,
              lastUpdatedAt: now,
              apiSourceName: sourceName,
              isSyncing: false,
            );

            final prefs = await SharedPreferences.getInstance();
            await prefs.setString(_prefKeyCachedRates, jsonEncode(updatedRates));
            await prefs.setInt(
              _prefKeyCachedTimestamp,
              now.millisecondsSinceEpoch,
            );
            return true;
          }
        }
      } catch (_) {
        // 当前节点超时或不可达时，自动尝试下一个汇率 API 源
      }
    }

    state = state.copyWith(isSyncing: false);
    return false;
  }

  /// 切换统计基准货币（CNY / JPY / HKD / USD 等）
  Future<void> setBaseCurrency(String newBaseCurrency) async {
    final normalized = LiveEvent.normalizeIsoCurrency(newBaseCurrency);
    state = state.copyWith(baseCurrency: normalized);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKeyBaseCurrency, normalized);
    } catch (_) {}
  }

  /// 保存用户手动微调的自定义汇率（以 1 CNY 兑目标货币为准）
  Future<void> saveCustomRates(Map<String, double> overrides) async {
    state = state.copyWith(
      customOverrides: overrides,
      isUsingCustomRates: overrides.isNotEmpty,
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      if (overrides.isEmpty) {
        await prefs.remove(_prefKeyCustomRates);
      } else {
        await prefs.setString(_prefKeyCustomRates, jsonEncode(overrides));
      }
    } catch (_) {}
  }

  /// 重置为默认/在线汇率（清除自定义汇率）
  Future<void> resetCustomRates() async {
    await saveCustomRates({});
  }

  /// 将任意币种金额换算为目标基准货币金额
  static double convertAmount({
    required double amount,
    required String fromCurrency,
    required String toBaseCurrency,
    required Map<String, double> effectiveRatesFromCny,
  }) {
    if (amount == 0) return 0.0;
    final fromIso = LiveEvent.normalizeIsoCurrency(fromCurrency);
    final toIso = LiveEvent.normalizeIsoCurrency(toBaseCurrency);
    if (fromIso == toIso) return amount;

    final fromRate =
        effectiveRatesFromCny[fromIso] ??
        defaultFallbackRatesFromCny[fromIso] ??
        1.0;
    final toRate =
        effectiveRatesFromCny[toIso] ??
        defaultFallbackRatesFromCny[toIso] ??
        1.0;

    // 先折算为 CNY，再折算为目标基准货币
    final amountInCny = amount / fromRate;
    return amountInCny * toRate;
  }

  /// 计算一组演出的双维度多币种账单汇总
  static MultiCurrencySummary summarizeEvents({
    required List<LiveEvent> events,
    required String baseCurrency,
    required Map<String, double> effectiveRatesFromCny,
  }) {
    final baseIso = LiveEvent.normalizeIsoCurrency(baseCurrency);
    if (events.isEmpty) {
      return MultiCurrencySummary(
        baseCurrency: baseIso,
        totalInBase: 0,
        maxSingleInBase: 0,
        averageInBase: 0,
        originalBreakdown: const {},
      );
    }

    double totalInBase = 0.0;
    double maxSingleInBase = 0.0;
    LiveEvent? maxSingleEvent;
    final Map<String, double> breakdown = {};

    for (final event in events) {
      final code = LiveEvent.normalizeIsoCurrency(event.currency);
      final rawAmount = event.priceAmount;
      if (rawAmount > 0) {
        breakdown[code] = (breakdown[code] ?? 0.0) + rawAmount;
      }

      final converted = convertAmount(
        amount: rawAmount,
        fromCurrency: code,
        toBaseCurrency: baseIso,
        effectiveRatesFromCny: effectiveRatesFromCny,
      );
      totalInBase += converted;
      if (converted >= maxSingleInBase) {
        maxSingleInBase = converted;
        maxSingleEvent = event;
      }
    }

    // 保持原币种明细按常用顺序排列
    final orderedBreakdown = <String, double>{};
    for (final meta in supportedCurrencies) {
      if (breakdown.containsKey(meta.code)) {
        orderedBreakdown[meta.code] = breakdown[meta.code]!;
      }
    }
    breakdown.forEach((k, v) {
      orderedBreakdown.putIfAbsent(k, () => v);
    });

    return MultiCurrencySummary(
      baseCurrency: baseIso,
      totalInBase: totalInBase,
      maxSingleInBase: maxSingleInBase,
      maxSingleEvent: maxSingleEvent,
      averageInBase: totalInBase / events.length,
      originalBreakdown: orderedBreakdown,
    );
  }

  /// 获取币种展示符号
  static String symbolFor(String isoCode) {
    final normalized = LiveEvent.normalizeIsoCurrency(isoCode);
    for (final meta in supportedCurrencies) {
      if (meta.code == normalized) return meta.symbol;
    }
    return '¥';
  }

  /// 格式化带千分位与货币符号的金额
  static String formatCurrency(double amount, String isoCode) {
    final normalized = LiveEvent.normalizeIsoCurrency(isoCode);
    final sym = symbolFor(normalized);
    final isZeroDecimal = normalized == 'JPY' || normalized == 'TWD';
    final formatter = NumberFormat(isZeroDecimal ? '#,##0' : '#,##0.00');
    return '$sym${formatter.format(amount)}';
  }
}

/// 全局汇率与多币种换算服务 Provider
final currencyServiceProvider =
    StateNotifierProvider<CurrencyService, CurrencyState>((ref) {
      return CurrencyService();
    });

