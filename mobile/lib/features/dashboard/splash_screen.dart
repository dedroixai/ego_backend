import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// Shown in place of the routed page for the brief window between app
/// launch and Firebase reporting a definitive sign-in state
/// (`AuthStatus.initializing` - `auth_state.dart`). Without this, a
/// returning signed-in user would see a flash of "signed out" content
/// (the dashboard's sign-in prompt, an empty AppBar location) for the
/// one frame or so before `authStateProvider` resolves - this masks that
/// instead of leaving it to flicker. Wired in `main.dart`'s `EgoApp`
/// builder, not a route, so it never touches go_router.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Matches android/.../values/colors.xml's launch_background and the
      // iOS LaunchScreen storyboard background - keeps this Dart screen a
      // seamless continuation of the native launch screen shown before the
      // Flutter engine draws its first frame, instead of a color flash.
      backgroundColor: AppColors.navy,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'EGO',
              style: TextStyle(
                color: AppColors.background,
                fontSize: 56,
                fontWeight: FontWeight.w900,
                letterSpacing: 6,
                height: 1,
              ),
            ),
            const SizedBox(height: 10),
            Container(width: 36, height: 3, color: AppColors.accent),
            const SizedBox(height: 14),
            Text(
              'HIRE FAST. WORK FAST.',
              style: TextStyle(
                color: AppColors.background.withValues(alpha: 0.65),
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 40),
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.background),
            ),
          ],
        ),
      ),
    );
  }
}
