import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/app_providers.dart';
import '../../core/theme/widgets/app_toast.dart';
import '../../core/utils/l10n_ext.dart';
import '../../data/repositories/drift_user_settings_repository.dart';

Future<void> showFinancialMonthSetting(
  BuildContext context,
  WidgetRef ref,
) async {
  final work = AdmittedLocalWork.capture(ref);
  if (work == null) return;
  final l10n = context.l10n;

  try {
    final current = await ref.read(financialMonthStartDayProvider.future);
    if (!context.mounted || !work.current) return;
    final selected = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(l10n.financialMonthTitle),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
            child: Text(l10n.financialMonthDescription),
          ),
          for (var day = 1; day <= 31; day++)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(day),
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.financialMonthDay(day)),
                selected: day == current,
                trailing: day == current ? const Icon(Icons.check) : null,
              ),
            ),
        ],
      ),
    );
    if (selected == null ||
        selected == current ||
        !context.mounted ||
        !work.current) {
      return;
    }
    await work.local(
      () => DriftUserSettingsRepository(work.database)
          .saveFinancialMonthStartDay(selected, isCurrent: () => work.current),
    );
    if (context.mounted && work.current) {
      ref.invalidate(financialMonthStartDayProvider);
    }
  } catch (_) {
    if (context.mounted && work.current) {
      AppToast.showError(context, l10n.financialMonthSaveFailed);
    }
  }
}
