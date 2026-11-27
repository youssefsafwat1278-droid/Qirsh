import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_companion/core/theme/app_theme.dart';
import 'package:money_companion/features/help/qirsh_tips_screen.dart';
import 'package:money_companion/l10n/app_localizations.dart';

void main() {
  for (final language in ['ar', 'en']) {
    testWidgets(
        'shows the illustrated correction in $language on a small phone',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 650);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        locale: Locale(language),
        supportedLocales: AppL10n.supportedLocales,
        localizationsDelegates: AppL10n.localizationsDelegates,
        home: const QirshTipsScreen(),
      ));
      await tester.pumpAndSettle();

      final l10n = AppL10n.of(tester.element(find.byType(QirshTipsScreen)));
      expect(find.text(l10n.qirshTipsQuestion), findsOneWidget);
      for (final step in [
        l10n.qirshTipsOpen,
        l10n.qirshTipsChange,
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
