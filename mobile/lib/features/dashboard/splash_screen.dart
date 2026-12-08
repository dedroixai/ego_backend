import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// Screen 01 of the redesign - shown in place of the routed page for the
/// brief window between app launch and Firebase reporting a definitive
/// sign-in state (`AuthStatus.initializing` - `auth_state.dart`), so a
/// returning signed-in user never sees a flash of signed-out content.
/// Wired in `main.dart`'s `InaivuApp` builder (via an `AnimatedSwitcher`),
/// not a route, so it never touches go_router.
///
/// White canvas, app icon, "People work / together." and a thin red
/// progress bar along the bottom. One `AnimationController` drives a
/// short staggered entrance and the progress sweep.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(duration: const Duration(milliseconds: 1400), vsync: this)..forward();

  late final _iconIn = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.0, 0.4, curve: Curves.easeOutBack),
  );
  late final _headlineIn = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.2, 0.6, curve: Curves.easeOutCubic),
  );
  late final _taglineIn = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.4, 0.8, curve: Curves.easeOut),
  );
  late final _progress = CurvedAnimation(parent: _controller, curve: Curves.easeInOutCubic);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _rise(Animation<double> animation, Widget child) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) => Opacity(
        opacity: animation.value.clamp(0.0, 1.0),
        child: Transform.translate(offset: Offset(0, 14 * (1 - animation.value)), child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Matches android/.../values/colors.xml's launch_background and the
      // iOS LaunchScreen storyboard background.
      backgroundColor: AppColors.splashBackground,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(36, 0, 36, 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Spacer(flex: 5),
              ScaleTransition(
                scale: _iconIn,
                alignment: Alignment.bottomLeft,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: SizedBox(
                    width: 96,
                    height: 96,
                    // The source PNG has transparent margin around the
                    // rounded card - scale it up so the card fills the box.
                    child: Transform.scale(
                      scale: 1.2,
                      child: Image.asset('assets/icon/app_icon.png', fit: BoxFit.cover),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 26),
              _rise(
                _headlineIn,
                const Text.rich(
                  TextSpan(
                    text: 'People work\n',
                    children: [
                      TextSpan(
                        text: 'together.',
                        style: TextStyle(color: AppColors.accent),
                      ),
                    ],
                  ),
                  style: TextStyle(
                    fontSize: 42,
                    fontWeight: FontWeight.w900,
                    height: 0.98,
                    letterSpacing: -1.4,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              _rise(
                _taglineIn,
                const Text(
                  'Local jobs and verified workers, same day.',
                  style: TextStyle(fontSize: 15, color: AppColors.textSecondary),
                ),
              ),
              const Spacer(flex: 4),
              AnimatedBuilder(
                animation: _progress,
                builder: (context, _) => ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: 0.15 + 0.85 * _progress.value,
                    minHeight: 4,
                    backgroundColor: AppColors.chip,
                    color: AppColors.accent,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
