import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../routing/route_paths.dart';
import '../dashboard/app_mode.dart';
import '../dashboard/app_mode_controller.dart';

/// Screen 02 - "Work today. Hire today." The first routed screen of a
/// signed-out launch. Picking a role sets [AppMode] and drops the user on
/// the public dashboard as a guest (screens 03/04) - no sign-in needed to
/// browse. "Sign in" goes to the phone/OTP flow directly.
class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void choose(AppMode mode) {
      ref.read(appModeProvider.notifier).setMode(mode);
      ref.read(roleChosenProvider.notifier).markChosen();
      context.go(RoutePaths.dashboard);
    }

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Expanded(child: _Hero()),
                  const SizedBox(height: 24),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      'How will you use Inaivu?',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textSecondary),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Column(
                      children: [
                        RoleOptionCard(
                          dark: true,
                          icon: Icons.handyman_outlined,
                          title: 'I want work',
                          subtitle: 'Find daily & monthly jobs nearby',
                          onTap: () => choose(AppMode.worker),
                        ),
                        const SizedBox(height: 12),
                        RoleOptionCard(
                          dark: false,
                          icon: Icons.work_outline_rounded,
                          title: 'I want to hire',
                          subtitle: 'Verified workers in minutes',
                          onTap: () => choose(AppMode.business),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: [
                        const Text('Already have an account? ', style: TextStyle(color: AppColors.textSecondary)),
                        InkWell(
                          onTap: () => context.go(RoutePaths.signIn),
                          child: const Text(
                            'Sign in',
                            style: TextStyle(fontWeight: FontWeight.w800, decoration: TextDecoration.underline),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(34),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.inkSoft, AppColors.inkMuted, AppColors.primary],
          stops: [0.0, 0.5, 1.0],
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // The brand mark (the "i" glyph from the Inaivu logo), bleeding
          // off the top-right corner as a background watermark in place of
          // a stock photo. The asset is pre-processed (see the logo file
          // at the repo root) so its near-black backdrop is fully
          // transparent - only the cream stem and orange dot carry alpha -
          // letting it sit on this gradient without a visible edge.
          Positioned(
            right: -56,
            top: -36,
            child: Opacity(
              opacity: 0.5,
              child: Image.asset('assets/images/brand_mark.png', height: 340, fit: BoxFit.contain),
            ),
          ),
          Positioned(
            left: 24,
            top: 26,
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 38,
                    height: 38,
                    child: Transform.scale(
                      scale: 1.2,
                      child: Image.asset('assets/icon/app_icon.png', fit: BoxFit.cover),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                const Text(
                  'Inaivu',
                  style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),
          const Positioned(
            left: 24,
            right: 24,
            bottom: 26,
            child: Text(
              'Work today.\nHire today.',
              style: TextStyle(
                color: Colors.white,
                fontSize: 36,
                fontWeight: FontWeight.w900,
                height: 1.0,
                letterSpacing: -1.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "I want work" / "I want to hire" card - also used by role selection.
class RoleOptionCard extends StatelessWidget {
  const RoleOptionCard({
    super.key,
    required this.dark,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final bool dark;
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = dark ? Colors.white : AppColors.textPrimary;
    return Material(
      color: dark ? AppColors.primary : AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: dark ? BorderSide.none : const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 20, 14),
          child: Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: dark ? AppColors.accent : AppColors.accentSoft,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(icon, color: dark ? Colors.white : AppColors.accentDeep, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: foreground),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: dark ? Colors.white.withValues(alpha: 0.72) : AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.arrow_forward, color: foreground, size: 22),
            ],
          ),
        ),
      ),
    );
  }
}
