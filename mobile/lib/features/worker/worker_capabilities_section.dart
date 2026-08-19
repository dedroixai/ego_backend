import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_spacing.dart';
import '../../routing/route_paths.dart';
import '../../widgets/cards/app_card.dart';
import '../dashboard/quick_action_tile.dart';
import 'worker_profile_status_controller.dart';

/// Authenticated-Worker section of the dashboard (Task 16 Step 6) - what
/// it shows depends on REAL backend profile data
/// ([workerProfileStatusProvider]), not an assumption that a signed-in
/// user automatically has a Worker profile:
///
/// - Still loading -> a small inline spinner (never a blank gap).
/// - Has a Worker profile -> real "My Worker Profile"/"My Applications"
///   navigation.
/// - No Worker profile yet -> a distinct "Set up your Worker profile" CTA
///   (Step 7: an appropriate profile/setup flow, not a login prompt -
///   the user IS authenticated, they just haven't created this profile).
/// - An error (including today's backend `501` -
///   docs/mvp-backend-audit.md section 12) -> shown plainly with retry,
///   never hidden (Step 7: "Do NOT simply hide authorization errors") -
///   and the navigation entries are still shown alongside it, since
///   `/worker/profile`/`/applications` are real, reachable routes
///   regardless of whether this status check itself succeeded.
class WorkerCapabilitiesSection extends ConsumerWidget {
  const WorkerCapabilitiesSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(workerProfileStatusProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        status.when(
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: LinearProgressIndicator(),
          ),
          error: (error, _) => _StatusBanner(
            message: "Couldn't check your worker profile status. You can still try the options below.",
            onRetry: () => ref.read(workerProfileStatusProvider.notifier).refresh(),
          ),
          data: (workerStatus) => switch (workerStatus) {
            WorkerProfileLoading() => const SizedBox.shrink(),
            WorkerProfileFound(:final worker) => Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: Text('Welcome back, ${worker.name}', style: Theme.of(context).textTheme.bodyMedium),
            ),
            WorkerProfileMissing() => Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: _StatusBanner(
                message: 'Set up your worker profile to start applying for jobs.',
                actionLabel: 'Set up profile',
                onAction: () => context.push(RoutePaths.workerProfile),
              ),
            ),
            WorkerProfileError() => _StatusBanner(
              message: "Couldn't check your worker profile status. You can still try the options below.",
              onRetry: () => ref.read(workerProfileStatusProvider.notifier).refresh(),
            ),
          },
        ),
        Row(
          children: [
            Expanded(
              child: QuickActionTile(
                icon: Icons.person_outline,
                label: 'My worker profile',
                onTap: () => context.push(RoutePaths.workerProfile),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: QuickActionTile(
                icon: Icons.assignment_outlined,
                label: 'My applications',
                onTap: () => context.push(RoutePaths.applications),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({required this.message, this.actionLabel, this.onAction, this.onRetry});

  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Row(
        children: [
          const Icon(Icons.info_outline, size: 20),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: Text(message, style: Theme.of(context).textTheme.bodySmall)),
          if (onAction != null) TextButton(onPressed: onAction, child: Text(actionLabel!)),
          if (onRetry != null) TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}
