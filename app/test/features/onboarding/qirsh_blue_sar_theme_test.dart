import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_companion/core/auth/auth_methods_config.dart';
import 'package:money_companion/core/theme/app_theme.dart';
import 'package:money_companion/features/onboarding/auth_screen.dart';
import 'package:money_companion/features/onboarding/ios_shortcut_guide.dart';
import 'package:money_companion/features/onboarding/setup_screen.dart';
import 'package:money_companion/features/onboarding/shortcut_setup_actions.dart';
import 'package:money_companion/features/onboarding/widgets/qirsh_blue.dart';
import 'package:money_companion/l10n/app_localizations.dart';

class _MemoryStore implements ShortcutSetupStore {
  Map<String, ShortcutSetupRecord> records = {};
  int saves = 0;
  @override
  Future<Map<String, ShortcutSetupRecord>> load() async => {...records};
  @override
  Future<void> save(Map<String, ShortcutSetupRecord> value) async {
    saves++;
    records = {...value};
  }
}

Widget _app(Widget home, {ThemeData? theme}) => ProviderScope(
      overrides: [
        authMethodsConfigProvider
            .overrideWithValue(const AuthMethodsConfig(google: true)),
      ],
      child: MaterialApp(
        theme: theme ?? AppTheme.light,
        locale: const Locale('en'),
        supportedLocales: AppL10n.supportedLocales,
        localizationsDelegates: AppL10n.localizationsDelegates,
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!),
        home: home,
      ),
    );

void main() {
  group('Qirsh SR sits in the SAR group', () {
    const sr = ValueKey('install-qirsh-sr');

    testWidgets('only with the Saudi shortcuts, on its own link',
        (tester) async {
      final opened = <Uri>[];
      final store = _MemoryStore();
      await tester.pumpWidget(_app(Scaffold(
          body: SingleChildScrollView(
              child: ShortcutSetupActions(
                  currencyCode: 'EGP',
                  store: store,
                  openUrl: (uri) async {
                    opened.add(uri);
                    return true;
                  })))));
      await tester.pumpAndSettle();
      expect(find.byKey(sr), findsNothing, reason: 'not in the EGP group');

      await tester.ensureVisible(
          find.byKey(const ValueKey('shortcut_currency_SAR')));
      await tester.tap(find.byKey(const ValueKey('shortcut_currency_SAR')));
      await tester.pumpAndSettle();
      expect(find.byKey(sr), findsOneWidget);
      expect(find.byKey(const ValueKey('shortcut_choose_SAR')), findsOneWidget);
      // The currency label is unchanged.
      expect(find.text('SAR'), findsWidgets);

      await tester.ensureVisible(find.byKey(sr));
      await tester.tap(find.byKey(sr));
      await tester.pumpAndSettle();
      expect(opened.single.toString(), qirshSrShortcutInstallUrl);
      // Independent of the keyword setup: no walkthrough, no record.
      expect(find.byKey(const Key('shortcut_install')), findsNothing);
      expect(store.records, isEmpty);
      expect(store.saves, 0);
    });

    testWidgets('also when a search shows the SAR group', (tester) async {
      await tester.pumpWidget(_app(const Scaffold(
          body: SingleChildScrollView(
              child: ShortcutSetupActions(currencyCode: 'EGP')))));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('shortcut_search')), 'SAR');
      await tester.pumpAndSettle();
      expect(find.byKey(sr), findsOneWidget);
      await tester.enterText(find.byKey(const Key('shortcut_search')), 'USD');
      await tester.pumpAndSettle();
      expect(find.byKey(sr), findsNothing);
    });

    testWidgets('the Settings guide has no separate Qirsh SR card',
        (tester) async {
      await tester.pumpWidget(_app(const Scaffold(
          body: SingleChildScrollView(
              child: IosShortcutGuide(currencyCode: 'SAR')))));
      await tester.pumpAndSettle();
      expect(find.byKey(sr), findsOneWidget);
      expect(find.text('Qirsh SR'), findsNothing);
    });
  });

  group('Qirsh Blue surfaces follow the Theme brightness', () {
    for (final dark in [false, true]) {
      final theme = dark ? AppTheme.dark : AppTheme.light;
      final palette = dark ? QirshMist.dark : QirshMist.light;

      testWidgets('setup background (dark=$dark)', (tester) async {
        await tester.pumpWidget(_app(const OnboardingSetupScreen(),
            theme: theme));
        await tester.pumpAndSettle();
        expect(tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
            palette.top);
      });

      testWidgets('shortcut module cards (dark=$dark)', (tester) async {
        await tester.pumpWidget(_app(
            const Scaffold(
                body: SingleChildScrollView(child: IosShortcutGuide())),
            theme: theme));
        await tester.pumpAndSettle();
        final hero = tester.widget<Container>(
            find.byKey(const Key('shortcut_connection_hero')));
        expect((hero.decoration! as BoxDecoration).color, palette.card);
      });

      testWidgets('sign-in field and readable copy (dark=$dark)',
          (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(_app(const OnboardingAuthScreen(),
            theme: theme));
        await tester.pumpAndSettle();
        final canvas =
            tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor!;
        expect(canvas.computeLuminance() > .5, !dark);
        final l = AppL10n.of(tester.element(find.byType(OnboardingAuthScreen)));
        final title = tester.widget<Text>(find.text(l.authTitle));
        final a = canvas.computeLuminance();
        final b = title.style!.color!.computeLuminance();
        final ratio = a > b ? (a + .05) / (b + .05) : (b + .05) / (a + .05);
        expect(ratio, greaterThanOrEqualTo(4.5));
      });
    }
  });
}
