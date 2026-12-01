import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_typography.dart';

/// The Qirsh Blue utility palette for auth, setup and the Apple Shortcut
/// page, resolved from the current Theme brightness: the prototype's light
/// "cool mist" (white cards, navy copy, blue actions) in light, and the app's
/// dark tokens ([AppColors.dark]: true-black canvas, charcoal cards, white
/// copy, the same blue action) in dark.
@immutable
class QirshMist {
  const QirshMist._({
    required this.top,
    required this.mid,
    required this.bottom,
    required this.card,
    required this.border,
    required this.borderStrong,
    required this.divider,
    required this.track,
    required this.ink,
    required this.inkSoft,
    required this.inkFaint,
    required this.actionText,
    required this.accent,
    required this.tint,
    required this.tintBorder,
    required this.selected,
    required this.lift,
  });

  static const QirshMist light = QirshMist._(
    top: Color(0xFFEEF3FD),
    mid: Color(0xFFE6EDFB),
    bottom: Color(0xFFDCE6FA),
    card: Colors.white,
    border: Color(0xFFDBE4F3),
    borderStrong: Color(0xFFC3D1EA),
    divider: Color(0xFFE3E9F4),
    track: Color(0xFFCFDAEE),
    ink: Color(0xFF0B1B3F),
    inkSoft: Color(0xFF3D5075),
    inkFaint: Color(0xFF5F6F8E),
    actionText: Color(0xFF0D3FB8),
    accent: AppBrandBlue.mid,
    tint: Color(0xFFE7EFFF),
    tintBorder: Color(0xFFC6D6FB),
    selected: Color(0xFFEEF4FF),
    lift: Color(0x0D0B1B3F),
  );

  static const QirshMist dark = QirshMist._(
    top: Color(0xFF0A0F1C),
    mid: Color(0xFF05070D),
    bottom: Color(0xFF000000),
    card: Color(0xFF121317),
    border: Color(0xFF24272F),
    borderStrong: Color(0xFF353A45),
    divider: Color(0xFF1A1D23),
    track: Color(0xFF262A32),
    ink: Colors.white,
    inkSoft: Color(0xFFC3C8D2),
    inkFaint: Color(0xFF8D94A2),
    actionText: Color(0xFF8FB0FF),
    accent: Color(0xFF8FB0FF),
    tint: Color(0xFF15233F),
    tintBorder: Color(0xFF26407A),
    selected: Color(0xFF0E1D33),
    lift: Color(0x00000000),
  );

  /// The palette for [context]'s Theme brightness.
  static QirshMist of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;

  /// The blue fill of every primary action; white on it reads in both themes.
  static const Color action = AppBrandBlue.mid;

  final Color top;
  final Color mid;
  final Color bottom;
  final Color card;
  final Color border;
  final Color borderStrong;
  final Color divider;
  final Color track;
  final Color ink;
  final Color inkSoft;
  final Color inkFaint;

  /// Text on the tinted secondary button.
  final Color actionText;

  /// Blue text and icons that do not sit on a blue fill (eyebrows, links,
  /// icon tiles, step numbers).
  final Color accent;
  final Color tint;
  final Color tintBorder;
  final Color selected;

  /// The card's soft drop shadow (none on the dark canvas).
  final Color lift;

  bool get isDark => identical(this, dark);

  BoxDecoration get background => BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [top, mid, bottom],
          stops: const [0, 0.6, 1],
        ),
      );

  /// The card with the hairline border and lift the prototype uses.
  BoxDecoration cardDecoration({double radius = 20}) => BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: border),
        boxShadow: [
          BoxShadow(color: lift, blurRadius: 2, offset: const Offset(0, 1)),
        ],
      );
}

/// The prototype's staggered entrance (`up`): fade in while rising 14px over
/// 800ms after [delay]. Static under Reduce Motion.
Widget qirshRise(BuildContext context, Widget child,
    {Duration delay = Duration.zero}) {
  if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) return child;
  return child
      .animate()
      .fadeIn(delay: delay, duration: 800.ms, curve: AppMotion.easeOut)
      .moveY(
          delay: delay,
          begin: 14,
          end: 0,
          duration: 800.ms,
          curve: AppMotion.easeOut);
}

/// The prototype's round back chip; mirrors for RTL.
class QirshBackChip extends StatelessWidget {
  const QirshBackChip({super.key, required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final m = QirshMist.of(context);
    return SizedBox.square(
      dimension: 36,
      child: IconButton(
        padding: EdgeInsets.zero,
        onPressed: onPressed,
        tooltip: MaterialLocalizations.of(context).backButtonTooltip,
        style: IconButton.styleFrom(
          backgroundColor: m.card,
          disabledBackgroundColor: m.card,
          side: BorderSide(color: m.border),
        ),
        icon: const BackButtonIcon(),
        color: m.ink,
        iconSize: 18,
      ),
    );
  }
}

/// The prototype's eyebrow: a short blue rule, then a blue label.
class QirshEyebrow extends StatelessWidget {
  const QirshEyebrow(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    final accent = QirshMist.of(context).accent;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 18,
          height: 1.5,
          decoration: BoxDecoration(
            color: accent,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(label,
              style: AppTypography.custom(
                  size: 12.5,
                  weight: FontWeight.w700,
                  height: 1.3,
                  color: accent)),
        ),
      ],
    );
  }
}
