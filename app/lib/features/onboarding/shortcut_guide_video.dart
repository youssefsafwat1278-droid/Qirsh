import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../core/theme/app_typography.dart';
import '../../core/utils/app_lucide_icons.dart';
import '../../core/utils/l10n_ext.dart';
import 'widgets/qirsh_blue.dart';

/// The silent "set up the Shortcut" walkthrough, bundled with the app (Arabic
/// and English). Nothing is loaded until the person taps play.
class ShortcutGuideVideo extends StatefulWidget {
  const ShortcutGuideVideo({super.key});

  static String assetFor(String languageCode) => languageCode == 'ar'
      ? 'assets/shortcut_guide/qirsh_shortcut_setup_ar.mp4'
      : 'assets/shortcut_guide/qirsh_shortcut_setup_en.mp4';

  @override
  State<ShortcutGuideVideo> createState() => _ShortcutGuideVideoState();
}

class _ShortcutGuideVideoState extends State<ShortcutGuideVideo> {
  VideoPlayerController? _controller;
  bool _loading = false;
  bool _failed = false;

  Future<void> _start() async {
    if (_loading || _controller != null) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    final controller = VideoPlayerController.asset(ShortcutGuideVideo.assetFor(
        Localizations.localeOf(context).languageCode));
    try {
      await controller.initialize();
      await controller.setVolume(0);
      await controller.setLooping(true);
      if (!mounted) {
        await controller.dispose();
        return;
      }
      controller.addListener(_onTick);
      setState(() {
        _controller = controller;
        _loading = false;
      });
      await controller.play();
    } catch (_) {
      await controller.dispose();
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  void _onTick() {
    if (mounted) setState(() {});
  }

  Future<void> _toggle() async {
    final controller = _controller;
    if (controller == null) return;
    if (controller.value.isPlaying) {
      await controller.pause();
    } else {
      await controller.play();
    }
  }

  @override
  void dispose() {
    _controller?.removeListener(_onTick);
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = QirshMist.of(context);
    final controller = _controller;
    final Widget media;
    if (controller == null) {
      // The prototype's video box: a lit Qirsh-blue frame with a glass play
      // disc. Nothing loads until it is tapped.
      media = Semantics(
        button: true,
        label: context.l10n.shortcutVideoTitle,
        child: InkWell(
          key: const Key('shortcutVideoPlay'),
          borderRadius: BorderRadius.circular(14),
          onTap: _loading ? null : _start,
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF1F5CF0), Color(0xFF0A2F9E)],
                ),
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  gradient: const RadialGradient(
                    center: Alignment.bottomCenter,
                    radius: .9,
                    colors: [Color(0x668FB0FF), Color(0x008FB0FF)],
                  ),
                ),
                child: Center(
                  child: Container(
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: .2),
                      border: Border.all(
                          color: Colors.white.withValues(alpha: .4)),
                    ),
                    child: _loading
                        ? const Padding(
                            padding: EdgeInsets.all(18),
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : Icon(
                            _failed
                                ? AppLucideIcons.alertCircle
                                : Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 30),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    } else {
      media = ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: GestureDetector(
          key: const Key('shortcutVideoSurface'),
          onTap: _toggle,
          child: Stack(alignment: Alignment.center, children: [
            AspectRatio(
              aspectRatio: controller.value.aspectRatio,
              child: VideoPlayer(controller),
            ),
            if (!controller.value.isPlaying)
              const Icon(AppLucideIcons.playCircle,
                  color: Colors.white, size: 64),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: VideoProgressIndicator(controller, allowScrubbing: true),
            ),
          ]),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: m.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(context.l10n.shortcutVideoTitle,
              style: AppTypography.custom(
                  size: 15.5,
                  weight: FontWeight.w800,
                  height: 1.3,
                  color: m.ink)),
          const SizedBox(height: 2),
          Text(context.l10n.shortcutVideoSubtitle,
              style: AppTypography.footnote(m.inkSoft)),
          const SizedBox(height: 12),
          media,
        ],
      ),
    );
  }
}
