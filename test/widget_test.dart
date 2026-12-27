import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inlive/core/l10n/app_localizations.dart';
import 'package:inlive/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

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
