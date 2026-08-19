import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/errors/app_exception.dart';
import '../../core/providers.dart';
import '../../models/application.dart';
import '../../models/job.dart';
import '../../routing/route_paths.dart';
import '../../widgets/buttons/app_primary_button.dart';
import '../../widgets/feedback/celebration_overlay.dart';
import '../worker/worker_profile_status_controller.dart';
import 'apply_controller.dart';
import 'my_applications_controller.dart';

/// The Worker action at the bottom of Job Details (Task 17 Steps 5-9,
/// 14, 17) - a single widget that derives which of the real,
/// backend-grounded states applies, in priority order, and renders
/// exactly one button (never invents a status not backed by real data):
///
/// 1. Job not open (`JobStatus.open` - docs/job-lifecycle.md) -> disabled
///    "Applications closed".
/// 2. Not signed in -> enabled "Apply"; tapping redirects to sign-in with
///    `?redirect=` back to this exact job (Step 6) - never a login
///    prompt shown inline, the router's existing sign-in screen handles
///    it, reusing `docs/flutter-authentication.md`'s established flow.
/// 3. Signed in, no Worker profile yet (`WorkerProfileStatus` -
///    Task 16) -> enabled "Set up worker profile to apply"; tapping goes
///    to `/worker/profile` instead of submitting (Step 7: "Do NOT simply
///    submit... wait for an authorization error" - checked client-side
///    first, with the backend's own `403` remaining the final authority
///    if this check itself is wrong or stale).
/// 4. Signed in, has a Worker profile, already has ANY application for
///    this job (any status - see `MyApplicationsController`'s doc
///    comment: the backend's own duplicate check doesn't care about
///    status either, withdrawn included) -> disabled, labeled with the
///    real status ("Applied" / "Accepted" / "Rejected" / "Withdrawn").
/// 5. Otherwise -> enabled "Apply"; tapping submits
///    (`ApplyController.apply`).
///
/// Submission in progress -> always disabled, spinner, regardless of the
/// above (Step 17: prevent repeated submissions).
class ApplyButton extends ConsumerWidget {
  const ApplyButton({super.key, required this.job});

  final Job job;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final applyState = ref.watch(applyControllerProvider);
    final authState = ref.watch(authStateProvider);

    if (applyState.isLoading) {
      return const AppPrimaryButton(label: 'Applying...', isLoading: true, onPressed: null);
    }

    if (!job.isOpen) {
      return const AppPrimaryButton(label: 'Applications closed', onPressed: null);
    }

    if (!authState.isAuthenticated) {
      return AppPrimaryButton(
        label: 'Apply for this job',
        onPressed: () {
          final target = RoutePaths.jobDetailPath(job.jobId);
          context.go('${RoutePaths.signIn}?redirect=${Uri.encodeComponent(target)}');
        },
      );
    }

    final workerStatus = ref.watch(workerProfileStatusProvider);
    return workerStatus.when(
      loading: () => const AppPrimaryButton(label: 'Apply for this job', isLoading: true, onPressed: null),
      error: (_, _) => _applyOrExisting(context, ref, job),
      data: (status) => switch (status) {
        WorkerProfileMissing() => AppPrimaryButton(
          label: 'Set up worker profile to apply',
          // "Return to Job" (Step 14) once profile setup exists - see
          // app_router.dart's `workerProfile` route for the other half
          // of this plumbing.
          onPressed: () {
            final target = RoutePaths.jobDetailPath(job.jobId);
            context.go('${RoutePaths.workerProfile}?redirect=${Uri.encodeComponent(target)}');
          },
        ),
        WorkerProfileFound() => _applyOrExisting(context, ref, job),
        WorkerProfileLoading() => const AppPrimaryButton(label: 'Apply for this job', isLoading: true, onPressed: null),
        WorkerProfileError() => _applyOrExisting(context, ref, job),
      },
    );
  }

  /// Has a Worker profile (or its status couldn't be confirmed - the
  /// backend remains the final authority either way, per Step 7) - decide
  /// between "Apply" and "already applied" using real application data.
  Widget _applyOrExisting(BuildContext context, WidgetRef ref, Job job) {
    final applicationsState = ref.watch(myApplicationsProvider);

    return applicationsState.when(
      loading: () => const AppPrimaryButton(label: 'Apply for this job', isLoading: true, onPressed: null),
      error: (_, _) => _ApplySubmitButton(job: job), // couldn't check - let the backend's own 409 be authoritative
      data: (applications) {
        Application? existing;
        for (final application in applications) {
          if (application.jobId == job.jobId) {
            existing = application;
            break;
          }
        }
        if (existing != null) {
          return AppPrimaryButton(label: _labelFor(existing.status), onPressed: null);
        }
        return _ApplySubmitButton(job: job);
      },
    );
  }

  String _labelFor(String status) {
    return switch (status) {
      ApplicationStatus.pending => 'Applied',
      ApplicationStatus.accepted => 'Application accepted',
      ApplicationStatus.rejected => 'Application not accepted',
      ApplicationStatus.withdrawn => 'Application withdrawn',
      _ => 'Applied', // any future backend-added status - still "you can't apply again", never a blank label
    };
  }
}

/// The actual "submit" button - only reached once every prior check
/// allows it. Submits via [ApplyController], shows a friendly message on
/// success or on a duplicate/other error (Step 9), and never fabricates a
/// local "application submitted" state if the backend call fails
/// (Step 10).
class _ApplySubmitButton extends ConsumerWidget {
  const _ApplySubmitButton({required this.job});

  final Job job;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppPrimaryButton(
      label: 'Apply for this job',
      onPressed: () async {
        await ref.read(applyControllerProvider.notifier).apply(job.jobId);
        if (!context.mounted) return;

        final result = ref.read(applyControllerProvider);
        if (result.hasError) {
          final error = result.error;
          ref.read(applyControllerProvider.notifier).reset();

          // Step 16: "For 401: redirect to authentication where
          // appropriate" - a submission-time 401 means the backend
          // rejected the token even though Firebase's LOCAL client state
          // still says signed in (rare - `AuthInterceptor` always fetches
          // a freshly-refreshed token first - but possible, e.g. a
          // disabled/revoked account). Signing out locally first is
          // required, not optional: `app_router.dart`'s redirect logic
          // bounces any signed-in user straight back off `/sign-in`, so
          // navigating there without first correcting the client's own
          // stale "signed in" state would silently do nothing.
          if (error is UnauthorizedException) {
            await ref.read(authRepositoryProvider).signOut();
            if (!context.mounted) return;
            final target = RoutePaths.jobDetailPath(job.jobId);
            context.go('${RoutePaths.signIn}?redirect=${Uri.encodeComponent(target)}');
            return;
          }

          final message = error is AppException ? error.message : 'Something went wrong. Please try again.';
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
          return;
        }

        // Only reached after the backend has actually confirmed the
        // application (never shown speculatively before `apply()`
        // resolves) - the same real `JobMatch` row `ApplicantsScreen`
        // reads on the business side, so this celebration always matches
        // something that's genuinely now visible to the job's poster too.
        // Captured now, while `context` is still definitely mounted -
        // `myApplicationsProvider`'s refresh (inside `apply()`, above)
        // already scheduled a rebuild that swaps this button out for a
        // disabled "Applied" one once it's processed, and awaiting the
        // overlay below is exactly the kind of yield that lets that
        // rebuild actually run before this closure resumes. A
        // `ScaffoldMessengerState`, unlike `context` itself, stays valid
        // to call after that swap.
        final scaffoldMessenger = ScaffoldMessenger.of(context);

        // Only reached after the backend has actually confirmed the
        // application (never shown speculatively before `apply()`
        // resolves) - the same real `JobMatch` row `ApplicantsScreen`
        // reads on the business side, so this celebration always matches
        // something that's genuinely now visible to the job's poster too.
        await showCelebrationOverlay(context, message: 'Application submitted!');

        scaffoldMessenger.showSnackBar(
          SnackBar(
            content: const Text('Application submitted successfully.'),
            action: SnackBarAction(
              label: 'View My Applications',
              onPressed: () => context.go(RoutePaths.applications),
            ),
            duration: const Duration(seconds: 6),
          ),
        );
      },
    );
  }
}
