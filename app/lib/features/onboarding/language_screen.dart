import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/di/app_providers.dart';
import '../../core/i18n/locale_provider.dart';
import '../../core/security/lock_prompt_language.dart';
import '../../core/session/app_session.dart';
import '../../core/theme/app_assets.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/widgets/app_toast.dart';
import '../../core/utils/l10n_ext.dart';
import '../settings/settings_providers.dart';
import 'widgets/qirsh_blue.dart';

/// First interactive screen; completion is local to this installation.
class OnboardingLanguageScreen extends ConsumerStatefulWidget {
  const OnboardingLanguageScreen({super.key});
  @override
  ConsumerState<OnboardingLanguageScreen> createState() => _LanguageState();
}

class _LanguageState extends ConsumerState<OnboardingLanguageScreen> {
  // Nothing is preselected (owner decision 3.6): Continue stays disabled
  // until the user picks a language explicitly.
  String? _selected;
  bool _saving = false;
  Future<void> _continue() async {
    final selected = _selected;
    if (_saving || selected == null) return;
    setState(() => _saving = true);
    try {
      try {
        await ref.read(saveLanguageUseCaseProvider).call(selected);
        ref.invalidate(userSettingsProvider);
      } catch (_) {
        // Signed-out settings may be read-only. This device mirror seeds the
        // account's settings after sign-in; it grants no account authority.
        await LockPromptLanguage.set(selected);
      }
      if (!mounted) return;
      ref.read(preSignInLanguageProvider.notifier).state = selected;
      await AppSession.instance.markOnboardingLanguageChosen();
      if (mounted) context.go('/welcome');
    } catch (_) {
      if (mounted) AppToast.showError(context, context.l10n.setupSaveFailed);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppBrandBlue.brand,
        body: DecoratedBox(
          // The prototype's language screen: a lit Qirsh-blue field, brightest
          // at the top centre.
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment.topCenter,
              radius: 1.25,
              colors: [Color(0xFF1D5BF0), Color(0xFF0B3BC6), AppBrandBlue.brand],
              stops: [0, .42, 1],
            ),
          ),
          child: SafeArea(
          child: Center(
              child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                          child: DecoratedBox(
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                                color: Color(0x73001050),
                                blurRadius: 28,
                                offset: Offset(0, 12)),
                          ],
                        ),
                        child:
                            Image.asset(AppAssets.qirshLogoFull, width: 96),
                      )),
                      const SizedBox(height: 36),
                      qirshRise(
                          context,
                          Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(l.languageFirstTitle,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 30,
                                        fontWeight: FontWeight.w800)),
                                const SizedBox(height: 12),
                                Text(l.languageFirstBody,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                        color: Colors.white
                                            .withValues(alpha: .76),
                                        fontSize: 16,
                                        height: 1.6)),
                              ]),
                          delay: 600.ms),
                      const SizedBox(height: 32),
                      qirshRise(context, _language('en', 'English', 'EN'),
                          delay: 800.ms),
                      const SizedBox(height: 12),
                      qirshRise(context, _language('ar', 'العربية', 'ع'),
                          delay: 900.ms),
                      const SizedBox(height: 32),
                      qirshRise(context, FilledButton(
                          key: const ValueKey('language-first-continue'),
                          onPressed:
                              _saving || _selected == null ? null : _continue,
                          style: FilledButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: AppBrandBlue.brand,
                              disabledBackgroundColor:
                                  Colors.white.withValues(alpha: .24),
                              disabledForegroundColor: Colors.white70,
                              minimumSize: const Size.fromHeight(54),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(18))),
                          child: Text(l.storyContinueCta)),
                          delay: 1000.ms),
                    ])),
          )),
        ),
        ),
      ),
    );
  }

  Widget _language(String code, String label, String short) {
    final selected = _selected == code;
    final color = selected ? AppBrandBlue.brand : Colors.white;
    return Semantics(
        selected: selected,
        button: true,
        child: Material(
          color: selected ? Colors.white : Colors.white.withValues(alpha: .10),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: selected
                  ? BorderSide.none
                  : BorderSide(color: Colors.white.withValues(alpha: .14))),
          child: InkWell(
            key: ValueKey('language-first-$code'),
            borderRadius: BorderRadius.circular(20),
            onTap: _saving
                ? null
                : () {
                    setState(() => _selected = code);
                    ref.read(preSignInLanguageProvider.notifier).state = code;
                  },
            child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 64),
                child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                child: Row(children: [
                  SizedBox.square(
                    dimension: 32,
                    child: Center(
                      child: Text(short,
                          style: TextStyle(
                              color: color,
                              fontSize: 18,
                              fontWeight: FontWeight.w700)),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                      child: Text(label,
                          style: TextStyle(
                              color: color,
                              fontSize: 20,
                              fontWeight: FontWeight.w700))),
                  Icon(
                      selected
                          ? Icons.check_circle_rounded
                          : Icons.circle_outlined,
                      size: 26,
                      color: selected
                          ? AppBrandBlue.brand
                          : Colors.white.withValues(alpha: .6)),
                ])),
            ),
          ),
        ));
  }
}
