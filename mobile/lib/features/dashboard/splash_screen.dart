import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// Shown in place of the routed page for the brief window between app
/// launch and Firebase reporting a definitive sign-in state
/// (`AuthStatus.initializing` - `auth_state.dart`). Without this, a
/// returning signed-in user would see a flash of "signed out" content
/// (the dashboard's sign-in prompt, an empty AppBar location) for the
/// one frame or so before `authStateProvider` resolves - this masks that
/// instead of leaving it to flicker. Wired in `main.dart`'s `EgoApp`
/// builder (via an `AnimatedSwitcher`, for a smooth cross-fade into the
/// real app once this resolves), not a route, so it never touches
/// go_router.
///
/// A single `AnimationController` drives a staggered entrance - icon
/// scales/fades in first, then the wordmark slides up under it, then the
/// tagline, then the spinner - rather than everything appearing at once,
/// which is what makes a launch screen read as "designed" instead of
/// "thrown together". Each element's [Interval] overlaps the next
/// slightly so the sequence feels continuous, not like a slideshow.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(duration: const Duration(milliseconds: 1200), vsync: this)..forward();

  late final _iconOpacity = CurvedAnimation(parent: _controller, curve: const Interval(0.0, 0.45, curve: Curves.easeOut));
  late final _iconScale = CurvedAnimation(parent: _controller, curve: const Interval(0.0, 0.55, curve: Curves.easeOutBack));
  late final _wordmarkOpacity = CurvedAnimation(parent: _controller, curve: const Interval(0.30, 0.65, curve: Curves.easeOut));
  late final _wordmarkSlide = CurvedAnimation(parent: _controller, curve: const Interval(0.30, 0.70, curve: Curves.easeOutCubic));
  late final _dividerWidth = CurvedAnimation(parent: _controller, curve: const Interval(0.55, 0.80, curve: Curves.easeOut));
  late final _taglineOpacity = CurvedAnimation(parent: _controller, curve: const Interval(0.65, 0.90, curve: Curves.easeOut));
  late final _spinnerOpacity = CurvedAnimation(parent: _controller, curve: const Interval(0.85, 1.0, curve: Curves.easeOut));

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Matches android/.../values/colors.xml's launch_background and the
      // iOS LaunchScreen storyboard background - keeps this Dart screen a
      // seamless continuation of the native launch screen shown before the
      // Flutter engine draws its first frame, instead of a color flash.
      backgroundColor: AppColors.navy,
      body: Center(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FadeTransition(
                  opacity: _iconOpacity,
                  child: ScaleTransition(
                    scale: _iconScale,
                    child: Image.asset('assets/icon/app_icon.png', width: 88, height: 88),
                  ),
                ),
                const SizedBox(height: 20),
                FadeTransition(
                  opacity: _wordmarkOpacity,
                  child: Transform.translate(
                    offset: Offset(0, 12 * (1 - _wordmarkSlide.value)),
                    child: const Text(
                      'INAIVU',
                      style: TextStyle(
                        color: AppColors.cream,
                        fontSize: 40,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 6,
                        height: 1,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(width: 36 * _dividerWidth.value, child: Container(height: 3, color: AppColors.accent)),
                const SizedBox(height: 14),
                FadeTransition(
                  opacity: _taglineOpacity,
                  child: Text(
                    'PEOPLE WORK TOGETHER',
                    style: TextStyle(
                      color: AppColors.cream.withValues(alpha: 0.65),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 2,
                    ),
                  ),
                ),
                const SizedBox(height: 40),
                FadeTransition(
                  opacity: _spinnerOpacity,
                  child: const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.cream),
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
