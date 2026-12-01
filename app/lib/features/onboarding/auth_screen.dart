import 'widgets/onboarding_language_button.dart';
import '../../core/session/admission_authority.dart';

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import '../../core/auth/auth_coordinator.dart';
import '../../core/auth/auth_service.dart';
import '../../core/auth/auth_methods_config.dart';
import '../../core/theme/widgets/glass_sheet.dart';
import 'widgets/email_code_sheet.dart';
import '../../core/auth/supabase_auth_service.dart'
    show
        AuthCancelledException,
        AuthConfigurationException,
        googleSignInConfigured,
        kGoogleAccountNew;
import '../../core/backend/supabase_config.dart';
import '../../core/privacy/cloud_egress_gate.dart' show EgressDeniedException;
import '../../core/privacy/consent_authority.dart' show ConsentAuthority;
import '../../core/router/app_router.dart';
import '../../core/session/app_session.dart';
import '../../core/theme/app_assets.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/l10n_ext.dart';
import '../../core/theme/widgets/app_toast.dart';
import '../../core/utils/app_lucide_icons.dart';
import '../consent/legal_links.dart';
import '../../core/theme/app_motion.dart';
import 'widgets/qirsh_blue.dart';

/// Sign-in colours per Theme brightness: the Qirsh Blue night field (the
/// prototype's `--night-0` … `--night-3`) in dark, and the cool-mist field
/// (white controls, navy copy) in light. The motion is the same in both.
@immutable
class _AuthPalette {
  const _AuthPalette({
    required this.canvas,
    required this.veil,
    required this.fieldTop,
    required this.fieldMid,
    required this.horizonTop,
    required this.horizonMid,
    required this.horizonEnd,
    required this.rim,
    required this.glow,
    required this.flare,
    required this.dust,
    required this.foreground,
    required this.secondary,
    required this.muted,
    required this.glass,
    required this.glassEdge,
    required this.appleFill,
    required this.appleInk,
    required this.link,
    required this.coinShadow,
  });

  static const dark = _AuthPalette(
    canvas: Color(0xFF050B1A),
    veil: Color(0xFF03070F),
    fieldTop: Color(0xFF12244A),
    fieldMid: Color(0xFF0A1630),
    horizonTop: Color(0xFF0D1C3D),
    horizonMid: Color(0xFF081430),
    horizonEnd: Color(0xFF03070F),
    rim: Color(0xBFE1ECFF),
    glow: Color(0x736091FF),
    flare: Color(0x8CE1ECFF),
    dust: null,
    foreground: Colors.white,
    secondary: Color(0xFFC3C8D2), // text.secondary (dark)
    muted: Color(0xFF8D94A2), // text.muted (dark), 6.6:1 on black
    glass: Color(0xB80E1C3C), // the prototype's glass button
    glassEdge: Color(0x38AAC3F5),
    appleFill: Colors.white,
    appleInk: Colors.black,
    link: Color(0xFF8FB0FF),
    coinShadow: Color(0x8C000000),
  );

  static const light = _AuthPalette(
    canvas: Color(0xFFE6EDFB),
    veil: Color(0xFFEEF3FD),
    fieldTop: Color(0xFFFFFFFF),
    fieldMid: Color(0xFFEEF3FD),
    horizonTop: Color(0xFFFFFFFF),
    horizonMid: Color(0xFFF4F7FE),
    horizonEnd: Color(0xFFDCE6FA),
    rim: Color(0x80155DFC),
    glow: Color(0x40155DFC),
    flare: Color(0x59155DFC),
    dust: Color(0x667FA6FF),
    foreground: Color(0xFF0B1B3F),
    secondary: Color(0xFF3D5075),
    muted: Color(0xFF5F6F8E),
    glass: Colors.white,
    glassEdge: Color(0xFFC3D1EA),
    appleFill: Colors.black,
    appleInk: Colors.white,
    link: Color(0xFF0D3FB8),
    coinShadow: Color(0x400B1B3F),
  );

  static _AuthPalette of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;

  bool get isDark => identical(this, dark);

  final Color canvas;
  final Color veil;
  final Color fieldTop;
  final Color fieldMid;
  final Color horizonTop;
  final Color horizonMid;
  final Color horizonEnd;
  final Color rim;
  final Color glow;
  final Color flare;

  /// One colour for every dust speck, or null for the night field's mix.
  final Color? dust;
  final Color foreground;
  final Color secondary;
  final Color muted;
  final Color glass;
  final Color glassEdge;

  /// Sign in with Apple: white on the night field, black on the light one.
  final Color appleFill;
  final Color appleInk;

  /// The create-account and legal links.
  final Color link;
  final Color coinShadow;
}

/// Whether this platform can complete Sign in with Apple.
///
/// V1 is iOS-only by decision (`Qirsh Production/17_Apple_Production/`). The
/// implementation uses the NATIVE flow — `SignInWithApple.getAppleIDCredential`
/// with no `webAuthenticationOptions`, exchanged via `signInWithIdToken` — which
/// cannot complete on Android. Showing the button there offers a control that
/// always fails.
///
/// Supporting Android would need a Services ID, the Supabase callback URL as a
/// Return URL, and `webAuthenticationOptions` in the credential request. None of
/// those exist, so the button is gated rather than half-supported.
///
/// Uses `defaultTargetPlatform` rather than `dart:io` so a test can drive it
/// through `debugDefaultTargetPlatformOverride`.
@visibleForTesting
bool get appleSignInSupported => defaultTargetPlatform == TargetPlatform.iOS;

String _egressCode(String reason) {
  final tag = ConsentAuthority.egressFreezeTag;
  return reason == 'frozen' && tag.isNotEmpty
      ? 'EgressDenied:frozen/$tag'
      : 'EgressDenied:$reason';
}

/// A short, non-sensitive reason code for a failed sign-in, for the debug log
/// (never shown to the user): the exception type and, for
/// an egress refusal, the gate's reason string. Never the exception message, a
/// token, an email or a uid. The Supabase client wraps a refused request in its
/// own exception type, so the reason is read from the stable `egress_denied:`
/// prefix that [EgressDeniedException] puts in its message (reason strings are
/// lower-case identifiers). Also logged by the account-check screen.
String signInFailureCode(Object error) {
  if (error is EgressDeniedException) return _egressCode(error.reason);
  final wrapped = RegExp(r'egress_denied:([a-z_]+)').firstMatch('$error');
  if (wrapped != null) return _egressCode(wrapped.group(1)!);
  return error.runtimeType.toString();
}

/// Whether a failed sign-in never reached the server. An egress refusal also
/// arrives as a fetch failure, but it is not a connection problem.
bool _offline(Object error) =>
    !signInFailureCode(error).startsWith('EgressDenied') &&
    (error is TimeoutException ||
        error is http.ClientException ||
        error is supabase.AuthRetryableFetchException);

/// Whether a failed email verification was the server rejecting the code
/// itself (wrong or expired), as opposed to any other sign-in failure.
@visibleForTesting
bool emailCodeRejected(Object error) =>
    error is supabase.AuthApiException && error.code == 'otp_expired';

/// Entry point for both first sign-in and recovery of an existing account.
class OnboardingAuthScreen extends ConsumerStatefulWidget {
  const OnboardingAuthScreen({super.key});

  @override
  ConsumerState<OnboardingAuthScreen> createState() =>
      _OnboardingAuthScreenState();
}

class _OnboardingAuthScreenState extends ConsumerState<OnboardingAuthScreen> {
  // Publishing the admitted account can remount this screen before routing.
  // Keep the active method busy until that same attempt hands off to setup.
  static final _pendingMethod = ValueNotifier<String?>(null);

  bool get _busy => _pendingMethod.value != null;
  bool _creatingAccount = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Warm the hero art so it doesn't flash in on first frame.
    precacheImage(const AssetImage(AppAssets.authHero), context);
  }

  Future<bool> _signIn(Future<AuthIdentity> Function() method,
      {required String provider,
      bool showFailureToast = true,
      void Function(Object error)? onFailure}) async {
    if (_busy) return false;
    HapticFeedback.lightImpact();
    _pendingMethod.value = provider;
    // F2: the attempt is captured BEFORE the provider is awaited. If Remove data
    // is accepted while the provider sheet is open, this attempt is stale and
    // cannot authorize (re)creating anything once it completes.
    final attempt = AppSession.instance.beginAuthAttempt();
    try {
      // ASR §4.4: the exchange carries this attempt's intent.
      final identity = attempt.intent == 0
          ? await method()
          : await AuthAttemptZone.run(attempt.intent, method);
      if (SupabaseConfig.isConfigured && identity.isCurrent == null) {
        throw const StaleAdmissionException();
      }
      // Admission publishes capture ownership through bootstrap's service for
      // the newly committed account scope. This screen's provider graph is
      // retired by that swap, so it must not retain a database-bound service.
      await AppSession.instance.setIdentity(
        method: identity.method,
        email: identity.email,
        userId: identity.userId,
        attempt: attempt,
        sessionCurrent: identity.isCurrent,
      );
      if (SupabaseConfig.isConfigured) {
        if (!AppSession.instance.hasCompletedOnboarding) {
          appRouter.go('/onboarding/check');
          return true;
        }
        await AppSession.instance.reconcileAccountOnboarding(
          supabase.Supabase.instance.client,
        );
      }
      if (AppSession.instance.hasCompletedOnboarding) {
        appRouter.go('/');
        return true;
      }

      appRouter.go('/onboarding/setup');
      return true;
    } catch (error, stackTrace) {
      // ASR §4.6: an exchange that never reached its commit releases the
      // exclusion after aligning SDK memory (no-op otherwise).
      if (attempt.intent != 0) {
        await AuthCoordinator.active?.abandonExplicit(attempt.intent);
      }
      if (kDebugMode) {
        debugPrint(
          '[Auth] interactive sign-in failed: ${signInFailureCode(error)}',
        );
        debugPrintStack(stackTrace: stackTrace);
      }
      onFailure?.call(error);
      if (mounted && showFailureToast) {
        if (error is AuthCancelledException) {
          // The user closed the sheet. Nothing failed; say nothing.
        } else {
          AppToast.showError(context, _failureMessage(error, provider));
        }
      }
      return false;
    } finally {
      _pendingMethod.value = null;
    }
  }

  /// Plain copy for a failed sign-in. The reason code goes to the debug log
  /// only; the user is told what happened and what to do.
  String _failureMessage(Object error, String provider) {
    final l = context.l10n;
    if (provider == 'google' &&
        error is supabase.AuthApiException &&
        error.message == kGoogleAccountNew) {
      return l.authGoogleSignupRequired;
    }
    // L5: the previous account's cleanup did not finish. Its data stays
    // locked; a retry re-runs the cleanup, and that account can always sign
    // back in.
    if (error is LocalDataOwnershipException) {
      return l.authPreviousAccountCleanupPending;
    }
    // A CONFIGURATION failure is permanent: "try again" would be a lie the
    // user could follow forever.
    if (error is AuthConfigurationException) return l.authGoogleUnavailable;
    if (_offline(error)) return l.repoErrNetwork;
    return l.authSignInError;
  }

  @override
  Widget build(BuildContext context) {
    final methods = ref.watch(authMethodsConfigProvider);
    final google = methods.google &&
        googleSignInConfigured() &&
        {TargetPlatform.iOS, TargetPlatform.android}
            .contains(defaultTargetPlatform);
    final a = _AuthPalette.of(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (a.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
          .copyWith(
        systemNavigationBarColor: a.canvas,
        systemNavigationBarIconBrightness:
            a.isDark ? Brightness.light : Brightness.dark,
      ),
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        backgroundColor: a.canvas,
        body: LayoutBuilder(builder: (context, viewport) {
          final compact = viewport.maxHeight < 730;
          final breathingRoom = viewport.maxHeight * (compact ? .25 : .35);
          final top = MediaQuery.paddingOf(context).top;
          final coin =
              math.max(0.0, math.min(236.0, (breathingRoom - top) * .85));
          return Stack(
            children: [
              const Positioned.fill(
                  child: ExcludeSemantics(child: _SignInBackdrop())),
              CustomScrollView(
                slivers: [
                  // The coin stage scrolls with the copy so it can never
                  // collide with it at large text sizes.
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: breathingRoom,
                      child: Padding(
                        padding: EdgeInsets.only(top: top),
                        child: Center(
                            child: ExcludeSemantics(
                                child: _RisingCoin(size: coin))),
                      ),
                    ),
                  ),
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: SafeArea(
                      top: false,
                      minimum: const EdgeInsets.fromLTRB(24, 16, 24, 16),
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 440),
                          child: _authPanel(
                            google: google,
                            email: methods.email,
                            compact: compact,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const PositionedDirectional(
                top: 0,
                end: AppSpacing.gutter,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: OnboardingLanguageButton(compact: true),
                  ),
                ),
              ),
            ],
          );
        }),
      ),
    );
  }

  Widget _authPanel(
      {required bool google, required bool email, required bool compact}) {
    final l = context.l10n;
    final a = _AuthPalette.of(context);
    final foreground = a.foreground;
    final secondary = a.secondary;
    final muted = a.muted;
    final theme = Theme.of(context);
    final trust = (theme.extension<AppColors>() ??
            (theme.brightness == Brightness.dark
                ? AppColors.dark
                : AppColors.light))
        .success;
    final glass = a.glass;
    final glassEdge = a.glassEdge;
    final appleFill = a.appleFill;
    final appleInk = a.appleInk;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Brand lock-up — replaces the ghosted watermark the scrim now hides.
        qirshRise(
            context,
            ExcludeSemantics(
              child: Row(children: [
                ClipOval(
                  child: Image.asset(AppAssets.qirshCoin,
                      width: 36, height: 36, cacheWidth: 108),
                ),
                const SizedBox(width: 10),
                Text(l.appTitle, style: AppTypography.sectionTitle(foreground)),
              ]),
            ),
            delay: 2150.ms),
        SizedBox(height: compact ? 16 : 22),
        qirshRise(
            context,
            Text(_creatingAccount ? l.authCreateAccount : l.authTitle,
                style: AppTypography.titleLarge(foreground)
                    .copyWith(fontSize: compact ? 28 : null)),
            delay: 2250.ms),
        const SizedBox(height: 8),
        qirshRise(
            context,
            Text(
                _creatingAccount ? l.authCreateAccountSubtitle : l.authSubtitle,
                style: AppTypography.callout(secondary)),
            delay: 2350.ms),
        const SizedBox(height: 24),
        qirshRise(
            context,
            ValueListenableBuilder<String?>(
                valueListenable: _pendingMethod,
                builder: (context, pending, _) => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (appleSignInSupported)
                          FilledButton.icon(
                            key: const ValueKey('auth-apple'),
                            onPressed: pending == null
                                ? () => _signIn(
                                    ref
                                        .read(authServiceProvider)
                                        .signInWithApple,
                                    provider: 'apple')
                                : null,
                            style: FilledButton.styleFrom(
                              backgroundColor: appleFill,
                              foregroundColor: appleInk,
                              disabledBackgroundColor: appleFill,
                              disabledForegroundColor: appleInk,
                              minimumSize: const Size.fromHeight(54),
                              shape: RoundedRectangleBorder(
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.button)),
                            ),
                            icon: _methodIcon(pending == 'apple', appleInk,
                                const Icon(Icons.apple, size: 23)),
                            label: Text(
                                pending == 'apple'
                                    ? l.startPreparing
                                    : l.authAppleCta,
                                style: AppTypography.bodyStrong(appleInk)),
                          ),
                        if (google) ...[
                          if (appleSignInSupported) const SizedBox(height: 10),
                          OutlinedButton.icon(
                            key: const ValueKey('auth-google'),
                            onPressed: pending == null
                                ? () => _signIn(
                                    _creatingAccount
                                        ? ref
                                            .read(authServiceProvider)
                                            .signUpWithGoogle
                                        : ref
                                            .read(authServiceProvider)
                                            .signInWithGoogle,
                                    provider: 'google')
                                : null,
                            style: OutlinedButton.styleFrom(
                              backgroundColor: glass,
                              foregroundColor: foreground,
                              side: BorderSide(color: glassEdge),
                              minimumSize: const Size.fromHeight(54),
                              shape: RoundedRectangleBorder(
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.button)),
                            ),
                            icon: _methodIcon(
                                pending == 'google',
                                foreground,
                                SvgPicture.asset('assets/brands/google.svg',
                                    width: 19, height: 19)),
                            label: Text(
                                pending == 'google'
                                    ? l.startPreparing
                                    : l.authGoogleCta,
                                style: AppTypography.bodyStrong(foreground)),
                          ),
                        ],
                        if (email) ...[
                          if (appleSignInSupported || google)
                            const SizedBox(height: 10),
                          OutlinedButton.icon(
                            key: const ValueKey('auth-email'),
                            onPressed: pending == null ? _emailSignIn : null,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: foreground,
                              backgroundColor: glass,
                              side: BorderSide(color: glassEdge),
                              minimumSize: const Size.fromHeight(54),
                              shape: RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(AppRadius.button),
                              ),
                            ),
                            icon: const Icon(Icons.mail_outline, size: 19),
                            label: Text(l.continueWithEmail,
                                style: AppTypography.bodyStrong(foreground)),
                          ),
                        ],
                      ],
                    )),
            delay: 2500.ms),
        qirshRise(
            context,
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (ref.watch(authMethodsConfigProvider).signup &&
                  (google || email))
                TextButton(
                  key: const ValueKey('auth-toggle-signup'),
                  onPressed: () {
                    if (!_busy) {
                      setState(() => _creatingAccount = !_creatingAccount);
                    }
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: a.link,
                    minimumSize: const Size.fromHeight(44),
                  ),
                  child: Text(_creatingAccount
                      ? l.authBackToSignIn
                      : l.authCreateAccount),
                ),
              if (!_creatingAccount &&
                  appleSignInSupported &&
                  (google || email)) ...[
                const SizedBox(height: 5),
                Text(l.authExistingAccountHint,
                    textAlign: TextAlign.center,
                    style: AppTypography.caption(muted)),
              ],
            ]),
            delay: 2600.ms),
        const SizedBox(height: 16),
        qirshRise(
            context,
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(AppLucideIcons.shieldCheck, size: 16, color: trust),
                const SizedBox(width: 6),
                Flexible(
                    child: Text(l.authTrustLocalEncryption,
                        style: AppTypography.caption(secondary))),
              ]),
              const SizedBox(height: 10),
              Text(l.authTermsNotice,
                  textAlign: TextAlign.center,
                  style:
                      AppTypography.caption(muted).copyWith(height: 20 / 13)),
              // UX-02 / decision 3.5: both documents open here, Cloud OFF
              // included.
              LegalLinks(color: a.link),
            ]),
            delay: 2700.ms),
      ],
    );
  }

  Widget _methodIcon(bool pending, Color color, Widget icon) => pending
      ? SizedBox.square(
          dimension: 18,
          child: CircularProgressIndicator(strokeWidth: 2, color: color))
      : icon;

  Future<void> _emailSignIn() async {
    final service = ref.read(authServiceProvider);
    await showGlassSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => EmailCodeSheet(
              onSend: _creatingAccount
                  ? service.sendEmailSignupCode
                  : service.sendEmailCode,
              creatingAccount: _creatingAccount,
              onVerify: (email, code, _) async {
                Object? failure;
                final ok = await _signIn(() async {
                  final identity =
                      await service.verifyEmailCode(email: email, code: code);
                  if (identity == null) throw const StaleAdmissionException();
                  return identity;
                },
                    provider: 'email',
                    showFailureToast: false,
                    onFailure: (error) => failure = error);
                if (ok) return EmailCodeResult.verified;
                // Only the server's rejection of the code itself is "wrong
                // code". Any other failure (network, a refused request, a
                // stale attempt) is reported as a sign-in failure, so the user
                // is not told to re-type a good code.
                final error = failure;
                if (error == null || emailCodeRejected(error)) {
                  return EmailCodeResult.invalid;
                }
                if (!mounted) return EmailCodeResult.invalid;
                throw EmailCodeFailure(_failureMessage(error, 'email'));
              },
            ));
  }
}

/// Progress of [t] through the CSS-timed window [delay, delay+duration]
/// (seconds) of a [total]-second timeline.
double _window(double t, double total, double delay, double duration,
    [Curve curve = AppMotion.easeOut]) {
  final local = ((t * total - delay) / duration).clamp(0.0, 1.0);
  return curve.transform(local);
}

/// Bounded ambient motion: [cycles] full sine cycles of [period] seconds that
/// start at [from] seconds into a [total]-second timeline; 0 → 1 → 0.
double _cycle(double t, double total, double from, double period) {
  final s = t * total - from;
  if (s <= 0) return 0;
  return (1 - math.cos(s / period * 2 * math.pi)) / 2;
}

/// The sign-in night field (the prototype's sign-in art): dust, a lit horizon
/// carrying the blue-toned hero photo, its flare, a small drifting coin, and
/// the veil it all fades in from. Static under Reduce Motion.
class _SignInBackdrop extends StatefulWidget {
  const _SignInBackdrop();

  @override
  State<_SignInBackdrop> createState() => _SignInBackdropState();
}

class _SignInBackdropState extends State<_SignInBackdrop>
    with SingleTickerProviderStateMixin {
  // 3.5s of intro, then three 9s bobs of the small coin; it then rests.
  static const _total = 30.5;
  late final AnimationController _t = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 30500));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) {
      _t.value = 1;
    } else {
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
    final a = _AuthPalette.of(context);
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth;
      final h = box.maxHeight;
      final horizonTop = h * .5;
      return AnimatedBuilder(
        animation: _t,
        builder: (context, _) {
          final t = _t.value;
          final veil = _window(t, _total, 0, 1.1, AppMotion.easeInOut);
          final horizon = _window(t, _total, .25, 1.8);
          final dust = _window(t, _total, 1, 2, Curves.ease);
          final flareT = _window(t, _total, .4, 2.6, Curves.linear);
          // flare keyframes: opacity 0 → 1 by 55%; scaleX .2 → 1.15 → 1.
          final flareOpacity = math.min(1.0, flareT / .55);
          final flareScale = flareT < .55
              ? .2 + .95 * AppMotion.easeOut.transform(flareT / .55)
              : 1.15 - .15 * ((flareT - .55) / .45);
          final drift = _window(t, _total, 1.1, 2.4);
          final bob = _cycle(t, _total, 3.5, 9);
          return Stack(children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment.topCenter,
                    radius: 1.2,
                    colors: [a.fieldTop, a.fieldMid, a.canvas],
                    stops: const [0, .35, .7],
                  ),
                ),
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: h * .6,
              child: Opacity(
                  opacity: .5 * dust,
                  child: CustomPaint(painter: _DustPainter(a.dust))),
            ),
            Positioned(
              top: horizonTop,
              left: -.55 * w,
              right: -.55 * w,
              height: 1.6 * h,
              child: Transform.translate(
                offset: Offset(0, 60 * (1 - horizon)),
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: ShapeDecoration(
                    shape:
                        OvalBorder(side: BorderSide(color: a.rim, width: 1.5)),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        a.horizonTop,
                        a.horizonMid,
                        a.canvas,
                        a.horizonEnd,
                      ],
                      stops: const [0, .06, .22, .6],
                    ),
                    shadows: [
                      BoxShadow(
                          color: a.glow,
                          blurRadius: 70,
                          spreadRadius: -24,
                          offset: const Offset(0, -26)),
                    ],
                  ),
                  child: Stack(children: [
                    Align(
                      alignment: Alignment.topCenter,
                      child: ShaderMask(
                        blendMode: BlendMode.dstIn,
                        shaderCallback: (rect) => const RadialGradient(
                          center: Alignment.topCenter,
                          radius: .9,
                          colors: [
                            Colors.black,
                            Colors.black,
                            Colors.transparent
                          ],
                          stops: [0, .2, .8],
                        ).createShader(rect),
                        child: const Opacity(
                          opacity: .2,
                          child: Image(
                            image: AssetImage(AppAssets.authHero),
                            width: 420,
                            height: 300,
                            fit: BoxFit.cover,
                            alignment: Alignment(0, -.4),
                          ),
                        ),
                      ),
                    ),
                    // horizon keyframe: brightness .3 → 1 (in light, it
                    // emerges from the field instead).
                    Positioned.fill(
                      child: ColoredBox(
                          color: (a.isDark ? Colors.black : a.veil)
                              .withValues(alpha: .7 * (1 - horizon))),
                    ),
                  ]),
                ),
              ),
            ),
            Positioned(
              top: horizonTop - 40,
              left: w / 2 - 180,
              width: 360,
              height: 80,
              child: Opacity(
                opacity: flareOpacity,
                child: Transform.scale(
                  scaleX: flareScale,
                  child: DecoratedBox(
                    decoration: ShapeDecoration(
                      shape: const OvalBorder(),
                      gradient: RadialGradient(colors: [
                        a.flare,
                        const Color(0x2E6091FF),
                        const Color(0x006091FF),
                      ], stops: const [
                        0,
                        .5,
                        1
                      ]),
                    ),
                  ),
                ),
              ),
            ),
            PositionedDirectional(
              top: h * .17,
              start: w * .13,
              width: 58,
              height: 58,
              child: Opacity(
                opacity: .75 * drift,
                child: Transform.translate(
                  offset: Offset(
                      30 * (1 - drift) - 4 * bob, 40 * (1 - drift) + 7 * bob),
                  child: Transform.scale(
                    scale: .7 + .3 * drift,
                    child: ImageFiltered(
                      imageFilter: ImageFilter.blur(sigmaX: 1.2, sigmaY: 1.2),
                      child: Opacity(
                        opacity: .8,
                        child:
                            Image.asset(AppAssets.qirshCoin, cacheWidth: 174),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: ColoredBox(color: a.veil.withValues(alpha: 1 - veil)),
              ),
            ),
          ]);
        },
      );
    });
  }
}

class _DustPainter extends CustomPainter {
  _DustPainter(this.tint);

  /// Paints every speck in this colour (the light field), or the night mix.
  final Color? tint;

  static const _specks = [
    (.18, .22, 1.0, Color(0xFFE3ECFF)),
    (.72, .14, 1.0, Color(0xFFCFE0FF)),
    (.84, .38, 1.5, Color(0xFF7FA6FF)),
    (.30, .46, 1.0, Color(0xFFCFE0FF)),
    (.58, .30, 1.0, Color(0xFFE3ECFF)),
    (.09, .58, 1.0, Color(0xFF7FA6FF)),
    (.44, .08, 1.0, Color(0xFFCFE0FF)),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    for (final (x, y, r, color) in _specks) {
      canvas.drawCircle(Offset(x * size.width, y * size.height), r,
          Paint()..color = tint ?? color);
    }
  }

  @override
  bool shouldRepaint(_DustPainter oldDelegate) => oldDelegate.tint != tint;
}

/// The sign-in hero: the blue-and-white coin rises and turns into place,
/// glowing, then floats. Static under Reduce Motion.
class _RisingCoin extends StatefulWidget {
  const _RisingCoin({required this.size});

  final double size;

  @override
  State<_RisingCoin> createState() => _RisingCoinState();
}

class _RisingCoinState extends State<_RisingCoin>
    with SingleTickerProviderStateMixin {
  // 2.8s of intro, then four 7s floats; it then rests.
  static const _total = 30.8;
  late final AnimationController _t = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 30800));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) {
      _t.value = 1;
    } else {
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
    final size = widget.size;
    if (size <= 0) return const SizedBox.shrink();
    return SizedBox.square(
      dimension: size,
      child: AnimatedBuilder(
        animation: _t,
        builder: (context, _) {
          final t = _t.value;
          final rise = _window(t, _total, .7, 2);
          final halo = _window(t, _total, .9, 2);
          final float = _cycle(t, _total, 2.8, 7);
          final breath = _cycle(t, _total, 3, 6);
          // rise keyframes: opacity reaches 1 at 45%.
          final opacity = math.min(1.0, rise / .45);
          return Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              OverflowBox(
                maxWidth: size * 1.9,
                maxHeight: size * 1.9,
                child: Opacity(
                  opacity: halo * (1 - .3 * breath),
                  child: Transform.scale(
                    scale: (.6 + .4 * halo) * (1 + .06 * breath),
                    child: const DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(colors: [
                          Color(0x616091FF),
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
                opacity: opacity,
                child: Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, 1 / 900)
                    ..translateByDouble(
                        0.0, 170 * (1 - rise) - 9 * float, 0.0, 1.0)
                    ..rotateY(-80 * math.pi / 180 * (1 - rise) +
                        9 * math.pi / 180 * float)
                    ..rotateX(3 * math.pi / 180 * float)
                    ..scaleByDouble(
                        .82 + .18 * rise, .82 + .18 * rise, 1.0, 1.0),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        const BoxShadow(
                            color: Color(0x616091FF),
                            blurRadius: 22,
                            offset: Offset(10, 14)),
                        BoxShadow(
                            color: _AuthPalette.of(context).coinShadow,
                            blurRadius: 40,
                            offset: const Offset(0, 30)),
                      ],
                    ),
                    child: Image.asset(AppAssets.getCoin(context),
                        width: size, height: size),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
