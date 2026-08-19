import 'dart:math';

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// A brief animated checkmark + confetti burst, auto-dismissing itself -
/// shown after a genuinely successful action (e.g. a job application that
/// actually reached the backend, never called speculatively before the
/// network call resolves). Purely decorative feedback layered on top of
/// the real confirmation (a `SnackBar`/message), never a replacement for
/// it - the caller still shows its own confirmation after this returns.
Future<void> showCelebrationOverlay(BuildContext context, {String message = 'Success!'}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: message,
    barrierColor: AppColors.primary.withValues(alpha: 0.35),
    transitionDuration: const Duration(milliseconds: 200),
    pageBuilder: (context, _, _) => _CelebrationDialog(message: message),
    transitionBuilder: (context, animation, _, child) => FadeTransition(opacity: animation, child: child),
  );
}

class _CelebrationDialog extends StatefulWidget {
  const _CelebrationDialog({required this.message});

  final String message;

  @override
  State<_CelebrationDialog> createState() => _CelebrationDialogState();
}

class _CelebrationDialogState extends State<_CelebrationDialog> with SingleTickerProviderStateMixin {
  // The whole shown-then-gone lifetime lives on one AnimationController -
  // deliberately not a separate `Future.delayed` for the auto-dismiss.
  // `pumpAndSettle()` (used throughout this app's widget tests) settles
  // once no more FRAMES are scheduled; a bare `Timer`/`Future.delayed`
  // isn't tied to frame scheduling, so `pumpAndSettle` was returning as
  // soon as the checkmark's own animation finished, well before that
  // timer fired - a real bug, found by the apply-flow tests hanging on a
  // still-open dialog. Ticking this same controller through to
  // `AnimationStatus.completed` keeps frames scheduled for the entire
  // visible duration, so `pumpAndSettle` genuinely waits for it.
  late final AnimationController _controller;
  late final List<_Confetto> _confetti;

  // The burst (checkmark scale-in + confetti) plays over the first 40%
  // of the controller's duration, then holds at fully-grown for the
  // remainder before the controller completes and this auto-pops.
  static const _burst = Interval(0.0, 0.4, curve: Curves.linear);

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) Navigator.of(context).maybePop();
      })
      ..forward();

    final random = Random();
    const colors = [AppColors.accent, AppColors.orange, AppColors.success, AppColors.navy];
    _confetti = List.generate(14, (i) {
      final angle = (i / 14) * 2 * pi + random.nextDouble() * 0.3;
      return _Confetto(angle: angle, distance: 60 + random.nextDouble() * 40, color: colors[i % colors.length]);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Material(
        color: Colors.transparent,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final t = _burst.transform(_controller.value).clamp(0.0, 1.0);
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 200,
                  height: 200,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      for (final confetto in _confetti)
                        Transform.translate(
                          offset: Offset(
                            cos(confetto.angle) * confetto.distance * t,
                            sin(confetto.angle) * confetto.distance * t,
                          ),
                          child: Opacity(
                            opacity: (1 - t).clamp(0, 1),
                            child: Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(color: confetto.color, shape: BoxShape.circle),
                            ),
                          ),
                        ),
                      Transform.scale(
                        scale: Curves.elasticOut.transform(t.clamp(0, 1)),
                        child: Container(
                          width: 88,
                          height: 88,
                          decoration: const BoxDecoration(color: AppColors.success, shape: BoxShape.circle),
                          child: const Icon(Icons.check_rounded, color: Colors.white, size: 48),
                        ),
                      ),
                    ],
                  ),
                ),
                Opacity(
                  opacity: t.clamp(0, 1),
                  child: Text(
                    widget.message,
                    style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Confetto {
  const _Confetto({required this.angle, required this.distance, required this.color});

  final double angle;
  final double distance;
  final Color color;
}
