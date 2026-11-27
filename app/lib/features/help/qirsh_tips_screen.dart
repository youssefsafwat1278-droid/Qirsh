import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/app_lucide_icons.dart';
import '../../core/utils/l10n_ext.dart';
import '../common/app_transaction_row.dart';
import '../settings/widgets/settings_v2.dart';

class QirshTipsScreen extends StatelessWidget {
  const QirshTipsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final cafe = l10n.setCategoryIconName('cafes');
    final merchant = l10n.qirshTipsSampleMerchant;
    final steps = [
      (
        instructions: l10n.qirshTipsOpen,
        title: l10n.txnTabTransactions,
        preview: AppTransactionRow(
          title: merchant,
          amount: 85,
          currency: 'EGP',
          isAi: true,
          categoryIcon: AppLucideIcons.shoppingBag,
          subtitle: l10n.setCategoryIconName('shopping'),
          horizontalPadding: 0,
        ),
      ),
      (
        instructions: l10n.qirshTipsChange,
        title: merchant,
        preview: Wrap(
          spacing: AppSpacing.s2,
          runSpacing: AppSpacing.s2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _PreviewChoice(l10n.setCategoryIconName('shopping')),
            _PreviewChoice(l10n.txnChangeCategory, selected: true),
          ],
        ),
      ),
      (
        instructions: l10n.qirshTipsScope,
        title: l10n.ccTitle,
        preview: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _PreviewChoice(cafe, selected: true, icon: AppLucideIcons.coffee),
            const SizedBox(height: AppSpacing.s3),
            Text(l10n.ccScope, style: AppTypography.caption(colors.textMuted)),
            const SizedBox(height: AppSpacing.s2),
            Wrap(
              spacing: AppSpacing.s2,
              runSpacing: AppSpacing.s2,
              children: [
                _PreviewChoice(l10n.ccScopeThis),
                _PreviewChoice(l10n.ccScopeMerchant, selected: true),
              ],
            ),
          ],
        ),
      ),
      (
        instructions: l10n.qirshTipsPast,
        title: l10n.ccAlsoUpdatePast,
        preview: Wrap(
          spacing: AppSpacing.s2,
          runSpacing: AppSpacing.s2,
          children: [
            _PreviewChoice(l10n.qirshTipsOn,
                selected: true, icon: Icons.toggle_on_outlined),
            _PreviewChoice(l10n.ccSave, selected: true),
          ],
        ),
      ),
      (
        instructions: l10n.qirshTipsRule,
        title: l10n.setLearnedRules,
        preview: ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(AppLucideIcons.coffee, color: colors.primary),
          title: Text(merchant),
          subtitle: Text(cafe),
        ),
      ),
    ];

    return SettingsV2Page(
      title: l10n.qirshTipsTitle,
      subtitle: l10n.qirshTipsToday,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.s4),
          child: Text(l10n.qirshTipsQuestion,
              style: AppTypography.sectionTitle(colors.textPrimary)),
        ),
        for (final step in steps) ...[
          Text(step.instructions,
              style: AppTypography.body(colors.textPrimary)),
          const SizedBox(height: AppSpacing.s2),
          ExcludeSemantics(
            child: SettingsV2Group(children: [
              Padding(
                padding: const EdgeInsets.all(AppSpacing.s3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(step.title,
                        style: AppTypography.subhead(colors.textPrimary)),
                    const SizedBox(height: AppSpacing.s2),
                    step.preview,
                  ],
                ),
              ),
            ]),
          ),
          const SizedBox(height: AppSpacing.s5),
        ],
      ],
    );
  }
}

class _PreviewChoice extends StatelessWidget {
  const _PreviewChoice(this.label, {this.selected = false, this.icon});

  final String label;
  final bool selected;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final color = selected ? context.colors.primary : context.colors.textMuted;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s3,
        vertical: AppSpacing.s2,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Wrap(
        spacing: AppSpacing.s2,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (icon != null) Icon(icon, size: 18, color: color),
          Text(label, style: AppTypography.caption(color)),
        ],
      ),
    );
  }
}
