import 'widgets/onboarding_language_button.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:flutter/services.dart';

import '../../core/session/app_session.dart';
import '../../core/theme/app_assets.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/theme/widgets/app_toast.dart';
import '../../core/utils/l10n_ext.dart';

/// The deepest stop of the reveal's lit-blue field; also the scaffold colour
/// behind it.
const _brandNight = Color(0xFF021457);

/// Page 2 of onboarding — the brand reveal that closes the cinematic sequence
/// started by the story screen.
///
/// The approved Qirsh Blue reveal, in both themes: on a lit Qirsh-blue field
/// the blue-and-white coin flips in, two rings ripple out behind a flash, the
/// wordmark wipes in from the reading edge, then the tagline and the action
/// rise. This is where the welcome-seen flag is set, right before handing off
/// to mandatory auth.
class OnboardingBrandScreen extends StatefulWidget {
  const OnboardingBrandScreen({super.key});

  @override
  State<OnboardingBrandScreen> createState() => _OnboardingBrandScreenState();
}

class _OnboardingBrandScreenState extends State<OnboardingBrandScreen>
    with TickerProviderStateMixin {
  bool _navigating = false;

  /// The 3.9s intro timeline; every reveal is an [Interval] of it.
  late final AnimationController _intro = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 3900));

  /// Slow ambient motion after the intro: the rays turn and the glow breathes.
  /// Bounded (one pass) so the screen comes to rest.
  late final AnimationController _ambient =
      AnimationController(vsync: this, duration: const Duration(seconds: 24));

  bool _started = false;

  bool get _reduceMotion =>
      MediaQuery.maybeOf(context)?.disableAnimations ?? false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (_reduceMotion) {
      _intro.value = 1;
    } else {
      _intro.forward();
      _ambient.forward();
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    _ambient.dispose();
    super.dispose();
  }

  Future<void> _continue() async {
    if (_navigating) return;
    setState(() => _navigating = true);
    HapticFeedback.lightImpact();
    try {
      await AppSession.instance.markWelcomeManifestoSeen();
      if (mounted) context.go('/onboarding/auth');
    } catch (_) {
      if (mounted) AppToast.showError(context, context.l10n.setupSaveFailed);
    } finally {
      if (mounted) setState(() => _navigating = false);
    }
  }

  /// [_intro] progress through the CSS-timed window [delay, delay+duration]
  /// (seconds), eased like the prototype.
  Animation<double> _at(double delay, double duration,
          {Curve curve = AppMotion.easeOut}) =>
      CurvedAnimation(
        parent: _intro,
        curve: Interval(delay / 3.9, math.min(1.0, (delay + duration) / 3.9),
            curve: curve),
      );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final coinIn = _at(.2, 1.9);
    final rings = [_at(1.1, 1.6), _at(1.25, 2)];
    final flash = _at(1.15, 1.1, curve: Curves.easeOut);
    final glow = _at(1.2, 1.4, curve: Curves.ease);
    final rays = _at(.6, 2, curve: Curves.ease);
    final wipe = _at(1.7, 1.1);
    final latin = _at(2.2, 1.4);
    final tagline = _at(2.6, .9);
    final foot = _at(3, .9);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: _brandNight,
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0, -.28),
              radius: .95,
              colors: [
                Color(0xFF2A66FF),
                Color(0xFF0F3FD0),
                Color(0xFF04208A),
                _brandNight,
              ],
              stops: [0, .38, .72, 1],
            ),
          ),
          child: SafeArea(
            child: Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
              child: LayoutBuilder(builder: (context, box) {
                final coin = math.min(176.0, box.maxHeight * .24);
                return CustomScrollView(
                  slivers: [
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Column(children: [
                        const Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: OnboardingLanguageButton(),
                        ),
                        const Spacer(flex: 2),
                        SizedBox.square(
                          dimension: coin,
                          child: AnimatedBuilder(
                            animation: Listenable.merge([_intro, _ambient]),
                            builder: (context, _) => _art(
                              coin: coin,
                              coinIn: coinIn.value,
                              rings: [rings[0].value, rings[1].value],
                              flash: flash.value,
                              glow: glow.value,
                              rays: rays.value,
                            ),
                          ),
                        ),
                        SizedBox(height: coin * .32),
                        AnimatedBuilder(
                          animation: wipe,
                          builder: (context, child) => ClipRect(
                            child: Align(
                              alignment: rtl
                                  ? Alignment.centerRight
                                  : Alignment.centerLeft,
                              widthFactor: wipe.value,
                              child: Opacity(
                                  opacity: .4 + .6 * wipe.value, child: child),
                            ),
                          ),
                          child: ShaderMask(
                            blendMode: BlendMode.srcIn,
                            shaderCallback: (rect) => const LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.white,
                                Color(0xFFEEF4FF),
                                Color(0xFFB9D0FF)
                              ],
                              stops: [0, .55, 1],
                            ).createShader(rect),
                            child: Text(
                              l10n.appTitle,
                              style: AppTypography.custom(
                                size: coin < 150 ? 56 : 68,
                                weight: FontWeight.w900,
                                height: 1.1,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        ExcludeSemantics(
                          child: AnimatedBuilder(
                            animation: latin,
                            builder: (context, _) => Opacity(
                              opacity: latin.value,
                              child: Text(
                                'QIRSH',
                                textDirection: TextDirection.ltr,
                                style: AppTypography.custom(
                                  size: 13,
                                  weight: FontWeight.w800,
                                  height: 1.3,
                                  // track-in: 1.4em → .6em.
                                  letterSpacing: 13 * (1.4 - .8 * latin.value),
                                  color: Colors.white.withValues(alpha: .72),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        _rise(
                          tagline,
                          Text(
                            l10n.brandTagline,
                            textAlign: TextAlign.center,
                            style: AppTypography.body(
                                Colors.white.withValues(alpha: .88)),
                          ),
                        ),
                        const Spacer(flex: 3),
                        _rise(
                          foot,
                          SizedBox(
                            width: double.infinity,
                            height: AppSpacing.buttonHeight,
                            child: FilledButton(
                              onPressed: _navigating ? null : _continue,
                              style: FilledButton.styleFrom(
                                backgroundColor:
                                    Colors.white.withValues(alpha: .14),
                                disabledBackgroundColor:
                                    Colors.white.withValues(alpha: .08),
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.button),
                                  side: BorderSide(
                                      color:
                                          Colors.white.withValues(alpha: .3)),
                                ),
                              ),
                              child: Text(
                                l10n.brandContinueCta,
                                style: AppTypography.bodyStrong(Colors.white),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.s5),
                      ]),
                    ),
                  ],
                );
              }),
            ),
          ),
        ),
      ),
    );
  }

  /// The coin with its rays, rings, glow and flash, all centred on it and
  /// allowed to spill past its box.
  Widget _art({
    required double coin,
    required double coinIn,
    required List<double> rings,
    required double flash,
    required double glow,
    required double rays,
  }) {
    final ambient = _ambient.value;
    // breathe: 6s cycles after the intro, opacity 1 → .7, scale 1 → 1.06.
    final breath = (1 - math.cos(ambient * 24 / 6 * 2 * math.pi)) / 2;
    // flash keyframes: 0 → 1 at 30% → 0.
    final flashOpacity = flash < .3 ? flash / .3 : (1 - flash) / .7;
    // coin-flip: opacity reaches 1 at 60%.
    final coinOpacity = math.min(1.0, coinIn / .6);
    final scale = coin / 176;
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        OverflowBox(
          maxWidth: 900 * scale,
          maxHeight: 900 * scale,
          child: Opacity(
            opacity: rays,
            child: Transform.rotate(
              angle: ambient * 24 / 80 * 2 * math.pi,
              child: CustomPaint(
                  size: Size.square(900 * scale), painter: _RaysPainter()),
            ),
          ),
        ),
        for (final (i, t) in rings.indexed)
          OverflowBox(
            maxWidth: (i == 0 ? 250 : 380) * scale,
            maxHeight: (i == 0 ? 250 : 380) * scale,
            child: Transform.scale(
              scale: .3 + .7 * t,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    width: 3 - 2 * t,
                    color: Color.lerp(const Color(0xE6E1ECFF),
                        Color.fromRGBO(225, 236, 255, i == 0 ? .35 : .16), t)!,
                  ),
                ),
                child: SizedBox.square(dimension: (i == 0 ? 250 : 380) * scale),
              ),
            ),
          ),
        OverflowBox(
          maxWidth: coin * 2.1,
          maxHeight: coin * 2.1,
          child: Opacity(
            opacity: glow * (1 - .3 * breath),
            child: Transform.scale(
              scale: 1 + .06 * breath,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [
                    Color(0x6160B0FF),
                    Color(0x1F6091FF),
                    Color(0x006091FF),
                  ], stops: [
                    0,
                    .55,
                    1
                  ]),
                ),
                child: SizedBox.expand(),
              ),
            ),
          ),
        ),
        Opacity(
          opacity: coinOpacity,
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 1 / 800)
              ..translateByDouble(0.0, -120 * scale * (1 - coinIn), 0.0, 1.0)
              ..rotateY(4 * math.pi * (1 - coinIn))
              ..scaleByDouble(.5 + .5 * coinIn, .5 + .5 * coinIn, 1.0, 1.0),
            child: ExcludeSemantics(
              child: Image(
                image: const AssetImage(AppAssets.qirshLogoFull),
                width: coin,
                height: coin,
              ),
            ),
          ),
        ),
        IgnorePointer(
          child: OverflowBox(
            maxWidth: 600 * scale,
            maxHeight: 600 * scale,
            child: Opacity(
              opacity: flashOpacity.clamp(0.0, 1.0),
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [
                    Color(0xE6E1ECFF),
                    Color(0x4D6091FF),
                    Color(0x006091FF),
                  ], stops: [
                    0,
                    .3,
                    .7
                  ]),
                ),
                child: SizedBox.expand(),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// The prototype's `up`: fade in while rising 14px.
  Widget _rise(Animation<double> t, Widget child) => AnimatedBuilder(
        animation: t,
        builder: (context, child) => Opacity(
          opacity: t.value,
          child: Transform.translate(
              offset: Offset(0, 14 * (1 - t.value)), child: child),
        ),
        child: child,
      );
}

/// Faint conic rays (3° wedges every 15°), fading out from the centre.
class _RaysPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2;
    final paint = Paint()
      ..shader = const RadialGradient(colors: [
        Color(0x1AFFFFFF),
        Color(0x1AFFFFFF),
        Color(0x00FFFFFF),
      ], stops: [
        0,
        .1,
        .7
      ]).createShader(Rect.fromCircle(center: center, radius: radius));
    for (var i = 0; i < 24; i++) {
      final start = i * 15 * math.pi / 180;
      canvas.drawArc(Rect.fromCircle(center: center, radius: radius), start,
          3 * math.pi / 180, true, paint);
    }
  }

  @override
  bool shouldRepaint(_RaysPainter oldDelegate) => false;
}
