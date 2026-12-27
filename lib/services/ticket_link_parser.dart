import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:html/parser.dart' as html_parser;

import '../core/l10n/app_localizations.dart';

/// 票务平台所属区域
enum TicketRegion {
  mainlandChina('中国大陆'),
  japan('日本'),
  hkMacauTaiwan('港澳台及亚太'),
  global('全球/欧美'),
  other('其他区域');

  final String label;
  const TicketRegion(this.label);
}

/// 解析完整度置信度
enum ParseConfidence {
  /// 完全解析（包含标题 + 场馆/艺人/时间等核心信息）
  full,

  /// 部分解析（提取到部分信息，可能缺少海报或时间等）
  partial,

  /// 仅识别平台与链接
  linkOnly,
}

/// 支持的四大区域票务平台矩阵（覆盖海内外 30+ 主流票务与演出平台）
enum TicketPlatform {
  // ================= 1. 中国大陆主流平台 =================
  damai(
    displayName: '大麦',
    region: TicketRegion.mainlandChina,
    icon: Icons.confirmation_number_rounded,
    brandColor: Color(0xFFFF1268),
    defaultCurrency: '¥',
    domainPatterns: [
      'damai.cn',
      'm.damai.cn',
      'detail.damai.cn',
      't.damai.cn',
      'm.tb.cn',
      's.tb.cn',
      'tb.cn',
    ],
    shareKeywords: ['大麦', 'damai', '来大麦看', '大麦网'],
  ),
  maoyan(
    displayName: '猫眼演出',
    region: TicketRegion.mainlandChina,
    icon: Icons.theaters_rounded,
    brandColor: Color(0xFFEF4238),
    defaultCurrency: '¥',
    domainPatterns: [
      'show.maoyan.com',
      'maoyan.com',
      'meituan.com',
      'dpurl.cn',
      '1url.cn',
    ],
    shareKeywords: ['猫眼演出', '猫眼', '美团演出', '大众点评演出'],
  ),
  showstart(
    displayName: '秀动',
    region: TicketRegion.mainlandChina,
    icon: Icons.speaker_group_rounded,
    brandColor: Color(0xFFFF4B3A),
    defaultCurrency: '¥',
    domainPatterns: [
      'showstart.com',
      'wap.showstart.com',
      'www.showstart.com',
      't.showstart.com',
      's.showstart.com',
    ],
    shareKeywords: ['秀动', 'showstart', '秀动呈献'],
  ),
  bilibili(
    displayName: 'B站会员购',
    region: TicketRegion.mainlandChina,
    icon: Icons.live_tv_rounded,
    brandColor: Color(0xFFFB7299),
    defaultCurrency: '¥',
    domainPatterns: [
      'show.bilibili.com',
      'mall.bilibili.com',
      'b23.tv',
      'bilibili.com',
    ],
    shareKeywords: ['会员购', 'bilibili', '哔哩哔哩'],
  ),
  piaoxingqiu(
    displayName: '票星球',
    region: TicketRegion.mainlandChina,
    icon: Icons.public_rounded,
    brandColor: Color(0xFF6C5CE7),
    defaultCurrency: '¥',
    domainPatterns: ['piaoxingqiu.com', 'm.piaoxingqiu.com'],
    shareKeywords: ['票星球'],
  ),
  moretickets(
    displayName: '摩天轮票务',
    region: TicketRegion.mainlandChina,
    icon: Icons.attractions_rounded,
    brandColor: Color(0xFFFF6B00),
    defaultCurrency: '¥',
    domainPatterns: ['moretickets.com'],
    shareKeywords: ['摩天轮票务', '摩天轮'],
  ),
  fenwandao(
    displayName: '纷玩岛',
    region: TicketRegion.mainlandChina,
    icon: Icons.explore_rounded,
    brandColor: Color(0xFF00B894),
    defaultCurrency: '¥',
    domainPatterns: ['fenwandao.com', 'm.fenwandao.com'],
    shareKeywords: ['纷玩岛'],
  ),
  poly(
    displayName: '保利票务',
    region: TicketRegion.mainlandChina,
    icon: Icons.account_balance_rounded,
    brandColor: Color(0xFFB71C1C),
    defaultCurrency: '¥',
    domainPatterns: ['polyt.cn'],
    shareKeywords: ['保利票务', '保利剧院'],
  ),
  allcpp(
    displayName: 'CPP同人站',
    region: TicketRegion.mainlandChina,
    icon: Icons.auto_awesome_mosaic_rounded,
    brandColor: Color(0xFF1E88E5),
    defaultCurrency: '¥',
    domainPatterns: ['allcpp.cn'],
    shareKeywords: ['无差别同人站', 'allcpp', 'CPP'],
  ),
  nyato(
    displayName: '喵特',
    region: TicketRegion.mainlandChina,
    icon: Icons.pets_rounded,
    brandColor: Color(0xFFFF7043),
    defaultCurrency: '¥',
    domainPatterns: ['nyato.com'],
    shareKeywords: ['喵特', 'nyato'],
  ),

  // ================= 2. 日本主流平台 =================
  eplus(
    displayName: 'eplus',
    region: TicketRegion.japan,
    icon: Icons.confirmation_number_outlined,
    brandColor: Color(0xFF00897B),
    defaultCurrency: 'JP¥',
    domainPatterns: ['eplus.jp', 'ib.eplus.jp'],
    shareKeywords: ['eplus', 'イープラス', 'e+'],
  ),
  ticketPia(
    displayName: 'Ticket Pia',
    region: TicketRegion.japan,
    icon: Icons.theater_comedy_rounded,
    brandColor: Color(0xFF1976D2),
    defaultCurrency: 'JP¥',
    domainPatterns: ['pia.jp', 'ticket.pia.jp', 't.pia.jp'],
    shareKeywords: ['チケットぴあ', 'Ticket Pia', 'ぴあ'],
  ),
  lawson(
    displayName: 'Lawson Ticket',
    region: TicketRegion.japan,
    icon: Icons.local_convenience_store_rounded,
    brandColor: Color(0xFF0288D1),
    defaultCurrency: 'JP¥',
    domainPatterns: ['l-tike.com', 'lawson.co.jp'],
    shareKeywords: ['ローチケ', 'ローソンチケット', 'Lawson Ticket'],
  ),
  rakuten(
    displayName: 'Rakuten Ticket',
    region: TicketRegion.japan,
    icon: Icons.shopping_bag_rounded,
    brandColor: Color(0xFFBF360C),
    defaultCurrency: 'JP¥',
    domainPatterns: ['ticket.rakuten.co.jp', 'rakuten.co.jp'],
    shareKeywords: ['楽天チケット', 'Rakuten Ticket'],
  ),
  livepocket(
    displayName: 'LivePocket',
    region: TicketRegion.japan,
    icon: Icons.account_balance_wallet_rounded,
    brandColor: Color(0xFF00ACC1),
    defaultCurrency: 'JP¥',
    domainPatterns: ['t.livepocket.jp', 'livepocket.jp'],
    shareKeywords: ['LivePocket', 'ライブポケット'],
  ),
  tiget(
    displayName: 'TIGET',
    region: TicketRegion.japan,
    icon: Icons.local_activity_rounded,
    brandColor: Color(0xFFE91E63),
    defaultCurrency: 'JP¥',
    domainPatterns: ['tiget.net'],
    shareKeywords: ['TIGET', 'チゲット'],
  ),
  zaiko(
    displayName: 'ZAIKO',
    region: TicketRegion.japan,
    icon: Icons.sensors_rounded,
    brandColor: Color(0xFF512DA8),
    defaultCurrency: 'JP¥',
    domainPatterns: ['zaiko.io'],
    shareKeywords: ['ZAIKO'],
  ),

  // ================= 3. 港澳台及亚太平台 =================
  kktix(
    displayName: 'KKTIX',
    region: TicketRegion.hkMacauTaiwan,
    icon: Icons.airplane_ticket_rounded,
    brandColor: Color(0xFF00BCD4),
    defaultCurrency: 'NT\$',
    domainPatterns: ['kktix.com', 'kktix.cc'],
    shareKeywords: ['KKTIX'],
  ),
  tixcraft(
    displayName: '拓元售票',
    region: TicketRegion.hkMacauTaiwan,
    icon: Icons.confirmation_number_rounded,
    brandColor: Color(0xFF3F51B5),
    defaultCurrency: 'NT\$',
    domainPatterns: ['tixcraft.com'],
    shareKeywords: ['拓元', 'tixCraft', '拓元售票'],
  ),
  cityline(
    displayName: 'Cityline',
    region: TicketRegion.hkMacauTaiwan,
    icon: Icons.location_city_rounded,
    brandColor: Color(0xFF00838F),
    defaultCurrency: 'HK\$',
    domainPatterns: ['cityline.com'],
    shareKeywords: ['Cityline', '购票通', '購票通'],
  ),
  urbtix(
    displayName: '城市售票网',
    region: TicketRegion.hkMacauTaiwan,
    icon: Icons.apartment_rounded,
    brandColor: Color(0xFF2E7D32),
    defaultCurrency: 'HK\$',
    domainPatterns: ['urbtix.hk'],
    shareKeywords: ['URBTIX', '城市售票网', '城市售票網'],
  ),
  ibon(
    displayName: 'ibon',
    region: TicketRegion.hkMacauTaiwan,
    icon: Icons.print_rounded,
    brandColor: Color(0xFFD32F2F),
    defaultCurrency: 'NT\$',
    domainPatterns: ['ticket.ibon.com.tw', 'ibon.com.tw'],
    shareKeywords: ['ibon售票', 'ibon'],
  ),

  // ================= 4. 全球及欧美平台 =================
  ticketmaster(
    displayName: 'Ticketmaster',
    region: TicketRegion.global,
    icon: Icons.public_rounded,
    brandColor: Color(0xFF026CDF),
    defaultCurrency: '\$',
    domainPatterns: [
      'ticketmaster.com',
      'ticketmaster.co.uk',
      'ticketmaster.ca',
      'ticketmaster.com.au',
      'ticketmaster.de',
      'ticketmaster.fr',
      'ticketmaster.nl',
      'ticketmaster.es',
      'ticketmaster.it',
      'ticketmaster.ie',
      'ticketmaster.sg',
      'ticketmaster.jp',
      'ticketmaster.co.nz',
      'livenation.com',
      'livenation.co.uk',
      'livenation.asia',
      'livenation.jp',
    ],
    shareKeywords: ['Ticketmaster', 'Live Nation', 'livenation'],
  ),
  axs(
    displayName: 'AXS',
    region: TicketRegion.global,
    icon: Icons.confirmation_number_outlined,
    brandColor: Color(0xFF1E88E5),
    defaultCurrency: '\$',
    domainPatterns: ['axs.com', 'axs.co.uk'],
    shareKeywords: ['AXS Tickets', 'AXS'],
  ),
  dice(
    displayName: 'DICE',
    region: TicketRegion.global,
    icon: Icons.casino_rounded,
    brandColor: Color(0xFF212121),
    defaultCurrency: '£',
    domainPatterns: ['dice.fm', 'link.dice.fm'],
    shareKeywords: ['dice.fm', 'DICE Tickets', 'DICE'],
  ),
  eventbrite(
    displayName: 'Eventbrite',
    region: TicketRegion.global,
    icon: Icons.event_available_rounded,
    brandColor: Color(0xFFF05537),
    defaultCurrency: '\$',
    domainPatterns: [
      'eventbrite.com',
      'eventbrite.co.uk',
      'eventbrite.ca',
      'eventbrite.com.au',
      'eventbrite.de',
      'eventbrite.fr',
      'eventbrite.sg',
    ],
    shareKeywords: ['Eventbrite'],
  ),
  ra(
    displayName: 'RA',
    region: TicketRegion.global,
    icon: Icons.graphic_eq_rounded,
    brandColor: Color(0xFF263238),
    defaultCurrency: '£',
    domainPatterns: ['ra.co', 'residentadvisor.net'],
    shareKeywords: ['Resident Advisor', 'ra.co', 'RA Tickets', 'RA Guide'],
  ),
  stubhub(
    displayName: 'StubHub',
    region: TicketRegion.global,
    icon: Icons.confirmation_number_rounded,
    brandColor: Color(0xFF3F1D7A),
    defaultCurrency: '\$',
    domainPatterns: [
      'stubhub.com',
      'stubhub.co.uk',
      'stubhub.ie',
      'stubhub.ca',
      'viagogo.com',
    ],
    shareKeywords: ['StubHub', 'Viagogo'],
  ),
  seatgeek(
    displayName: 'SeatGeek',
    region: TicketRegion.global,
    icon: Icons.event_seat_rounded,
    brandColor: Color(0xFFFF5B49),
    defaultCurrency: '\$',
    domainPatterns: ['seatgeek.com'],
    shareKeywords: ['SeatGeek'],
  ),
  eventim(
    displayName: 'Eventim',
    region: TicketRegion.global,
    icon: Icons.local_activity_rounded,
    brandColor: Color(0xFF002D5A),
    defaultCurrency: '€',
    domainPatterns: [
      'eventim.de',
      'eventim.co.uk',
      'eventim.it',
      'eventim.nl',
      'oeticket.com',
      'ticketone.it',
    ],
    shareKeywords: ['Eventim', 'CTS Eventim', 'oeticket', 'TicketOne'],
  ),
  seetickets(
    displayName: 'See Tickets',
    region: TicketRegion.global,
    icon: Icons.confirmation_number_outlined,
    brandColor: Color(0xFFE30613),
    defaultCurrency: '£',
    domainPatterns: ['seetickets.com', 'seetickets.us'],
    shareKeywords: ['See Tickets', 'seetickets'],
  ),
  interpark(
    displayName: 'Interpark',
    region: TicketRegion.hkMacauTaiwan,
    icon: Icons.airplane_ticket_rounded,
    brandColor: Color(0xFF8E43E7),
    defaultCurrency: '\$',
    domainPatterns: [
      'tickets.interpark.com',
      'globalinterpark.com',
      'nol.interpark.com',
      'ticket.yes24.com',
      'tkglobal.melon.com',
    ],
    shareKeywords: ['Interpark', 'INTERPARK', 'YES24 Ticket', 'Melon Ticket'],
  ),

  // ================= 5. 其他/通用兜底 =================
  other(
    displayName: '手动录入',
    region: TicketRegion.other,
    icon: Icons.edit_note_rounded,
    brandColor: Color(0xFF18181B),
    defaultCurrency: '\$',
    domainPatterns: [],
    shareKeywords: [],
  );

  final String displayName;
  final TicketRegion region;
  final IconData icon;
  final Color brandColor;
  final String defaultCurrency;
  final List<String> domainPatterns;
  final List<String> shareKeywords;

  const TicketPlatform({
    required this.displayName,
    required this.region,
    required this.icon,
    required this.brandColor,
    required this.defaultCurrency,
    required this.domainPatterns,
    required this.shareKeywords,
  });

  /// 根据链接域名或分享文本识别所属购票平台（对短英文词强制词边界匹配，杜绝 Olympia 误中 Pia、Radiohead 误中 RA）
  static TicketPlatform detect({String? url, String? rawText}) {
    final lowerUrl = url?.toLowerCase() ?? '';
    final fullText = rawText ?? '';
    final lowerText = fullText.toLowerCase();

    // 1. 优先通过 URL 域名精准匹配
    if (lowerUrl.isNotEmpty) {
      for (final platform in TicketPlatform.values) {
        if (platform == TicketPlatform.other) continue;
        for (final domain in platform.domainPatterns) {
          if (lowerUrl.contains(domain.toLowerCase())) {
            return platform;
          }
        }
      }
    }

    // 2. 通过分享口令文本关键词匹配（英文词严格校验边界）
    if (lowerText.isNotEmpty) {
      for (final platform in TicketPlatform.values) {
        if (platform == TicketPlatform.other) continue;
        for (final kw in platform.shareKeywords) {
          if (_matchesKeyword(fullText, lowerText, kw)) {
            return platform;
          }
        }
      }
    }

    return TicketPlatform.other;
  }

  static bool _matchesKeyword(
    String rawText,
    String lowerText,
    String keyword,
  ) {
    final lowerKw = keyword.toLowerCase();
    final isAscii = RegExp(r'^[a-z0-9.+\-\s]+$').hasMatch(lowerKw);
    if (!isAscii) {
      return lowerText.contains(lowerKw);
    }
    // 对短英文品牌词（如 AXS / DICE / CPP / e+），严格校验前后非字母数字边界
    final escaped = RegExp.escape(lowerKw);
    final isShortUpperTag =
        keyword.length <= 4 && keyword == keyword.toUpperCase() && keyword != 'e+';
    if (isShortUpperTag) {
      // 全大写短词如 AXS / DICE / CPP 要求原文同样保持大写或独立词，防止英文单词 "dice" / "axes" 误触发
      return RegExp(
        '(?<![A-Za-z0-9])${RegExp.escape(keyword)}(?![A-Za-z0-9])',
      ).hasMatch(rawText);
    }
    return RegExp('(?<![a-z0-9])$escaped(?![a-z0-9])').hasMatch(lowerText);
  }
}

/// 统一票务解析结果模型
class ParsedTicketResult {
  final TicketPlatform platform;
  final String? sourceUrl;
  final String? resolvedUrl;
  final String? title;
  final String? artist;
  final String? venue;
  final String? city;
  final DateTime? eventDate;
  final String? currency;
  final String? priceAmount;
  final String? seatInfo;
  final String? posterUrl;
  final ParseConfidence confidence;
  final String statusMessage;

  const ParsedTicketResult({
    required this.platform,
    this.sourceUrl,
    this.resolvedUrl,
    this.title,
    this.artist,
    this.venue,
    this.city,
    this.eventDate,
    this.currency,
    this.priceAmount,
    this.seatInfo,
    this.posterUrl,
    required this.confidence,
    required this.statusMessage,
  });

  /// 返回已成功提取的字段键列表（用于多语言状态提示）
  List<String> get filledFieldKeys {
    final keys = <String>[];
    if (title != null && title!.trim().isNotEmpty) keys.add('title');
    if (artist != null && artist!.trim().isNotEmpty) keys.add('artist');
    if (eventDate != null) keys.add('date');
    if (venue != null && venue!.trim().isNotEmpty) keys.add('venue');
    if (city != null && city!.trim().isNotEmpty) keys.add('city');
    if (priceAmount != null && priceAmount!.trim().isNotEmpty) {
      keys.add('price');
    }
    if (seatInfo != null && seatInfo!.trim().isNotEmpty) keys.add('seat');
    if (posterUrl != null && posterUrl!.trim().isNotEmpty) keys.add('poster');
    return keys;
  }

  /// 生成多语言解析结果反馈（中 / 繁 / EN / JA）
  String localizedStatusMessage(AppStrings strings) {
    final keys = filledFieldKeys;
    final pName = platform != TicketPlatform.other
        ? strings.platformLabel(platform.displayName)
        : '';

    if (keys.isNotEmpty) {
      final labels = keys.map((k) {
        switch (k) {
          case 'title':
            return strings.tr(zhHans: '名称', zhHant: '名稱', en: 'Title', ja: '公演名');
          case 'artist':
            return strings.tr(zhHans: '艺人', zhHant: '藝人', en: 'Artist', ja: '出演');
          case 'date':
            return strings.tr(zhHans: '时间', zhHant: '時間', en: 'Date', ja: '日時');
          case 'venue':
            return strings.tr(zhHans: '场馆', zhHant: '場館', en: 'Venue', ja: '会場');
          case 'city':
            return strings.tr(zhHans: '城市', zhHant: '城市', en: 'City', ja: '都市');
          case 'price':
            return strings.tr(zhHans: '票价', zhHant: '票價', en: 'Price', ja: '価格');
          case 'seat':
            return strings.tr(zhHans: '座位', zhHant: '座位', en: 'Seat', ja: '座席');
          case 'poster':
            return strings.tr(zhHans: '海报', zhHant: '海報', en: 'Poster', ja: '画像');
          default:
            return k;
        }
      }).toList();

      final sep = strings.lang == ResolvedLanguage.en ? ', ' : '、';
      final joined = labels.join(sep);
      return strings.tr(
        zhHans: '已${pName.isNotEmpty ? "从【$pName】" : ""}自动填入：$joined',
        zhHant: '已${pName.isNotEmpty ? "從【$pName】" : ""}自動填入：$joined',
        en: 'Auto-filled${pName.isNotEmpty ? " from $pName" : ""}: $joined',
        ja: '${pName.isNotEmpty ? "$pName から" : ""}自動入力しました：$joined',
      );
    }

    if (platform != TicketPlatform.other) {
      return strings.tr(
        zhHans: '已识别【$pName】平台，该链接受防爬或登录保护，建议复制含文字的订单/分享文案解析',
        zhHant: '已識別【$pName】平台，該連結受防爬或登入保護，建議複製含文字的訂單/分享文案解析',
        en: 'Detected $pName. This page is protected — try pasting the ticket confirmation text for full auto-fill.',
        ja: '$pName を検出しました。保護されたページのため、案内メール等のテキストを貼り付けると自動入力できます。',
      );
    }

    return strings.tr(
      zhHans: '未能从文本中识别出结构化字段，请手动补充',
      zhHant: '未能從文字中識別出結構化欄位，請手動補充',
      en: 'Could not extract structured fields automatically. Please fill in manually.',
      ja: 'テキストから公演情報を抽出できませんでした。手動で入力してください。',
    );
  }

  /// 合并字段：优先保留已有非空字段，用 fallback 补齐缺失字段
  ParsedTicketResult mergeWith(ParsedTicketResult fallback) {
    final myTitle =
        (title != null && !TicketLinkParser._isGenericSiteTitle(title))
        ? title
        : null;
    final myArtist =
        (artist != null && !TicketLinkParser._isGenericSiteTitle(artist))
        ? artist
        : null;

    return ParsedTicketResult(
      platform: platform != TicketPlatform.other ? platform : fallback.platform,
      sourceUrl: sourceUrl ?? fallback.sourceUrl,
      resolvedUrl: resolvedUrl ?? fallback.resolvedUrl,
      title: _nonEmpty(myTitle) ?? _nonEmpty(fallback.title),
      artist: _nonEmpty(myArtist) ?? _nonEmpty(fallback.artist),
      venue: _nonEmpty(venue) ?? _nonEmpty(fallback.venue),
      city: _nonEmpty(city) ?? _nonEmpty(fallback.city),
      eventDate: eventDate ?? fallback.eventDate,
      currency: _nonEmpty(currency) ?? _nonEmpty(fallback.currency),
      priceAmount: _nonEmpty(priceAmount) ?? _nonEmpty(fallback.priceAmount),
      seatInfo: _nonEmpty(seatInfo) ?? _nonEmpty(fallback.seatInfo),
      posterUrl: _nonEmpty(posterUrl) ?? _nonEmpty(fallback.posterUrl),
      confidence: confidence,
      statusMessage: statusMessage,
    );
  }

  static String? _nonEmpty(String? val) {
    if (val == null || val.trim().isEmpty) return null;
    return val.trim();
  }
}

/// 五轨驱动全球票务智能解析引擎：
/// 1. 自然语言多语语义层（中/日/英日期 + 12h AM/PM + 欧美/欧陆/日韩/国内票价与座位 + 150+ 全球知名场馆）
/// 2. 短链与前端 JS 跳转解包层（m.tb.cn / b23.tv / dpurl.cn / link.dice.fm / canonical）
/// 3. 平台专用开放 API / SSR 直连层（大麦 / B站 / 秀动 / 猫眼 / KKTIX / 票星球）
/// 4. 通用网页结构化数据层（Schema.org JSON-LD + Microdata + Next.js/Vuex 7层递归状态树 + HTML 实体解码）
/// 5. 抗防爬 URL Slug 零网络兜底层（Ticketmaster / Live Nation / Eventbrite / DICE / AXS 即使 403 也能提取核心字段）
class TicketLinkParser {
  final Dio _dio;

  TicketLinkParser({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 7),
              receiveTimeout: const Duration(seconds: 7),
              followRedirects: true,
              maxRedirects: 6,
              responseType: ResponseType.bytes,
              headers: const {
                'User-Agent':
                    'Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Mobile/15E148 Safari/604.1',
                'Accept':
                    'text/html,application/xhtml+xml,application/xml,application/json;q=0.9,*/*;q=0.8',
                'Accept-Language': 'en-US,en;q=0.9,ja;q=0.8,zh-CN;q=0.7',
              },
            ),
          );

  static const String _desktopUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36';

  /// 150+ 全球主流巡演场馆索引（覆盖欧美、日韩、东南亚、澳新、港澳台、内地，用于无标签文本秒级反推标准场馆与城市）
  static const Map<String, (String venue, String city)> _famousVenueIndex = {
    // ================= 欧美 / 英国 / 澳新主流巡演场馆 =================
    'Wembley Stadium': ('Wembley Stadium', 'London'),
    'Wembley Arena': ('OVO Arena Wembley', 'London'),
    'OVO Arena Wembley': ('OVO Arena Wembley', 'London'),
    'The O2 Arena': ('The O2 Arena', 'London'),
    'The O2': ('The O2 Arena', 'London'),
    'O2 Arena': ('The O2 Arena', 'London'),
    'Royal Albert Hall': ('Royal Albert Hall', 'London'),
    'Alexandra Palace': ('Alexandra Palace', 'London'),
    'O2 Academy Brixton': ('O2 Academy Brixton', 'London'),
    'Brixton Academy': ('O2 Academy Brixton', 'London'),
    'Roundhouse': ('Roundhouse', 'London'),
    'Hyde Park': ('BST Hyde Park', 'London'),
    'Co-op Live': ('Co-op Live', 'Manchester'),
    'AO Arena': ('AO Arena', 'Manchester'),
    'OVO Hydro': ('OVO Hydro', 'Glasgow'),
    '3Arena': ('3Arena', 'Dublin'),
    'Madison Square Garden': ('Madison Square Garden', 'New York'),
    'Barclays Center': ('Barclays Center', 'New York'),
    'Radio City Music Hall': ('Radio City Music Hall', 'New York'),
    'Carnegie Hall': ('Carnegie Hall', 'New York'),
    'Terminal 5': ('Terminal 5', 'New York'),
    'Bowery Ballroom': ('Bowery Ballroom', 'New York'),
    'Forest Hills Stadium': ('Forest Hills Stadium', 'New York'),
    'MetLife Stadium': ('MetLife Stadium', 'New York'),
    'Hollywood Bowl': ('Hollywood Bowl', 'Los Angeles'),
    'Crypto.com Arena': ('Crypto.com Arena', 'Los Angeles'),
    'SoFi Stadium': ('SoFi Stadium', 'Los Angeles'),
    'Kia Forum': ('Kia Forum', 'Los Angeles'),
    'The Forum': ('Kia Forum', 'Los Angeles'),
    'The Wiltern': ('The Wiltern', 'Los Angeles'),
    'Greek Theatre': ('Greek Theatre', 'Los Angeles'),
    'Rose Bowl': ('Rose Bowl Stadium', 'Los Angeles'),
    'Chase Center': ('Chase Center', 'San Francisco'),
    'The Fillmore': ('The Fillmore', 'San Francisco'),
    'Bill Graham Civic': ('Bill Graham Civic Auditorium', 'San Francisco'),
    'United Center': ('United Center', 'Chicago'),
    'Soldier Field': ('Soldier Field', 'Chicago'),
    'TD Garden': ('TD Garden', 'Boston'),
    'Fenway Park': ('Fenway Park', 'Boston'),
    'Red Rocks': ('Red Rocks Amphitheatre', 'Denver'),
    'Moody Center': ('Moody Center', 'Austin'),
    'Climate Pledge Arena': ('Climate Pledge Arena', 'Seattle'),
    'Kaseya Center': ('Kaseya Center', 'Miami'),
    'Scotiabank Arena': ('Scotiabank Arena', 'Toronto'),
    'Rogers Centre': ('Rogers Centre', 'Toronto'),
    'Rogers Arena': ('Rogers Arena', 'Vancouver'),
    'Accor Arena': ('Accor Arena', 'Paris'),
    'Stade de France': ('Stade de France', 'Paris'),
    'Paris La Défense Arena': ('Paris La Défense Arena', 'Paris'),
    'Uber Arena': ('Uber Arena', 'Berlin'),
    'Mercedes-Benz Arena Berlin': ('Uber Arena', 'Berlin'),
    'Tempodrom': ('Tempodrom', 'Berlin'),
    'Ziggo Dome': ('Ziggo Dome', 'Amsterdam'),
    'Paradiso': ('Paradiso', 'Amsterdam'),
    'WiZink Center': ('WiZink Center', 'Madrid'),
    'Palau Sant Jordi': ('Palau Sant Jordi', 'Barcelona'),
    'Avicii Arena': ('Avicii Arena', 'Stockholm'),
    'Wiener Stadthalle': ('Wiener Stadthalle', 'Vienna'),
    'Qudos Bank Arena': ('Qudos Bank Arena', 'Sydney'),
    'Sydney Opera House': ('Sydney Opera House', 'Sydney'),
    'Rod Laver Arena': ('Rod Laver Arena', 'Melbourne'),
    'Marvel Stadium': ('Marvel Stadium', 'Melbourne'),

    // ================= 韩国 / 东南亚巡演场馆 =================
    'KSPO Dome': ('KSPO Dome (Olympic Gymnastics Arena)', 'Seoul'),
    'KSPO DOME': ('KSPO Dome (Olympic Gymnastics Arena)', 'Seoul'),
    'Gocheok Sky Dome': ('Gocheok Sky Dome', 'Seoul'),
    'YES24 Live Hall': ('YES24 Live Hall', 'Seoul'),
    'Singapore Indoor Stadium': ('Singapore Indoor Stadium', 'Singapore'),
    'National Stadium Singapore': ('National Stadium', 'Singapore'),
    'Impact Arena': ('IMPACT Arena', 'Bangkok'),
    'IMPACT Arena': ('IMPACT Arena', 'Bangkok'),
    'Rajamangala': ('Rajamangala National Stadium', 'Bangkok'),
    'Axiata Arena': ('Axiata Arena', 'Kuala Lumpur'),

    // ================= 日本主流 Live / Arena / Dome =================
    '日本武道館': ('日本武道館', 'Tokyo'),
    '武道館': ('日本武道館', 'Tokyo'),
    '武道馆': ('日本武道馆', '东京'),
    '東京ドーム': ('Tokyo Dome', 'Tokyo'),
    '东京巨蛋': ('Tokyo Dome (东京巨蛋)', '东京'),
    'Tokyo Dome': ('Tokyo Dome', 'Tokyo'),
    '有明アリーナ': ('Ariake Arena', 'Tokyo'),
    'Ariake Arena': ('Ariake Arena', 'Tokyo'),
    '代々木第一体育館': ('国立代々木競技場 第一体育館', 'Tokyo'),
    '国立代々木競技場': ('国立代々木競技場 第一体育館', 'Tokyo'),
    '東京国際フォーラム': ('東京国際フォーラム ホールA', 'Tokyo'),
    'NHKホール': ('NHKホール', 'Tokyo'),
    '味の素スタジアム': ('味の素スタジアム', 'Tokyo'),
    'Zepp DiverCity': ('Zepp DiverCity (TOKYO)', 'Tokyo'),
    'Zepp Haneda': ('Zepp Haneda (TOKYO)', 'Tokyo'),
    'Zepp Shinjuku': ('Zepp Shinjuku (TOKYO)', 'Tokyo'),
    'Spotify O-EAST': ('Spotify O-EAST', 'Tokyo'),
    'LIQUIDROOM': ('恵比寿 LIQUIDROOM', 'Tokyo'),
    'EX THEATER ROPPONGI': ('EX THEATER ROPPONGI', 'Tokyo'),
    'LINE CUBE SHIBUYA': ('LINE CUBE SHIBUYA', 'Tokyo'),
    '幕張メッセ': ('幕張メッセ (Makuhari Messe)', 'Chiba'),
    'Makuhari Messe': ('Makuhari Messe', 'Chiba'),
    'さいたまスーパーアリーナ': ('さいたまスーパーアリーナ (SSA)', 'Saitama'),
    'Saitama Super Arena': ('Saitama Super Arena', 'Saitama'),
    'K-Arena': ('K-Arena Yokohama', 'Yokohama'),
    'Kアリーナ横浜': ('K-Arena Yokohama', 'Yokohama'),
    '横滨Arena': ('Yokohama Arena', '横滨'),
    '横浜アリーナ': ('横浜アリーナ', 'Yokohama'),
    'Yokohama Arena': ('Yokohama Arena', 'Yokohama'),
    '日産スタジアム': ('日産スタジアム', 'Yokohama'),
    'ぴあアリーナMM': ('ぴあアリーナMM', 'Yokohama'),
    'KT Zepp Yokohama': ('KT Zepp Yokohama', 'Yokohama'),
    '京セラドーム': ('京セラドーム大阪', 'Osaka'),
    'Kyocera Dome': ('Kyocera Dome Osaka', 'Osaka'),
    '大阪城ホール': ('大阪城ホール', 'Osaka'),
    'Osaka-jo Hall': ('Osaka-jo Hall', 'Osaka'),
    'Zepp Namba': ('Zepp Namba (OSAKA)', 'Osaka'),
    'Zepp Osaka Bayside': ('Zepp Osaka Bayside', 'Osaka'),
    'Zepp Nagoya': ('Zepp Nagoya', 'Nagoya'),
    'バンテリンドーム': ('バンテリンドーム ナゴヤ', 'Nagoya'),
    'Zepp Fukuoka': ('Zepp Fukuoka', 'Fukuoka'),
    'マリンメッセ福岡': ('マリンメッセ福岡', 'Fukuoka'),
    'PayPayドーム': ('みずほPayPayドーム福岡', 'Fukuoka'),
    'Zepp Sapporo': ('Zepp Sapporo', 'Sapporo'),

    // ================= 港澳台巡演场馆 =================
    '台北小巨蛋': ('台北小巨蛋', '台北'),
    '小巨蛋': ('台北小巨蛋', '台北'),
    'Taipei Arena': ('Taipei Arena', 'Taipei'),
    '台北大巨蛋': ('台北大巨蛋', '台北'),
    '大巨蛋': ('台北大巨蛋', '台北'),
    'Taipei Dome': ('Taipei Dome', 'Taipei'),
    '台北流行音乐中心': ('台北流行音乐中心', '台北'),
    '台北流行音樂中心': ('台北流行音樂中心', '台北'),
    '北流': ('台北流行音乐中心', '台北'),
    'Legacy Taipei': ('Legacy Taipei', '台北'),
    'Zepp New Taipei': ('Zepp New Taipei', '台北'),
    '高雄巨蛋': ('高雄巨蛋', '高雄'),
    '高雄国家体育场': ('高雄国家体育场 (世运主场馆)', '高雄'),
    '亚洲国际博览馆': ('亚洲国际博览馆 Arena', '香港'),
    '亞洲國際博覽館': ('亞洲國際博覽館 Arena', '香港'),
    'AsiaWorld-Expo': ('AsiaWorld-Expo Arena', 'Hong Kong'),
    '亚博': ('亚洲国际博览馆 Arena', '香港'),
    '红磡': ('香港体育馆 (红馆)', '香港'),
    '红馆': ('香港体育馆 (红馆)', '香港'),
    '紅館': ('香港體育館 (紅館)', '香港'),
    'Hong Kong Coliseum': ('Hong Kong Coliseum', 'Hong Kong'),
    '中环海滨': ('中环海滨活动空间', '香港'),
    '启德': ('启德体育园主场馆', '香港'),
    'Kai Tak Stadium': ('Kai Tak Stadium', 'Hong Kong'),
    '威尼斯人综艺馆': ('澳门威尼斯人金光综艺馆', '澳门'),
    '金光综艺馆': ('澳门威尼斯人金光综艺馆', '澳门'),
    '银河综艺馆': ('澳门银河综艺馆', '澳门'),
    'Galaxy Arena': ('Galaxy Arena', 'Macau'),

    // ================= 中国大陆主流体育场馆与 Livehouse =================
    '梅赛德斯': ('梅赛德斯-奔驰文化中心', '上海'),
    '梅奔': ('梅赛德斯-奔驰文化中心', '上海'),
    'VAS': ('瓦肆 VAS SHANGHAI', '上海'),
    '瓦肆': ('瓦肆 VAS SHANGHAI', '上海'),
    'MAO': ('MAO Livehouse', '上海'),
    '育音堂': ('育音堂音乐公园', '上海'),
    'Modernsky': ('MODERNSKY LAB', '上海'),
    '摩登天空': ('MODERNSKY LAB', '上海'),
    '静安体育中心': ('静安体育中心体育馆', '上海'),
    '东方体育中心': ('浦发银行东方体育中心', '上海'),
    '虹口足球场': ('虹口足球场', '上海'),
    '八万人体育场': ('上海体育场', '上海'),
    '上海体育场': ('上海体育场', '上海'),
    '上海体育馆': ('上海体育馆 (万体馆)', '上海'),
    '万体馆': ('上海体育馆 (万体馆)', '上海'),
    '万代南梦宫': ('万代南梦宫上海文化中心', '上海'),
    '浅水湾': ('万代南梦宫上海文化中心', '上海'),
    '回响之地': ('回响之地 Music Park', '上海'),
    '国家体育场': ('国家体育场 (鸟巢)', '北京'),
    '鸟巢': ('国家体育场 (鸟巢)', '北京'),
    '凯迪拉克中心': ('华熙LIVE·五棵松', '北京'),
    '五棵松': ('华熙LIVE·五棵松', '北京'),
    '工人体育场': ('北京工人体育场', '北京'),
    '工体': ('北京工人体育场', '北京'),
    '首都体育馆': ('首都体育馆', '北京'),
    '首体': ('首都体育馆', '北京'),
    '国家体育馆': ('国家体育馆', '北京'),
    '糖果': ('糖果TANGO', '北京'),
    '疆进酒': ('疆进酒·OMNI SPACE', '北京'),
    '福浪': ('福浪LIVEHOUSE', '北京'),
    '东市': ('东市·OMNI CLUB', '北京'),
    '乐空间': ('乐空间 YUE SPACE', '北京'),
    '东安湖': ('东安湖体育公园多功能体育馆', '成都'),
    '凤凰山': ('凤凰山体育公园综合体育馆', '成都'),
    '华熙LIVE·528': ('华熙LIVE·528M空间', '成都'),
    '正火艺术中心': ('正火艺术中心', '成都'),
    '梵木创艺区': ('梵木创艺区', '成都'),
    'CH8': ('CH8冇独空间', '成都'),
    '大麦66': ('大麦·66LiveHouse', '杭州'),
    '黄龙体育中心': ('黄龙体育中心体育馆', '杭州'),
    '杭州奥体中心': ('杭州奥体中心体育场 (大莲花)', '杭州'),
    '大莲花': ('杭州奥体中心体育场 (大莲花)', '杭州'),
    '蛙厂': ('蛙厂RMMF', '杭州'),
    '酒球会': ('九莱福 (酒球会)', '杭州'),
    '南京奥体中心': ('南京奥体中心体育馆', '南京'),
    '奥体中心': ('奥体中心体育馆', '南京'),
    '青奥体育公园': ('南京青奥体育公园体育馆', '南京'),
    '1701': ('1701 Live House Max', '南京'),
    '稻香音乐空间': ('稻香音乐空间', '南京'),
    '宝能广州国际体育演艺中心': ('广州宝能观致文化中心', '广州'),
    '宝能': ('广州宝能观致文化中心', '广州'),
    '海心沙': ('海心沙亚运公园', '广州'),
    '太空间': ('太空间Livehouse', '广州'),
    '声音共和': ('声音共和Livehouse', '广州'),
    'SD Livehouse': ('SD Livehouse', '广州'),
    '中央车站': ('中央车站展演中心', '广州'),
    '深圳湾体育中心': ('华润深圳湾体育中心“春茧”体育馆', '深圳'),
    '春茧': ('华润深圳湾体育中心“春茧”体育馆', '深圳'),
    '大运中心': ('深圳大运中心体育场', '深圳'),
    'B10': ('B10现场', '深圳'),
    'HOU LIVE': ('HOU LIVE', '深圳'),
    'NUBOND': ('NUBOND AIR', '深圳'),
    'VOX': ('VOX LIVEHOUSE', '武汉'),
    '不晚InTime': ('不晚InTime Live', '武汉'),
    '五百里': ('五百里LIVE', '昆明'),
    '坚果': ('坚果NUTS LIVEHOUSE', '重庆'),
    '西演SPACE': ('西演SPACE·塞斯拾陆', '西安'),
    '星球工厂': ('星球工厂LIVEHOUSE', '西安'),
    '达丰空间': ('达丰空间', '长沙'),
  };

  /// 常见全球巡演城市词典（支持中/日/英大小写无关边界匹配）
  static const List<String> _knownCities = [
    // 中国大陆及港澳台
    '上海', '北京', '广州', '深圳', '成都', '杭州', '南京', '武汉', '重庆', '西安',
    '长沙', '苏州', '天津', '郑州', '青岛', '厦门', '福州', '合肥', '济南', '昆明',
    '沈阳', '大连', '哈尔滨', '长春', '南昌', '南宁', '贵阳', '太原', '石家庄', '珠海',
    '佛山', '东莞', '宁波', '无锡', '常州', '温州', '嘉兴', '绍兴', '南通', '徐州',
    '烟台', '潍坊', '威海', '海口', '三亚', '兰州', '银川', '西宁', '乌鲁木齐', '呼和浩特',
    '香港', '澳门', '澳門', '台北', '臺北', '高雄', '台中', '臺中', '台南', '新北', '桃园', '桃園',
    // 日本
    '东京', '東京', '大阪', '横滨', '横浜', '名古屋', '福冈', '福岡', '札幌',
    '京都', '神户', '神戸', '埼玉', 'さいたま', '千叶', '千葉', '仙台', '广岛', '広島',
    'Tokyo', 'Osaka', 'Yokohama', 'Nagoya', 'Fukuoka', 'Sapporo', 'Kyoto',
    'Kobe', 'Saitama', 'Chiba', 'Sendai',
    // 亚太 / 欧美 / 澳新主流巡演城市（复合多词城市置于单词前缀之前，避免 Miami 抢先命中 Miami Gardens）
    'Miami Gardens', 'San Francisco', 'Los Angeles', 'Kuala Lumpur',
    'Mexico City', 'New York', 'Hong Kong', 'Las Vegas', 'San Diego',
    'Taipei', 'Kaohsiung', 'Macau', 'Seoul', 'Busan', 'Singapore',
    'Bangkok', 'Jakarta', 'Manila', 'Sydney', 'Melbourne',
    'Brisbane', 'Auckland',
    'London', 'Manchester', 'Birmingham', 'Glasgow', 'Dublin', 'Edinburgh',
    'Paris', 'Berlin', 'Munich', 'Hamburg', 'Cologne', 'Frankfurt',
    'Amsterdam', 'Rotterdam', 'Brussels', 'Antwerp', 'Madrid', 'Barcelona',
    'Milan', 'Rome', 'Vienna', 'Zurich', 'Stockholm', 'Copenhagen', 'Oslo',
    'Warsaw', 'Prague', 'Lisbon',
    'Brooklyn', 'Inglewood',
    'Chicago', 'Boston', 'Seattle', 'Austin', 'Dallas', 'Houston', 'Miami',
    'Atlanta', 'Denver', 'Philadelphia',
    'Washington', 'Nashville', 'Phoenix', 'Portland', 'Minneapolis',
    'Toronto', 'Vancouver', 'Montreal',
  ];

  static const Map<String, int> _englishMonthMap = {
    'jan': 1, 'january': 1,
    'feb': 2, 'february': 2,
    'mar': 3, 'march': 3,
    'apr': 4, 'april': 4,
    'may': 5,
    'jun': 6, 'june': 6,
    'jul': 7, 'july': 7,
    'aug': 8, 'august': 8,
    'sep': 9, 'sept': 9, 'september': 9,
    'oct': 10, 'october': 10,
    'nov': 11, 'november': 11,
    'dec': 12, 'december': 12,
  };

  /// 解析主入口
  Future<ParsedTicketResult> parse(String rawInput) async {
    final text = rawInput.trim();
    if (text.isEmpty) {
      return const ParsedTicketResult(
        platform: TicketPlatform.other,
        confidence: ParseConfidence.linkOnly,
        statusMessage: '未检测到有效内容',
      );
    }

    // 1. 优先提取口令/订单文本中的纯文本语义
    final textLayer = extractFromShareText(text);
    final extractedUrl = textLayer.sourceUrl;

    // 2. 若没有任何 URL，直接返回纯文本智能分析结果
    if (extractedUrl == null || extractedUrl.isEmpty) {
      final inferredCity = textLayer.city ??
          _extractCityFromText(
            '${textLayer.title ?? ''} ${textLayer.venue ?? ''}',
          );
      final inferredArtist =
          textLayer.artist ?? _inferArtistFromTitle(textLayer.title);
      final effectiveCurrency =
          textLayer.currency ??
          _inferCurrencyByContext(
            textLayer.platform,
            detectedCity: inferredCity,
            rawText: text,
          );
      final enriched = ParsedTicketResult(
        platform: textLayer.platform,
        title: textLayer.title,
        artist: inferredArtist,
        venue: textLayer.venue,
        city: inferredCity,
        eventDate: textLayer.eventDate,
        currency: effectiveCurrency,
        priceAmount: textLayer.priceAmount,
        seatInfo: textLayer.seatInfo,
        confidence: ParseConfidence.linkOnly,
        statusMessage: '',
      );
      final conf = _evaluateConfidence(enriched);
      return ParsedTicketResult(
        platform: enriched.platform,
        title: enriched.title,
        artist: enriched.artist,
        venue: enriched.venue,
        city: enriched.city,
        eventDate: enriched.eventDate,
        currency: enriched.currency,
        priceAmount: enriched.priceAmount,
        seatInfo: enriched.seatInfo,
        confidence: conf,
        statusMessage: _buildFilledFieldsSummary(enriched, conf),
      );
    }

    // 3. 有 URL：先解包短链（含淘宝/大麦 m.tb.cn JS 二次跳转、canonical 等）
    TicketPlatform currentPlatform = textLayer.platform;
    String finalUrl = extractedUrl;
    String? preFetchedHtml;
    ParsedTicketResult? apiResult;

    try {
      final unwrapped = await _unwrapShortLinkAndRedirect(extractedUrl);
      finalUrl = unwrapped.$1;
      preFetchedHtml = unwrapped.$2;
      final detectedByFinalUrl = TicketPlatform.detect(
        url: finalUrl,
        rawText: text,
      );
      if (detectedByFinalUrl != TicketPlatform.other) {
        currentPlatform = detectedByFinalUrl;
      }

      // 3.2 针对主流平台走专用开放 API / SSR 直连通道
      apiResult = await _fetchViaPlatformDedicatedChannel(
        finalUrl,
        currentPlatform,
        preFetchedHtml: preFetchedHtml,
      );

      // 3.3 若专用通道未完全解析，走通用网页 JSON-LD + Microdata + SPA 状态树 + DOM 降级
      if (apiResult == null ||
          apiResult.title == null ||
          apiResult.venue == null ||
          apiResult.eventDate == null) {
        final webResult = await _fetchViaUniversalWebScrape(
          finalUrl,
          currentPlatform,
          preFetchedHtml: preFetchedHtml,
        );
        apiResult =
            apiResult != null ? apiResult.mergeWith(webResult) : webResult;
      }
    } catch (_) {
      // 网络超时或 Cloudflare 403 反爬时优雅降级至 URL Slug 离线提取层 + 口令文本层
    }

    // 3.4 抗防爬 URL Slug 零网络提取兜底（Ticketmaster / Live Nation / Eventbrite / DICE / AXS 即使 403 也能抽出字段！）
    final slugLayer = extractFromUrlSlug(finalUrl, currentPlatform);

    // 4. 聚合数据：有效网页层 > 口令文本层 > URL Slug 兜底层（严格防过期短链/404 页覆盖用户显式口令）
    final bool hasValidApiEvent =
        apiResult != null &&
        apiResult.title != null &&
        apiResult.title!.trim().isNotEmpty &&
        !_isGenericSiteTitle(apiResult.title!);

    ParsedTicketResult merged;
    if (apiResult == null) {
      merged = slugLayer != null ? textLayer.mergeWith(slugLayer) : textLayer;
    } else if (hasValidApiEvent) {
      merged = apiResult.mergeWith(textLayer);
      if (slugLayer != null) {
        merged = merged.mergeWith(slugLayer);
      }
    } else {
      merged = textLayer.mergeWith(apiResult);
      if (slugLayer != null) {
        merged = merged.mergeWith(slugLayer);
      }
    }

    final effectivePlatform = currentPlatform != TicketPlatform.other
        ? currentPlatform
        : merged.platform;
    final inferredCity = merged.city ??
        _extractCityFromText('${merged.title ?? ''} ${merged.venue ?? ''}');
    final inferredArtist = merged.artist ?? _inferArtistFromTitle(merged.title);
    final effectiveCurrency =
        merged.currency ??
        _inferCurrencyByContext(
          effectivePlatform,
          detectedCity: inferredCity,
          url: finalUrl,
          rawText: text,
        );

    final finalResult = ParsedTicketResult(
      platform: effectivePlatform,
      sourceUrl: extractedUrl,
      resolvedUrl: finalUrl,
      title: merged.title,
      artist: inferredArtist,
      venue: merged.venue,
      city: inferredCity,
      eventDate: merged.eventDate,
      currency: effectiveCurrency,
      priceAmount: merged.priceAmount,
      seatInfo: merged.seatInfo,
      posterUrl: merged.posterUrl,
      confidence: ParseConfidence.linkOnly,
      statusMessage: '',
    );

    final conf = _evaluateConfidence(finalResult);
    return ParsedTicketResult(
      platform: finalResult.platform,
      sourceUrl: finalResult.sourceUrl,
      resolvedUrl: finalResult.resolvedUrl,
      title: finalResult.title,
      artist: finalResult.artist,
      venue: finalResult.venue,
      city: finalResult.city,
      eventDate: finalResult.eventDate,
      currency: finalResult.currency,
      priceAmount: finalResult.priceAmount,
      seatInfo: finalResult.seatInfo,
      posterUrl: finalResult.posterUrl,
      confidence: conf,
      statusMessage: _buildFilledFieldsSummary(finalResult, conf),
    );
  }

  /// 根据区域域名、平台、城市与语种上下文智能推导默认币种（如 .co.uk -> £、台北 -> NT$、Berlin -> €、东京 -> JP¥）
  String _inferCurrencyByContext(
    TicketPlatform platform, {
    String? detectedCity,
    String? url,
    String? rawText,
  }) {
    if (url != null && url.isNotEmpty) {
      final u = url.toLowerCase();
      if (u.contains('.co.uk') || u.contains('.uk/')) return '£';
      if (u.contains('.de/') ||
          u.contains('.fr/') ||
          u.contains('.nl/') ||
          u.contains('.es/') ||
          u.contains('.it/') ||
          u.contains('.ie/') ||
          u.contains('.at/') ||
          u.contains('.be/')) {
        return '€';
      }
      if (u.contains('.jp/') || u.endsWith('.jp')) return 'JP¥';
      if (u.contains('.hk/') || u.endsWith('.hk')) return 'HK\$';
      if (u.contains('.tw/') || u.endsWith('.tw')) return 'NT\$';
      if (u.contains('.cn/') || u.endsWith('.cn')) return '¥';
    }

    if (platform != TicketPlatform.other) {
      return platform.defaultCurrency;
    }

    final text = rawText ?? '';
    const jpCities = {
      'Tokyo', 'Osaka', 'Yokohama', 'Nagoya', 'Fukuoka', 'Sapporo',
      'Kyoto', 'Kobe', 'Saitama', 'Chiba', 'Sendai',
      '东京', '大阪', '横滨', '名古屋', '福冈', '札幌', '京都', '神户', '埼玉', '千叶',
    };
    const ukCities = {'London', 'Manchester', 'Birmingham', 'Glasgow', 'Edinburgh'};
    const euroCities = {
      'Paris', 'Berlin', 'Munich', 'Hamburg', 'Cologne', 'Frankfurt',
      'Amsterdam', 'Rotterdam', 'Brussels', 'Antwerp', 'Madrid', 'Barcelona',
      'Milan', 'Rome', 'Vienna', 'Dublin', 'Lisbon',
    };
    const twCities = {'台北', '高雄', '台中', '台南', '新北', '桃园', 'Taipei', 'Kaohsiung'};
    const hkMoCities = {'香港', 'Hong Kong', '澳门', 'Macau'};

    if (jpCities.contains(detectedCity) ||
        RegExp(r'[\u3040-\u30ff]|会場|開演|開場|料金|整理番号|円').hasMatch(text)) {
      return 'JP¥';
    }
    if (ukCities.contains(detectedCity)) return '£';
    if (euroCities.contains(detectedCity)) return '€';
    if (twCities.contains(detectedCity)) return 'NT\$';
    if (hkMoCities.contains(detectedCity)) return 'HK\$';

    // 若为中文语境（且非日/台/港），默认人民币 ¥
    if (RegExp(r'[\u4e00-\u9fa5]').hasMatch(detectedCity ?? '') ||
        RegExp(r'票价|实付|演出|演唱会|专场|场馆|看台|内场|元').hasMatch(text)) {
      return '¥';
    }
    return '\$';
  }

  /// 抗防爬 URL Slug 零网络解析（当 Ticketmaster / Eventbrite / DICE / AXS / StubHub / Eventim / See Tickets 返回 403 时，直接从路径提取演出名、艺人、场馆、城市与日期）
  ParsedTicketResult? extractFromUrlSlug(String url, TicketPlatform platform) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.pathSegments.isEmpty) return null;

    final host = uri.host.toLowerCase();
    final segments = uri.pathSegments.where((s) => s.trim().isNotEmpty).toList();
    if (segments.isEmpty) return null;

    String? slug;
    String? explicitVenueSlug;
    if (host.contains('ticketmaster.') ||
        host.contains('livenation.') ||
        host.contains('stubhub.')) {
      // 格式：/<artist-tour-city-state-MM-DD-YYYY>/event/<id>
      final eventIdx = segments.indexOf('event');
      if (eventIdx > 0) {
        slug = segments[eventIdx - 1];
      } else if (segments.first.contains('-')) {
        slug = segments.first;
      }
    } else if (host.contains('eventbrite.')) {
      // 格式：/e/<event-name-tickets-1234567890>
      final eIdx = segments.indexOf('e');
      if (eIdx >= 0 && eIdx + 1 < segments.length) {
        slug = segments[eIdx + 1];
      }
    } else if (host.contains('dice.fm')) {
      // 格式：/event/<5charId>-<artist-date-venue-city-tickets>
      final eIdx = segments.indexOf('event');
      if (eIdx >= 0 && eIdx + 1 < segments.length) {
        slug = segments[eIdx + 1].replaceFirst(RegExp(r'^[a-z0-9]{4,8}-'), '');
      }
    } else if (host.contains('axs.com') || host.contains('axs.co.uk')) {
      // 格式：/events/<id>/<artist-tour-tickets>
      final eIdx = segments.indexOf('events');
      if (eIdx >= 0 && eIdx + 2 < segments.length) {
        slug = segments[eIdx + 2];
      }
    } else if (host.contains('seetickets.')) {
      // 格式：/event/<event-name>/<venue-name>/<id>
      final eIdx = segments.indexOf('event');
      if (eIdx >= 0 && eIdx + 1 < segments.length) {
        slug = segments[eIdx + 1];
        if (eIdx + 2 < segments.length &&
            !RegExp(r'^\d+$').hasMatch(segments[eIdx + 2])) {
          explicitVenueSlug = segments[eIdx + 2];
        }
      }
    } else if (host.contains('eventim.') ||
        host.contains('oeticket.') ||
        host.contains('ticketone.')) {
      // 格式：/event/<artist-tour-venue-123456>/
      final eIdx = segments.indexOf('event');
      if (eIdx >= 0 && eIdx + 1 < segments.length) {
        slug = segments[eIdx + 1];
      }
    } else if (host.contains('seatgeek.')) {
      // 格式：/<artist-tickets>/<city-venue-YYYY-MM-DD>/...
      if (segments.isNotEmpty && segments.first.contains('-')) {
        slug = segments.length >= 2 && segments[1].contains('-')
            ? '${segments[0]}-${segments[1]}'
            : segments[0];
      }
    }

    if (slug == null || slug.length < 4 || !slug.contains('-')) return null;

    final decodedSlug = Uri.decodeComponent(slug);
    // 跳过明显无语义的占位 demo slug（如 demo2026 / yoasobi2026）
    if (RegExp(r'^(?:demo|test|sample)\d*$', caseSensitive: false)
        .hasMatch(decodedSlug)) {
      return null;
    }

    // 1. 提取 Ticketmaster/StubHub 尾部日期 MM-DD-YYYY（如 -07-26-2026）或 YYYY-MM-DD
    DateTime? slugDate;
    var cleaned = decodedSlug;
    final tmDateMatch = RegExp(
      r'-(\d{2})-(\d{2})-(20\d{2})(?:$|-)',
    ).firstMatch(cleaned);
    if (tmDateMatch != null) {
      final m = int.tryParse(tmDateMatch.group(1)!) ?? 0;
      final d = int.tryParse(tmDateMatch.group(2)!) ?? 0;
      final y = int.tryParse(tmDateMatch.group(3)!) ?? 0;
      if (m >= 1 && m <= 12 && d >= 1 && d <= 31) {
        slugDate = _safeDateTime(y, m, d, 19, 30);
      }
      cleaned = cleaned.substring(0, tmDateMatch.start);
    } else {
      final isoSlugDate = RegExp(
        r'-(20\d{2})-(\d{2})-(\d{2})(?:$|-)',
      ).firstMatch(cleaned);
      if (isoSlugDate != null) {
        final y = int.tryParse(isoSlugDate.group(1)!) ?? 0;
        final m = int.tryParse(isoSlugDate.group(2)!) ?? 0;
        final d = int.tryParse(isoSlugDate.group(3)!) ?? 0;
        slugDate = _safeDateTime(y, m, d, 19, 30);
        cleaned = cleaned.substring(0, isoSlugDate.start);
      }
    }

    // 2. 清理尾部 tickets-123456 / -tickets / 尾部数字 ID
    cleaned = cleaned
        .replaceAll(RegExp(r'-tickets(?:-\d+)?$', caseSensitive: false), '')
        .replaceAll(RegExp(r'-\d{6,}$'), '')
        .replaceAll('-', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    if (cleaned.length < 3) return null;

    // 3. 识别 DICE 风格的 "18th oct" 英文短日期
    slugDate ??= _extractDateTime(cleaned, platform: platform);

    // 4. 提取城市与知名场馆（同时兼容 See Tickets 独立场馆路径段）
    final venueProbe = explicitVenueSlug != null
        ? '${explicitVenueSlug.replaceAll('-', ' ')} $cleaned'
        : cleaned;
    final venueInfo = _extractVenueAndCitySmart(venueProbe);
    final city = venueInfo['city'] ?? _extractCityFromText(venueProbe);
    final venue =
        venueInfo['venue'] ??
        (explicitVenueSlug != null
            ? _toTitleCaseIfAllLower(explicitVenueSlug.replaceAll('-', ' '))
            : null);

    // 5. Title Case 美化英文标题（剥离 DICE 内嵌日期段、尾部城市/州与重复场馆）
    var titleWords = cleaned;
    if (host.contains('dice.fm')) {
      final diceDateSplit = RegExp(
        r'\s+\d{1,2}(?:st|nd|rd|th)?\s+(?:jan|feb|mar|apr|may|jun|jul|aug|sep|sept|oct|nov|dec)[a-z]*\b.*$',
        caseSensitive: false,
      ).firstMatch(titleWords);
      if (diceDateSplit != null && diceDateSplit.start >= 3) {
        titleWords = titleWords.substring(0, diceDateSplit.start).trim();
      }
    }
    if (city != null) {
      titleWords = titleWords
          .replaceAll(
            RegExp(
              '\\s+${RegExp.escape(city)}(?:\\s+(?:florida|california|texas|new york|illinois|massachusetts|washington|georgia|nevada|ontario|england|uk|germany|france))?\$',
              caseSensitive: false,
            ),
            '',
          )
          .trim();
    }
    if (titleWords.isEmpty) titleWords = cleaned;
    final prettyTitle = _toTitleCaseIfAllLower(titleWords);
    final inferredArtist = _inferArtistFromTitle(prettyTitle);

    return ParsedTicketResult(
      platform: platform,
      title: prettyTitle,
      artist: inferredArtist,
      venue: venue,
      city: city,
      eventDate: slugDate,
      currency: _inferCurrencyByContext(
        platform,
        detectedCity: city,
        url: url,
      ),
      confidence: ParseConfidence.partial,
      statusMessage: 'URL Slug 智能解析完成',
    );
  }

  String _toTitleCaseIfAllLower(String input) {
    if (input != input.toLowerCase()) return input;
    const minorWords = {'of', 'the', 'at', 'in', 'on', 'and', 'for', 'to', 'a'};
    final words = input.split(' ');
    return words
        .asMap()
        .entries
        .map((e) {
          final w = e.value;
          if (w.isEmpty) return w;
          if (e.key > 0 && minorWords.contains(w)) return w;
          return w[0].toUpperCase() + w.substring(1);
        })
        .join(' ');
  }

  /// 生成清晰的解析反馈提示，直观告知用户自动填入了哪些字段
  String _buildFilledFieldsSummary(ParsedTicketResult r, ParseConfidence conf) {
    final fields = <String>[];
    if (r.title != null && r.title!.isNotEmpty) fields.add('名称');
    if (r.artist != null && r.artist!.isNotEmpty) fields.add('艺人');
    if (r.eventDate != null) fields.add('时间');
    if (r.venue != null && r.venue!.isNotEmpty) fields.add('场馆');
    if (r.city != null && r.city!.isNotEmpty) fields.add('城市');
    if (r.priceAmount != null && r.priceAmount!.isNotEmpty) fields.add('票价');
    if (r.seatInfo != null && r.seatInfo!.isNotEmpty) fields.add('座位');
    if (r.posterUrl != null && r.posterUrl!.isNotEmpty) fields.add('海报');

    final pName = r.platform != TicketPlatform.other
        ? '【${r.platform.displayName}】'
        : '';

    if (fields.isNotEmpty) {
      return '已从$pName自动填入：${fields.join('、')}';
    }
    if (r.platform != TicketPlatform.other) {
      return '已识别$pName平台，该链接需登录或受防爬保护，建议直接复制带文字的分享口令解析';
    }
    return '未能从文本中识别出结构化字段，请手动补充';
  }

  /// 解包短链接与二次 JS 跳转（支持 m.tb.cn / b23.tv / dpurl.cn / link.dice.fm / meta refresh / canonical）
  Future<(String finalUrl, String? html)> _unwrapShortLinkAndRedirect(
    String initialUrl,
  ) async {
    String currentUrl = initialUrl;
    String? htmlBody;

    try {
      final res = await _dio.get<List<int>>(
        currentUrl,
        options: Options(followRedirects: true, maxRedirects: 6),
      );
      final real = res.realUri.toString();
      if (real.isNotEmpty && real != currentUrl) {
        currentUrl = real;
      }
      if (res.data != null && res.data!.isNotEmpty) {
        final contentType = res.headers.value('content-type') ?? '';
        htmlBody = _decodeHtmlBytes(
          Uint8List.fromList(res.data!),
          contentTypeHeader: contentType,
        );

        final embeddedUrlPatterns = [
          RegExp(
            r'''(?:var\s+url|location\.href|window\.location)\s*=\s*['"](https?://[^'"]+)['"]''',
            caseSensitive: false,
          ),
          RegExp(
            r'''"url"\s*:\s*"(https?:\\?/\\?/(?:detail|m)\.damai\.cn[^"]+)"''',
            caseSensitive: false,
          ),
          RegExp(
            r'''(https?://(?:detail|m)\.damai\.cn/[^\s"'<>]+)''',
            caseSensitive: false,
          ),
          RegExp(
            r'''(https?://(?:wap|www)\.showstart\.com/[^\s"'<>]+)''',
            caseSensitive: false,
          ),
          RegExp(
            r'''(https?://show\.maoyan\.com/[^\s"'<>]+)''',
            caseSensitive: false,
          ),
          RegExp(
            r'''(https?://show\.bilibili\.com/[^\s"'<>]+)''',
            caseSensitive: false,
          ),
          RegExp(
            r'''content=["']\d+;\s*url=(https?://[^"']+)["']''',
            caseSensitive: false,
          ),
        ];

        final bodyText = htmlBody;
        for (final pat in embeddedUrlPatterns) {
          final m = pat.firstMatch(bodyText);
          if (m != null && m.group(1) != null) {
            final candidate = m.group(1)!.replaceAll(r'\/', '/').trim();
            if (candidate.startsWith('http') && candidate != currentUrl) {
              currentUrl = candidate;
              htmlBody = null;
              break;
            }
          }
        }
      }
    } catch (_) {}

    return (currentUrl, htmlBody);
  }

  /// 针对主流平台的专用数据通道（大麦、B站、秀动、猫眼、票星球、KKTIX）
  Future<ParsedTicketResult?> _fetchViaPlatformDedicatedChannel(
    String url,
    TicketPlatform platform, {
    String? preFetchedHtml,
  }) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return null;

    // ================= 1. 大麦 (Damai) 专用 SSR / DataDefault 通道 =================
    if (platform == TicketPlatform.damai || url.contains('damai.cn')) {
      final itemId = uri.queryParameters['id'] ??
          uri.queryParameters['itemId'] ??
          uri.queryParameters['projectId'] ??
          RegExp(r'(?:id|itemId|projectId)=(\d+)').firstMatch(url)?.group(1);
      if (itemId != null) {
        try {
          final res = await _dio.get<List<int>>(
            'https://detail.damai.cn/item.htm?id=$itemId',
            options: Options(headers: {'User-Agent': _desktopUserAgent}),
          );
          if (res.data != null && res.data!.isNotEmpty) {
            final html = _decodeHtmlBytes(
              Uint8List.fromList(res.data!),
              contentTypeHeader: res.headers.value('content-type') ?? '',
            );
            final dataDefaultMatch = RegExp(
              r'<div[^>]+id=["\x27]dataDefault["\x27][^>]*>([\s\S]*?)</div>',
              caseSensitive: false,
            ).firstMatch(html);
            if (dataDefaultMatch != null) {
              final rawJson = dataDefaultMatch.group(1)?.trim();
              if (rawJson != null && rawJson.startsWith('{')) {
                final decoded = jsonDecode(rawJson);
                if (decoded is Map<String, dynamic>) {
                  final deep = _deepExtractFromJsonMap(
                    decoded,
                    TicketPlatform.damai,
                  );
                  if (deep != null && deep.title != null) return deep;
                }
              }
            }
            final htmlParsed = _parseHtmlDocument(
              htmlContent: html,
              platform: TicketPlatform.damai,
            );
            if (htmlParsed.title != null) return htmlParsed;
          }
        } catch (_) {}
      }
    }

    // ================= 2. B站会员购 (Bilibili) 官方开放接口 =================
    if (platform == TicketPlatform.bilibili || url.contains('bilibili.com')) {
      final id = uri.queryParameters['id'] ??
          RegExp(r'(?:id=|project/)(\d+)(?=$|[/?#&])').firstMatch(url)?.group(1);
      if (id != null) {
        for (final endpoint in [
          'https://show.bilibili.com/api/ticket/project/getV2?version=134&id=$id',
          'https://show.bilibili.com/api/ticket/project/get?version=134&id=$id',
        ]) {
          try {
            final res = await _dio.get<List<int>>(endpoint);
            final rawStr = _extractStringFromResponse(res.data);
            final decoded = jsonDecode(rawStr);
            final data = decoded is Map ? decoded['data'] : null;
            if (data is Map) {
              final name = _decodeHtmlEntities(data['name']?.toString());
              final venueInfo = data['venue_info'];
              final venueName = _decodeHtmlEntities(
                (venueInfo is Map ? venueInfo['name'] : null)?.toString(),
              );
              final cityName = (data['city_name'] ??
                      data['city'] ??
                      (venueInfo is Map ? venueInfo['city_name'] : null))
                  ?.toString();
              final startTime = data['start_time'] as num?;
              final cover =
                  (data['cover'] ?? data['performance_image'])?.toString();
              final priceLow = (data['price_low'] as num?)?.toDouble();
              final priceHigh = (data['price_high'] as num?)?.toDouble();
              final performersList = (data['performers'] ?? data['guests'])
                      is List
                  ? ((data['performers'] ?? data['guests']) as List)
                        .map(
                          (e) =>
                              e is Map ? e['name']?.toString() : e.toString(),
                        )
                        .whereType<String>()
                        .where((s) => s.trim().isNotEmpty)
                        .join(' / ')
                  : null;

              DateTime? evtDate;
              if (startTime != null && startTime > 0) {
                evtDate = DateTime.fromMillisecondsSinceEpoch(
                  startTime.toInt() * 1000,
                );
              }

              final priceStr = priceLow != null && priceLow > 0
                  ? (priceLow >= 10000
                        ? (priceLow / 100).toStringAsFixed(0)
                        : priceLow.toStringAsFixed(0))
                  : (priceHigh != null && priceHigh > 0
                        ? (priceHigh >= 10000
                              ? (priceHigh / 100).toStringAsFixed(0)
                              : priceHigh.toStringAsFixed(0))
                        : null);

              if (name != null && name.isNotEmpty) {
                return ParsedTicketResult(
                  platform: TicketPlatform.bilibili,
                  title: name,
                  artist: performersList != null && performersList.isNotEmpty
                      ? performersList
                      : _inferArtistFromTitle(name),
                  venue: venueName,
                  city: cityName,
                  eventDate: evtDate,
                  priceAmount: priceStr,
                  posterUrl: cover?.startsWith('//') == true
                      ? 'https:$cover'
                      : cover,
                  confidence: ParseConfidence.full,
                  statusMessage: 'B站会员购数据解析成功',
                );
              }
            }
          } catch (_) {}
        }
      }
    }

    // ================= 3. 秀动 (ShowStart) PC SSR 直连通道 =================
    if (platform == TicketPlatform.showstart || url.contains('showstart.com')) {
      final actId = uri.queryParameters['activityId'] ??
          uri.queryParameters['id'] ??
          RegExp(r'(?:event|activityId|activity/detail)[/=_](\d+)(?=$|[/?#&])')
              .firstMatch(url)
              ?.group(1);
      if (actId != null) {
        try {
          final res = await _dio.get<List<int>>(
            'https://www.showstart.com/event/$actId',
            options: Options(headers: {'User-Agent': _desktopUserAgent}),
          );
          if (res.data != null && res.data!.isNotEmpty) {
            final rawHtml = _decodeHtmlBytes(
              Uint8List.fromList(res.data!),
              contentTypeHeader: res.headers.value('content-type') ?? '',
            );
            final parsed = parseHtmlContent(rawHtml, TicketPlatform.showstart);
            if (parsed.title != null) return parsed;
          }
        } catch (_) {}
      }
    }

    // ================= 4. 猫眼演出 (Maoyan) 官方 Ajax 接口 =================
    if (platform == TicketPlatform.maoyan || url.contains('maoyan.com')) {
      final perfId = uri.queryParameters['id'] ??
          uri.queryParameters['performanceId'] ??
          RegExp(r'(?:detail|performance|project)[/=_](\d+)(?=$|[/?#&])')
              .firstMatch(url)
              ?.group(1);
      if (perfId != null) {
        try {
          final res = await _dio.get<List<int>>(
            'https://show.maoyan.com/maoyansh/myshow/ajax/v2/performance/$perfId',
          );
          final rawStr = _extractStringFromResponse(res.data);
          final json = jsonDecode(rawStr);
          final data = json is Map ? json['data'] : null;
          if (data is Map) {
            final name = _decodeHtmlEntities(data['name']?.toString());
            final venueName = _decodeHtmlEntities(
              (data['venueName'] ?? data['shopName'])?.toString(),
            );
            final cityName = data['cityName']?.toString();
            final posterUrl = data['posterUrl']?.toString();
            final showTime =
                (data['showTime'] ?? data['showTimeRange'])?.toString();
            final priceRange =
                (data['priceRange'] ?? data['minPrice'])?.toString();

            DateTime? evtDate;
            if (showTime != null) {
              evtDate = _extractDateTime(showTime);
            }

            if (name != null && name.isNotEmpty) {
              return ParsedTicketResult(
                platform: TicketPlatform.maoyan,
                title: name,
                artist: _inferArtistFromTitle(name),
                venue: venueName,
                city: cityName,
                eventDate: evtDate,
                priceAmount:
                    RegExp(r'(\d+)').firstMatch(priceRange ?? '')?.group(1),
                posterUrl: posterUrl,
                confidence: ParseConfidence.full,
                statusMessage: '猫眼演出数据解析成功',
              );
            }
          }
        } catch (_) {}
      }
    }

    // ================= 5. KKTIX 官方 JSON 通道 =================
    if (platform == TicketPlatform.kktix || url.contains('kktix.cc')) {
      final slug = RegExp(r'events/([\w\-]+)').firstMatch(url)?.group(1);
      if (slug != null) {
        try {
          final host = uri.host.isNotEmpty ? uri.host : 'kktix.cc';
          final res = await _dio.get<List<int>>(
            'https://$host/events/$slug.json',
          );
          final rawStr = _extractStringFromResponse(res.data);
          final json = jsonDecode(rawStr);
          if (json is Map) {
            final name = _decodeHtmlEntities(json['name']?.toString());
            final startAt = json['start_at']?.toString();
            final coverUrl = json['cover_url']?.toString();
            final venue = _decodeHtmlEntities(
              (json['venue'] ?? json['location'])?.toString(),
            );
            DateTime? evtDate;
            if (startAt != null) {
              evtDate = DateTime.tryParse(startAt)?.toLocal();
            }
            return ParsedTicketResult(
              platform: TicketPlatform.kktix,
              title: name,
              artist: _inferArtistFromTitle(name),
              venue: venue,
              city: venue != null ? _extractCityFromText(venue) : null,
              eventDate: evtDate,
              posterUrl: coverUrl,
              confidence: ParseConfidence.partial,
              statusMessage: 'KKTIX 活动数据解析成功',
            );
          }
        } catch (_) {}
      }
    }

    return null;
  }

  /// 通用网页抓取 + JSON-LD + Microdata + SPA 状态树 + DOM 降级
  Future<ParsedTicketResult> _fetchViaUniversalWebScrape(
    String url,
    TicketPlatform platform, {
    String? preFetchedHtml,
  }) async {
    String htmlContent = preFetchedHtml ?? '';
    if (htmlContent.isEmpty) {
      final response = await _dio.get<List<int>>(url);
      final bytes = response.data;
      if (bytes == null || bytes.isEmpty) {
        return ParsedTicketResult(
          platform: platform,
          confidence: ParseConfidence.linkOnly,
          statusMessage: '未能获取网页数据',
        );
      }

      final contentType = response.headers.value('content-type') ?? '';
      htmlContent = _decodeHtmlBytes(
        Uint8List.fromList(bytes),
        contentTypeHeader: contentType,
      );
    }

    return parseHtmlContent(htmlContent, platform);
  }

  /// 纯 HTML 文本解析管线（JSON-LD -> SPA 深层状态树 -> DOM/OG/Microdata），可直接用于单元测试与离线 HTML 解析
  ParsedTicketResult parseHtmlContent(
    String htmlContent,
    TicketPlatform platform,
  ) {
    final jsonLdResult = _extractFromJsonLd(htmlContent, platform);
    final spaResult = _extractFromSpaStateOrHtml(htmlContent, platform);
    final domResult = _parseHtmlDocument(
      htmlContent: htmlContent,
      platform: platform,
    );

    ParsedTicketResult combined = domResult;
    if (spaResult != null) {
      combined = spaResult.mergeWith(combined);
    }
    if (jsonLdResult != null) {
      combined = jsonLdResult.mergeWith(combined);
    }
    return combined;
  }

  /// 提取网页中的 Schema.org Event / MusicEvent JSON-LD 结构化数据（欧美与日本主流票务标准）
  ParsedTicketResult? _extractFromJsonLd(
    String html,
    TicketPlatform platform,
  ) {
    final scriptRegex = RegExp(
      r'<script[^>]+type=["\x27]application/ld\+json["\x27][^>]*>([\s\S]*?)</script>',
      caseSensitive: false,
    );
    for (final match in scriptRegex.allMatches(html)) {
      final raw = match.group(1)?.trim();
      if (raw == null || raw.isEmpty) continue;
      try {
        final decoded = jsonDecode(raw);
        final eventMap = _findJsonLdEventNode(decoded);
        if (eventMap != null) {
          final rawName = _decodeHtmlEntities(eventMap['name']?.toString());
          final title = rawName != null ? _stripPlatformSuffix(rawName) : null;
          final startDateStr =
              (eventMap['startDate'] ?? eventMap['startTime'])?.toString();
          final evtDate = startDateStr != null
              ? (DateTime.tryParse(startDateStr)?.toLocal() ??
                    _extractDateTime(startDateStr))
              : null;

          // 解析 image
          String? poster;
          final imgNode = eventMap['image'];
          if (imgNode is String) {
            poster = imgNode;
          } else if (imgNode is List && imgNode.isNotEmpty) {
            final first = imgNode.first;
            poster = first is Map ? first['url']?.toString() : first.toString();
          } else if (imgNode is Map) {
            poster = imgNode['url']?.toString();
          }
          if (poster != null && poster.startsWith('//')) {
            poster = 'https:$poster';
          }

          // 解析 location (Place)
          String? venue;
          String? city;
          final loc = eventMap['location'];
          if (loc is Map) {
            venue = _decodeHtmlEntities(loc['name']?.toString());
            final addr = loc['address'];
            if (addr is Map) {
              city = _decodeHtmlEntities(
                (addr['addressLocality'] ?? addr['addressRegion'])?.toString(),
              );
              venue ??= _decodeHtmlEntities(addr['streetAddress']?.toString());
            } else if (addr is String) {
              final cleanAddr = _decodeHtmlEntities(addr) ?? addr;
              city = _extractCityFromText(cleanAddr);
              venue ??= cleanAddr;
            }
          } else if (loc is String) {
            venue = _decodeHtmlEntities(loc);
            city = venue != null ? _extractCityFromText(venue) : null;
          }

          // 解析 performer
          String? artist;
          final perf = eventMap['performer'] ?? eventMap['performers'];
          if (perf is Map) {
            artist = _decodeHtmlEntities(perf['name']?.toString());
          } else if (perf is List) {
            artist = perf
                .map(
                  (e) => _decodeHtmlEntities(
                    e is Map ? e['name']?.toString() : e.toString(),
                  ),
                )
                .whereType<String>()
                .where((s) => s.trim().isNotEmpty)
                .join(' / ');
          } else if (perf is String) {
            artist = _decodeHtmlEntities(perf);
          }

          // 解析 offers (支持单 Offer、AggregateOffer 和 List<Offer>)
          String? priceAmount;
          String? currency;
          final offers = eventMap['offers'];
          final offerList = offers is List ? offers : (offers != null ? [offers] : const []);
          double? lowestNumeric;
          for (final item in offerList) {
            if (item is Map) {
              final rawP =
                  (item['lowPrice'] ?? item['price'])?.toString() ?? '';
              final numMatch = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(rawP);
              if (numMatch != null) {
                final val = double.tryParse(numMatch.group(1)!);
                if (val != null &&
                    val > 0 &&
                    (lowestNumeric == null || val < lowestNumeric)) {
                  lowestNumeric = val;
                  priceAmount = numMatch.group(1);
                }
              }
              final rawCur = item['priceCurrency']?.toString();
              if (currency == null && rawCur != null && rawCur.isNotEmpty) {
                currency = _normalizeCurrencyCode(rawCur);
              }
            }
          }

          if (title != null && !_isGenericSiteTitle(title)) {
            return ParsedTicketResult(
              platform: platform,
              title: title,
              artist: (artist != null && artist.isNotEmpty)
                  ? artist
                  : _inferArtistFromTitle(title),
              venue: venue,
              city: city ?? _extractCityFromText('${venue ?? ''} $title'),
              eventDate: evtDate,
              currency: currency,
              priceAmount: priceAmount,
              posterUrl: poster,
              confidence: ParseConfidence.full,
              statusMessage: 'JSON-LD 结构化数据解析成功',
            );
          }
        }
      } catch (_) {}
    }
    return null;
  }

  Map<String, dynamic>? _findJsonLdEventNode(dynamic node) {
    if (node is Map<String, dynamic>) {
      final rawType = node['@type'];
      final typeStr = rawType is List
          ? rawType.join(' ').toLowerCase()
          : (rawType?.toString().toLowerCase() ?? '');
      if (typeStr.contains('event') ||
          typeStr.contains('concert') ||
          typeStr.contains('festival') ||
          (node.containsKey('startDate') && node.containsKey('name'))) {
        return node;
      }
      if (node['@graph'] is List) {
        for (final item in node['@graph'] as List) {
          final found = _findJsonLdEventNode(item);
          if (found != null) return found;
        }
      }
    } else if (node is List) {
      for (final item in node) {
        final found = _findJsonLdEventNode(item);
        if (found != null) return found;
      }
    }
    return null;
  }

  /// 从现代前端框架的全局状态变量中递归嗅探数据（Next.js / Nuxt / Vuex / SSR）
  ParsedTicketResult? _extractFromSpaStateOrHtml(
    String html,
    TicketPlatform platform,
  ) {
    final statePatterns = [
      RegExp(
        r'<script[^>]+id=["\x27]__NEXT_DATA__["\x27][^>]*>([\s\S]*?)</script>',
        caseSensitive: false,
      ),
      RegExp(
        r'<div[^>]+id=["\x27]dataDefault["\x27][^>]*>([\s\S]*?)</div>',
        caseSensitive: false,
      ),
      RegExp(
        r'window\.__INITIAL_STATE__\s*=\s*(\{.+?\});\s*</script>',
        dotAll: true,
      ),
      RegExp(
        r'window\.__INITIAL_DATA__\s*=\s*(\{.+?\});\s*</script>',
        dotAll: true,
      ),
      RegExp(r'window\.__INITIAL_STATE__\s*=\s*(\{.+?\});', dotAll: true),
      RegExp(r'window\.__INITIAL_DATA__\s*=\s*(\{.+?\});', dotAll: true),
      RegExp(r'window\.__SERVER_DATA__\s*=\s*(\{.+?\});', dotAll: true),
    ];

    for (final pattern in statePatterns) {
      final match = pattern.firstMatch(html);
      if (match != null) {
        final rawJson = match.group(1)?.trim();
        if (rawJson != null && rawJson.startsWith('{')) {
          try {
            final decoded = jsonDecode(rawJson);
            if (decoded is Map<String, dynamic>) {
              final extracted = _deepExtractFromJsonMap(decoded, platform);
              if (extracted != null && extracted.title != null) {
                return extracted;
              }
            }
          } catch (_) {}
        }
      }
    }
    return null;
  }

  /// 递归扫描多层 JSON 树（最多 7 层），自动提取嵌套的演出标题、场馆、城市、时间、艺人与海报
  ParsedTicketResult? _deepExtractFromJsonMap(
    Map<String, dynamic> root,
    TicketPlatform platform,
  ) {
    String? title;
    String? venue;
    String? city;
    String? artist;
    String? poster;
    String? priceStr;
    String? currency;
    DateTime? eventDate;

    void walk(dynamic node, int depth) {
      if (depth > 7 || node == null) return;
      if (node is Map) {
        for (final entry in node.entries) {
          final kLower = entry.key.toString().toLowerCase();
          final v = entry.value;

          if (v is String && v.trim().isNotEmpty) {
            final val = _decodeHtmlEntities(v.trim()) ?? v.trim();
            if (title == null &&
                const {
                  'projecttitle',
                  'projectname',
                  'itemname',
                  'activityname',
                  'actname',
                  'performancename',
                  'showname',
                  'eventname',
                  'title',
                  'name',
                }.contains(kLower)) {
              if (val.length >= 4 &&
                  val.length <= 120 &&
                  !_isGenericSiteTitle(val) &&
                  !val.startsWith('http')) {
                title = _stripPlatformSuffix(val);
              }
            }
            if (venue == null &&
                const {
                  'venuename',
                  'sitename',
                  'hallname',
                  'placename',
                  'fieldname',
                  'venue',
                  'shopname',
                }.contains(kLower)) {
              if (val.length >= 2 && val.length <= 60) {
                venue = val;
              }
            }
            if (city == null &&
                const {
                  'cityname',
                  'city',
                  'locationcity',
                  'addresslocality',
                }.contains(kLower)) {
              if (val.length >= 2 && val.length <= 24) {
                city = val.replaceAll(RegExp(r'市$'), '');
              }
            }
            if (artist == null &&
                const {
                  'artistname',
                  'artist',
                  'performer',
                  'actorname',
                  'actors',
                  'singer',
                  'lineup',
                }.contains(kLower)) {
              if (val.length >= 2 &&
                  val.length <= 60 &&
                  !_isGenericSiteTitle(val)) {
                artist = val;
              }
            }
            if (poster == null &&
                const {
                  'posterurl',
                  'poster',
                  'verticalpic',
                  'projectpic',
                  'mainimageurl',
                  'cover',
                  'coverurl',
                  'eventimage',
                }.contains(kLower)) {
              if (val.startsWith('http') || val.startsWith('//')) {
                poster = val.startsWith('//') ? 'https:$val' : val;
              }
            }
            if (eventDate == null &&
                const {
                  'showtime',
                  'showtimerange',
                  'starttime',
                  'startdate',
                  'eventdate',
                  'performtime',
                }.contains(kLower)) {
              eventDate =
                  DateTime.tryParse(val)?.toLocal() ?? _extractDateTime(val);
            }
            if (currency == null &&
                const {'currency', 'pricecurrency', 'currencycode'}
                    .contains(kLower)) {
              currency = _normalizeCurrencyCode(val);
            }
            if (priceStr == null &&
                const {
                  'pricestr',
                  'pricerange',
                  'lowprice',
                  'minprice',
                  'ticketprice',
                  'price',
                }.contains(kLower)) {
              final m = RegExp(r'(\d{1,6}(?:\.\d{1,2})?)').firstMatch(val);
              if (m != null) priceStr = m.group(1);
            }
          } else if (v is num) {
            if (eventDate == null &&
                const {'starttime', 'showtime', 'performtime'}
                    .contains(kLower)) {
              final ts = v.toInt();
              if (ts > 1600000000 && ts < 4000000000) {
                eventDate = DateTime.fromMillisecondsSinceEpoch(ts * 1000);
              } else if (ts > 1600000000000) {
                eventDate = DateTime.fromMillisecondsSinceEpoch(ts);
              }
            }
            if (priceStr == null &&
                const {'lowprice', 'minprice', 'price'}.contains(kLower) &&
                v > 0) {
              priceStr = v == v.roundToDouble()
                  ? v.toInt().toString()
                  : v.toStringAsFixed(2);
            }
          } else if (v is Map || v is List) {
            walk(v, depth + 1);
          }
        }
      } else if (node is List) {
        for (final item in node.take(15)) {
          walk(item, depth + 1);
        }
      }
    }

    walk(root, 0);

    if (title == null) return null;
    return ParsedTicketResult(
      platform: platform,
      title: title,
      artist: artist ?? _inferArtistFromTitle(title),
      venue: venue,
      city: city ?? _extractCityFromText('${venue ?? ''} $title'),
      eventDate: eventDate,
      currency: currency,
      priceAmount: priceStr,
      posterUrl: poster,
      confidence: ParseConfidence.full,
      statusMessage: '单页应用首屏数据提取成功',
    );
  }

  /// 纯口令长文本 / 英文确认邮件 / 日文当选通知 / 购票短信智能语义分析
  ParsedTicketResult extractFromShareText(String rawText) {
    // 1. 提取 HTTP 链接
    final urlRegex = RegExp(
      r'https?://[A-Za-z0-9\-._~:/?#\[\]@!$&()*+,;=%]+',
      caseSensitive: false,
    );
    final urlMatch = urlRegex.firstMatch(rawText);
    final extractedUrl = urlMatch?.group(0)?.replaceAll(
      RegExp(r'[，。！？、）》」】\]\)]+$'),
      '',
    );

    // 2. 识别平台
    final platform = TicketPlatform.detect(url: extractedUrl, rawText: rawText);

    // 3. 剥离 URL 与淘口令乱码后缀，保留纯净文本用于分词分析
    final cleanText = rawText
        .replaceAll(urlRegex, ' ')
        .replaceAll(RegExp(r'[￥$€¢][A-Za-z0-9]{6,14}[￥$€¢]'), ' ')
        .replaceAll(RegExp(r'h:/\d+\s*\S+'), ' ')
        .trim();

    // 4. 智能提取各核心字段
    final extractedTitle = _extractConcertTitle(cleanText);
    final extractedDate = _extractDateTime(cleanText, platform: platform);
    final venueAndCity = _extractVenueAndCitySmart(cleanText);
    final extractedVenue = venueAndCity['venue'];
    final extractedCity =
        venueAndCity['city'] ??
        _extractCityFromText('$cleanText ${extractedTitle ?? ''}');
    String? extractedArtist = _extractArtistExplicit(cleanText);
    final priceInfo = _extractPriceAndCurrency(
      cleanText,
      platform,
      detectedCity: extractedCity,
    );
    final extractedSeat = _extractSeatInfo(cleanText);
    extractedArtist ??= _inferArtistFromTitle(extractedTitle);

    return ParsedTicketResult(
      platform: platform,
      sourceUrl: extractedUrl,
      title: extractedTitle,
      artist: extractedArtist,
      venue: extractedVenue,
      city: extractedCity,
      eventDate: extractedDate,
      currency: priceInfo['currency'],
      priceAmount: priceInfo['price'],
      seatInfo: extractedSeat,
      confidence: ParseConfidence.partial,
      statusMessage: '口令文本解析完成',
    );
  }

  /// 核心艺人推断算法：兼容中/日/英巡演标题（支持冒号、破折号、竖线、at/@、书名号与年份巡演格式）
  static String? _inferArtistFromTitle(String? title) {
    if (title == null || title.trim().isEmpty) return null;
    if (_isGenericSiteTitle(title)) return null;
    var s = title.trim();

    // 剥离最外层城市前缀如【上海】、[北京站]
    s = s.replaceAll(RegExp(r'^[【\[][\u4e00-\u9fa5]{2,5}(?:站)?[】\]]\s*'), '');
    s = s.replaceAll(RegExp(r'^[【《「『]+|[】》」』]+$'), '').trim();
    s = s.replaceAll(RegExp(r'^[【\[][\u4e00-\u9fa5]{2,5}(?:站)?[】\]]\s*'), '');

    // 1. 主题在前，艺人在后：『主题』艺人名 2026/专场
    final themeFirstMatch = RegExp(
      r'^[《「『【](.+?)[》」』】]\s*([^\r\n\d]+?)(?:\s*202[0-9]|\s+TOUR|\s+Live|\s+演唱会|\s+专场|\s+巡演|\s*$)',
      caseSensitive: false,
    ).firstMatch(s);
    if (themeFirstMatch != null) {
      final cand = themeFirstMatch.group(2)?.trim();
      if (cand != null &&
          cand.length >= 2 &&
          cand.length <= 32 &&
          !_isGenericSiteTitle(cand)) {
        return _cleanArtistName(cand);
      }
    }

    // 2. 艺人在前，主题在后：艺人名「主题」专场、艺人名《主题》巡演
    final quoteMatch = RegExp(
      r'^([^\r\n《「【『\[“"]+?)[\s]*[《「【『\[“"]',
    ).firstMatch(s);
    if (quoteMatch != null) {
      final cand = quoteMatch.group(1)?.trim();
      if (cand != null &&
          cand.length >= 2 &&
          cand.length <= 32 &&
          !_isGenericSiteTitle(cand)) {
        return _cleanArtistName(cand);
      }
    }

    // 3. 欧美常见格式："Coldplay: Music Of The Spheres" / "Taylor Swift | The Eras Tour" / "Radiohead — Live at The O2" / "Four Tet at Alexandra Palace" / "Fred again.. @ O2"
    final westernSplit = RegExp(
      r'^([A-Za-z0-9\u4e00-\u9fa5\u3040-\u30ff\s.&+!?\x27\-]{2,34}?)(?:\s*[:：|｜]\s+|\s+[—–\-]\s+|\s+(?:at|@|presents|live\s+at)\s+)',
      caseSensitive: false,
    ).firstMatch(s);
    if (westernSplit != null) {
      final cand = westernSplit.group(1)?.trim();
      if (cand != null &&
          cand.length >= 2 &&
          cand.length <= 34 &&
          !_isGenericSiteTitle(cand) &&
          !RegExp(r'^(?:live|tour|concert|show|tickets)$', caseSensitive: false)
              .hasMatch(cand)) {
        return _cleanArtistName(cand);
      }
    }

    // 4. 艺人名 + 年份/巡演关键词：如 "周杰伦 2026 嘉年华世界巡回演唱会" / "YOASOBI HALL TOUR 2026"
    final yearTourMatch = RegExp(
      r'^([^\r\n]+?)(?:\s*202[0-9]|\s+HALL\s+TOUR|\s+ARENA\s+TOUR|\s+WORLD\s+TOUR|\s+ASIA\s+TOUR|\s+DOME\s+TOUR|\s+LIVE\s+TOUR|\s+STADIUM\s+TOUR|\s+TOUR|\s+Live|\s+演唱会|\s+巡回演唱会|\s+巡演|\s+音乐会|\s+专场|\s+个人巡演)',
      caseSensitive: false,
    ).firstMatch(s);
    if (yearTourMatch != null) {
      final cand = yearTourMatch.group(1)?.trim();
      if (cand != null &&
          cand.length >= 2 &&
          cand.length <= 32 &&
          !_isGenericSiteTitle(cand)) {
        return _cleanArtistName(cand);
      }
    }

    final cleanWords = s
        .replaceAll(
          RegExp(
            r'(?:202[0-9]|世界巡回演唱会|巡回演唱会|演唱会|特别专场|专场|巡演|公演|音乐节|音乐会|现场|LIVE|TOUR|全国巡回).*$',
            caseSensitive: false,
          ),
          '',
        )
        .trim();
    if (cleanWords.length >= 2 &&
        cleanWords.length <= 32 &&
        !_isGenericSiteTitle(cleanWords)) {
      return _cleanArtistName(cleanWords);
    }

    return null;
  }

  static bool _isGenericSiteTitle(String? s) {
    if (s == null || s.trim().isEmpty) return true;
    final lower = s.trim().toLowerCase();
    const generic = [
      '秀动', 'showstart', '秀动-showstart', '大麦', '大麦网', 'damai',
      '猫眼', '猫眼演出', 'maoyan', '哔哩哔哩', 'bilibili', 'b站会员购',
      '票星球', '纷玩岛', '摩天轮', 'eplus', 'イープラス', 'ticketmaster',
      'kktix', 'axs', 'dice', 'eventbrite', 'resident advisor',
      'just a moment...', 'access denied', 'attention required!',
      'pardon our interruption', 'robot or human?', 'verify you are human',
    ];
    if (generic.contains(lower)) return true;
    if (lower.contains('全球演出赛事') ||
        lower.contains('购票平台') ||
        lower.contains('页面不存在') ||
        lower.contains('404 not found') ||
        lower.contains('403 forbidden') ||
        lower.contains('cloudflare') ||
        lower.contains('活动详情') ||
        lower.contains('演出详情') ||
        lower.contains('ticket confirmation') ||
        lower.contains('order confirmation') ||
        lower.contains('booking confirmation') ||
        lower.contains('order summary') ||
        lower.contains('thank you for your order') ||
        lower.contains('your tickets are ready') ||
        lower.contains('抽選結果のお知らせ') ||
        lower.contains('当選のお知らせ') ||
        lower.contains('発券のご案内') ||
        lower.contains('チケット申込完了')) {
      return true;
    }
    return false;
  }

  static String _cleanArtistName(String raw) {
    return raw
        .replaceAll(
          RegExp(
            r'^(?:秀动呈献|大麦呈献|大麦|猫眼|LiveNation呈献|Live\s*Nation\s+presents?|AEG\s+Presents?|主办方)\s*[:：·]?\s*',
            caseSensitive: false,
          ),
          '',
        )
        .replaceAll(RegExp(r'^[【\[][\u4e00-\u9fa5]{2,5}(?:站)?[】\]]\s*'), '')
        .replaceAll(RegExp(r'^[【《「『\[“"]+|[】》」』\]”"]+$'), '')
        .replaceAll(RegExp(r'\s*202[0-9]\s*$'), '')
        .replaceAll(RegExp(r'[\s\-—·:,]+$'), '')
        .trim();
  }

  /// 智能提取演出主标题（兼容中/日/英显式标签、大麦/猫眼单行分享、欧美确认邮件、日文当选通知）
  String? _extractConcertTitle(String cleanText) {
    // 1. 优先匹配显式标题标签（中/日/英）
    final explicitTitleMatch = RegExp(
      r'(?:演出名称|演出项目|项目名称|活动名称|公演名|イベント名|Event|Show|Concert|Tour\s*Title|Title)\s*[:：]\s*([^\r\n]+)',
      caseSensitive: false,
    ).firstMatch(cleanText);
    if (explicitTitleMatch != null) {
      var t = explicitTitleMatch.group(1)!.trim();
      t = t
          .split(
            RegExp(
              r'\s+(?:演出时间|活动时间|时间|日期|演出场馆|演出地点|场馆|地点|场地|座位|票价|艺人|Date|Time|Venue|Location|Seat|Price|Artist)\s*[:：]',
              caseSensitive: false,
            ),
          )
          .first
          .trim();
      if (t.length >= 3) return _stripShareNoise(t);
    }

    // 2. 匹配中文购票短信/分享语式
    final shareDiscoveryMatch = RegExp(
      r'(?:发现了|购买的|买了|推荐演出|来看)\s*[“"《「『]?((?:【[\u4e00-\u9fa5]{2,5}】)?[^，,。\r\n”"》」』]{4,70})[”"》」』]?',
    ).firstMatch(cleanText);
    if (shareDiscoveryMatch != null) {
      final candidate = _stripShareNoise(shareDiscoveryMatch.group(1)!);
      if (candidate.length >= 4 && !_isGenericSiteTitle(candidate)) {
        return candidate;
      }
    }

    // 3. 多行文本逐行扫描（跳过所有中/日/英元数据前缀行，如 Order #, Date:, Time:, Venue:, Seat:, Price:, 公演日 等）
    if (cleanText.contains('\n')) {
      final lines = cleanText.split(RegExp(r'[\r\n]+'));
      final metaLinePrefix = RegExp(
        r'^(?:演出时间|活动时间|时间|時間|日期|日時|公演日|公演日時|开演|開演|開場|地点|场馆|場館|场地|会場|会场|地址|票价|门票|价格|料金|艺人|阵容|乐队|出演|座位|区域|席位|座席|整理番号|注文番号|受付番号|Date|Time|Doors|Starts|Showtime|Venue|Location|Address|City|Price|Total|Subtotal|Fees|Face\s*Value|Artist|Performer|Lineup|Seat|Section|Sec|Row|Gate|Entry|Order|Confirmation|Booking|Ticket\s*(?:Type|Info|#)|Reference|http)',
        caseSensitive: false,
      );
      final dateOnlyLine = RegExp(
        r'^(?:20\d{2}[年./\-]\d{1,2}[月./\-]\d{1,2}|(?:Mon|Tue|Wed|Thu|Fri|Sat|Sun)[a-z]*,?\s+(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)|\d{1,2}(?:st|nd|rd|th)?\s+(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)|\d{1,2}/\d{1,2}/20\d{2})',
        caseSensitive: false,
      );
      for (final line in lines) {
        final trimmed = _stripShareNoise(line);
        if (trimmed.length >= 3 &&
            !metaLinePrefix.hasMatch(trimmed) &&
            !dateOnlyLine.hasMatch(trimmed) &&
            !_isGenericSiteTitle(trimmed)) {
          return trimmed;
        }
      }
    }

    // 4. 单行文本：若日期在中间/后部，截取日期之前的文本作为标题（同时支持英文月份日期）
    final dateMatch = RegExp(
      r'(?:(?:演出时间|活动时间|时间|時間|日期|日時|Date)\s*[:：]\s*)?(?:20\d{2}[年./\-]\d{1,2}[月./\-]\d{1,2}|\d{1,2}月\d{1,2}日|(?:(?:Mon|Tue|Wed|Thu|Fri|Sat|Sun)[a-z]*,?\s+)?(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Sept|Oct|Nov|Dec)[a-z]*\.?\s+\d{1,2}|\d{1,2}(?:st|nd|rd|th)?\s+(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Sept|Oct|Nov|Dec)[a-z]*)',
      caseSensitive: false,
    ).firstMatch(cleanText);
    if (dateMatch != null && dateMatch.start >= 4) {
      var head = cleanText.substring(0, dateMatch.start).trim();
      head = _stripShareNoise(head);
      if (head.length >= 4 && !_isGenericSiteTitle(head)) {
        return head;
      }
    }

    // 5. 提取书名号 / 方括号中的标题候选
    final bracketTitle = _extractBracketTitle(cleanText);
    if (bracketTitle != null) return bracketTitle;

    // 6. 单行无标签自由文本兜底
    if (!cleanText.contains('\n') &&
        cleanText.length >= 4 &&
        cleanText.length <= 100) {
      var freeText = cleanText
          .replaceAll(
            RegExp(
              r'20\d{2}[年./\-]\d{1,2}[月./\-]\d{1,2}\s*日?(?:\s*\d{1,2}[:：]\d{2})?',
            ),
            ' ',
          )
          .replaceAll(
            RegExp(r'(?:¥|￥|JP¥|NT\$|HK\$|\$|€|£)\s*[\d,.]+|\d+\s*(?:元|円)'),
            ' ',
          )
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      freeText = _stripShareNoise(freeText);
      if (freeText.length >= 3 && !_isGenericSiteTitle(freeText)) {
        return freeText;
      }
    }

    return null;
  }

  /// 清理分享口令首尾的营销噪音与多余包裹符号
  String _stripShareNoise(String input) {
    var s = input.trim();
    s = s
        .replaceAll(
          RegExp(
            r'^(?:复制这段(?:文字|内容)?|打开.*?App|快来[！!]*|我在(?:大麦|猫眼|秀动|票星球|摩天轮|B站|会员购)发现了|分享自.*?[:：]?|来看[！!]*|淘口令\s*|【(?:秀动呈献|秀动|大麦网|大麦|猫眼演出|猫眼|B站|哔哩哔哩|会员购|票星球|摩天轮|纷玩岛)】|Your\s+tickets?\s+(?:to|for)\s+|Order\s+Confirmed\s*[-—:]?\s*)',
            caseSensitive: false,
          ),
          '',
        )
        .replaceAll(
          RegExp(
            r'[，,。！!\s]*(?:演出票已出票|门票正在火热抢购中|一起来现场吧|点击链接查看详情|复制后打开).*$',
          ),
          '',
        )
        .replaceAll(RegExp(r'[，,；;｜|\-—•·\s]+$'), '')
        .trim();

    final outerMatch =
        RegExp(r'^[《『「“"]([^》』」”"]+)[》』」”"]$').firstMatch(s);
    if (outerMatch != null) {
      s = outerMatch.group(1)!.trim();
    } else if (RegExp(r'^【[^】]+】$').hasMatch(s)) {
      s = s.substring(1, s.length - 1).trim();
    }

    return _stripPlatformSuffix(s);
  }

  /// 智能提取场馆与城市（支持中文 `上海市 | 场馆`、英文 `Venue, City, State`、英文 `at/@ Venue, City`、150+ 全球知名场馆）
  Map<String, String?> _extractVenueAndCitySmart(String text) {
    String? venue;
    String? city;

    // 1. 优先扫描显式前缀：场馆： / 会場： / Venue: / Location:（保留英文逗号以拆出城市）
    final explicitRegex = RegExp(
      r'(?:演出场馆|演出地点|活动地点|演出场地|地点|场馆|場館|场地|会場|会场|地址|位置|Venue|Location|Place)\s*[:：]\s*([^\r\n。；;]+)',
      caseSensitive: false,
    );
    final match = explicitRegex.firstMatch(text);
    if (match != null) {
      var rawVal = match.group(1)!.trim();
      // 截断同行后面的其他字段标签（支持中/英/日标签）
      rawVal = rawVal
          .split(
            RegExp(
              r'(?:[，,]\s*|\s+)(?:演出时间|时间|日期|票价|门票|价格|料金|艺人|阵容|出演|座位|区域|席位|Date|Time|Price|Seat|Section|Artist)\s*[:：]|，(?:看台|内场|VIP|票价|实付)',
              caseSensitive: false,
            ),
          )
          .first
          .trim();

      // 情况 A：大麦 / 猫眼 / Ticketmaster 竖线分隔 ("上海市 | 梅赛德斯-奔驰文化中心" 或 "London | Wembley Stadium")
      if (rawVal.contains('|') || rawVal.contains('｜')) {
        final parts = rawVal
            .split(RegExp(r'[|｜]'))
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();
        if (parts.length >= 2) {
          final firstCity = _extractCityFromText(parts.first);
          final secondCity = _extractCityFromText(parts.last);
          if (firstCity != null) {
            city = firstCity;
            venue = parts.sublist(1).join(' ');
          } else if (secondCity != null) {
            venue = parts.first;
            city = secondCity;
          } else {
            city = parts.first.replaceAll(RegExp(r'[市省区县]$'), '');
            venue = parts.sublist(1).join(' ');
          }
        } else if (parts.isNotEmpty) {
          venue = parts.first;
        }
      }
      // 情况 B：欧美逗号分隔 ("Madison Square Garden, New York, NY" / "Wembley Stadium, London, UK")
      else if (rawVal.contains(',')) {
        final parts = rawVal
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();
        if (parts.length >= 2) {
          venue = parts.first;
          city = _extractCityFromText(parts.sublist(1).join(', ')) ??
              (parts[1].length <= 24 ? parts[1] : null);
        } else {
          venue = rawVal;
        }
      } else {
        // 中文单行逗号后可能紧跟座位/票价（如 "场馆：上海体育场，票价：1280"）
        venue = rawVal.split('，').first.trim();
      }

      if (venue != null && venue.isNotEmpty) {
        city ??= _extractCityFromText(venue) ?? _extractCityFromText(text);
        for (final entry in _famousVenueIndex.entries) {
          if (venue.toLowerCase().contains(entry.key.toLowerCase())) {
            city ??= entry.value.$2;
            break;
          }
        }
        return {'venue': venue, 'city': city};
      }
    }

    // 2. 在无前缀文本中扫描 150+ 全球知名场馆索引（大小写无关匹配）
    final lowerText = text.toLowerCase();
    for (final entry in _famousVenueIndex.entries) {
      final keyLower = entry.key.toLowerCase();
      final isShortAscii =
          keyLower.length <= 4 && RegExp(r'^[a-z0-9]+$').hasMatch(keyLower);
      final matched = isShortAscii
          ? RegExp('(?<![a-z0-9])${RegExp.escape(keyLower)}(?![a-z0-9])')
                .hasMatch(lowerText)
          : lowerText.contains(keyLower);
      if (matched) {
        venue = entry.value.$1;
        city = entry.value.$2;
        return {'venue': venue, 'city': city};
      }
    }

    // 3. 匹配欧美自然语言 "@ <Venue>, <City>" 或 "at <Venue>, <City>"（严格要求首字母大写的专有名词，避免误匹配 "at the door"）
    final atVenueMatch = RegExp(
      r'(?:\s+@\s+|\s+at\s+)([A-Z][A-Za-z0-9\x27&\-\s]{2,42}?)(?:,\s*([A-Z][A-Za-z\s]{2,24}?))?(?=\s+\d{1,2}\s+(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec|JAN|FEB|MAR|APR|MAY|JUN|JUL|AUG|SEP|OCT|NOV|DEC)|\s+20\d{2}|\s*[—–|·\r\n]|$)',
    ).firstMatch(text);
    if (atVenueMatch != null) {
      final candVenue = atVenueMatch.group(1)?.trim();
      final candCity = atVenueMatch.group(2)?.trim();
      if (candVenue != null &&
          candVenue.length >= 3 &&
          !RegExp(r'^\d{1,2}(?::\d{2})?\s*(?:am|pm)?$', caseSensitive: false)
              .hasMatch(candVenue)) {
        return {
          'venue': candVenue,
          'city': (candCity != null ? _extractCityFromText(candCity) ?? candCity : null) ??
              _extractCityFromText(text),
        };
      }
    }

    // 4. 正则匹配带中/日/英场馆后缀的名词
    final suffixRegex = RegExp(
      r'((?:Zepp\s+[A-Za-z\s\(\)]+|[\u4e00-\u9fa5A-Za-z0-9\-·\s]{2,28}(?:Livehouse|LIVEHOUSE|Live\s*House|Amphitheatre|Amphitheater|Coliseum|Auditorium|Music\s*Hall|Opera\s*House|Convention\s*Center|大剧院|大剧场|剧院|剧场|音乐厅|音乐现场|展演中心|演艺中心|艺术中心|文化中心|体育馆|体育场|体育中心|体育公园|会展中心|博览馆|博览中心|音乐公园|文创园|俱乐部|空间|Arena|Dome|Hall|Stadium|Theater|Theatre|Palace|Pavilion|Ballroom|Academy|Bowl|Club|SPACE|Space|LAB|Lab|武道館|体育館|ドーム|アリーナ|ホール|会館)))',
    );
    for (final suffixMatch in suffixRegex.allMatches(text)) {
      var cand = suffixMatch.group(1)?.trim() ?? '';
      cand = cand.replaceFirst(RegExp(r'^(?:在于到去|at|in|@)\s+', caseSensitive: false), '');
      cand = cand.replaceFirst(RegExp(r'^[在于到去]\s*'), '');
      if (cand.length >= 3 && !_isGenericSiteTitle(cand)) {
        venue = cand;
        city = _extractCityFromText(cand) ?? _extractCityFromText(text);
        return {'venue': venue, 'city': city};
      }
    }

    return {'venue': null, 'city': _extractCityFromText(text)};
  }

  /// 提取显式声明的艺人字段
  String? _extractArtistExplicit(String text) {
    final artistRegex = RegExp(
      r'(?:演出艺人|参演艺人|音乐人|艺人|阵容|乐队|歌手|出演|演出者|主演|嘉宾|Artist|Lineup|Performer|Headliner|Featuring)\s*[:：]\s*([^\r\n｜|，,；;]+)',
      caseSensitive: false,
    );
    final match = artistRegex.firstMatch(text);
    if (match == null) return null;
    var val = match.group(1)!.trim();
    val = val
        .split(
          RegExp(
            r'\s+(?:演出时间|时间|地点|场馆|场地|票价|价格|座位|票品价格|立减|预售票|Date|Venue|Location|Price|Seat)\s*[:：]?|[￥¥]|\s{2,}',
            caseSensitive: false,
          ),
        )
        .first
        .trim();
    if (val.isEmpty || val.length > 48) return null;
    return val;
  }

  /// 提取座位 / 区域 / 入场番号信息（全面覆盖中/日/英购票短信、确认邮件、Ticketmaster / e+ / 大麦格式）
  String? _extractSeatInfo(String text) {
    // 1. 显式标签：座位： / 座席： / 整理番号： / Seat: / Section:
    final explicitSeat = RegExp(
      r'(?:座位信息|座位号|座位|座席|席位|区域|入场番号|整理番号|Seat(?:s|\s*Info)?|Section|Zone)\s*[:：]\s*([^\r\n，。；;]+)',
      caseSensitive: false,
    ).firstMatch(text);
    if (explicitSeat != null) {
      var s = explicitSeat.group(1)!.trim();
      s = s
          .split(
            RegExp(
              r'\s+(?:票价|价格|时间|场馆|地点|Price|Total|Date|Venue)\s*[:：]',
              caseSensitive: false,
            ),
          )
          .first
          .trim();
      if (s.isNotEmpty) return s;
    }

    // 2. 欧美站席/GA 格式（优先于通用 Floor <ID> 规则，防止 "Floor Standing GA" 被截断为 "Floor Standing"）
    final gaSeat = RegExp(
      r'\b((?:Floor\s+Standing(?:\s+GA)?|General\s+Admission(?:\s+Standing)?|GA\s+(?:Pit|Floor|Standing)|Standing\s+Room\s+Only|Golden\s+Circle\s+Standing|VIP\s+Standing))\b',
      caseSensitive: false,
    ).firstMatch(text);
    if (gaSeat != null) {
      return gaSeat.group(1)!.trim();
    }

    // 3. 欧美 Ticketmaster / AXS / StubHub 复合座位格式："Sec 104, Row 12, Seat 8" / "Block 112 Row J Seat 345" / "Section A · Row B · Seat 14"
    final westernSeat = RegExp(
      r'\b((?:Sec(?:tion)?|Block|Blk|Balcony|Orchestra|Mezzanine|Floor|Tier|Level)\s+[A-Za-z0-9\-]+(?:[\s,·•\-]+Row\s+[A-Za-z0-9]+)?(?:[\s,·•\-]+Seats?\s+[A-Za-z0-9\-]+)?)\b',
      caseSensitive: false,
    ).firstMatch(text);
    if (westernSeat != null) {
      final s = westernSeat.group(1)!.trim();
      if (s.length >= 5) return s;
    }

    // 4. 日本 Arena / Stand / 整理番号格式："アリーナ B3ブロック 42番" / "スタンド 2階 12列 8番" / "S席 1階 5列 12番"
    final jpSeat = RegExp(
      r'((?:アリーナ|スタンド|スタンディング|全席指定|指定席|注釈付指定席|S席|A席|SS席|VIP席)[A-Za-z0-9\u4e00-\u9fa5\u30a0-\u30ff\s\-]{0,24}?(?:\d+[番列席]|ブロック\s*\d*番?))',
    ).firstMatch(text);
    if (jpSeat != null) {
      return jpSeat.group(1)!.trim();
    }

    // 5. 中文短信/口令无标签座位格式："看台5区12排8座"、"内场VIP2区6排15座"
    final cnSeat = RegExp(
      r'((?:内场|看台|VIP|站席|全席指定|指定席|スタンディング|Standing)[A-Za-z0-9\u4e00-\u9fa5\- ]{0,12}?(?:(?:\d+|[A-Z])区\s*)?(?:\d+[排列行]\s*)?(?:\d+[座号番])|(?:\d+|[A-Z])区\s*\d+[排列行]\s*\d+[座号])',
      caseSensitive: false,
    ).firstMatch(text);
    if (cnSeat != null) {
      return cnSeat.group(1)?.trim();
    }

    return null;
  }

  /// 智能提取标题中的括号内容（自动拼接【城市】前缀 + 紧随其后的演出标题）
  String? _extractBracketTitle(String text) {
    final cityPrefixTitle = RegExp(
      r'(【[\u4e00-\u9fa5]{2,4}(?:站)?】\s*[^\r\n，,。；;]{4,50})',
    ).firstMatch(text);
    if (cityPrefixTitle != null) {
      final cand = cityPrefixTitle.group(1)!.trim();
      if (!cand.contains('发现了') && !cand.contains('大麦')) {
        return _stripPlatformSuffix(cand);
      }
    }

    final bracketPatterns = [
      RegExp(r'【([^】]+)】'),
      RegExp(r'《([^》]+)》'),
      RegExp(r'「([^」]+)」'),
      RegExp(r'『([^』]+)』'),
      RegExp(r'“([^”]+)”'),
    ];

    final candidates = <String>[];
    for (final pattern in bracketPatterns) {
      for (final match in pattern.allMatches(text)) {
        final content = match.group(1)?.trim() ?? '';
        if (content.length >= 4 &&
            !content.startsWith('http') &&
            !content.contains('购票') &&
            !content.contains('复制') &&
            !_isGenericSiteTitle(content)) {
          candidates.add(content);
        }
      }
    }

    if (candidates.isNotEmpty) {
      candidates.sort((a, b) => b.length.compareTo(a.length));
      return candidates.first;
    }
    return null;
  }

  /// 全球多语智能日期时间解析（支持 Y-M-D、英文月份 Oct 18, 2026 / 15 Nov 2026、US/UK 斜杠日期、日本令和年、12h AM/PM、开场/开演双时间）
  DateTime? _extractDateTime(String text, {TicketPlatform? platform}) {
    int? year;
    int? month;
    int? day;
    String tail = text;

    // 1. 标准数字年月日：2026.11.15 / 2026-11-15 / 2026年11月15日
    final ymdMatch = RegExp(
      r'(20\d{2})\s*[年./\-]\s*(\d{1,2})\s*[月./\-]\s*(\d{1,2})\s*日?(?:\s*[-~至]\s*(?:20\d{2}[年./\-])?(?:\d{1,2}[月./\-])?\d{1,2}日?)?(?:\s*[\(（]?[周星期月火水木金土日MonTueWedThuFriSatSun一二三四五六日天]{1,3}[\)）]?)?',
      caseSensitive: false,
    ).firstMatch(text);
    if (ymdMatch != null) {
      year = int.tryParse(ymdMatch.group(1)!);
      month = int.tryParse(ymdMatch.group(2)!);
      day = int.tryParse(ymdMatch.group(3)!);
      tail = text.substring(ymdMatch.end);
    }

    // 2. 英文 Month-First 带明确年份：Sat, Oct 18, 2026 / November 15, 2026
    if (month == null) {
      final enMonthFirstWithYear = RegExp(
        r'\b(Jan(?:uary)?|Feb(?:ruary)?|Mar(?:ch)?|Apr(?:il)?|May|Jun(?:e)?|Jul(?:y)?|Aug(?:ust)?|Sep(?:t|tember)?|Oct(?:ober)?|Nov(?:ember)?|Dec(?:ember)?)\.?\s+(\d{1,2})(?:st|nd|rd|th)?,?\s+(20\d{2})\b',
        caseSensitive: false,
      ).firstMatch(text);
      if (enMonthFirstWithYear != null) {
        month = _englishMonthMap[enMonthFirstWithYear.group(1)!.toLowerCase()];
        day = int.tryParse(enMonthFirstWithYear.group(2)!);
        year = int.tryParse(enMonthFirstWithYear.group(3)!);
        tail = text.substring(enMonthFirstWithYear.end);
      }
    }

    // 3. 英文 Day-First (UK / EU / DICE / RA)：15 Nov 2026 / 18th October 2026 / 15 Nov
    if (month == null) {
      final enDayFirst = RegExp(
        r'\b(\d{1,2})(?:st|nd|rd|th)?\s+(Jan(?:uary)?|Feb(?:ruary)?|Mar(?:ch)?|Apr(?:il)?|May|Jun(?:e)?|Jul(?:y)?|Aug(?:ust)?|Sep(?:t|tember)?|Oct(?:ober)?|Nov(?:ember)?|Dec(?:ember)?)\.?(?:,?\s*(20\d{2}))?\b',
        caseSensitive: false,
      ).firstMatch(text);
      if (enDayFirst != null) {
        day = int.tryParse(enDayFirst.group(1)!);
        month = _englishMonthMap[enDayFirst.group(2)!.toLowerCase()];
        year = enDayFirst.group(3) != null
            ? int.tryParse(enDayFirst.group(3)!)
            : DateTime.now().year;
        tail = text.substring(enDayFirst.end);
      }
    }

    // 3b. 无年份英文 Month-First：Oct 18 / Dec 5th（严格排除后接 ":MM" 或 "AM/PM" 的时间数字如 "Nov 20:00"）
    if (month == null) {
      final enMonthFirstNoYear = RegExp(
        r'\b(Jan(?:uary)?|Feb(?:ruary)?|Mar(?:ch)?|Apr(?:il)?|May|Jun(?:e)?|Jul(?:y)?|Aug(?:ust)?|Sep(?:t|tember)?|Oct(?:ober)?|Nov(?:ember)?|Dec(?:ember)?)\.?\s+(\d{1,2})(?:st|nd|rd|th)?\b(?!\s*[:：]\d|\s*(?:am|pm|a\.m\.|p\.m\.)\b)',
        caseSensitive: false,
      ).firstMatch(text);
      if (enMonthFirstNoYear != null) {
        month = _englishMonthMap[enMonthFirstNoYear.group(1)!.toLowerCase()];
        day = int.tryParse(enMonthFirstNoYear.group(2)!);
        year = DateTime.now().year;
        tail = text.substring(enMonthFirstNoYear.end);
      }
    }

    // 4. 日本令和年号：令和8年11月15日
    if (month == null) {
      final reiwaMatch = RegExp(
        r'令和\s*(\d{1,2})\s*年\s*(\d{1,2})\s*月\s*(\d{1,2})\s*日',
      ).firstMatch(text);
      if (reiwaMatch != null) {
        final r = int.tryParse(reiwaMatch.group(1)!) ?? 0;
        year = 2018 + r;
        month = int.tryParse(reiwaMatch.group(2)!);
        day = int.tryParse(reiwaMatch.group(3)!);
        tail = text.substring(reiwaMatch.end);
      }
    }

    // 5. 欧美斜杠日期 MM/DD/YYYY 或 DD/MM/YYYY
    if (month == null) {
      final slashY4 = RegExp(r'\b(\d{1,2})/(\d{1,2})/(20\d{2})\b').firstMatch(
        text,
      );
      if (slashY4 != null) {
        final a = int.tryParse(slashY4.group(1)!) ?? 0;
        final b = int.tryParse(slashY4.group(2)!) ?? 0;
        year = int.tryParse(slashY4.group(3)!);
        if (a > 12 && b <= 12) {
          day = a;
          month = b;
        } else if (b > 12 && a <= 12) {
          month = a;
          day = b;
        } else if (platform == TicketPlatform.dice ||
            platform == TicketPlatform.ra) {
          day = a;
          month = b;
        } else {
          month = a;
          day = b;
        }
        tail = text.substring(slashY4.end);
      }
    }

    // 6. 无年份短日期：11月15日 或 12/05(土)
    if (month == null) {
      final shortCnJp = RegExp(
        r'(\d{1,2})\s*月\s*(\d{1,2})\s*日(?:\s*[\(（]?[周星期月火水木金土日一二三四五六天]{1,3}[\)）]?)?',
      ).firstMatch(text);
      if (shortCnJp != null) {
        year = DateTime.now().year;
        month = int.tryParse(shortCnJp.group(1)!);
        day = int.tryParse(shortCnJp.group(2)!);
        tail = text.substring(shortCnJp.end);
      } else {
        final shortJpSlash = RegExp(
          r'\b(\d{1,2})/(\d{1,2})\s*[\(（][月火水木金土日][\)）]',
        ).firstMatch(text);
        if (shortJpSlash != null) {
          year = DateTime.now().year;
          month = int.tryParse(shortJpSlash.group(1)!);
          day = int.tryParse(shortJpSlash.group(2)!);
          tail = text.substring(shortJpSlash.end);
        }
      }
    }

    if (year == null || month == null || day == null) return null;
    if (year < 1995 || year > 2040 || month < 1 || month > 12 || day < 1 || day > 31) {
      return null;
    }

    // 解析具体开演时间（先看日期后文，若无再在全文里找显式开演时间）
    final parsedTime = _extractTimeOfDay(tail) ?? _extractTimeOfDay(text);
    final hour = parsedTime?.$1 ?? 19;
    final minute = parsedTime?.$2 ?? 30;

    return _safeDateTime(year, month, day, hour, minute);
  }

  /// 解析具体小时与分钟（支持開演/START/Show 双时间优先、日本后置 18:00開演、12 小时 AM/PM、24 小时制）
  (int, int)? _extractTimeOfDay(String scope) {
    // 1. 优先匹配明确的「開演 / 开演 / START / Showtime / Show」（区分开场/Doors 与开演/Show）
    final explicitStartAmPm = RegExp(
      r'(?:開演|开演|START|Starts?\s*(?:at)?|Show(?:\s*time)?)\s*[:：]?\s*(\d{1,2})(?:[:：](\d{2}))?\s*(AM|PM|A\.M\.|P\.M\.)\b',
      caseSensitive: false,
    ).firstMatch(scope);
    if (explicitStartAmPm != null) {
      return _convert12Hour(
        int.tryParse(explicitStartAmPm.group(1)!) ?? 19,
        int.tryParse(explicitStartAmPm.group(2) ?? '0') ?? 0,
        explicitStartAmPm.group(3)!,
      );
    }

    // 优先匹配前置「開演 18:00 / Show: 20:00」，再兜底后置「18:30開演」（避免 "開場17:00 開演18:00" 误把 17:00 粘到后面的 開演）
    final explicitStart24Prefix = RegExp(
      r'(?:開演|开演|START|Starts?\s*(?:at)?|Show(?:\s*time)?)\s*[:：]?\s*(\d{1,2})[:：](\d{2})',
      caseSensitive: false,
    ).firstMatch(scope);
    if (explicitStart24Prefix != null) {
      final h = int.tryParse(explicitStart24Prefix.group(1)!) ?? -1;
      final m = int.tryParse(explicitStart24Prefix.group(2)!) ?? -1;
      if (h >= 0 && h <= 23 && m >= 0 && m <= 59) return (h, m);
    }

    final explicitStart24Suffix = RegExp(
      r'(\d{1,2})[:：](\d{2})\s*(?:開演|开演|START)(?!\s*[:：]?\s*\d)',
      caseSensitive: false,
    ).firstMatch(scope);
    if (explicitStart24Suffix != null) {
      final h = int.tryParse(explicitStart24Suffix.group(1)!) ?? -1;
      final m = int.tryParse(explicitStart24Suffix.group(2)!) ?? -1;
      if (h >= 0 && h <= 23 && m >= 0 && m <= 59) return (h, m);
    }

    // 2. 匹配 12 小时制 AM/PM（如 7:30 PM, 8pm, 7:00 p.m.）
    final amPmMatch = RegExp(
      r'\b(\d{1,2})(?:[:：](\d{2}))?\s*(AM|PM|A\.M\.|P\.M\.)\b',
      caseSensitive: false,
    ).firstMatch(scope);
    if (amPmMatch != null) {
      return _convert12Hour(
        int.tryParse(amPmMatch.group(1)!) ?? 19,
        int.tryParse(amPmMatch.group(2) ?? '0') ?? 0,
        amPmMatch.group(3)!,
      );
    }

    // 3. 匹配标准 24 小时制 HH:MM
    final general24 = RegExp(r'\b(\d{1,2})[:：](\d{2})\b').firstMatch(scope);
    if (general24 != null) {
      final h = int.tryParse(general24.group(1)!) ?? -1;
      final m = int.tryParse(general24.group(2)!) ?? -1;
      if (h >= 0 && h <= 23 && m >= 0 && m <= 59) return (h, m);
    }

    return null;
  }

  (int, int)? _convert12Hour(int rawHour, int minute, String meridiem) {
    if (rawHour < 1 || rawHour > 12 || minute < 0 || minute > 59) return null;
    final isPm = meridiem.toUpperCase().startsWith('P');
    int hour = rawHour;
    if (isPm && hour < 12) hour += 12;
    if (!isPm && hour == 12) hour = 0;
    return (hour, minute);
  }

  DateTime _safeDateTime(int year, int month, int day, int hour, int minute) {
    final maxDay = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, day.clamp(1, maxDay), hour, minute);
  }

  /// 全球多币种价格提取（兼容欧洲小数逗号 €85,00、美/日/中千分位、日文 ¥ 自动消歧为 JP¥）
  Map<String, String?> _extractPriceAndCurrency(
    String text,
    TicketPlatform platform, {
    String? detectedCity,
  }) {
    final isJapaneseContext =
        platform.region == TicketRegion.japan ||
        RegExp(r'[\u3040-\u30ff]|会場|開演|開場|料金|整理番号|公演').hasMatch(text) ||
        const {
          'Tokyo', 'Osaka', 'Yokohama', 'Nagoya', 'Fukuoka', 'Sapporo',
          'Kyoto', 'Kobe', 'Saitama', 'Chiba', '东京', '大阪', '横滨',
        }.contains(detectedCity);

    // 1. 日元后置匹配：8,800円 / 12500円
    final yenMatch = RegExp(r'(\d[\d,]*)\s*円').firstMatch(text);
    if (yenMatch != null) {
      return {
        'currency': 'JP¥',
        'price': yenMatch.group(1)!.replaceAll(',', ''),
      };
    }

    // 2. 常见币种符号/ISO代码匹配（支持 €85,00 欧洲小数逗号与 $1,250.50 千分位）
    final symMatch = RegExp(
      r'(JP¥|JPY|HK\$|HKD|NT\$|TWD|US\$|USD|EUR|GBP|RMB|CNY|¥|￥|\$|€|£)\s*(\d[\d.,]*)',
      caseSensitive: false,
    ).firstMatch(text);
    if (symMatch != null) {
      final rawSym = symMatch.group(1)!.toUpperCase();
      final rawNum = symMatch.group(2)!;
      final normalizedCur = (rawSym == '¥' || rawSym == '￥') && isJapaneseContext
          ? 'JP¥'
          : _normalizeCurrencyCode(rawSym);
      final normalizedAmt = _normalizePriceNumber(
        rawNum,
        preferCommaDecimal: normalizedCur == '€',
      );
      if (normalizedAmt != null) {
        return {'currency': normalizedCur, 'price': normalizedAmt};
      }
    }

    // 3. 后置币种（如 "85,00 €" / "1.250,50 €" / "120 USD" / "95 GBP"，注意 € / £ 非单词字符不能加 \b）
    final suffixCurMatch = RegExp(
      r'(\d[\d.,]*)\s*(?:(EUR|USD|GBP|JPY|HKD|TWD|CNY)\b|(€|£))',
      caseSensitive: false,
    ).firstMatch(text);
    if (suffixCurMatch != null) {
      final rawCur = suffixCurMatch.group(2) ?? suffixCurMatch.group(3) ?? '';
      final normalizedCur = _normalizeCurrencyCode(rawCur);
      final normalizedAmt = _normalizePriceNumber(
        suffixCurMatch.group(1)!,
        preferCommaDecimal: normalizedCur == '€',
      );
      if (normalizedAmt != null) {
        return {'currency': normalizedCur, 'price': normalizedAmt};
      }
    }

    // 4. 中文/英文显式价格标签（“380元” / “票价：380” / “Price: 120” / “Total: 95.50”）
    final labelPriceMatch = RegExp(
      r'(?:(?:票价|实付|门票|票面|价格|料金|预售|全价|Price|Total|Face\s*Value)\s*[:：]?\s*(?:¥|￥|\$|€|£)?\s*([\d,.]+)|([\d,]{2,6})\s*(?:元|円))',
      caseSensitive: false,
    ).firstMatch(text);
    if (labelPriceMatch != null) {
      final rawP = labelPriceMatch.group(1) ?? labelPriceMatch.group(2);
      if (rawP != null) {
        final normalizedAmt = _normalizePriceNumber(rawP);
        if (normalizedAmt != null) {
          return {
            'currency': isJapaneseContext
                ? 'JP¥'
                : _inferCurrencyByContext(
                    platform,
                    detectedCity: detectedCity,
                    rawText: text,
                  ),
            'price': normalizedAmt,
          };
        }
      }
    }

    return {'currency': null, 'price': null};
  }

  /// 智能清洗价格数字（准确区分欧洲小数逗号 "85,50" -> "85.50" 与千分位 "12,800" -> "12800"）
  String? _normalizePriceNumber(
    String raw, {
    bool preferCommaDecimal = false,
  }) {
    var s = raw.trim().replaceAll(RegExp(r'[.,]+$'), '');
    if (s.isEmpty) return null;

    if (s.contains(',') && !s.contains('.')) {
      final parts = s.split(',');
      // 形如 "85,00" 或 "120,50"（单个逗号且后跟恰好2位小数）
      if (parts.length == 2 && parts[1].length == 2) {
        final combined = '${parts[0]}.${parts[1]}';
        final val = double.tryParse(combined);
        if (val != null) {
          return val == val.roundToDouble()
              ? val.toInt().toString()
              : val.toStringAsFixed(2);
        }
      } else if (preferCommaDecimal && parts.length == 2 && parts[1].length == 1) {
        return '${parts[0]}.${parts[1]}0';
      }
      // 否则逗号是千分位（如 8,800 / 12,500）
      s = s.replaceAll(',', '');
    } else if (s.contains(',') && s.contains('.')) {
      if (s.lastIndexOf(',') > s.lastIndexOf('.')) {
        // 欧陆格式 1.250,50 -> 1250.50
        s = s.replaceAll('.', '').replaceAll(',', '.');
      } else {
        // 英美格式 1,250.50 -> 1250.50
        s = s.replaceAll(',', '');
      }
    }

    final parsed = double.tryParse(s);
    if (parsed == null || parsed <= 0 || parsed > 1000000) return null;
    return parsed == parsed.roundToDouble()
        ? parsed.toInt().toString()
        : parsed.toStringAsFixed(2);
  }

  String _normalizeCurrencyCode(String raw) {
    final upper = raw.trim().toUpperCase();
    if (upper == 'JPY' || upper == 'JP¥' || upper == '円') return 'JP¥';
    if (upper == 'HKD' || upper == 'HK\$') return 'HK\$';
    if (upper == 'TWD' || upper == 'NT\$') return 'NT\$';
    if (upper == 'USD' || upper == 'US\$' || upper == '\$') return '\$';
    if (upper == 'EUR' || upper == '€') return '€';
    if (upper == 'GBP' || upper == '£') return '£';
    return '¥';
  }

  /// 大小写无关 + 英文词边界安全的全球城市提取
  String? _extractCityFromText(String text) {
    final lower = text.toLowerCase();
    for (final city in _knownCities) {
      final lowerCity = city.toLowerCase();
      final isAscii = RegExp(r'^[a-z\s]+$').hasMatch(lowerCity);
      final matched = isAscii
          ? RegExp('(?<![a-z])${RegExp.escape(lowerCity)}(?![a-z])')
                .hasMatch(lower)
          : text.contains(city);
      if (matched) {
        if (city == '東京') return '东京';
        if (city == '横浜') return '横滨';
        if (city == '福岡') return '福冈';
        if (city == '神戸') return '神户';
        if (city == 'さいたま') return '埼玉';
        if (city == '千葉') return '千叶';
        if (city == '広島') return '广岛';
        if (city == '臺北') return '台北';
        if (city == '臺中') return '台中';
        if (city == '澳門') return '澳门';
        return city;
      }
    }
    return null;
  }

  String _stripPlatformSuffix(String rawTitle) {
    return rawTitle
        .replaceAll(
          RegExp(
            r'\s*[-_｜|—]\s*(?:门票|Tickets?)?\s*[-_｜|—]?\s*(?:大麦网|大麦|秀动网|秀动|猫眼演出|猫眼|票星球|哔哩哔哩会员购|会员购|摩天轮票务|纷玩岛|イープラス|e\+|eplus|PIA|チケットぴあ|ローチケ|KKTIX|Ticketmaster(?:\s+[A-Z]{2})?|Live\s*Nation|Eventbrite|DICE|AXS|Resident\s*Advisor).*$',
            caseSensitive: false,
          ),
          '',
        )
        .trim();
  }

  /// HTML 实体解码（清理 `&amp;`、`&#39;`、`&quot;`、`&nbsp;`、`&#x27;` 等）
  static String? _decodeHtmlEntities(String? raw) {
    if (raw == null) return null;
    var s = raw
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#34;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&#x27;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&nbsp;', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return s.isEmpty ? null : s;
  }

  /// 标准 HTML DOM / OpenGraph / Microdata 解析降级
  ParsedTicketResult _parseHtmlDocument({
    required String htmlContent,
    required TicketPlatform platform,
  }) {
    final doc = html_parser.parse(htmlContent);

    final microEventName =
        doc
            .querySelector('[itemtype*="Event"] > [itemprop="name"]')
            ?.attributes['content'] ??
        doc.querySelector('[itemtype*="Event"] > [itemprop="name"]')?.text ??
        doc
            .querySelector('[itemtype*="Event"] [itemprop="name"]')
            ?.attributes['content'] ??
        doc.querySelector('[itemtype*="Event"] [itemprop="name"]')?.text;
    final rawTitle = _decodeHtmlEntities(
      microEventName ??
          doc.querySelector('meta[property="og:title"]')?.attributes['content'] ??
          doc.querySelector('meta[name="twitter:title"]')?.attributes['content'] ??
          doc.querySelector('h1')?.text ??
          doc.querySelector('title')?.text,
    );
    final image =
        doc.querySelector('meta[property="og:image"]')?.attributes['content'] ??
        doc.querySelector('meta[name="twitter:image"]')?.attributes['content'] ??
        doc.querySelector('[itemprop="image"]')?.attributes['content'] ??
        doc.querySelector('[itemprop="image"]')?.attributes['src'] ??
        doc.querySelector('.poster img, .cover img')?.attributes['src'];
    final desc = _decodeHtmlEntities(
          doc
                  .querySelector('meta[property="og:description"]')
                  ?.attributes['content'] ??
              doc
                  .querySelector('meta[name="description"]')
                  ?.attributes['content'] ??
              '',
        ) ??
        '';

    // Microdata 专有属性提取（Eventim / Songkick / 日系场馆页广泛使用）
    final microStartDate =
        doc.querySelector('[itemprop="startDate"]')?.attributes['content'] ??
        doc.querySelector('[itemprop="startDate"]')?.attributes['datetime'] ??
        doc.querySelector('meta[property="event:start_time"]')?.attributes['content'] ??
        doc.querySelector('[itemprop="startDate"]')?.text;
    final microLocation = _decodeHtmlEntities(
      doc
              .querySelector('[itemprop="location"] [itemprop="name"]')
              ?.attributes['content'] ??
          doc.querySelector('[itemprop="location"] [itemprop="name"]')?.text ??
          doc.querySelector('[itemprop="location"]')?.attributes['content'] ??
          doc.querySelector('[itemprop="location"]')?.text,
    );
    final microCity = _decodeHtmlEntities(
      doc
              .querySelector('[itemprop="addressLocality"]')
              ?.attributes['content'] ??
          doc.querySelector('[itemprop="addressLocality"]')?.text,
    );
    final microPerformer = _decodeHtmlEntities(
      doc
              .querySelector('[itemprop="performer"] [itemprop="name"]')
              ?.text ??
          doc.querySelector('[itemprop="performer"]')?.text,
    );
    final microPrice =
        doc.querySelector('[itemprop="lowPrice"]')?.attributes['content'] ??
        doc.querySelector('[itemprop="lowPrice"]')?.text ??
        doc.querySelector('[itemprop="price"]')?.attributes['content'] ??
        doc.querySelector('[itemprop="price"]')?.text;
    final microCurrency =
        doc.querySelector('[itemprop="priceCurrency"]')?.attributes['content'];

    final bodyText = doc.body?.text ?? '';
    final stripped = rawTitle != null ? _stripPlatformSuffix(rawTitle) : null;
    final cleanTitle =
        (stripped != null && !_isGenericSiteTitle(stripped)) ? stripped : null;

    final combinedContext =
        '${cleanTitle ?? ''}\n$desc\n${bodyText.length > 2500 ? bodyText.substring(0, 2500) : bodyText}';
    final venueInfo = _extractVenueAndCitySmart(combinedContext);
    final explicitArtist = _extractArtistExplicit(combinedContext);
    final artist =
        (microPerformer != null && microPerformer.isNotEmpty)
        ? microPerformer
        : (explicitArtist ??
              ((cleanTitle != null)
                  ? _inferArtistFromTitle(cleanTitle)
                  : null));

    final evtDate = (microStartDate != null && microStartDate.trim().isNotEmpty)
        ? (DateTime.tryParse(microStartDate.trim())?.toLocal() ??
              _extractDateTime(microStartDate, platform: platform))
        : (_extractDateTime(desc, platform: platform) ??
              _extractDateTime(combinedContext, platform: platform));

    final priceInfo = _extractPriceAndCurrency(
      combinedContext,
      platform,
      detectedCity: microCity ?? venueInfo['city'],
    );

    final resolvedPrice =
        (microPrice != null ? _normalizePriceNumber(microPrice) : null) ??
        priceInfo['price'];
    final resolvedCurrency =
        (microCurrency != null && microCurrency.trim().isNotEmpty
            ? _normalizeCurrencyCode(microCurrency)
            : null) ??
        priceInfo['currency'];

    return ParsedTicketResult(
      platform: platform,
      title: cleanTitle,
      artist: artist,
      venue: microLocation ?? venueInfo['venue'],
      city: microCity ?? venueInfo['city'],
      eventDate: evtDate,
      currency: resolvedCurrency,
      priceAmount: resolvedPrice,
      posterUrl: image?.startsWith('//') == true ? 'https:$image' : image,
      confidence: cleanTitle != null
          ? ParseConfidence.partial
          : ParseConfidence.linkOnly,
      statusMessage: '网页元数据解析成功',
    );
  }

  String _extractStringFromResponse(dynamic data) {
    if (data is String) return data;
    if (data is List<int>) return utf8.decode(data, allowMalformed: true);
    return data.toString();
  }

  String _decodeHtmlBytes(Uint8List bytes, {String contentTypeHeader = ''}) {
    try {
      if (contentTypeHeader.toLowerCase().contains('gbk') ||
          contentTypeHeader.toLowerCase().contains('gb2312')) {
        return latin1.decode(bytes);
      }
      return utf8.decode(bytes);
    } catch (_) {
      return utf8.decode(bytes, allowMalformed: true);
    }
  }

  ParseConfidence _evaluateConfidence(ParsedTicketResult r) {
    final hasTitle = r.title != null && r.title!.trim().isNotEmpty;
    final hasDate = r.eventDate != null;
    final hasVenue = r.venue != null && r.venue!.trim().isNotEmpty;
    final hasArtist = r.artist != null && r.artist!.trim().isNotEmpty;

    if (hasTitle && (hasDate || hasVenue || hasArtist)) {
      return ParseConfidence.full;
    }
    if (hasTitle || (hasVenue && hasDate)) {
      return ParseConfidence.partial;
    }
    return ParseConfidence.linkOnly;
  }
}
