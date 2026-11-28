import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/l10n_ext.dart';
import '../settings/widgets/settings_v2.dart';

class QirshTipsScreen extends StatelessWidget {
  const QirshTipsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final stepNumber = NumberFormat.decimalPattern(l10n.localeName);
    final steps = [
      (
        title: l10n.txnTabTransactions,
        instructions: l10n.qirshTipsOpen,
        frames: const [_Frame('transactions', 720 / 164)],
      ),
      (
        title: l10n.txnChangeCategory,
        instructions: l10n.qirshTipsChange,
        frames: const [_Frame('details', 1080 / 235)],
      ),
      (
        title: l10n.qirshTipsPickCategoryTitle,
        instructions: l10n.qirshTipsPickCategory,
        frames: const [_Frame('category', 1080 / 438)],
      ),
      (
        title: l10n.ccScope,
        instructions: l10n.qirshTipsScope,
        frames: const [
          _Frame('merchant-scope', 1080 / 154),
          _Frame('update-and-save', 1080 / 465),
        ],
      ),
      (
        title: l10n.setLearnedRules,
        instructions: l10n.qirshTipsRule,
        frames: const [
          _Frame('rules-heading', 1080 / 192),
          _Frame('saved-rule', 1080 / 195),
        ],
      ),
    ];

    return SettingsV2Page(
      title: l10n.qirshTipsTitle,
      children: [
        const SizedBox(height: AppSpacing.s4),
        SettingsV2Group(
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.s4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l10n.qirshTipsToday,
                    style: AppTypography.caption(colors.textSecondary),
                  ),
                  const SizedBox(height: AppSpacing.s2),
                  Semantics(
                    header: true,
                    child: Text(
                      l10n.qirshTipsQuestion,
                      style: AppTypography.title2(colors.textPrimary),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.s4),
        SettingsV2Group(
          dividerIndent: AppSpacing.s4,
          children: [
            for (final (index, step) in steps.indexed)
              _GuideStep(
                number: stepNumber.format(index + 1),
                title: step.title,
                instructions: step.instructions,
                extra: index == 3 ? l10n.qirshTipsPast : null,
                frames: step.frames,
              ),
          ],
        ),
      ],
    );
  }
}

class _Frame {
  const _Frame(this.asset, this.aspectRatio);

  final String asset;
  final double aspectRatio;
}

class _GuideStep extends StatelessWidget {
  const _GuideStep({
    required this.number,
    required this.title,
    required this.instructions,
    required this.extra,
    required this.frames,
  });

  final String number;
  final String title;
  final String instructions;
  final String? extra;
  final List<_Frame> frames;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final bodyStyle = AppTypography.callout(colors.textSecondary);

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.s2,
                  vertical: AppSpacing.s1,
                ),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child:
                    Text(number, style: AppTypography.caption(colors.primary)),
              ),
              const SizedBox(width: AppSpacing.s2),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(title,
                      style: AppTypography.subhead(colors.textPrimary)),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s2),
          Text(instructions, style: bodyStyle),
          if (extra case final text?) ...[
            const SizedBox(height: AppSpacing.s2),
            Text(text, style: bodyStyle),
          ],
          const SizedBox(height: AppSpacing.s3),
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: colors.divider),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Padding(
              padding: const EdgeInsets.all(1),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.md - 1),
                child: Column(
                  children: [
                    for (final (index, frame) in frames.indexed) ...[
                      if (index > 0) Divider(height: 1, color: colors.divider),
                      AspectRatio(
                        aspectRatio: frame.aspectRatio,
                        child: Image.asset(
                          'assets/tips/${frame.asset}.png',
                          fit: BoxFit.fill,
                          excludeFromSemantics: true,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
