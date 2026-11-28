import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_companion/core/theme/app_theme.dart';
import 'package:money_companion/features/help/qirsh_tips_screen.dart';
import 'package:money_companion/l10n/app_localizations.dart';

void main() {
  testWidgets('all seven excerpts from the five captures are bundled',
      (tester) async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    expect(
      manifest.listAssets().where((asset) => asset.startsWith('assets/tips/')),
      unorderedEquals([
        'assets/tips/transactions.png',
        'assets/tips/details.png',
        'assets/tips/category.png',
        'assets/tips/merchant-scope.png',
        'assets/tips/update-and-save.png',
        'assets/tips/rules-heading.png',
        'assets/tips/saved-rule.png',
      ]),
    );
  });

  for (final language in ['ar', 'en']) {
    testWidgets(
        'shows the illustrated correction in $language on a small phone',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 650);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(MaterialApp(
        theme: language == 'ar' ? AppTheme.light : AppTheme.dark,
        locale: Locale(language),
        supportedLocales: AppL10n.supportedLocales,
        localizationsDelegates: AppL10n.localizationsDelegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.25)),
          child: child!,
        ),
        home: const QirshTipsScreen(),
      ));
      await tester.pumpAndSettle();

      final l10n = AppL10n.of(tester.element(find.byType(QirshTipsScreen)));
      expect(find.text(l10n.qirshTipsQuestion), findsOneWidget);
      for (final step in [
        l10n.qirshTipsOpen,
        l10n.qirshTipsChange,
        l10n.qirshTipsPickCategory,
        l10n.qirshTipsScope,
        l10n.qirshTipsPast,
        l10n.qirshTipsRule,
      ]) {
        await tester.ensureVisible(find.text(step));
        await tester.pumpAndSettle();
        expect(find.text(step).hitTestable(), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
