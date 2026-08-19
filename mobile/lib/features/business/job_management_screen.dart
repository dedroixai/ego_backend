import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_spacing.dart';
import '../../core/errors/app_exception.dart';
import '../../core/providers.dart';
import '../../models/job.dart';
import '../../routing/route_paths.dart';
import '../../widgets/buttons/app_primary_button.dart';
import '../../widgets/feedback/error_state.dart';
import '../../widgets/feedback/loading_indicator.dart';
import '../jobs/job_details_controller.dart';
import 'business_profile_status_controller.dart';
import 'job_status_controller.dart';

/// The EXACT lifecycle transitions the backend allows
/// (`JobService._VALID_TRANSITIONS`, backend/app/services/job_service.py -
/// inspected directly per Step 13's "must inspect, not assume" - a naive
/// draft -> open -> closed reading would be wrong here: `open` can ONLY
/// go to `closed`, never back to `draft`, and `closed` is terminal).
const Map<String, List<String>> _validTransitions = {
  JobStatus.draft: [JobStatus.open, JobStatus.closed],
  JobStatus.open: [JobStatus.closed],
  JobStatus.closed: [],
};

const Map<String, String> _transitionLabels = {JobStatus.open: 'Publish (Open)', JobStatus.closed: 'Close job'};

/// `/business/jobs/:jobId` (Task 18 Steps 10, 12, 13) - reuses the same
/// `jobDetailsProvider(jobId)` `JobDetailsScreen` (Task 17) reads, since
/// `GET /api/v1/jobs/{id}` is public and already returns every field this
/// screen needs regardless of status. The one thing that endpoint can't
/// do is prove OWNERSHIP - the router protects `/business/jobs/*` for
/// "signed in", not "signed in as the business that owns job X" (no
/// per-job route guard is possible with a static redirect table). So this
/// screen does the ownership check itself, client-side, by comparing
/// `job.hiringPartyId` against the current business's `userId` (Step 12) -
/// this is a UX guard only, never a security boundary
/// (`app_router.dart`'s doc comment: "the backend is the actual
/// authorization boundary" - a `PATCH` from a non-owner still gets a real
/// `403` from the backend regardless of what this screen shows).
class JobManagementScreen extends ConsumerWidget {
  const JobManagementScreen({super.key, required this.jobId});

  final String jobId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jobAsync = ref.watch(jobDetailsProvider(jobId));
    final businessStatus = ref.watch(businessProfileStatusProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Manage job')),
      body: SafeArea(
        child: jobAsync.when(
          loading: () => const LoadingIndicator(message: 'Loading job...'),
          error: (error, _) => Center(
            child: ErrorState(
              message: error is NotFoundException
                  ? 'This job could not be found.'
                  : error is AppException
                  ? error.message
                  : 'Something went wrong. Please try again.',
              onRetry: () => ref.invalidate(jobDetailsProvider(jobId)),
            ),
          ),
          data: (job) => businessStatus.when(
            loading: () => const LoadingIndicator(),
            error: (error, _) => Center(
              child: ErrorState(
                message: error is AppException ? error.message : 'Could not verify your business profile.',
                onRetry: () => ref.invalidate(businessProfileStatusProvider),
              ),
            ),
            data: (status) {
              final ownerId = switch (status) {
                BusinessProfileFound(:final business) => business.userId,
                _ => null,
              };

              if (ownerId == null) {
                return const Center(
                  child: ErrorState(message: 'A business profile is required to manage jobs.'),
                );
              }

              if (ownerId != job.hiringPartyId) {
                // Step 12: a clean permission message, not just UI-hiding -
                // and no internal detail (no IDs, no "expected X got Y").
                return const Center(
                  child: ErrorState(message: "You don't have permission to manage this job."),
                );
              }

              return _JobManagementView(job: job);
            },
          ),
        ),
      ),
    );
  }
}

class _JobManagementView extends ConsumerWidget {
  const _JobManagementView({required this.job});

  final Job job;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statusState = ref.watch(jobStatusControllerProvider);
    final isUpdating = statusState.isLoading;
    final availableTransitions = _validTransitions[job.status] ?? const [];

    Future<void> transitionTo(String newStatus) async {
      final ok = await ref.read(jobStatusControllerProvider.notifier).updateStatus(job.jobId, newStatus);
      if (!context.mounted) return;
      if (!ok) {
        final error = ref.read(jobStatusControllerProvider).error;
        ref.read(jobStatusControllerProvider.notifier).reset();

        // See `CreateJobScreen._submit`'s identical comment - same rare
        // stale-local-session case `ApplyButton` (Task 17 Step 16) handles.
        if (error is UnauthorizedException) {
          await ref.read(authRepositoryProvider).signOut();
          if (!context.mounted) return;
          final target = RoutePaths.businessJobDetailPath(job.jobId);
          context.go('${RoutePaths.signIn}?redirect=${Uri.encodeComponent(target)}');
          return;
        }

        final message = error is AppException ? error.message : 'Something went wrong. Please try again.';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Job status updated to $newStatus')));
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(job.title, style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: AppSpacing.sm),
          _StatusBadge(status: job.status),
          const SizedBox(height: AppSpacing.md),
          if (job.description != null) Text(job.description!, style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: AppSpacing.md),
          _DetailRow(icon: Icons.location_on_outlined, label: job.location),
          const SizedBox(height: AppSpacing.xs),
          _DetailRow(icon: Icons.payments_outlined, label: '₹${job.budget}'),
          if (job.duration != null) ...[
            const SizedBox(height: AppSpacing.xs),
            _DetailRow(icon: Icons.schedule_outlined, label: job.duration!),
          ],
          const SizedBox(height: AppSpacing.lg),
          OutlinedButton.icon(
            onPressed: isUpdating ? null : () => context.push(RoutePaths.businessJobApplicantsPath(job.jobId)),
            icon: const Icon(Icons.people_outline),
            label: const Text('View applicants'),
          ),
          const SizedBox(height: AppSpacing.sm),
          AppPrimaryButton(
            label: 'Edit job',
            onPressed: isUpdating ? null : () => context.push(RoutePaths.businessJobEditPath(job.jobId)),
          ),
          if (availableTransitions.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            Text('Change status', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            for (final transition in availableTransitions) ...[
              AppPrimaryButton(
                label: _transitionLabels[transition] ?? transition,
                isLoading: isUpdating,
                onPressed: () => transitionTo(transition),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(status, style: const TextStyle(fontWeight: FontWeight.w600)),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: Text(label, style: Theme.of(context).textTheme.bodyMedium)),
      ],
    );
  }
}
