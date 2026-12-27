import '../core/l10n/app_localizations.dart';

/// 演出票务状态枚举：已开演 / 待开演 / 待开票
enum EventTicketStatus {
  attended('attended', '已开演'),
  upcoming('upcoming', '待开演'),
  pendingTicket('pending_ticket', '待开票');

  final String code;
  final String label;
  const EventTicketStatus(this.code, this.label);

  static EventTicketStatus fromCode(String? code, DateTime eventDate, String seatInfo) {
    if (code == 'pending_ticket' ||
        seatInfo.contains('待开票') ||
        seatInfo.contains('未开票') ||
        seatInfo.contains('待抢票')) {
      return EventTicketStatus.pendingTicket;
    }
    if (code == 'upcoming') return EventTicketStatus.upcoming;
    if (code == 'attended') return EventTicketStatus.attended;
    // 未显式指定时，根据演出时间与当前时间自动推断
    return eventDate.isAfter(DateTime.now())
        ? EventTicketStatus.upcoming
        : EventTicketStatus.attended;
  }
}

class LiveEvent {
  final String id; // UUID
  final String userId; // 所属用户 ID
  final String title; // 演出名称
  final String artist; // 演出艺人/乐队/阵容
  final String venue; // 场馆名称
  final String city; // 城市
  final DateTime eventDate; // 演出日期与时间
  final double priceAmount; // 纯数字票价金额（如 880.0 或 12000.0）
  final String currency; // 标准 ISO 货币代码：CNY / JPY / HKD / TWD / USD / EUR / GBP
  final String seatInfo; // 座位号/区域（如 "スタンディング A区 120番" 或 "内场前排"）
  final String platform; // 购票平台来源：大麦 / 秀动 / B站会员购 / eplus / 手动录入
  final String? ticketStatus; // 演出状态：attended(已开演) / upcoming(待开演) / pending_ticket(待开票)
  final String? sourceUrl; // 原始购票链接
  final String? posterUrl; // 演出海报本地/云端路径
  final List<String> photoUrls; // 现场实拍照片路径列表
  final double rating; // 评分 1-5 星
  final String notes; // 现场 repo / 随笔感想
  final List<String> setlist; // 歌单记录，字符串数组
  final DateTime updatedAt; // 最后修改时间（用于 WebDAV 多端合并冲突裁决）

  LiveEvent({
    required this.id,
    this.userId = 'local_device',
    required this.title,
    required this.artist,
    required this.venue,
    required this.city,
    required this.eventDate,
    double? priceAmount,
    String? currency,
    String? price,
    required this.seatInfo,
    required this.platform,
    this.ticketStatus,
    this.sourceUrl,
    this.posterUrl,
    this.photoUrls = const [],
    this.rating = 5.0,
    this.notes = '',
    this.setlist = const [],
    DateTime? updatedAt,
  }) : priceAmount = priceAmount ?? _parsePriceAmount(price),
       currency = normalizeIsoCurrency(
         currency ?? _parseCurrencyFromPrice(price),
       ),
       updatedAt = updatedAt ?? DateTime.now();

  /// 获取当前演出的有效票务状态（已开演 / 待开演 / 待开票）
  EventTicketStatus get effectiveStatus =>
      EventTicketStatus.fromCode(ticketStatus, eventDate, seatInfo);

  /// 距离开演或距离演出的天数文案
  String get statusBadgeText {
    final status = effectiveStatus;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(eventDate.year, eventDate.month, eventDate.day);
    final diffDays = target.difference(today).inDays;

    if (status == EventTicketStatus.pendingTicket) {
      return diffDays > 0 ? '待开票 · 距演出$diffDays天' : '待开票';
    }
    if (status == EventTicketStatus.upcoming) {
      if (diffDays == 0) return '今日开演';
      if (diffDays > 0) return '待开演 · 还有$diffDays天';
      return '待开演';
    }
    return '已开演';
  }

  /// 多语言短状态标签（已开演 / 待开演 / 待开票）
  String localizedStatusLabel(AppStrings strings) {
    switch (effectiveStatus) {
      case EventTicketStatus.attended:
        return strings.statusAttended;
      case EventTicketStatus.upcoming:
        return strings.statusUpcoming;
      case EventTicketStatus.pendingTicket:
        return strings.statusPendingTicket;
    }
  }

  /// 多语言带倒计时的状态标签（用于票根视图、详情与列表卡片）
  String localizedStatusBadgeText(AppStrings strings) {
    final status = effectiveStatus;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(eventDate.year, eventDate.month, eventDate.day);
    final diffDays = target.difference(today).inDays;

    if (status == EventTicketStatus.pendingTicket) {
      if (diffDays > 0) {
        return strings.tr(
          zhHans: '待开票 · 距演出$diffDays天',
          zhHant: '待開票 · 距演出$diffDays天',
          en: 'Ticketing · ${diffDays}d',
          ja: '発券待ち · あと$diffDays日',
        );
      }
      return strings.statusPendingTicket;
    }
    if (status == EventTicketStatus.upcoming) {
      if (diffDays == 0) {
        return strings.tr(
          zhHans: '今日开演',
          zhHant: '今日開演',
          en: 'Today',
          ja: '本日開演',
        );
      }
      if (diffDays > 0) {
        return strings.tr(
          zhHans: '待开演 · 还有$diffDays天',
          zhHant: '待開演 · 還有$diffDays天',
          en: 'In ${diffDays}d',
          ja: 'あと$diffDays日',
        );
      }
      return strings.statusUpcoming;
    }
    return strings.statusAttended;
  }

  /// 标准 ISO 货币代码转展示符号
  static String currencySymbol(String isoCode) {
    switch (normalizeIsoCurrency(isoCode)) {
      case 'JPY':
        return 'JP¥';
      case 'HKD':
        return 'HK\$';
      case 'TWD':
        return 'NT\$';
      case 'USD':
        return '\$';
      case 'EUR':
        return '€';
      case 'GBP':
        return '£';
      case 'CNY':
      default:
        return '¥';
    }
  }

  /// 将各种货币符号或别名标准化为 ISO 货币代码 (CNY/JPY/HKD/TWD/USD/EUR/GBP)
  static String normalizeIsoCurrency(String? raw) {
    if (raw == null || raw.trim().isEmpty) return 'CNY';
    final u = raw.trim().toUpperCase();
    if (u == 'JPY' || u == 'JP¥' || u.contains('円')) return 'JPY';
    if (u == 'HKD' || u == 'HK\$') return 'HKD';
    if (u == 'TWD' || u == 'NT\$') return 'TWD';
    if (u == 'USD' || u == '\$' || u == 'US\$') return 'USD';
    if (u == 'EUR' || u == '€') return 'EUR';
    if (u == 'GBP' || u == '£') return 'GBP';
    if (u == 'CNY' || u == 'RMB' || u == '¥' || u == '￥') return 'CNY';
    return 'CNY';
  }

  static double _parsePriceAmount(String? rawPrice) {
    if (rawPrice == null || rawPrice.trim().isEmpty) return 0.0;
    final cleaned = rawPrice.replaceAll(',', '');
    final match = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(cleaned);
    if (match == null) return 0.0;
    return double.tryParse(match.group(1)!) ?? 0.0;
  }

  static String _parseCurrencyFromPrice(String? rawPrice) {
    if (rawPrice == null || rawPrice.trim().isEmpty) return 'CNY';
    final s = rawPrice.trim().toUpperCase();
    if (s.startsWith('JP¥') || s.startsWith('JPY') || s.contains('円')) {
      return 'JPY';
    }
    if (s.startsWith('HK\$') || s.startsWith('HKD')) return 'HKD';
    if (s.startsWith('NT\$') || s.startsWith('TWD')) return 'TWD';
    if (s.startsWith('\$') || s.startsWith('USD')) return 'USD';
    if (s.startsWith('€') || s.startsWith('EUR')) return 'EUR';
    if (s.startsWith('£') || s.startsWith('GBP')) return 'GBP';
    return 'CNY';
  }

  /// 格式化展示用的带币种符号票价字符串（如 "¥ 380"、"JP¥ 12500"）
  String get price {
    final sym = currencySymbol(currency);
    final isInt = priceAmount == priceAmount.roundToDouble();
    final numStr = isInt
        ? priceAmount.toInt().toString()
        : priceAmount.toStringAsFixed(2);
    return '$sym $numStr';
  }

  /// 默认折算为近似人民币（用于简易快速统计，精确多币种换算由 CurrencyService 提供）
  double get estimatedPriceInCny {
    switch (currency) {
      case 'JPY':
        return priceAmount / 21.5;
      case 'HKD':
        return priceAmount / 1.09;
      case 'TWD':
        return priceAmount / 4.5;
      case 'USD':
        return priceAmount / 0.14;
      case 'EUR':
        return priceAmount / 0.13;
      case 'GBP':
        return priceAmount / 0.11;
      case 'CNY':
      default:
        return priceAmount;
    }
  }

  factory LiveEvent.fromJson(Map<String, dynamic> json) {
    final rawPriceStr = json['price'] as String?;
    final parsedAmount = (json['price_amount'] ?? json['priceAmount']) as num?;
    final parsedCurrency = (json['currency']) as String?;
    final parsedEventDate = json['event_date'] != null
        ? DateTime.parse(json['event_date'] as String)
        : (json['eventDate'] != null
              ? DateTime.parse(json['eventDate'] as String)
              : DateTime.now());
    final rawUpdatedAt = (json['updated_at'] ?? json['updatedAt']) as String?;
    final parsedUpdatedAt = rawUpdatedAt != null
        ? (DateTime.tryParse(rawUpdatedAt) ?? parsedEventDate)
        : parsedEventDate;

    return LiveEvent(
      id: json['id'] as String? ?? '',
      userId: (json['user_id'] ?? json['userId']) as String? ?? 'local_device',
      title: json['title'] as String? ?? '',
      artist: json['artist'] as String? ?? '',
      venue: json['venue'] as String? ?? '',
      city: json['city'] as String? ?? '',
      eventDate: parsedEventDate,
      priceAmount: parsedAmount?.toDouble() ?? _parsePriceAmount(rawPriceStr),
      currency: normalizeIsoCurrency(
        parsedCurrency ?? _parseCurrencyFromPrice(rawPriceStr),
      ),
      seatInfo: (json['seat_info'] ?? json['seatInfo']) as String? ?? '',
      platform: json['platform'] as String? ?? '手动录入',
      ticketStatus:
          (json['ticket_status'] ?? json['ticketStatus']) as String?,
      sourceUrl: (json['source_url'] ?? json['sourceUrl']) as String?,
      posterUrl: (json['poster_url'] ?? json['posterUrl']) as String?,
      photoUrls:
          ((json['photo_urls'] ?? json['photoUrls']) as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      rating: ((json['rating'] as num?) ?? 5.0).toDouble(),
      notes: json['notes'] as String? ?? '',
      setlist:
          (json['setlist'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      updatedAt: parsedUpdatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'title': title,
      'artist': artist,
      'venue': venue,
      'city': city,
      'event_date': eventDate.toIso8601String(),
      'price_amount': priceAmount,
      'currency': currency,
      'price': price,
      'seat_info': seatInfo,
      'platform': platform,
      'ticket_status': ticketStatus ?? effectiveStatus.code,
      'source_url': sourceUrl,
      'poster_url': posterUrl,
      'photo_urls': photoUrls,
      'rating': rating,
      'notes': notes,
      'setlist': setlist,
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  LiveEvent copyWith({
    String? id,
    String? userId,
    String? title,
    String? artist,
    String? venue,
    String? city,
    DateTime? eventDate,
    double? priceAmount,
    String? currency,
    String? seatInfo,
    String? platform,
    String? ticketStatus,
    String? sourceUrl,
    String? posterUrl,
    List<String>? photoUrls,
    double? rating,
    String? notes,
    List<String>? setlist,
    DateTime? updatedAt,
  }) {
    return LiveEvent(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      venue: venue ?? this.venue,
      city: city ?? this.city,
      eventDate: eventDate ?? this.eventDate,
      priceAmount: priceAmount ?? this.priceAmount,
      currency: currency ?? this.currency,
      seatInfo: seatInfo ?? this.seatInfo,
      platform: platform ?? this.platform,
      ticketStatus: ticketStatus ?? this.ticketStatus,
      sourceUrl: sourceUrl ?? this.sourceUrl,
      posterUrl: posterUrl ?? this.posterUrl,
      photoUrls: photoUrls ?? this.photoUrls,
      rating: rating ?? this.rating,
      notes: notes ?? this.notes,
      setlist: setlist ?? this.setlist,
      updatedAt: updatedAt ?? DateTime.now(),
    );
  }
}
