import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_spacing.dart';
import '../../core/theme/app_colors.dart';
import '../../routing/route_paths.dart';
import '../dashboard/app_mode.dart';
import '../dashboard/app_mode_controller.dart';

/// Shown once, only to a brand-new user, right after their first
/// successful sign-in (see `route_paths.dart`'s onboarding block and
/// `SignInScreen._goToDestination`'s "no Worker AND no Business profile
/// yet" detection) - added on explicit product request: "if no account
/// found ask for work or hire."
///
/// Choosing sets [AppMode] to match (so the dashboard/nav the user lands
/// on afterward is already showing the right side - Step 9's UI-only
/// concept, see `AppMode`'s doc comment) and continues into the matching
/// profile-creation form, chaining this flow's next step (KYC) as ITS
/// `redirect` so profile creation lands there next, not back on the
/// dashboard early.
class RoleSelectionScreen extends ConsumerWidget {
  const RoleSelectionScreen({super.key, this.redirectPath});

  /// Where the WHOLE onboarding flow should end up once KYC is also
  /// done - carried through every step's own `redirect` param, never the
  /// direct target of a step in between.
  final String? redirectPath;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kycPath = RoutePaths.kyc + (redirectPath != null ? '?redirect=${Uri.encodeComponent(redirectPath!)}' : '');

    void choose(AppMode mode) {
      ref.read(appModeProvider.notifier).setMode(mode);
      final profilePath = mode.isWorker ? RoutePaths.workerProfile : RoutePaths.businessProfile;
      context.go('$profilePath?redirect=${Uri.encodeComponent(kycPath)}');
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Welcome to Inaivu'), automaticallyImplyLeading: false),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('What brings you here?', style: Theme.of(context).textTheme.headlineMedium),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      "Tell us what you're looking for - you can always switch later.",
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    _RoleCard(
                      icon: Icons.handyman_outlined,
                      title: 'Find work',
                      subtitle: 'Browse jobs and apply as a worker',
                      onTap: () => choose(AppMode.worker),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    _RoleCard(
                      icon: Icons.storefront_outlined,
                      title: 'Hire people',
                      subtitle: 'Post jobs and find workers',
                      onTap: () => choose(AppMode.business),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RoleCard extends StatelessWidget {
  const _RoleCard({required this.icon, required this.title, required this.subtitle, required this.onTap});

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                alignment: Alignment.center,
                decoration: const BoxDecoration(color: AppColors.background, shape: BoxShape.circle),
                child: Icon(icon, size: 28, color: AppColors.accent),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: AppColors.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}
