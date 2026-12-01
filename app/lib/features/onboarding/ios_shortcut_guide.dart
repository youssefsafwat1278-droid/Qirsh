import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/di/app_providers.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/theme/widgets/navy_sheet_theme.dart';
import '../../core/utils/l10n_ext.dart';
import '../../core/utils/app_lucide_icons.dart';
import 'shortcut_guide_video.dart';
import 'shortcut_setup_actions.dart';
import 'widgets/qirsh_blue.dart';

TextStyle _alex(double size, FontWeight weight, double height, Color color,
    {bool tabular = false, List<Shadow>? shadows}) {
  return AppTypography.custom(
    size: size,
    weight: weight,
    height: height,
    color: color,
    shadows: shadows,
    tabular: tabular,
  );
}

const String _defaultShortcutCurrency = 'SAR';

String _shortcutCurrency(String? currency) {
  final normalized = currency?.trim().toUpperCase();
  if (normalized == null || normalized.isEmpty) return _defaultShortcutCurrency;
  return normalized;
}

/// The shared Apple Shortcut module (setup step 6 and the Settings page), in
/// the prototype's order: the message → Qirsh visual with the currency and
/// install controls, the setup video, then the manual guide.
class IosShortcutGuide extends StatelessWidget {
  const IosShortcutGuide({
    super.key,
    this.currencyCode = _defaultShortcutCurrency,
  });

  final String currencyCode;

  /// One list, both languages.
  ///
  /// This used to be `if (locale == 'en') return [...]; return [...]` — two
  /// complete step lists, maintained in parallel, already visibly drifting
  /// (the Arabic steps carried colloquial forms the English ones did not, and
  /// one Arabic step had been half-migrated to the ARB while its neighbour had
  /// not). The ARB does the switching now, so there is one list and one place
  /// to change a step.
  static List<(String, String)> _getSteps(
    BuildContext context,
    String currencyCode,
  ) {
    final l = context.l10n;
    return [
      (l.iosStep1, l.iosStep1Body),
      (l.iosStep2, l.iosStep2Body),
      (l.iosStep3, l.iosStep3Body(currencyCode)),
      (l.iosStep4, l.iosStep4Body),
      (l.iosStep5, l.iosStep5Body),
      (l.iosStep6, l.iosStep6Body),
      (l.iosStep7, l.iosStep7Body),
      (l.iosStep8, l.iosStep8Body),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final steps = _getSteps(context, _shortcutCurrency(currencyCode));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ShortcutSetupActions(currencyCode: _shortcutCurrency(currencyCode)),
        const SizedBox(height: 14),
        const ShortcutGuideVideo(),
        const SizedBox(height: 14),
        ShortcutManualGuide(
          steps: steps,
          intro: context.l10n.doStepsOnceFromShortcuts,
          // "Message Contents" and the finished automation.
          shots: const {
            2: ShortcutManualGuide.filterShot,
            6: ShortcutManualGuide.automationShot,
          },
        ),
      ],
    );
  }
}

/// The manual automation steps as one expandable white card: numbered steps
/// the user can tick off as they go, with the bundled screenshots under the
/// steps they illustrate (tap to enlarge).
class ShortcutManualGuide extends StatefulWidget {
  const ShortcutManualGuide({
    super.key,
    required this.steps,
    this.intro,
    this.shots = const {},
  });

  static const filterShot = 'assets/shortcut_guide/message-filter.png';
  static const automationShot = 'assets/shortcut_guide/automation.png';

  /// (title, body) per step.
  final List<(String, String)> steps;
  final String? intro;

  /// Step index → screenshot asset shown under that step.
  final Map<int, String> shots;

  @override
  State<ShortcutManualGuide> createState() => _ShortcutManualGuideState();
}

class _ShortcutManualGuideState extends State<ShortcutManualGuide> {
  final Set<int> _done = {};

  @override
  Widget build(BuildContext context) {
    final m = QirshMist.of(context);
    final steps = widget.steps;
    return Container(
      decoration: m.cardDecoration(),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: ExpansionTile(
          shape: const Border(),
          collapsedShape: const Border(),
          tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          iconColor: m.inkFaint,
          collapsedIconColor: m.inkFaint,
          leading: const _IconTile(icon: AppLucideIcons.fileText),
          title: Text(context.l10n.shortcutManualSteps,
              style: _alex(15.5, FontWeight.w800, 1.3, m.ink)),
          subtitle: widget.intro == null
              ? null
              : Text(widget.intro!,
                  style: _alex(12, FontWeight.w500, 1.5, m.inkFaint)),
          children: [
            for (var i = 0; i < steps.length; i++)
              _ManualStep(
                index: i,
                title: steps[i].$1,
                body: steps[i].$2,
                shot: widget.shots[i],
                done: _done.contains(i),
                first: i == 0,
                onChanged: (done) =>
                    setState(() => done ? _done.add(i) : _done.remove(i)),
              ),
          ],
        ),
      ),
    );
  }
}

class _ManualStep extends StatelessWidget {
  const _ManualStep({
    required this.index,
    required this.title,
    required this.body,
    required this.shot,
    required this.done,
    required this.first,
    required this.onChanged,
  });

  final int index;
  final String title;
  final String body;
  final String? shot;
  final bool done;
  final bool first;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final m = QirshMist.of(context);
    final ink = done ? m.inkFaint : m.ink;
    final decoration = done ? TextDecoration.lineThrough : null;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: first ? null : Border(top: BorderSide(color: m.divider)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: m.tint, shape: BoxShape.circle),
            child: Text('${index + 1}',
                style: _alex(12, FontWeight.w900, 1, m.accent)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                MergeSemantics(
                  child: InkWell(
                    onTap: () => onChanged(!done),
                    borderRadius: BorderRadius.circular(8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox.square(
                          dimension: 24,
                          child: Checkbox(
                            value: done,
                            onChanged: (v) => onChanged(v ?? false),
                            activeColor: QirshMist.action,
                            side: BorderSide(color: m.borderStrong, width: 1.5),
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(title,
                                  style: _alex(14, FontWeight.w800, 1.4, ink)
                                      .copyWith(decoration: decoration)),
                              const SizedBox(height: 2),
                              Text(body,
                                  style: _alex(13, FontWeight.w500, 1.6,
                                          done ? m.inkFaint : m.inkSoft)
                                      .copyWith(decoration: decoration)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (shot != null) ...[
                  const SizedBox(height: 10),
                  _GuideShot(asset: shot!),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A bundled Shortcuts screenshot, cropped to its top; tap to enlarge.
class _GuideShot extends StatelessWidget {
  const _GuideShot({required this.asset});

  final String asset;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = QirshMist.of(context);
    return Semantics(
      button: true,
      label: l.shortcutVisualEnlarge,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => showDialog<void>(
          context: context,
          builder: (context) => Dialog(
            backgroundColor: Colors.black,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Flexible(
                child: InteractiveViewer(
                  minScale: 1,
                  maxScale: 4,
                  child: Image.asset(asset, fit: BoxFit.contain),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(l.rcStepDone),
              ),
            ]),
          ),
        ),
        child: Container(
          height: 210,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: m.track,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: m.border),
          ),
          child: Stack(children: [
            Positioned.fill(
              child: Image.asset(asset,
                  fit: BoxFit.cover, alignment: Alignment.topCenter),
            ),
            PositionedDirectional(
              bottom: 8,
              end: 8,
              child: Container(
                height: 28,
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: .65),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Icon(Icons.zoom_in_rounded,
                    size: 15, color: Colors.white),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _IconTile extends StatelessWidget {
  const _IconTile({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final m = QirshMist.of(context);
    return Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: m.tint,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, size: 21, color: m.accent),
    );
  }
}

/// Opens the Apple Shortcut guide as a sheet (Home and capture entry points).
/// Settings opens the full page, [IosShortcutGuideScreen].
Future<void> showIosShortcutSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    backgroundColor: QirshMist.of(context).top,
    barrierColor: Colors.black.withValues(alpha: 0.55),
    shape: const RoundedRectangleBorder(
      borderRadius:
          BorderRadius.vertical(top: Radius.circular(AppRadius.sheet)),
    ),
    constraints: BoxConstraints(
      maxHeight: MediaQuery.of(context).size.height * 0.9,
    ),
    builder: (_) =>
        const DismissKeyboardOnOutsideTap(child: _IosShortcutSheet()),
  );
}

class _IosShortcutSheet extends ConsumerWidget {
  const _IosShortcutSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = QirshMist.of(context);
    final shortcutCurrency =
        _shortcutCurrency(ref.watch(baseCurrencyProvider).valueOrNull);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.gutter,
        0,
        AppSpacing.gutter,
        AppSpacing.gutter,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(context.l10n.setupAppleShortcut,
              style: _alex(26, FontWeight.w900, 1.2, m.ink)),
          const SizedBox(height: 8),
          Text(context.l10n.autoTrackingSubtitleIos,
              style: _alex(15, FontWeight.w400, 1.65, m.inkSoft)),
          const SizedBox(height: 20),
          IosShortcutGuide(currencyCode: shortcutCurrency),
          const SizedBox(height: 18),
        ],
      ),
    );
  }
}

/// Settings → Apple Shortcut as a full page: its own header and back, the
/// shared module (visual, currency and install — Qirsh SR sits in the SAR
/// group — video, manual guide). Follows the current Theme brightness.
class IosShortcutGuideScreen extends ConsumerWidget {
  const IosShortcutGuideScreen({super.key});

  static const path = '/settings/apple-shortcut';

  static Future<void> open(BuildContext context) => context.push<void>(path);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final m = QirshMist.of(context);
    final shortcutCurrency =
        _shortcutCurrency(ref.watch(baseCurrencyProvider).valueOrNull);
    return Scaffold(
      backgroundColor: m.top,
      body: DecoratedBox(
        decoration: m.background,
        child: DismissKeyboardOnOutsideTap(
          child: CustomScrollView(
            slivers: [
              SliverAppBar(
                pinned: true,
                automaticallyImplyLeading: false,
                backgroundColor: m.top,
                surfaceTintColor: Colors.transparent,
                elevation: 0,
                scrolledUnderElevation: 0,
                systemOverlayStyle: m.isDark
                    ? SystemUiOverlayStyle.light
                    : SystemUiOverlayStyle.dark,
                titleSpacing: 16,
                title: Row(children: [
                  QirshBackChip(onPressed: () => context.pop()),
                  const SizedBox(width: 10),
                  ExcludeSemantics(
                    child: Text(l.setSettings,
                        style: _alex(15, FontWeight.w700, 1.2, m.accent)),
                  ),
                ]),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      qirshRise(context, QirshEyebrow(l.setV2Tools),
                          delay: const Duration(milliseconds: 50)),
                      const SizedBox(height: 10),
                      qirshRise(
                        context,
                        Semantics(
                          header: true,
                          child: Text(l.setAppleShortcut,
                              style: _alex(30, FontWeight.w900, 1.15, m.ink)),
                        ),
                        delay: const Duration(milliseconds: 100),
                      ),
                      const SizedBox(height: 10),
                      qirshRise(
                        context,
                        Text(l.autoTrackingSubtitleIos,
                            style: _alex(15, FontWeight.w400, 1.65, m.inkSoft)),
                        delay: const Duration(milliseconds: 150),
                      ),
                    ],
                  ),
                ),
              ),
              SliverSafeArea(
                top: false,
                minimum: const EdgeInsets.only(bottom: 32),
                sliver: SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                  sliver: SliverToBoxAdapter(
                    child: qirshRise(
                      context,
                      IosShortcutGuide(currencyCode: shortcutCurrency),
                      delay: const Duration(milliseconds: 220),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
