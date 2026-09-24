import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../routing/route_paths.dart';
import '../dashboard/app_mode.dart';
import '../dashboard/app_mode_controller.dart';
import 'welcome_screen.dart';

/// Shown once to a brand-new user right after their first sign-in, only
/// when they didn't already pick a role on the welcome screen (see
/// `SignInScreen._goToDestination`). Choosing sets [AppMode] and continues
/// into the matching profile setup, chaining KYC as ITS `redirect`.
class RoleSelectionScreen extends ConsumerWidget {
  const RoleSelectionScreen({super.key, this.redirectPath});

  /// Where the WHOLE onboarding flow should end up once KYC is also done.
  final String? redirectPath;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kycPath = RoutePaths.kyc + (redirectPath != null ? '?redirect=${Uri.encodeComponent(redirectPath!)}' : '');

    void choose(AppMode mode) {
      ref.read(appModeProvider.notifier).setMode(mode);
      ref.read(roleChosenProvider.notifier).markChosen();
      final profilePath = mode.isWorker ? RoutePaths.workerProfile : RoutePaths.businessProfile;
      context.go('$profilePath?redirect=${Uri.encodeComponent(kycPath)}');
    }

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('What brings you here?', style: Theme.of(context).textTheme.headlineLarge),
                  const SizedBox(height: 10),
                  Text(
                    'Tell us what you are looking for - you can always switch later.',
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                  const SizedBox(height: 28),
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
          ),
        ),
      ),
    );
  }
}
