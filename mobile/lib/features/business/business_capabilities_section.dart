import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_spacing.dart';
import '../../routing/route_paths.dart';
import '../../widgets/cards/app_card.dart';
import '../dashboard/quick_action_tile.dart';
import 'business_profile_status_controller.dart';

/// Authenticated-Business section of the dashboard - the Business
/// counterpart to `WorkerCapabilitiesSection` (see its doc comment for
/// the full rationale: real backend-driven state, no assumption a
/// signed-in user has a Business profile, errors shown not hidden).
class BusinessCapabilitiesSection extends ConsumerWidget {
  const BusinessCapabilitiesSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(businessProfileStatusProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        status.when(
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: LinearProgressIndicator(),
          ),
          error: (error, _) => _StatusBanner(
            message: "Couldn't check your business profile status. You can still try the options below.",
            onRetry: () => ref.read(businessProfileStatusProvider.notifier).refresh(),
          ),
          data: (businessStatus) => switch (businessStatus) {
            BusinessProfileLoading() => const SizedBox.shrink(),
            BusinessProfileFound(:final business) => Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: Text(
                'Welcome back, ${business.businessName ?? 'there'}',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
            BusinessProfileMissing() => Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: _StatusBanner(
                message: 'Set up your business profile to start posting jobs.',
                actionLabel: 'Set up profile',
                onAction: () => context.push(RoutePaths.businessProfile),
              ),
            ),
            BusinessProfileError() => _StatusBanner(
              message: "Couldn't check your business profile status. You can still try the options below.",
              onRetry: () => ref.read(businessProfileStatusProvider.notifier).refresh(),
            ),
          },
        ),
        Row(
          children: [
            Expanded(
              child: QuickActionTile(
                icon: Icons.storefront_outlined,
                label: 'My business profile',
                onTap: () => context.push(RoutePaths.businessProfile),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            // One dashboard entry point ("My jobs") rather than a separate
            // "Post a job" tile - `MyJobsScreen` itself has the "Create job"
            // action (a `FloatingActionButton`, Task 18 Step 9), so a second
            // dashboard entry pointing at `/business/jobs/create` would just
            // duplicate that, not add a distinct destination.
            Expanded(
              child: QuickActionTile(
                icon: Icons.post_add_outlined,
                label: 'My jobs',
                onTap: () => context.push(RoutePaths.businessJobs),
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
