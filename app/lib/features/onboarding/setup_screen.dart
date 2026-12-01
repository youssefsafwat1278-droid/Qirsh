import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/di/app_providers.dart';
import '../../core/i18n/country_catalog.dart';
import '../../core/session/app_session.dart';
import '../../core/theme/app_assets.dart';
import '../../core/theme/widgets/app_toast.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/l10n_ext.dart';
import '../../domain/errors/repo_exceptions.dart';
import '../../l10n/app_localizations.dart';
import '../capture/services/local_notification_service.dart';
import '../capture/services/native_capture_bridge.dart';
import '../capture/widgets/sms_auto_capture_enable.dart';
import '../settings/settings_providers.dart';
import 'country_picker_sheet.dart';
import 'ios_shortcut_guide.dart';
import 'onboarding_account_step.dart';
import 'onboarding_consent_steps.dart';
import 'onboarding_options.dart';
import 'shortcut_guide_video.dart';
import 'shortcut_setup_actions.dart';
import 'widgets/qirsh_blue.dart';
import '../../core/utils/app_lucide_icons.dart';
import '../../core/theme/app_colors.dart';
import '../common/repo_error_messages.dart';

/// Page 4 of the redesigned onboarding: one activation step at a time.
///
/// Steps, in order:
///   0. Country / currency   → saves the base currency (no account is created)
///   1. Cloud Sync and Smart Analysis → one explicit disclosed choice
///   2. Readiness            → live registration status (never blocks)
///   3. Account Setup        → the user creates their first account (local,
///                             works offline); there is no default account
///   4. Notifications        → OS permission prompt
///   5. iOS: Shortcut install → instructions carousel, self-declared
///      Android: automatic bank-SMS capture → the same opt-in as the
///      Settings switch (disclosure first); "Not now" leaves it off
///
/// Cloud and AI processing consent default OFF (NULL state = off, MALI-059n);
/// each is only granted by its explicit opt-in here or in the privacy
/// settings. It stays the USER's revocable choice (MALI-001): the toggles live
/// in الإعدادات ← الأمان والخصوصية and every capture/sync/AI path honors the
/// stored value.
///
/// Completing a step auto-advances to the next one. The final "ابدأ" finishes
/// onboarding and enters the app once all steps are done AND an account exists.
enum OnboardingSetupEntry { full, captureGuide }

class OnboardingSetupScreen extends ConsumerStatefulWidget {
  const OnboardingSetupScreen({
    super.key,
    this.entry = OnboardingSetupEntry.full,
  });

  final OnboardingSetupEntry entry;

  @override
  ConsumerState<OnboardingSetupScreen> createState() =>
      _OnboardingSetupScreenState();
}

class _OnboardingSetupScreenState extends ConsumerState<OnboardingSetupScreen> {
  static const _stepCount = 6;
  static const _accountStep = 3;

  final _done = List<bool>.filled(_stepCount, false);
  // The CODE is state; the label is not, so the name follows the language.
  // Nothing is preselected: the user picks from every ISO country (3.7).
  String? _countryCode;
  // The base currency the account and Shortcut steps use. A starting
  // preference only; the parser never takes it as a message's currency proof.
  String _currency = 'SAR';

  bool _busy = false;
  int _currentStep = 0;

  /// Which way the last step change travelled; only drives the transition.
  bool _forward = true;

  @override
  void initState() {
    super.initState();
    if (widget.entry == OnboardingSetupEntry.captureGuide) {
      // Restored user: everything up to and including notifications is done;
      // only the capture step remains. (`_finish` still verifies an account.)
      for (var i = 0; i < _stepCount - 1; i++) {
        _done[i] = true;
      }
      _currentStep = _stepCount - 1;
      unawaited(_loadRestoredCurrency());
    }
  }

  Future<void> _loadRestoredCurrency() async {
    final settings =
        await ref.read(userSettingsRepositoryProvider).getSettings();
    if (!mounted) return;
    setState(() {
      _countryCode = countryByCode(settings.country)?.code;
      _currency = settings.currency.trim().toUpperCase();
    });
  }

  bool get _canFinish => _done.every((done) => done);
  int get _completed => _done.where((d) => d).length;

  void _markDone(int step) {
    if (!mounted) return;
    HapticFeedback.lightImpact();
    setState(() => _done[step] = true);
    if (step == _currentStep && step < _stepCount - 1) {
      Future.delayed(const Duration(milliseconds: 600), () {
        if (!mounted || _currentStep != step) return;
        setState(() {
          _forward = true;
          _currentStep = step + 1;
        });
      });
    }
  }

  void _goBack() {
    if (_currentStep == 0) return;
    HapticFeedback.selectionClick();
    setState(() {
      _forward = false;
      _currentStep--;
    });
  }

  // ── Step 0: country / currency ────────────────────────────────────────
  Future<void> _chooseCountry() async {
    if (_busy) return;
    HapticFeedback.selectionClick();
    final choice = await showCountryPicker(context, current: _countryCode);
    if (choice == null || !mounted) return;
    // Only a currency stored money supports: the country's default, or the
    // user's explicit choice when the app cannot store that one.
    final currency = await currencyForCountry(context, choice);
    if (currency == null || !mounted) return;
    await _saveCountry(choice, currency);
  }

  Future<void> _saveCountry(IsoCountry choice, String currency) async {
    if (_busy) return;
    setState(() {
      _countryCode = choice.code;
      _currency = currency;
      _busy = true;
    });
    try {
      ref.read(onboardingSelectionProvider.notifier).state = OnboardingCountry(
        code: choice.code,
        name: choice.nameIn(Localizations.localeOf(context).languageCode),
        currency: currency,
        currencyCode: currency,
      );
      await ref
          .read(saveCountryCurrencyUseCaseProvider)
          .call(choice.code, currency);
      _markDone(0);
    } catch (error) {
      if (!mounted) return;
      final message = error is RepoException
          ? repoErrorMessage(context, error)
          : context.l10n.setupSaveFailed;
      AppToast.showError(context, message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ── Step 2: notifications ─────────────────────────────────────────────
  Future<void> _enableNotifications() async {
    setState(() => _busy = true);
    try {
      await LocalNotificationService.instance.requestPermissionsIfNeeded();
      _markDone(4);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ── Finish ────────────────────────────────────────────────────────────
  Future<void> _finish() async {
    HapticFeedback.lightImpact();
    setState(() => _busy = true);
    try {
      // Onboarding ends only once an account exists locally.
      final accounts = await ref.read(accountRepositoryProvider).getAll();
      if (accounts.isEmpty) {
        if (!mounted) return;
        setState(() {
          _busy = false;
          _done[_accountStep] = false;
          _forward = false;
          _currentStep = _accountStep;
        });
        AppToast.showError(context, context.l10n.onbAccountRequired);
        return;
      }
      await AppSession.instance.finishOnboarding();
      if (mounted) context.go('/');
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      AppToast.showError(context, context.l10n.setupFinishFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Setup is a utility flow on the Qirsh Blue utility surfaces, in the
    // current Theme's brightness (see [QirshMist]).
    return Builder(builder: (context) {
        final l10n = context.l10n;
        final rtl = Directionality.of(context) == TextDirection.rtl;
        // The prototype's screen-in: the next step travels in from the
        // forward side (the left in Arabic), a previous one from the other.
        final from = (_forward ? 1 : -1) * (rtl ? -.08 : .08);
        return AnnotatedRegion<SystemUiOverlayStyle>(
            value: m.isDark
                ? SystemUiOverlayStyle.light
                : SystemUiOverlayStyle.dark,
            child: Scaffold(
              backgroundColor: m.top,
              body: DecoratedBox(
                decoration: m.background,
                child: SafeArea(
                  child: Column(
                    children: [
                      const SizedBox(height: AppSpacing.s2),
                      const ExcludeSemantics(
                        child: Image(
                          image: AssetImage(AppAssets.qirshLogoFull),
                          height: 32,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.s2),
                      _header(l10n),
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 550),
                          switchInCurve: AppMotion.easeOut,
                          switchOutCurve: Curves.easeInCubic,
                          transitionBuilder: (child, animation) =>
                              FadeTransition(
                            opacity: animation,
                            child: SlideTransition(
                              position: Tween<Offset>(
                                begin: Offset(from, 0),
                                end: Offset.zero,
                              ).animate(animation),
                              child: child,
                            ),
                          ),
                          child: KeyedSubtree(
                            key: ValueKey(_currentStep),
                            child: _stepPage(l10n, _currentStep),
                          ),
                        ),
                      ),
                      _finishBar(l10n),
                    ],
                  ),
                ),
              ),
            ));
    });
  }

  /// The utility palette for the current Theme brightness.
  QirshMist get m => QirshMist.of(context);

  Widget _header(AppL10n l10n) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.gutter, 12, AppSpacing.gutter, 8),
      child: Row(
        children: [
          SizedBox(
            width: 36,
            height: 36,
            child: _currentStep > 0
                ? QirshBackChip(onPressed: _busy ? null : _goBack)
                : null,
          ),
          const SizedBox(width: AppSpacing.s3),
          // Six segments, each filling from the leading edge when reached,
          // then «الخطوة 1 من 6» at the trailing end.
          Expanded(
            child: Row(
              children: [
                for (var i = 0; i < _stepCount; i++) ...[
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: SizedBox(
                        height: 4,
                        child: ColoredBox(
                          color: m.track,
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(
                                end: _done[i] || i <= _currentStep ? 1 : 0),
                            duration: const Duration(milliseconds: 900),
                            curve: AppMotion.easeOut,
                            builder: (context, fill, _) =>
                                FractionallySizedBox(
                              alignment: AlignmentDirectional.centerStart,
                              widthFactor: fill,
                              child:
                                  const ColoredBox(color: QirshMist.action),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (i < _stepCount - 1) const SizedBox(width: 3),
                ],
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.s3),
          Text(
            l10n.setupStepLabel(_currentStep + 1, _stepCount),
            style: AppTypography.caption(m.inkSoft)
                .copyWith(fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }

  Widget _stepPage(AppL10n l10n, int step) {
    switch (step) {
      case 0:
        return _countryStep(l10n);
      case 1:
        return OnboardingConsentStep(
          kind: OnboardingConsentKind.cloud,
          onDark: false,
          onDone: (_) => _markDone(1),
        );
      case 2:
        return OnboardingReadinessStep(
            onDark: false, onDone: () => _markDone(2));
      case _accountStep:
        return OnboardingAccountStep(
          currency: _currency,
          onDark: false,
          onDone: () => _markDone(_accountStep),
        );
      case 4:
        return _actionStep(
          step: 4,
          icon: AppLucideIcons.bellRing,
          title: l10n.setupNotificationsTitle,
          body: l10n.setupNotificationsBody,
          cta: l10n.setupNotificationsCta,
          onTap: _enableNotifications,
          visual: const _LockScreenPreview(),
        );
      default:
        // Android has no Shortcuts app; it captures bank SMS itself once the
        // user opts in, so the last step offers that opt-in instead.
        return defaultTargetPlatform == TargetPlatform.android
            ? _smsCaptureStep(l10n)
            : _shortcutStep(l10n);
    }
  }

  /// Shared layout for a single step, after the prototype: an optional visual,
  /// then the eyebrow, title and lede from the reading edge, then the step's
  /// own control, each rising in turn.
  Widget _stepHero({
    required int step,
    required IconData icon,
    required String title,
    required String body,
    required Widget control,
    Widget? visual,
    Widget? footnote,
  }) {
    final done = _done[step];
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.gutter, AppSpacing.s4, AppSpacing.gutter, AppSpacing.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (visual != null) ...[
            qirshRise(context, visual, delay: 50.ms),
            const SizedBox(height: 22),
          ],
          qirshRise(
              context,
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: QirshEyebrow(context.l10n.setupHeaderTitle),
              ),
              delay: 100.ms),
          const SizedBox(height: 10),
          qirshRise(
              context,
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Text(
                    title,
                    style: AppTypography.custom(
                      size: 30,
                      weight: FontWeight.w900,
                      height: 1.15,
                      color: m.ink,
                    ),
                  ),
                ),
                if (done)
                  Padding(
                      padding: const EdgeInsetsDirectional.only(start: 8),
                      child: Icon(AppLucideIcons.checkCircle,
                          color: context.colors.success, size: 26)),
              ]),
              delay: 150.ms),
          const SizedBox(height: 10),
          qirshRise(
              context,
              Text(
                body,
                style: AppTypography.body(m.inkSoft)
                    .copyWith(height: 1.65),
              ),
              delay: 200.ms),
          const SizedBox(height: 22),
          qirshRise(context, control, delay: 300.ms),
          if (footnote != null) ...[
            const SizedBox(height: 12),
            footnote,
          ],
        ],
      ),
    );
  }

  Widget _countryStep(AppL10n l10n) {
    return _stepHero(
      step: 0,
      icon: AppLucideIcons.globe,
      title: l10n.setupCountryTitle,
      body: l10n.setupCountryBody,
      control: _CountryField(
        country: _countryCode == null ? null : countryByCode(_countryCode!),
        currency: _currency,
        onTap: _busy ? null : _chooseCountry,
      ),
      footnote: Text(
        l10n.setupHeaderSubtitle,
        style: AppTypography.caption(m.inkFaint),
      ),
    );
  }

  Widget _actionStep({
    required int step,
    required IconData icon,
    required String title,
    required String body,
    required String cta,
    required Future<void> Function() onTap,
    Widget? visual,
  }) {
    return _stepHero(
      step: step,
      icon: icon,
      title: title,
      body: body,
      visual: visual,
      control: _done[step]
          ? const SizedBox.shrink()
          : SizedBox(
              width: double.infinity,
              height: AppSpacing.buttonHeight,
              child: FilledButton(
                onPressed: _busy ? null : () => onTap(),
                style: _primaryButtonStyle(m),
                child: Text(cta, style: AppTypography.bodyStrong(Colors.white)),
              ),
            ),
    );
  }

  Widget _shortcutStep(AppL10n l10n) {
    const step = _stepCount - 1;
    final steps = <(String, String)>[
      (l10n.setupShortcutStep1Title, l10n.setupShortcutStep1Body),
      (l10n.setupShortcutStep2Title, l10n.setupShortcutStep2Body),
      (
        l10n.setupShortcutStep3Title,
        l10n.setupShortcutStep3Body(_currency)
      ),
      (l10n.setupShortcutStep4Title, l10n.setupShortcutStep4Body),
      (l10n.setupShortcutStep5Title, l10n.setupShortcutStep5Body),
      (l10n.setupShortcutStep6Title, l10n.setupShortcutStep6Body),
    ];
    return _stepHero(
      step: step,
      icon: AppLucideIcons.share,
      title: l10n.setupShortcutTitle,
      body: l10n.setupShortcutBody,
      control: _done[step]
          ? const SizedBox.shrink()
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ShortcutSetupActions(currencyCode: _currency),
                const SizedBox(height: 14),
                const ShortcutGuideVideo(),
                const SizedBox(height: 14),
                ShortcutManualGuide(
                  steps: steps,
                  // "Message Contents" and Process Bank SMS.
                  shots: const {
                    2: ShortcutManualGuide.filterShot,
                    4: ShortcutManualGuide.automationShot,
                  },
                ),
                const SizedBox(height: AppSpacing.s4),
                SizedBox(
                  width: double.infinity,
                  height: AppSpacing.buttonHeight,
                  child: FilledButton(
                    onPressed: _busy ? null : () => _markDone(step),
                    style: _primaryButtonStyle(m),
                    child: Text(l10n.setupShortcutCta,
                        style: AppTypography.bodyStrong(Colors.white)),
                  ),
                ),
              ],
            ),
    );
  }

  // ── Step 5 (Android): automatic bank-SMS capture ──────────────────────
  Future<void> _refreshCaptureCapabilities() async {
    ref.invalidate(captureCapabilitiesProvider);
    await ref.read(captureCapabilitiesProvider.future);
  }

  Future<void> _enableSmsCapture() async {
    setState(() => _busy = true);
    try {
      final status = await enableAutomaticSmsCapture(context,
          onRequested: _refreshCaptureCapabilities);
      if (status == SmsPermissionStatus.granted) _markDone(_stepCount - 1);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _smsCaptureStep(AppL10n l10n) {
    const step = _stepCount - 1;
    final caps = ref.watch(captureCapabilitiesProvider).valueOrNull;
    // The platform's effective state, never a local flag (see the Settings
    // switch): a permission revoked or an opt-in reset elsewhere shows as off.
    final enabled = caps?.isAutomaticSmsCaptureEnabled ?? false;
    final canEnable = !enabled && (caps?.receiveSmsDeclared ?? false);
    return _stepHero(
      step: step,
      icon: AppLucideIcons.messageSquare,
      title: l10n.smsAutoCaptureTitle,
      body: l10n.setupSmsCaptureBody,
      control: _done[step]
          ? const SizedBox.shrink()
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (enabled)
                  Text(
                    l10n.smsAutoCaptureSubtitleOn,
                    textAlign: TextAlign.center,
                    style: AppTypography.bodyStrong(context.colors.success),
                  ),
                if (canEnable)
                  SizedBox(
                    width: double.infinity,
                    height: AppSpacing.buttonHeight,
                    child: FilledButton(
                      key: const ValueKey('setup-sms-enable'),
                      onPressed: _busy ? null : _enableSmsCapture,
                      style: _primaryButtonStyle(m),
                      child: Text(l10n.setupSmsCaptureCta,
                          style: AppTypography.bodyStrong(Colors.white)),
                    ),
                  ),
                const SizedBox(height: AppSpacing.s2),
                // Optional: declining keeps share and manual capture working.
                TextButton(
                  key: const ValueKey('setup-sms-skip'),
                  onPressed: _busy ? null : () => _markDone(step),
                  style: TextButton.styleFrom(
                      foregroundColor: m.inkSoft,
                      minimumSize: const Size.fromHeight(44)),
                  child: Text(enabled ? l10n.setupSmsCaptureContinue : l10n.notNow),
                ),
              ],
            ),
    );
  }

  Widget _finishBar(AppL10n l10n) {
    final ready = _canFinish && !_busy;
    return Container(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.gutter, 18, AppSpacing.gutter, 16),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x00E6EDFB), Color(0xFFE3EAFA)],
          stops: [0, .3],
        ),
      ),
      child: SizedBox(
        width: double.infinity,
        height: AppSpacing.buttonHeight,
        child: FilledButton(
          onPressed: ready ? _finish : null,
          style: _primaryButtonStyle(m),
          // Disabled label stays readable on the track fill, still clearly off.
          child: Text(l10n.setupFinishCta,
              style: AppTypography.bodyStrong(
                ready ? Colors.white : m.inkSoft,
              )),
        ),
      ).animate(target: _completed == _stepCount ? 1 : 0).scaleXY(
            begin: 1,
            end: 1.03,
            duration: 260.ms,
            curve: Curves.easeOutBack,
          ),
    );
  }
}

/// The setup primary action: the prototype's solid blue button.
ButtonStyle _primaryButtonStyle(QirshMist m) => FilledButton.styleFrom(
  backgroundColor: QirshMist.action,
  foregroundColor: Colors.white,
  disabledBackgroundColor: m.track,
  disabledForegroundColor: m.inkSoft,
  minimumSize: const Size.fromHeight(AppSpacing.buttonHeight),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
);

/// The notifications step's visual: a Qirsh-blue lock screen where two Qirsh
/// notifications drop in, one after the other.
class _LockScreenPreview extends StatelessWidget {
  const _LockScreenPreview();

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    Widget banner(int i, String body, String when) {
      final card = Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .18),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: .2)),
        ),
        child: Row(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.asset(AppAssets.qirshCoin,
                width: 30, height: 30, cacheWidth: 90),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Expanded(
                    child: Text(l.appTitle,
                        style: AppTypography.custom(
                            size: 12.5,
                            weight: FontWeight.w800,
                            height: 1.3,
                            color: Colors.white)),
                  ),
                  Text(when,
                      style: AppTypography.custom(
                          size: 12,
                          weight: FontWeight.w600,
                          height: 1.3,
                          color: Colors.white.withValues(alpha: .66))),
                ]),
                Text(body,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.custom(
                        size: 12.5,
                        weight: FontWeight.w500,
                        height: 1.4,
                        color: Colors.white.withValues(alpha: .82))),
              ],
            ),
          ),
        ]),
      );
      if (reduce) return card;
      // banner-in: drops 40px with a slight overshoot, staggered.
      return card
          .animate(delay: (600 + i * 450).ms)
          .fadeIn(duration: 800.ms)
          .moveY(
              begin: -40,
              end: 0,
              duration: 800.ms,
              curve: const Cubic(.3, 1.3, .5, 1))
          .scaleXY(begin: .94, end: 1, duration: 800.ms);
    }

    return ExcludeSemantics(
      child: Container(
        height: 260,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF1F5CF0), Color(0xFF0A2F9E)],
          ),
          boxShadow: const [
            BoxShadow(
                color: Color(0x660A2F9E),
                blurRadius: 36,
                spreadRadius: -20,
                offset: Offset(0, 18)),
          ],
        ),
        child: Stack(children: [
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(0, 1.2),
                  radius: .8,
                  colors: [Color(0x738FB0FF), Color(0x008FB0FF)],
                ),
              ),
            ),
          ),
          SizedBox(
            width: double.infinity,
            child: Column(children: [
            const SizedBox(height: 20),
            Text('9:41',
                textDirection: TextDirection.ltr,
                style: AppTypography.custom(
                    size: 54,
                    weight: FontWeight.w300,
                    height: 1,
                    letterSpacing: -1,
                    color: Colors.white)),
            const SizedBox(height: 6),
            Text(
                MaterialLocalizations.of(context)
                    .formatMediumDate(DateTime.now()),
                style: AppTypography.custom(
                    size: 13,
                    weight: FontWeight.w500,
                    height: 1.3,
                    color: Colors.white.withValues(alpha: .82))),
          ])),
          Positioned(
            left: 12,
            right: 12,
            top: 112,
            child: Column(children: [
              banner(0, l.setNotifyOnCapture, l.now),
              const SizedBox(height: 8),
              banner(1, l.bfBudgetAlertValue('80'), l.bfBudgetAlert),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// The country step's single control: the chosen country (or a prompt to
/// choose one) and the honest bank-coverage note.
class _CountryField extends StatelessWidget {
  const _CountryField({
    required this.country,
    required this.currency,
    required this.onTap,
  });

  final IsoCountry? country;
  final String currency;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = QirshMist.of(context);
    final chosen = country;
    final language = Localizations.localeOf(context).languageCode;
    // The prototype's country option: a flag tile, the name over its
    // currency, selected in blue.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: const ValueKey('setup-country-field'),
            onTap: onTap,
            borderRadius: BorderRadius.circular(16),
            child: Ink(
              decoration: ShapeDecoration(
                color: chosen == null ? m.card : m.selected,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(
                      color: chosen == null
                          ? m.border
                          : QirshMist.action,
                      width: chosen == null ? 1 : 2),
                ),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 60),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  child: Row(children: [
                    if (chosen != null)
                      CountryFlagTile(flag: chosen.flag, selected: true)
                    else
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: m.tint,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(AppLucideIcons.globe,
                            size: 18, color: m.accent),
                      ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: chosen == null
                          ? Text(l.countryPickerChoose,
                              style: AppTypography.bodyStrong(m.ink))
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(chosen.nameIn(language),
                                    style:
                                        AppTypography.bodyStrong(m.ink)),
                                Text(currency,
                                    style: AppTypography.caption(
                                            m.inkFaint)
                                        .copyWith(fontWeight: FontWeight.w700)),
                              ],
                            ),
                    ),
                    Icon(Icons.expand_more_rounded,
                        color: chosen == null
                            ? m.inkFaint
                            : m.accent),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
