import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inlive/core/l10n/app_localizations.dart';
import 'package:inlive/main.dart';
import 'package:inlive/models/live_event.dart';
import 'package:inlive/providers/app_providers.dart';
import 'package:inlive/ui/screens/add_event_screen.dart';
import 'package:inlive/widgets/world_map_footprint_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('Map tiles default to keyless Esri World Street Map and OSM fallback', () {
    final defaultUrl = MapTileProviderSource.mapboxStreets.buildTileUrl(4, 13, 6);
    expect(
      defaultUrl,
      'https://server.arcgisonline.com/ArcGIS/rest/services/World_Street_Map/MapServer/tile/4/6/13',
    );
    expect(defaultUrl.contains('cartocdn.com'), isFalse);

    final osmUrl = MapTileProviderSource.osmStandard.buildTileUrl(4, 13, 6);
    expect(osmUrl, 'https://tile.openstreetmap.org/4/13/6.png');
    expect(
      MapTileProviderSource.mapboxStreets.effectiveCacheNamespace,
      'esriWorldStreet',
    );
  });

  test(
    'FrequentHistorySuggestions ranks artists, cities, and city-linked venues cleanly',
    () {
      final events = [
        LiveEvent(
          id: 'e1',
          title: 'Show 1',
          artist: 'YOASOBI / 米津玄师',
          venue: '日本武道館',
          city: '东京',
          eventDate: DateTime(2026, 5, 1),
          priceAmount: 12000,
          currency: 'JPY',
          seatInfo: 'Arena',
          platform: 'eplus',
        ),
        LiveEvent(
          id: 'e2',
          title: 'Show 2',
          artist: 'yoasobi',
          venue: 'MAO Livehouse',
          city: '上海',
          eventDate: DateTime(2026, 8, 1),
          priceAmount: 380,
          currency: 'CNY',
          seatInfo: 'Standing',
          platform: '秀动',
        ),
        LiveEvent(
          id: 'e3',
          title: 'Show 3',
          artist: '草东没有派对',
          venue: 'MAO Livehouse',
          city: '上海',
          eventDate: DateTime(2026, 9, 1),
          priceAmount: 420,
          currency: 'CNY',
          seatInfo: 'Standing',
          platform: '秀动',
        ),
        LiveEvent(
          id: 'e4',
          title: 'Show 4',
          artist: '未知艺人',
          venue: '未知场馆',
          city: '未知城市',
          eventDate: DateTime(2026, 10, 1),
          priceAmount: 0,
          currency: 'CNY',
          seatInfo: '',
          platform: '手动录入',
        ),
      ];

      final suggestions = FrequentHistorySuggestions.fromEvents(events);
      expect(suggestions.artists.map((a) => a.value).toList(), [
        'yoasobi',
        '草东没有派对',
        '米津玄师',
      ]);
      expect(suggestions.artists.first.count, 2);

      expect(suggestions.cities.map((c) => c.value).toList(), ['上海', '东京']);
      expect(suggestions.cities.first.count, 2);

      expect(suggestions.venues.first.venue, 'MAO Livehouse');
      expect(suggestions.venues.first.city, '上海');
      expect(suggestions.venues.first.count, 2);

      // Selecting 东京 prioritizes 东京 venues first while keeping others accessible
      final tokyoFirst = suggestions.venuesForCity('东京');
      expect(tokyoFirst.first.venue, '日本武道館');
      expect(tokyoFirst.length, 2);
    },
  );

  testWidgets(
    'AddEventScreen exposes frequent artist/city/venue quick-pick and auto-fills city from venue',
    (WidgetTester tester) async {
      final seeded = [
        LiveEvent(
          id: 'seed_1',
          title: 'YOASOBI Tokyo',
          artist: 'YOASOBI',
          venue: '日本武道館',
          city: '东京',
          eventDate: DateTime(2026, 5, 1),
          priceAmount: 12000,
          currency: 'JPY',
          seatInfo: 'A1',
          platform: 'eplus',
        ),
        LiveEvent(
          id: 'seed_2',
          title: 'YOASOBI Shanghai',
          artist: 'YOASOBI',
          venue: '梅赛德斯-奔驰文化中心',
          city: '上海',
          eventDate: DateTime(2026, 8, 1),
          priceAmount: 880,
          currency: 'CNY',
          seatInfo: 'B2',
          platform: '大麦',
        ),
        LiveEvent(
          id: 'seed_3',
          title: 'King Gnu Live',
          artist: 'King Gnu',
          venue: '梅赛德斯-奔驰文化中心',
          city: '上海',
          eventDate: DateTime(2026, 9, 1),
          priceAmount: 780,
          currency: 'CNY',
          seatInfo: 'C3',
          platform: '大麦',
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appLanguageProvider.overrideWith(
              (ref) =>
                  AppLanguageNotifier()..setLanguageMode(AppLanguageMode.zhHans),
            ),
            frequentHistorySuggestionsProvider.overrideWithValue(
              FrequentHistorySuggestions.fromEvents(seeded),
            ),
          ],
          child: const MaterialApp(home: AddEventScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // Inline quick-pick strips should not clutter the form; only right-side history icons appear
      expect(find.text('常看艺人'), findsNothing);
      expect(find.text('常去城市'), findsNothing);
      expect(find.text('常去场馆'), findsNothing);

      // 1. Open frequent artist picker via suffix history icon -> select YOASOBI
      final artistHistoryBtn = find.byTooltip('从常看艺人中选择');
      await tester.ensureVisible(artistHistoryBtn);
      await tester.pumpAndSettle();
      await tester.tap(artistHistoryBtn);
      await tester.pumpAndSettle();
      expect(find.text('选择常看艺人 (2)'), findsOneWidget);
      await tester.tap(find.text('YOASOBI'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextFormField, 'YOASOBI'), findsOneWidget);

      // Re-open artist picker and append second artist
      await tester.tap(artistHistoryBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.text('拼接'));
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(TextFormField, 'YOASOBI / King Gnu'),
        findsOneWidget,
      );

      // 2. Open frequent city picker -> select 上海
      final cityHistoryBtn = find.byTooltip('从常去城市中选择');
      await tester.ensureVisible(cityHistoryBtn);
      await tester.pumpAndSettle();
      await tester.tap(cityHistoryBtn);
      await tester.pumpAndSettle();
      expect(find.text('选择常去城市 (2)'), findsOneWidget);
      await tester.tap(find.text('上海'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextFormField, '上海'), findsOneWidget);

      // 3. Open frequent venue picker -> pick 日本武道館, auto-filling both venue & city (东京)
      final venueHistoryBtn = find.byTooltip('从常去场馆中选择');
      await tester.ensureVisible(venueHistoryBtn);
      await tester.pumpAndSettle();
      await tester.tap(venueHistoryBtn);
      await tester.pumpAndSettle();
      expect(find.text('选择常去场馆 (2)'), findsOneWidget);
      await tester.tap(find.text('日本武道館'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextFormField, '日本武道館'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, '东京'), findsOneWidget);
    },
  );

  testWidgets('InLive home renders cleanly and exposes WebDAV & OSS license info', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appLanguageProvider.overrideWith(
            (ref) =>
                AppLanguageNotifier()..setLanguageMode(AppLanguageMode.zhHans),
          ),
        ],
        child: const InLiveApp(),
      ),
    );
    await tester.pump();

    expect(find.text('InLive 在场'), findsWidgets);
    expect(find.text('总场次'), findsOneWidget);
    expect(find.textContaining('/10'), findsNothing);
    expect(find.textContaining('Open Source'), findsNothing);
    expect(find.text('同步与设置'), findsOneWidget);

    await tester.tap(find.text('同步与设置'));
    await tester.pumpAndSettle();
    expect(find.text('WebDAV 自建云同步'), findsOneWidget);
    expect(find.textContaining('Open Source'), findsNothing);
    expect(find.textContaining('无账号'), findsNothing);

    // 打开设置页验证开源仓库与第三方开源许可入口
    await tester.tap(find.text('设置'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('第三方开源组件许可'), 300);
    expect(find.text('GitHub 项目仓库'), findsOneWidget);
    expect(find.text('第三方开源组件许可'), findsOneWidget);
    expect(find.textContaining('GNU GPLv3'), findsOneWidget);
  });
}
