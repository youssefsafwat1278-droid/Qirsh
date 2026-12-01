import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/app_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/theme/widgets/navy_sheet_theme.dart';
import '../../core/utils/currency.dart';
import '../../core/utils/l10n_ext.dart';
import '../accounts/account_form_sheet.dart';
import 'widgets/qirsh_blue.dart';

/// Account Setup step. The user creates their first account through the SAME
/// form (and repository create path) as Accounts → New account; there is no
/// default account and no default name. Works offline: the create is a local
/// write that records an outbox intent.
///
/// [onDone] fires after an account is created, or when the user continues past
/// an account that already exists (upgrade mid-onboarding).
class OnboardingAccountStep extends ConsumerStatefulWidget {
  const OnboardingAccountStep({
    super.key,
    required this.currency,
    required this.onDone,
    this.onDark = true,
  });

  /// The currency chosen on the country step; pre-fills the form.
  final String currency;
  final VoidCallback onDone;
  final bool onDark;

  @override
  ConsumerState<OnboardingAccountStep> createState() =>
      _OnboardingAccountStepState();
}

class _OnboardingAccountStepState extends ConsumerState<OnboardingAccountStep> {
  bool _adding = false;
  // A new key gives the form a fresh State (and a fresh creation id) so a
  // second account is never confused with the first; a failed save keeps the
  // same State and therefore retries with the same id.
  int _formEpoch = 0;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final m = QirshMist.of(context);
    // On the Qirsh setup surfaces (light or dark, per the Theme).
    final onMist = !widget.onDark;
    // The prototype's ink copy and blue action.
    final fg = widget.onDark ? Colors.white : m.ink;
    final muted = widget.onDark ? Colors.white.withValues(alpha: .72) : m.inkSoft;
    final accounts = ref.watch(accountsProvider).valueOrNull ?? const [];
    final showList = accounts.isNotEmpty && !_adding;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.gutter, AppSpacing.s4, AppSpacing.gutter, AppSpacing.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (onMist) ...[
            qirshRise(
                context,
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: QirshEyebrow(l10n.setupHeaderTitle),
                ),
                delay: const Duration(milliseconds: 100)),
            const SizedBox(height: 10),
          ],
          qirshRise(
              context,
              Text(
                showList ? l10n.onbAccountExistingTitle : l10n.onbAccountTitle,
                style: onMist
                    ? AppTypography.custom(
                        size: 30,
                        weight: FontWeight.w900,
                        height: 1.15,
                        color: fg)
                    : AppTypography.sectionTitle(fg),
              ),
              delay: const Duration(milliseconds: 150)),
          const SizedBox(height: AppSpacing.s3),
          qirshRise(
              context,
              Text(
                showList ? l10n.onbAccountExistingBody : l10n.onbAccountBody,
                style: AppTypography.body(muted).copyWith(height: 1.65),
              ),
              delay: const Duration(milliseconds: 200)),
          SizedBox(height: onMist ? 22 : AppSpacing.s4),
          if (showList) ...[
            for (final account in accounts)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.s2),
                child: Container(
                  padding: const EdgeInsets.all(AppSpacing.s3),
                  decoration: onMist
                      ? m.cardDecoration(radius: 16)
                      : BoxDecoration(
                          color: Colors.white.withValues(alpha: .08),
                          borderRadius: BorderRadius.circular(AppRadius.md),
                        ),
                  child: Row(
                    children: [
                      if (onMist)
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: m.tint,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(accountTypeIcon(account.type),
                              size: 18, color: m.accent),
                        )
                      else
                        Icon(accountTypeIcon(account.type),
                            size: 18, color: fg),
                      SizedBox(width: onMist ? 12 : AppSpacing.s2),
                      Expanded(
                        child: Text(account.name,
                            style: AppTypography.bodyStrong(fg)),
                      ),
                      Text(Currency.codeWithLabel(context, account.currency),
                          style: AppTypography.caption(
                              muted)),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: AppSpacing.s3),
            SizedBox(
              height: AppSpacing.buttonHeight,
              child: FilledButton(
                key: const ValueKey('onboarding-account-continue'),
                onPressed: widget.onDone,
                style: FilledButton.styleFrom(
                  backgroundColor:
                      widget.onDark ? Colors.white : QirshMist.action,
                  foregroundColor: widget.onDark ? AppBrandBlue.brand : c.onCta,
                  shape: onMist
                      ? RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16))
                      : null,
                ),
                child: Text(l10n.onbAccountContinue),
              ),
            ),
            TextButton(
              key: const ValueKey('onboarding-account-add-another'),
              onPressed: () => setState(() => _adding = true),
              style: TextButton.styleFrom(
                  foregroundColor: onMist ? m.actionText : fg),
              child: Text(l10n.onbAccountAddAnother),
            ),
          ] else
            navySheetTheme(Builder(
              builder: (context) => Material(
                color: Theme.of(context).colorScheme.surface,
                shape: RoundedRectangleBorder(
                  borderRadius:
                      BorderRadius.circular(onMist ? 20 : AppRadius.md),
                  side: onMist
                      ? BorderSide(color: m.border)
                      : BorderSide.none,
                ),
                clipBehavior: Clip.antiAlias,
                child: AccountFormPanel(
                  key: ValueKey('onboarding-account-form-$_formEpoch'),
                  initialCurrency: widget.currency,
                  showTitle: false,
                  onSaved: () {
                    if (!mounted) return;
                    setState(() {
                      _adding = false;
                      _formEpoch++;
                    });
                    widget.onDone();
                  },
                ),
              ),
            )),
        ],
      ),
    );
  }
}
