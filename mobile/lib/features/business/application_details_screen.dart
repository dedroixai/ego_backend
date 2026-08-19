import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_spacing.dart';
import '../../core/errors/app_exception.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../models/applicant_application.dart';
import '../../models/application.dart';
import '../../routing/route_paths.dart';
import '../../widgets/buttons/app_primary_button.dart';
import '../../widgets/feedback/error_state.dart';
import '../../widgets/feedback/loading_indicator.dart';
import 'application_details_controller.dart';
import 'review_application_controller.dart';

/// `/business/applications/:applicationId` (Task 19 Steps 5-9) -
/// `GET /applications/{id}` via `applicationDetailsProvider`, shared
/// between the applicant worker and the owning business server-side
/// (docs/access-control.md) - this app only ever links here from the
/// Business Applicants list, so a real `403` (e.g. a stale/guessed link
/// to an unrelated application) surfaces as the same clean `ErrorState`
/// every other error does, not a special case.
class ApplicationDetailsScreen extends ConsumerWidget {
  const ApplicationDetailsScreen({super.key, required this.applicationId});

  final String applicationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final applicationAsync = ref.watch(applicationDetailsProvider(applicationId));

    return Scaffold(
      appBar: AppBar(title: const Text('Application')),
      body: SafeArea(
        child: applicationAsync.when(
          loading: () => const LoadingIndicator(message: 'Loading application...'),
          error: (error, _) => Center(
            child: ErrorState(
              message: error is NotFoundException
                  ? 'This application could not be found.'
                  : error is AppException
                  ? error.message
                  : 'Something went wrong. Please try again.',
              onRetry: () => ref.invalidate(applicationDetailsProvider(applicationId)),
            ),
          ),
          data: (applicant) => _ApplicationDetailsView(applicant: applicant),
        ),
      ),
    );
  }
}

class _ApplicationDetailsView extends ConsumerWidget {
  const _ApplicationDetailsView({required this.applicant});

  final ApplicantApplication applicant;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final worker = applicant.worker;
    final application = applicant.application;
    final reviewState = ref.watch(reviewApplicationControllerProvider);
    final isReviewing = reviewState.isLoading;
    final textTheme = Theme.of(context).textTheme;

    Future<void> handleReview(String status) async {
      final label = status == ApplicationStatus.accepted ? 'accept' : 'reject';
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(status == ApplicationStatus.accepted ? 'Accept applicant?' : 'Reject applicant?'),
          content: Text('This will $label ${worker.name}\'s application. This cannot be undone.'),
          actions: [
            TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Cancel')),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(status == ApplicationStatus.accepted ? 'Accept' : 'Reject'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;

      final ok = await ref
          .read(reviewApplicationControllerProvider.notifier)
          .review(applicationId: application.matchId, jobId: application.jobId, status: status);
      if (!context.mounted) return;

      if (!ok) {
        final error = ref.read(reviewApplicationControllerProvider).error;
        ref.read(reviewApplicationControllerProvider.notifier).reset();

        // Same rare stale-local-session case handled identically
        // throughout the Business flow (see `CreateJobScreen._submit`'s
        // comment, Task 18 Step 16).
        if (error is UnauthorizedException) {
          await ref.read(authRepositoryProvider).signOut();
          if (!context.mounted) return;
          final target = RoutePaths.businessApplicationDetailPath(application.matchId);
          context.go('${RoutePaths.signIn}?redirect=${Uri.encodeComponent(target)}');
          return;
        }

        final message = error is AppException ? error.message : 'Something went wrong. Please try again.';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
        return;
      }

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Application ${status == ApplicationStatus.accepted ? 'accepted' : 'rejected'}')));
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(worker.name, style: textTheme.headlineMedium)),
              if (worker.verifiedBadge) const Icon(Icons.verified, color: AppColors.success),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          _StatusBadge(status: application.status),
          const SizedBox(height: AppSpacing.lg),
          if (worker.skills.isNotEmpty) ...[
            Text('Skills', style: textTheme.titleSmall),
            const SizedBox(height: AppSpacing.xs),
            Text(worker.skills.join(', '), style: textTheme.bodyMedium),
            const SizedBox(height: AppSpacing.md),
          ],
          if (worker.availability != null) ...[
            Text('Availability', style: textTheme.titleSmall),
            const SizedBox(height: AppSpacing.xs),
            Text(worker.availability!, style: textTheme.bodyMedium),
            const SizedBox(height: AppSpacing.md),
          ],
          if (worker.rating != null) ...[
            Text('Rating', style: textTheme.titleSmall),
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                const Icon(Icons.star, size: 16, color: AppColors.warning),
                const SizedBox(width: 4),
                Text(worker.rating!, style: textTheme.bodyMedium),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          if (application.status == ApplicationStatus.pending) ...[
            const SizedBox(height: AppSpacing.md),
            AppPrimaryButton(
              label: 'Accept',
              isLoading: isReviewing,
              onPressed: () => handleReview(ApplicationStatus.accepted),
            ),
            const SizedBox(height: AppSpacing.sm),
            OutlinedButton(
              onPressed: isReviewing ? null : () => handleReview(ApplicationStatus.rejected),
              child: const Text('Reject'),
            ),
          ],
          // Chat unlocks once accepted - a real match, not just an
          // application (see MessageService.send_message's docstring on
          // the backend, and the product request this was built for:
          // "if he accepts its a match and a chat option").
          if (application.status == ApplicationStatus.accepted) ...[
            const SizedBox(height: AppSpacing.md),
            AppPrimaryButton(
              label: 'Chat with ${worker.name}',
              onPressed: () => context.push(
                RoutePaths.chatPath(worker.userId, jobId: application.jobId, otherUserName: worker.name),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      ApplicationStatus.accepted => AppColors.success,
      ApplicationStatus.rejected => AppColors.error,
      ApplicationStatus.withdrawn => AppColors.textSecondary,
      _ => AppColors.warning,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999)),
      child: Text(status, style: TextStyle(fontWeight: FontWeight.w600, color: color)),
    );
  }
}
