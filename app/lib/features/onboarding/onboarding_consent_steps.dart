import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_assets.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/app_lucide_icons.dart';
import '../../core/utils/l10n_ext.dart';
import 'widgets/qirsh_blue.dart';
import '../consent/smart_analysis_consent_sheet.dart';
import '../settings/settings_providers.dart';

enum OnboardingConsentKind { cloud, smartAnalysis }

/// One explicit consent decision on the navy onboarding surface. Nothing is
/// pre-selected: Accept grants both; local use persists both denials.
/// [onDone] fires with true after a grant and false for "Not now".
class OnboardingConsentStep extends ConsumerStatefulWidget {
  const OnboardingConsentStep({
    super.key,
    required this.kind,
    required this.onDone,
    this.onDark = true,
    this.privacyRoute = '/onboarding/privacy',
  });

  final OnboardingConsentKind kind;
  final ValueChanged<bool> onDone;
  final bool onDark;
  final String privacyRoute;

  @override
  ConsumerState<OnboardingConsentStep> createState() =>
      _OnboardingConsentStepState();
}

class _OnboardingConsentStepState extends ConsumerState<OnboardingConsentStep> {
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.gutter, AppSpacing.s6, AppSpacing.gutter, AppSpacing.s4),
        child: SmartAnalysisConsentPanel(
            onDone: widget.onDone,
            onDark: widget.onDark,
            privacyRoute: widget.privacyRoute),
      );
}

/// Readiness step: live registration status when Cloud Sync is on. Never
/// blocks — Continue is always available.
class OnboardingReadinessStep extends ConsumerWidget {
  const OnboardingReadinessStep({super.key, required this.onDone, this.onDark = true});

  final VoidCallback onDone;
  final bool onDark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.colors;
    final m = QirshMist.of(context);
    // On the setup surfaces: the prototype's ink copy and blue action.
    final fg = onDark ? Colors.white : m.ink;
    final muted = onDark ? Colors.white.withValues(alpha: .72) : m.inkSoft;
    final cloudOn =
        ref.watch(userSettingsProvider).valueOrNull?.cloudProcessingEnabled ??
            false;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.gutter, AppSpacing.s4, AppSpacing.gutter, AppSpacing.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!onDark) ...[
            qirshRise(context, _ConnectionVisual(cloudOn: cloudOn),
                delay: const Duration(milliseconds: 100)),
            const SizedBox(height: 22),
            qirshRise(
                context,
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: QirshEyebrow(l10n.setupHeaderTitle),
                ),
                delay: const Duration(milliseconds: 200)),
            const SizedBox(height: 10),
          ],
          qirshRise(
              context,
              Text(l10n.onbReadyTitle,
                  style: onDark
                      ? AppTypography.sectionTitle(fg)
                      : AppTypography.custom(
                          size: 30,
                          weight: FontWeight.w900,
                          height: 1.15,
                          color: fg)),
              delay: const Duration(milliseconds: 250)),
          const SizedBox(height: AppSpacing.s3),
          qirshRise(
              context,
              Text(
                cloudOn ? l10n.onbReadyBodyOn : l10n.onbReadyBodyOff,
                style: AppTypography.body(muted).copyWith(height: 1.65),
              ),
              delay: const Duration(milliseconds: 300)),
          if (cloudOn) ...[
            const SizedBox(height: AppSpacing.s4),
            SmartAnalysisRegistrationStatus(onDark: onDark),
          ],
          const SizedBox(height: AppSpacing.s5),
          SizedBox(
            height: AppSpacing.buttonHeight,
            child: FilledButton(
              onPressed: onDone,
              style: FilledButton.styleFrom(
                backgroundColor: onDark ? Colors.white : QirshMist.action,
                foregroundColor: onDark ? AppBrandBlue.brand : c.onCta,
                shape: onDark
                    ? null
                    : RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
              ),
              child: Text(l10n.setupCloudCta),
            ),
          ),
        ],
      ),
    );
  }
}

/// The prototype's connection visual: this phone (with the Qirsh coin) and
/// the cloud. Local only: the cloud is dimmed and struck through. Cloud on:
/// pulses travel the link and both nodes breathe a blue halo. The motion is
/// bounded and comes to rest; static under Reduce Motion.
class _ConnectionVisual extends StatefulWidget {
  const _ConnectionVisual({required this.cloudOn});

  final bool cloudOn;

  @override
  State<_ConnectionVisual> createState() => _ConnectionVisualState();
}

class _ConnectionVisualState extends State<_ConnectionVisual>
    with SingleTickerProviderStateMixin {
  // Four halo pulses (2.6s each); the link carries pulses meanwhile.
  late final AnimationController _t = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 10400));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!(MediaQuery.maybeOf(context)?.disableAnimations ?? false)) {
      _t.forward();
    }
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = QirshMist.of(context);
    final cloudOn = widget.cloudOn;
    final halo = cloudOn ? m.accent : context.colors.success;
    Widget node(Widget icon, {Widget? badge}) => SizedBox.square(
          dimension: 84,
          child: Stack(clipBehavior: Clip.none, children: [
            // pulse-ring: 0.85 → 1.35, fading out.
            Positioned(
              left: -12,
              right: -12,
              top: -12,
              bottom: -12,
              child: AnimatedBuilder(
                animation: _t,
                builder: (context, _) {
                  final moving = _t.isAnimating;
                  final p = moving ? (_t.value * 4) % 1 : 0.0;
                  return Transform.scale(
                    scale: .85 + .5 * p,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                            color: halo.withValues(
                                alpha: .45 * (moving ? 1 - p : 1))),
                      ),
                    ),
                  );
                },
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    center: const Alignment(-.3, -.4),
                    colors: [
                      m.isDark ? const Color(0xFF1C2232) : Colors.white,
                      m.tint,
                    ],
                  ),
                  border: Border.all(color: m.tintBorder),
                  boxShadow: [
                    BoxShadow(
                        color: m.isDark
                            ? const Color(0x99000000)
                            : const Color(0x590B1B3F),
                        blurRadius: 26,
                        spreadRadius: -14,
                        offset: const Offset(0, 12)),
                  ],
                ),
                child: Center(child: icon),
              ),
            ),
            if (badge != null)
              PositionedDirectional(bottom: -6, end: -6, child: badge),
          ]),
        );
    final cloud = node(Icon(
        cloudOn ? AppLucideIcons.cloud : AppLucideIcons.cloudOff,
        size: 34,
        color: m.accent));
    return ExcludeSemantics(
      child: Container(
        height: 190,
        decoration: BoxDecoration(
          color: m.card,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: m.border),
        ),
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const RadialGradient(
            center: Alignment.bottomCenter,
            radius: .9,
            colors: [Color(0x1A155DFC), Color(0x00155DFC)],
            stops: [0, .6],
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 38),
        child: Row(children: [
          node(
            Icon(AppLucideIcons.smartphone, size: 34, color: m.accent),
            badge: Image.asset(AppAssets.getCoin(context),
                width: 30, height: 30, cacheWidth: 90),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: SizedBox(
                height: 8,
                child: AnimatedBuilder(
                  animation: _t,
                  builder: (context, _) => CustomPaint(
                    painter: _LinkPainter(
                      cloudOn: cloudOn,
                      // travel: 1.6s per pulse, three staggered pulses.
                      phase: _t.isAnimating ? _t.value * 10.4 / 1.6 : null,
                      rtl: Directionality.of(context) == TextDirection.rtl,
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (cloudOn)
            cloud
          else
            // Local only: the cloud greyed out at 35%.
            Opacity(
              opacity: .35,
              child: ColorFiltered(
                colorFilter: const ColorFilter.matrix(<double>[
                  .2126, .7152, .0722, 0, 0, //
                  .2126, .7152, .0722, 0, 0, //
                  .2126, .7152, .0722, 0, 0, //
                  0, 0, 0, 1, 0,
                ]),
                child: cloud,
              ),
            ),
        ]),
      ),
    );
  }
}

/// The dashed link between the nodes, with travelling pulses when the cloud
/// is on.
class _LinkPainter extends CustomPainter {
  _LinkPainter({required this.cloudOn, required this.phase, required this.rtl});

  final bool cloudOn;
  final double? phase;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final dash = Paint()
      ..color = QirshMist.action.withValues(alpha: cloudOn ? .3 : .12)
      ..strokeWidth = 2;
    for (var x = 0.0; x < size.width; x += 12) {
      canvas.drawLine(Offset(x, y), Offset(x + 6, y), dash);
    }
    final p = phase;
    if (!cloudOn || p == null) return;
    for (var i = 0; i < 3; i++) {
      final t = (p - i / 3) % 1;
      // travel: fade in over the first 15%, out over the last 15%.
      final o = t < .15 ? t / .15 : (t > .85 ? (1 - t) / .15 : 1.0);
      final x = (rtl ? 1 - t : t) * (size.width - 8) + 4;
      canvas.drawCircle(
          Offset(x, y),
          6,
          Paint()
            ..color = QirshMist.action.withValues(alpha: .35 * o)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
      canvas.drawCircle(Offset(x, y), 4,
          Paint()..color = QirshMist.action.withValues(alpha: o));
    }
  }

  @override
  bool shouldRepaint(_LinkPainter old) =>
      old.phase != phase || old.cloudOn != cloudOn || old.rtl != rtl;
}
