import 'package:flutter_test/flutter_test.dart';
import 'package:inlive/core/l10n/app_localizations.dart';
import 'package:inlive/services/ticket_link_parser.dart';

void main() {
  final parser = TicketLinkParser();

  group('Chinese / Asian Share Copy & SMS Parsing', () {
    test('Parse ShowStart share text with brackets and full info', () async {
      const raw = '''
【秀动呈献】「冀西南林路行」万能青年旅店 2026 特别专场
时间：2026年11月15日 20:00
艺人：万能青年旅店
地点：上海 MAO Livehouse
票价：¥ 380
https://wap.showstart.com/event/2026demo
''';

      final result = await parser.parse(raw);
      expect(result.platform, TicketPlatform.showstart);
      expect(result.artist, '万能青年旅店');
      expect(result.venue, contains('MAO Livehouse'));
      expect(result.city, '上海');
      expect(result.priceAmount, '380');
      expect(result.currency, anyOf('¥', 'CNY'));
      expect(result.eventDate?.year, 2026);
      expect(result.eventDate?.month, 11);
      expect(result.eventDate?.day, 15);
      expect(result.eventDate?.hour, 20);
    });

    test('Parse natural language Taipei text with inferred NT\$ currency', () async {
      const raw =
          '【草东没有派对《瓦合》巡回演唱会】2026.11.28 19:30 台北小巨蛋 票价 3200元';

      final result = await parser.parse(raw);
      expect(result.artist, contains('草东没有派对'));
      expect(result.venue, contains('小巨蛋'));
      expect(result.city, '台北');
      expect(result.priceAmount, '3200');
      expect(result.currency, 'NT\$');
      expect(result.eventDate?.year, 2026);
      expect(result.eventDate?.month, 11);
      expect(result.eventDate?.day, 28);
      expect(result.eventDate?.hour, 19);
      expect(result.eventDate?.minute, 30);
    });

    test('Parse famous venue without explicit city label and infer RMB', () async {
      const raw = '陈绮贞「时间的歌」专场 2026-10-01 20:00 梅奔 票价 580';
      final result = await parser.parse(raw);
      expect(result.artist, contains('陈绮贞'));
      expect(result.city, '上海');
      expect(result.venue, contains('梅赛德斯-奔驰文化中心'));
      expect(result.priceAmount, '580');
      expect(result.currency, '¥');
    });

    test('Infer artist from diverse tour title patterns', () async {
      final r1 = await parser.parse(
        '回春丹 2026「开炉」巡回演唱会 2026.08.15 20:00 广州大剧院 票价 480',
      );
      expect(r1.artist, '回春丹');
      expect(r1.city, '广州');

      final r2 = await parser.parse(
        '告五人 [ 宇宙的有趣 ] 第一次新世界巡回演唱会 2026-09-20 工体 680元',
      );
      expect(r2.artist, '告五人');
      expect(r2.city, '北京');
      expect(r2.venue, contains('工人体育场'));
    });

    test('Parse Damai single-line share copy with pipe-separated city | venue and seat', () async {
      const raw =
          '【大麦】快来！我在大麦发现了【上海】周杰伦 2026 嘉年华世界巡回演唱会，时间：2026.10.18 周日 19:00，场馆：上海市 | 上海体育场，看台5区12排8座，票价：¥1280 https://m.tb.cn/h.demo2026';

      final result = await parser.parse(raw);
      expect(result.platform, TicketPlatform.damai);
      expect(result.artist, '周杰伦');
      expect(result.city, '上海');
      expect(result.venue, contains('上海体育场'));
      expect(result.seatInfo, contains('看台5区12排8座'));
      expect(result.priceAmount, '1280');
      expect(result.eventDate?.year, 2026);
      expect(result.eventDate?.month, 10);
      expect(result.eventDate?.day, 18);
      expect(result.eventDate?.hour, 19);
    });

    test('Parse ticket SMS notification with seat info and Maoyan pipe venue', () async {
      const raw = '''
【猫眼演出】您购买的【深圳】五月天 [ 回到那一天 ] 25周年巡回演唱会已出票！
场次：2026-12-12 18:30
场馆：深圳市｜深圳大运中心体育场
座位：内场VIP2区6排15座
实付：1555元
''';

      final result = await parser.parse(raw);
      expect(result.platform, TicketPlatform.maoyan);
      expect(result.artist, '五月天');
      expect(result.city, '深圳');
      expect(result.venue, contains('深圳大运中心体育场'));
      expect(result.seatInfo, contains('内场VIP2区6排15座'));
      expect(result.priceAmount, '1555');
      expect(result.eventDate?.year, 2026);
      expect(result.eventDate?.month, 12);
      expect(result.eventDate?.day, 12);
    });
  });

  group('Japanese Ticketing & Calendar Parsing', () {
    test('Parse Japanese eplus text with Japanese datetime & venue', () async {
      const raw = '''
『YOASOBI HALL TOUR 2026』
2026/12/05(土) 開場 17:00 / 開演 18:00
出演：YOASOBI
会場：東京 日本武道館
料金：8,800円
https://eplus.jp/sf/detail/yoasobi2026
''';

      final result = await parser.parse(raw);
      expect(result.platform, TicketPlatform.eplus);
      expect(result.artist, 'YOASOBI');
      expect(result.venue, anyOf(contains('日本武道館'), contains('日本武道馆')));
      expect(result.city, anyOf('东京', '東京'));
      expect(result.priceAmount, '8800');
      expect(result.currency, anyOf('JP¥', 'JPY'));
      expect(result.eventDate?.year, 2026);
      expect(result.eventDate?.month, 12);
      expect(result.eventDate?.day, 5);
      expect(result.eventDate?.hour, 18);
    });

    test('Disambiguate ¥ as JP¥ in Japanese context, parse Reiwa date, suffix 開演 & Arena seat', () async {
      const raw = '''
King Gnu LIVE TOUR 2026
公演日：令和8年11月15日(日) 17:00開場 / 18:30開演
会場：さいたまスーパーアリーナ
座席：アリーナ B3ブロック 42番
料金：¥12,500
''';

      final result = await parser.parse(raw);
      expect(result.artist, 'King Gnu');
      expect(result.venue, contains('さいたまスーパーアリーナ'));
      expect(result.city, anyOf('Saitama', '埼玉'));
      expect(result.currency, 'JP¥');
      expect(result.priceAmount, '12500');
      expect(result.seatInfo, contains('アリーナ B3ブロック 42番'));
      expect(result.eventDate?.year, 2026);
      expect(result.eventDate?.month, 11);
      expect(result.eventDate?.day, 15);
      expect(result.eventDate?.hour, 18);
      expect(result.eventDate?.minute, 30);
    });

    test('Parse Japanese short slash date with weekday', () async {
      const raw = '''
藤井 風 ARENA TOUR
12/05(土) 開場17:00 開演18:00
会場：Kアリーナ横浜
料金：11,000円
''';

      final result = await parser.parse(raw);
      expect(result.venue, anyOf(contains('Kアリーナ横浜'), contains('K-Arena Yokohama')));
      expect(result.city, anyOf('Yokohama', '横滨'));
      expect(result.currency, 'JP¥');
      expect(result.priceAmount, '11000');
      expect(result.eventDate?.month, 12);
      expect(result.eventDate?.day, 5);
      expect(result.eventDate?.hour, 18);
    });
  });

  group('Overseas (US / UK / EU) Ticketing & Anti-False-Positive Tests', () {
    test('Parse Ticketmaster US confirmation email with header skipping, 12h PM & compound seat', () async {
      const raw = '''
Order #: TM-9283741
Coldplay: Music Of The Spheres World Tour
Sat, Oct 18, 2026 • 7:30 PM
Venue: Madison Square Garden, New York, NY
Sec 104, Row 12, Seat 8
Total: \$149.50
''';

      final result = await parser.parse(raw);
      expect(result.title, 'Coldplay: Music Of The Spheres World Tour');
      expect(result.artist, 'Coldplay');
      expect(result.venue, 'Madison Square Garden');
      expect(result.city, 'New York');
      expect(result.seatInfo, 'Sec 104, Row 12, Seat 8');
      expect(result.currency, '\$');
      expect(result.priceAmount, '149.50');
      expect(result.eventDate?.year, 2026);
      expect(result.eventDate?.month, 10);
      expect(result.eventDate?.day, 18);
      expect(result.eventDate?.hour, 19);
      expect(result.eventDate?.minute, 30);
    });

    test('Parse international Ticketmaster UK English text with GBP currency and seat', () async {
      const raw = '''
Coldplay: Music Of The Spheres World Tour
Date: 2026-09-12 19:30
Artist: Coldplay
Venue: London | Wembley Stadium
Seat: Floor Standing GA
Price: £115
https://www.ticketmaster.co.uk/event/demo2026
''';

      final result = await parser.parse(raw);
      expect(result.platform, TicketPlatform.ticketmaster);
      expect(result.artist, 'Coldplay');
      expect(result.city, anyOf('London', '伦敦'));
      expect(result.venue, contains('Wembley Stadium'));
      expect(result.seatInfo, contains('Floor Standing GA'));
      expect(result.priceAmount, '115');
      expect(result.currency, anyOf('£', 'GBP'));
    });

    test('Parse UK day-first date, 8pm 12h time, GA standing & prevent 15 Nov 20:00 misparse', () async {
      const rawUk = '''
Four Tet at Alexandra Palace, London
15 Nov 2026, 8pm
Floor Standing GA
£42.50
''';
      final rUk = await parser.parse(rawUk);
      expect(rUk.artist, 'Four Tet');
      expect(rUk.venue, 'Alexandra Palace');
      expect(rUk.city, 'London');
      expect(rUk.seatInfo, 'Floor Standing GA');
      expect(rUk.currency, '£');
      expect(rUk.priceAmount, '42.50');
      expect(rUk.eventDate?.year, 2026);
      expect(rUk.eventDate?.month, 11);
      expect(rUk.eventDate?.day, 15);
      expect(rUk.eventDate?.hour, 20);
      expect(rUk.eventDate?.minute, 0);

      // Regression guard: "15 Nov 20:00" must parse as Nov 15 at 20:00, NEVER Nov 20!
      final rNoYear = await parser.parse(
        'Four Tet at Alexandra Palace — 15 Nov 20:00',
      );
      expect(rNoYear.eventDate?.month, 11);
      expect(rNoYear.eventDate?.day, 15);
      expect(rNoYear.eventDate?.hour, 20);
      expect(rNoYear.eventDate?.minute, 0);

      // Dual Doors / Showtime priority
      final rDoorsShow = await parser.parse(
        'Arctic Monkeys at Royal Albert Hall\n18 Oct 2026 · Doors 7:00 PM / Show: 8:30 PM',
      );
      expect(rDoorsShow.eventDate?.hour, 20);
      expect(rDoorsShow.eventDate?.minute, 30);
    });

    test('Parse European Eventim text with comma-decimal Euro price & Berlin venue', () async {
      const rawEu = '''
Eventim Ticket Confirmation
Fred again.. — Live in Berlin
12 Dec 2026 20:00
Uber Arena, Berlin
€85,50
''';
      final rEu = await parser.parse(rawEu);
      expect(rEu.platform, TicketPlatform.eventim);
      expect(rEu.artist, 'Fred again..');
      expect(rEu.venue, 'Uber Arena');
      expect(rEu.city, 'Berlin');
      expect(rEu.currency, '€');
      expect(rEu.priceAmount, '85.50');
      expect(rEu.eventDate?.year, 2026);
      expect(rEu.eventDate?.month, 12);
      expect(rEu.eventDate?.day, 12);
      expect(rEu.eventDate?.hour, 20);

      // European thousand-dot + comma-decimal format (1.250,50 €)
      final rThousand = await parser.parse(
        'VIP Box at Accor Arena, Paris\n14 Nov 2026 20:00\n1.250,50 €',
      );
      expect(rThousand.currency, '€');
      expect(rThousand.priceAmount, '1250.50');
      expect(rThousand.city, 'Paris');
    });

    test('Prevent short-keyword false positives (Radiohead != RA, Olympia != Pia, dice != DICE)', () async {
      final r1 = await parser.parse(
        'Radiohead at Olympia Theatre, Dublin 12 Nov 2026 20:00 Price: 75',
      );
      expect(r1.platform, TicketPlatform.other);
      expect(r1.artist, 'Radiohead');
      expect(r1.venue, 'Olympia Theatre');
      expect(r1.city, 'Dublin');
      expect(r1.currency, '€');
      expect(r1.priceAmount, '75');

      final r2 = await parser.parse(
        'Sabrina Carpenter at Chase Center\nOct 22, 2026 8:00 PM\nPrice: 120',
      );
      expect(r2.platform, TicketPlatform.other);
      expect(r2.artist, 'Sabrina Carpenter');
      expect(r2.venue, 'Chase Center');
      expect(r2.city, 'San Francisco');
      expect(r2.currency, '\$');

      expect(
        TicketPlatform.detect(rawText: 'Rolling the dice at Wembley Stadium'),
        TicketPlatform.other,
      );
      expect(
        TicketPlatform.detect(rawText: 'DICE Tickets — Four Tet London'),
        TicketPlatform.dice,
      );
      expect(
        TicketPlatform.detect(url: 'https://www.stubhub.com/coldplay-tickets/event/123'),
        TicketPlatform.stubhub,
      );
      expect(
        TicketPlatform.detect(url: 'https://www.globalinterpark.com/product/26001234'),
        TicketPlatform.interpark,
      );
    });
  });

  group('Anti-Bot Offline URL Slug Extraction', () {
    test('Extract Ticketmaster US/UK, DICE, Eventbrite & See Tickets slugs offline', () {
      final tmUs = parser.extractFromUrlSlug(
        'https://www.ticketmaster.com/coldplay-music-of-the-spheres-world-tour-miami-gardens-florida-07-26-2026/event/0D00614',
        TicketPlatform.ticketmaster,
      );
      expect(tmUs, isNotNull);
      expect(tmUs!.title, 'Coldplay Music of the Spheres World Tour');
      expect(tmUs.city, 'Miami Gardens');
      expect(tmUs.currency, '\$');
      expect(tmUs.eventDate?.year, 2026);
      expect(tmUs.eventDate?.month, 7);
      expect(tmUs.eventDate?.day, 26);

      final tmUk = parser.extractFromUrlSlug(
        'https://www.ticketmaster.co.uk/oasis-live-26-london-07-04-2026/event/3500611',
        TicketPlatform.ticketmaster,
      );
      expect(tmUk, isNotNull);
      expect(tmUk!.city, 'London');
      expect(tmUk.currency, '£');

      final dice = parser.extractFromUrlSlug(
        'https://dice.fm/event/abc12-fred-again-18th-oct-alexandra-palace-london-tickets',
        TicketPlatform.dice,
      );
      expect(dice, isNotNull);
      expect(dice!.title, 'Fred Again');
      expect(dice.artist, 'Fred Again');
      expect(dice.venue, 'Alexandra Palace');
      expect(dice.city, 'London');
      expect(dice.eventDate?.month, 10);
      expect(dice.eventDate?.day, 18);
      expect(dice.currency, '£');

      final eb = parser.extractFromUrlSlug(
        'https://www.eventbrite.co.uk/e/four-tet-live-at-alexandra-palace-tickets-1234567890',
        TicketPlatform.eventbrite,
      );
      expect(eb, isNotNull);
      expect(eb!.venue, 'Alexandra Palace');
      expect(eb.city, 'London');
      expect(eb.currency, '£');

      final see = parser.extractFromUrlSlug(
        'https://www.seetickets.com/event/the-cure/ovo-arena-wembley/123456',
        TicketPlatform.seetickets,
      );
      expect(see, isNotNull);
      expect(see!.title, 'The Cure');
      expect(see.venue, 'OVO Arena Wembley');
      expect(see.city, 'London');
      expect(see.currency, '£');
    });
  });

  group('HTML JSON-LD, Microdata & Localized Feedback', () {
    test('Parse Schema.org JSON-LD @graph with HTML entities and multi-offer lowest price', () {
      const html = '''
<!doctype html>
<html>
<head>
  <title>Guns N&#39; Roses &amp; Friends - Ticketmaster</title>
  <script type="application/ld+json">
  {
    "@context": "https://schema.org",
    "@graph": [
      {
        "@type": "WebSite",
        "name": "Ticketmaster"
      },
      {
        "@type": "MusicEvent",
        "name": "Guns N&#39; Roses &amp; Friends World Tour",
        "startDate": "2026-08-20T19:30:00",
        "image": ["https://cdn.example.com/gnr-poster.jpg"],
        "location": {
          "@type": "Place",
          "name": "Madison Square Garden",
          "address": {
            "@type": "PostalAddress",
            "addressLocality": "New York"
          }
        },
        "performer": [
          {"@type": "MusicGroup", "name": "Guns N&#39; Roses"}
        ],
        "offers": [
          {"@type": "Offer", "price": "250.00", "priceCurrency": "USD"},
          {"@type": "AggregateOffer", "lowPrice": "89.50", "priceCurrency": "USD"}
        ]
      }
    ]
  }
  </script>
</head>
<body></body>
</html>
''';

      final result = parser.parseHtmlContent(html, TicketPlatform.ticketmaster);
      expect(result.title, "Guns N' Roses & Friends World Tour");
      expect(result.artist, "Guns N' Roses");
      expect(result.venue, 'Madison Square Garden');
      expect(result.city, 'New York');
      expect(result.priceAmount, '89.50');
      expect(result.currency, '\$');
      expect(result.posterUrl, 'https://cdn.example.com/gnr-poster.jpg');
      expect(result.eventDate?.year, 2026);
      expect(result.eventDate?.month, 8);
      expect(result.eventDate?.day, 20);
    });

    test('Parse HTML Microdata MusicEvent and ignore Cloudflare challenge title', () {
      const microHtml = '''
<html>
<body>
  <div itemscope itemtype="https://schema.org/MusicEvent">
    <h1 itemprop="name">Thom Yorke Solo Show</h1>
    <time itemprop="startDate" datetime="2026-11-05T20:00:00">Nov 5, 2026</time>
    <div itemprop="performer"><span itemprop="name">Thom Yorke</span></div>
    <div itemprop="location" itemscope itemtype="https://schema.org/Place">
      <span itemprop="name">Royal Albert Hall</span>
      <span itemprop="addressLocality">London</span>
    </div>
    <div itemprop="offers">
      <meta itemprop="priceCurrency" content="GBP" />
      <span itemprop="price" content="68.00">£68.00</span>
    </div>
  </div>
</body>
</html>
''';
      final micro = parser.parseHtmlContent(microHtml, TicketPlatform.seetickets);
      expect(micro.title, 'Thom Yorke Solo Show');
      expect(micro.artist, 'Thom Yorke');
      expect(micro.venue, 'Royal Albert Hall');
      expect(micro.city, 'London');
      expect(micro.priceAmount, '68');
      expect(micro.currency, '£');
      expect(micro.eventDate?.year, 2026);
      expect(micro.eventDate?.month, 11);
      expect(micro.eventDate?.day, 5);

      // Anti-bot challenge page must NOT pollute title
      const cfHtml = '<html><head><title>Just a moment...</title></head><body>Verify you are human</body></html>';
      final cf = parser.parseHtmlContent(cfHtml, TicketPlatform.ticketmaster);
      expect(cf.title, isNull);
    });

    test('Generate localized status messages in EN, JA, and ZH', () {
      final sample = ParsedTicketResult(
        platform: TicketPlatform.ticketmaster,
        title: 'Coldplay',
        venue: 'Wembley Stadium',
        eventDate: DateTime(2026, 9, 12, 19, 30),
        confidence: ParseConfidence.full,
        statusMessage: '',
      );

      final enMsg = sample.localizedStatusMessage(
        const AppStrings(ResolvedLanguage.en, AppLanguageMode.en),
      );
      expect(enMsg, contains('Auto-filled from Ticketmaster'));
      expect(enMsg, contains('Title'));
      expect(enMsg, contains('Venue'));

      final jaMsg = sample.localizedStatusMessage(
        const AppStrings(ResolvedLanguage.ja, AppLanguageMode.ja),
      );
      expect(jaMsg, contains('Ticketmaster から自動入力しました'));
      expect(jaMsg, contains('公演名'));

      final zhMsg = sample.localizedStatusMessage(
        const AppStrings(ResolvedLanguage.zhHans, AppLanguageMode.zhHans),
      );
      expect(zhMsg, contains('已从【Ticketmaster】自动填入'));

      const blocked = ParsedTicketResult(
        platform: TicketPlatform.dice,
        confidence: ParseConfidence.linkOnly,
        statusMessage: '',
      );
      expect(
        blocked.localizedStatusMessage(
          const AppStrings(ResolvedLanguage.en, AppLanguageMode.en),
        ),
        contains('Detected DICE'),
      );
    });
  });
}
