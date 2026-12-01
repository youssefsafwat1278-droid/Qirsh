import 'dart:io' show File;
import 'package:path_provider/path_provider.dart';
import 'core/startup/install_presentation_store.dart';
import 'core/security/lock_prompt_language.dart';
import 'dart:async';
import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/backend/sentry_config.dart';
import 'core/di/local_read_providers.dart';
import 'core/observability/diagnostics.dart';
import 'core/observability/app_diagnostics.dart';
import 'core/observability/flutter_diagnostics.dart';
import 'core/observability/sentry_lifecycle.dart';
import 'core/session/account_scope.dart';
import 'core/session/app_session.dart';
import 'core/startup/account_scope_overrides.dart';
import 'core/startup/bootstrap_runner.dart';
import 'core/startup/qa_local_identity.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/font_licenses.dart';
import 'features/app/startup_loading_screen.dart';
import 'features/capture/background/headless_capture_drain.dart';
import 'features/capture/services/native_capture_bridge.dart';
import 'core/startup/automatic_session_recovery.dart';
import 'core/utils/app_lucide_icons.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'l10n/app_localizations.dart';
import 'core/utils/l10n_ext.dart';
import 'core/theme/widgets/native_glass.dart';
import 'core/theme/widgets/qirsh_error_boundary.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // v2 error boundary: a calm placeholder instead of the framework's error
  // box when a widget throws during build (debug keeps the red screen).
  if (!kDebugMode) ErrorWidget.builder = qirshErrorWidget;
  // The bundled fonts' OFL notices. Registered here rather than lazily so the
  // obligation is discharged on every launch path, including the one that skips
  // Sentry. The generator is lazy internally, so this costs nothing until the
  // licence page is actually opened.
  registerBundledFontLicenses();
  // MALI-039 — redact + bound every diagnostic line (all call sites, plugins,
  // future code) before it reaches the platform log, in debug and release.
  Diag.installRedactingSink();
  FlutterDiagnostics.install();
  unawaited(getApplicationSupportDirectory()
      .then(AppDiagnostics.attach)
      .catchError((Object _) {}));
  var lastSessionStatus = AppSession.instance.status;
  AppSession.instance.addListener(() {
    final next = AppSession.instance.status;
    if (next == lastSessionStatus) return;
    lastSessionStatus = next;
    AppDiagnostics.record(AppOperation.session, switch (next) {
      SessionStatus.authenticated => AppEventState.confirmed,
      SessionStatus.needsOnboarding => AppEventState.pending,
      SessionStatus.sessionExpired => AppEventState.blocked,
      SessionStatus.unknown => AppEventState.started,
    });
  });
  // Astra H2.5: Sentry is NOT initialised here. It is started (and closed again)
  // by SentryLifecycle only while the egress gate permits and diagnostics
  // consent is open — never before bootstrap resolved the gate, never while
  // Cloud is OFF. `attach` only wires the listeners.
  if (SentryConfig.isConfigured) SentryLifecycle.attach();
  // One cached channel call: lets explicit native hosts (sheets, dialogs,
  // toasts, nav) use Apple's real Liquid Glass on iOS 26+.
  unawaited(NativeGlassSupport.probe());
  runApp(const StartupApp());
}

/// Cold-start background capture drain. Run by a HEADLESS engine that the
/// Android worker (`CaptureDrainWorker`) or the iOS BGTask handler
/// (`CaptureBackgroundDrain`) starts when the OS scheduler fires and no live
/// engine exists (process killed, after a reboot, iOS background launch). It
/// shows nothing: it registers this engine as a one-run drain host and tells
/// native it is ready; native then asks it to run ONE drain
/// (`runBackgroundDrain`) and destroys the engine once it answered. See
/// [HeadlessCaptureDrain] for what runs and what never does.
@pragma('vm:entry-point')
Future<void> captureBackgroundMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  Diag.installRedactingSink();
  // Sentry opens only per diagnostics consent (resolved during bootstrap).
  if (SentryConfig.isConfigured) SentryLifecycle.attach();
  final drain = HeadlessCaptureDrain();
  final journal = getApplicationSupportDirectory()
      .then((directory) => AppDiagnostics.attach(directory, background: true))
      .catchError((Object _) {});
  NativeCaptureBridge.setBackgroundDrainHandler(
    () async {
      try {
        return (await AppDiagnostics.run(AppOperation.capture, drain.run)).name;
      } finally {
        // Diagnostics must never consume the background worker's deadline.
        await journal.timeout(const Duration(milliseconds: 500), onTimeout: () {});
        await AppDiagnostics.flush().timeout(const Duration(milliseconds: 500), onTimeout: () {});
      }
    },
    cancel: drain.cancel,
  );
  await NativeCaptureBridge.setBackgroundDrainReady(true);
}

/// Root widget for the first frame. Renders [StartupLoadingScreen] while
/// [BootstrapRunner] performs real async initialization (Supabase, session
/// restore, local DB, seed data, feature flags, capture registration), then
/// swaps itself out for the real [MoneyApp] in the same widget tree. Bootstrap
/// starts after the loading screen's first frame so fast/synchronously
/// completing startup work cannot replace it before the spinner is painted.
/// Nothing here is a fixed/minimum-duration splash; the loading screen is
/// removed the instant bootstrap actually finishes.
class StartupApp extends StatefulWidget {
  const StartupApp(
      {super.key,
      this.runner,
      this.externalOverrides = const [],
      this.externalObservers = const []});

  /// Injectable for lifecycle tests. Production always uses a fresh runner.
  final BootstrapRunner? runner;

  /// External service overrides for real startup lifecycle tests.
  @visibleForTesting
  final List<Override> externalOverrides;

  /// Test-only observers (e.g. to record which providers a scope ever builds).
  @visibleForTesting
  final List<ProviderObserver> externalObservers;

  /// Android: the app only runs once the user's storage is unlocked, so a
  /// deferral there is a session-storage failure a retry may fix, never "wait
  /// for first unlock". One that persists this many times in a row ends on the
  /// retryable error screen instead of an endless loading screen. iOS keeps
  /// waiting (ASR §6.7).
  static const int maxAndroidDeferrals = 5;

  @override
  State<StartupApp> createState() => _StartupAppState();
}

class _StartupAppState extends State<StartupApp> {
  late final BootstrapRunner _runner;
  AccountScopeHost? _accountScope;
  Object? _error;
  bool _bootstrapping = false;
  InstallPresentationStore? _installPresentation;

  /// ASR §6.7: while auth is deferred (protected data locked) the loading
  /// screen stays up and bootstrap re-runs when protected data becomes
  /// available, on the next foreground, or after a short backoff.
  Timer? _deferredRetry;
  StreamSubscription<void>? _deferredAvailable;

  /// Consecutive [BootstrapAuthDeferred] results (see
  /// [StartupApp.maxAndroidDeferrals]).
  int _consecutiveDeferrals = 0;
  AppLifecycleListener? _deferredResume;

  @override
  void initState() {
    super.initState();
    _runner = widget.runner ?? BootstrapRunner();
    AppSession.instance.addListener(_onStartupSessionChanged);
    AutomaticSessionRecovery.recoveryTimedOut.addListener(_onAccountScopeChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _attempt();
    });
  }

  void _attempt() {
    _clearDeferredRetry();
    setState(() => _error = null);
    // A run still in flight (one that timed out keeps going) is being awaited:
    // joined, never started a second time.
    if (_bootstrapping) return;
    unawaited(_runBootstrap());
  }

  Future<void> _resetDatabaseAndRetry() async {
    await _runner.resetDatabaseAndRetry();
    _attempt();
  }

  /// A switch of account (sign-in of another uid, sign-out, removal) withdraws
  /// the published scope and later publishes a new one: rebuild so every
  /// provider built on the old database is disposed with it.
  void _onAccountScopeChanged() {
    if (mounted) setState(() {});
  }

  void _onStartupSessionChanged() {
    if (_error is BootstrapSessionRefreshPending &&
        AppSession.instance.status != SessionStatus.sessionExpired) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _error is BootstrapSessionRefreshPending) _attempt();
      });
      WidgetsBinding.instance.ensureVisualUpdate();
    }
  }

  @override
  void dispose() {
    _accountScope?.removeListener(_onAccountScopeChanged);
    AppSession.instance.removeListener(_onStartupSessionChanged);
    AutomaticSessionRecovery.recoveryTimedOut.removeListener(_onAccountScopeChanged);
    _clearDeferredRetry();
    super.dispose();
  }

  void _clearDeferredRetry() {
    _deferredRetry?.cancel();
    _deferredRetry = null;
    _deferredAvailable?.cancel();
    _deferredAvailable = null;
    _deferredResume?.dispose();
    _deferredResume = null;
  }

  /// [backoff] false: no timer, only protected data becoming available or the
  /// next foreground (a stored error is never retried in a foreground loop).
  void _scheduleDeferredRetry({bool backoff = true}) {
    _clearDeferredRetry();
    void retry() {
      _clearDeferredRetry();
      if (mounted) _attempt();
    }

    if (backoff) _deferredRetry = Timer(const Duration(seconds: 3), retry);
    _deferredAvailable =
        _runner.protectedDataAvailableEvents?.listen((_) => retry());
    _deferredResume = AppLifecycleListener(onResume: retry);
  }

  Future<void> _runBootstrap() async {
    _bootstrapping = true;
    try {
      if (widget.runner == null && _installPresentation == null) {
        final support = await getApplicationSupportDirectory();
        final presentation = InstallPresentationStore(
            File('${support.path}/qirsh_install_presentation_v1.json'));
        await presentation.prepare(
          hasExistingData: () => BootstrapRunner.localPresentationDataPresent(support.path),
          resetPresentation: () async {
            await AppSession.instance.resetInstallPresentation();
            await LockPromptLanguage.set('en');
          },
        );
        AppSession.instance.configureInstallPresentation(presentation);
        _installPresentation = presentation;
      }
      // A timed-out run keeps going (the runner is single-flight): show the
      // timeout and keep waiting on that same run, so its late success still
      // proceeds without a tap.
      while (true) {
        try {
          await _runner.run();
          break;
        } on BootstrapTimeoutException catch (timedOut) {
          if (!mounted) return;
          setState(() => _error = timedOut);
        }
      }
      _consecutiveDeferrals = 0;
      if (widget.runner == null) await debugQaLocalIdentity();
      if (!mounted) return;
      final host = _runner.accountScope;
      if (!identical(host, _accountScope)) {
        _accountScope?.removeListener(_onAccountScopeChanged);
        host.addListener(_onAccountScopeChanged);
      }
      setState(() {
        _accountScope = host;
        _error = null; // a timeout shown while the run was still going
      });
    } catch (error) {
      if (!mounted) return;
      if (error is BootstrapAuthDeferred &&
          defaultTargetPlatform == TargetPlatform.android &&
          ++_consecutiveDeferrals >= StartupApp.maxAndroidDeferrals) {
        _consecutiveDeferrals = 0;
        _scheduleDeferredRetry(backoff: false);
        setState(() => _error = error);
        return;
      }
      if (error is BootstrapAuthDeferred ||
          error is BootstrapHeadlessDrainActive) {
        // Not a failure: nothing was initialized or published. Keep loading.
        // (A headless capture drain is finishing its current item and will
        // release the coordinator; the retry finds it gone.)
        _scheduleDeferredRetry();
        return;
      }
      setState(() => _error = error);
      // Not proven permanent: retried on the next foreground or unlock.
      if (error is! BootstrapDatabaseUnreadable) {
        _scheduleDeferredRetry(backoff: false);
      }
    } finally {
      _bootstrapping = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    // While an account switch is in flight the host has withdrawn the previous
    // scope and not yet published the next: the loading screen below shows.
    final host = _accountScope;
    final scope = host?.current;
    if (scope != null) {
      return ProviderScope(
        // A new generation is a new database and therefore a new provider
        // graph: nothing built for the previous account survives the switch.
        key: ValueKey(scope.generation),
        observers: [
          const DiagnosticProviderObserver(),
          ...widget.externalObservers
        ],
        overrides: [
          ...widget.externalOverrides,
          if (scope.isLocalRead) ...localReadProviderOverrides(scope),
          ...accountScopeProviderOverrides(scope, host!),
        ],
        child: const MoneyApp(),
      );
    }

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      locale: Locale(LockPromptLanguage.initialSettingsLanguage),
      // Loading uses the same language-independent branded view as MoneyApp.
      // Retry/error copy uses the saved language mirror once bootstrap reads it.
      supportedLocales: AppL10n.supportedLocales,
      localizationsDelegates: const [
        ...AppL10n.localizationsDelegates,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      // Only a positively unreadable database (classified by the runner) is
      // routed to the destructive reset flow; a timeout, busy/locked database,
      // keychain read error or refusal is the retry screen.
      home: AutomaticSessionRecovery.recoveryTimedOut.value
          ? StartupLoadingScreen(
              error: const BootstrapTimeoutException('session_recovery'),
              lastStep: 'session_recovery',
              onRetry: () => AutomaticSessionRecovery.active?.trigger(),
            )
          : _error is BootstrapCoordinatorUnavailable
          // C1: fail closed. No database is involved in this screen and nothing
          // behind it can open; Retry re-runs bootstrap from the start.
          ? _CoordinatorUnavailableView(onRetry: _attempt)
          : _error is BootstrapDatabaseUnreadable
          ? _DatabaseRecoveryView(onReset: _resetDatabaseAndRetry)
          : StartupLoadingScreen(
              updatingData: host?.swapInProgress ?? false,
              error: _error,
              lastStep: _runner.lastStep,
              onRetry: _attempt,
            ),
    );
  }
}

/// C1: the database-access coordinator could not be created or proven. Shown
/// before any persistent replica is opened; offers only Retry (never a reset,
/// never an offline fallback).
class _CoordinatorUnavailableView extends StatelessWidget {
  const _CoordinatorUnavailableView({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const ValueKey('startup-coordinator-unavailable'),
      backgroundColor: Colors.black,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(AppLucideIcons.alertCircle,
                  color: Colors.white70, size: 64),
              const SizedBox(height: 16),
              Text(
                context.l10n.startupCoordinatorTitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              Text(
                context.l10n.startupCoordinatorBody,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, height: 1.5),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const ValueKey('startup-coordinator-retry'),
                  onPressed: onRetry,
                  child: Text(context.l10n.startupCoordinatorRetry),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shown only for [BootstrapDatabaseUnreadable] (the key was read and the file
/// is not a database / corrupt) — lets the user explicitly reset their data,
/// behind a confirmation, rather than being stuck on a generic retry that would
/// just fail identically.
class _DatabaseRecoveryView extends StatefulWidget {
  const _DatabaseRecoveryView({required this.onReset});

  final Future<void> Function() onReset;

  @override
  State<_DatabaseRecoveryView> createState() => _DatabaseRecoveryViewState();
}

class _DatabaseRecoveryViewState extends State<_DatabaseRecoveryView> {
  bool _resetting = false;

  Future<void> _reset() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.dbResetConfirmTitle),
        content: Text(context.l10n.dbResetConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(context.l10n.commonCancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(
                foregroundColor: const Color(0xFFDC2626)),
            child: Text(context.l10n.dbResetConfirmAction),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _resetting = true);
    try {
      await widget.onReset();
    } catch (_) {
      if (mounted) setState(() => _resetting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Direction follows the resolved locale — this view is now localized, and
    // a forced RTL would mirror an English layout.
    return Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(AppLucideIcons.alertCircle,
                  color: Colors.white70, size: 64),
              const SizedBox(height: 16),
              Text(
                context.l10n.dbRecoveryTitle,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              Text(
                context.l10n.dbRecoveryBody,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, height: 1.5),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _resetting ? null : _reset,
                  // الشاشة دي خلفيتها سودا صريحة تحت ثيم فاتح — زر ink
                  // الفاتح (أسود) هيختفي عليها، فنقلب الألوان يدويًا.
                  //
                  // DESTRUCTIVE, and styled as such. This button deletes the
                  // user's entire local financial history, and it rendered
                  // white-on-black: the neutral, default affordance, on the
                  // only control this screen has. The prototype's
                  // SHELL-DATABASE-RECOVERY frame draws it red, and the rest
                  // of the app already reserves red for deletion.
                  //
                  // The colour is a literal because this view runs BEFORE the
                  // database opens, which is before the theme extension that
                  // carries `danger` is available; it is the same
                  // 0xFFDC2626 that token holds.
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFDC2626),
                    foregroundColor: Colors.white,
                  ),
                  child: _resetting
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : Text(context.l10n.dbRecoveryReset),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
