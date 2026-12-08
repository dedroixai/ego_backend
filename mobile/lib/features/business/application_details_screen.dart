import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/errors/app_exception.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../models/applicant_application.dart';
import '../../models/application.dart';
import '../../routing/route_paths.dart';
import '../../widgets/buttons/app_primary_button.dart';
import '../../widgets/feedback/error_state.dart';
import '../../widgets/feedback/loading_indicator.dart';
import '../../widgets/inaivu/inaivu_kit.dart';
import '../applications/application_card.dart';
import '../applications/completion_controller.dart';
import '../jobs/job_details_controller.dart';
import 'application_details_controller.dart';
import 'payment_controller.dart';
import 'review_application_controller.dart';

/// Pay for an accepted hire - launches Razorpay Checkout, then confirms
/// with the backend on success. Shown from [_PostAcceptActions] below.
Future<void> _payForHire(BuildContext context, WidgetRef ref, {required String applicationId, required String jobTitle}) async {
  final outcome = await ref
      .read(paymentControllerProvider.notifier)
      .payForHire(applicationId: applicationId, jobTitle: jobTitle);
  if (!context.mounted) return;

  switch (outcome) {
    case PaymentOutcome.success:
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Payment secured')));
    case PaymentOutcome.cancelled:
      ref.read(paymentControllerProvider.notifier).reset();
    case PaymentOutcome.failed:
      final error = ref.read(paymentControllerProvider).error;
      ref.read(paymentControllerProvider.notifier).reset();
      final message = error is AppException ? error.message : 'Payment failed. Please try again.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }
}

/// Confirm a hire's work is complete (either party - see
/// `CompletionController`). Shown from [_PostAcceptActions] below.
Future<void> _confirmCompletion(BuildContext context, WidgetRef ref, String applicationId) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Confirm job complete?'),
      content: const Text('Confirm the work is finished. This cannot be undone.'),
      actions: [
        TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: const Text('Confirm')),
      ],
    ),
  );
  if (confirmed != true) return;

  final ok = await ref.read(completionControllerProvider.notifier).confirm(applicationId);
  if (!context.mounted) return;
  if (!ok) {
    final error = ref.read(completionControllerProvider).error;
    ref.read(completionControllerProvider.notifier).reset();
    final message = error is AppException ? error.message : 'Something went wrong. Please try again.';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    return;
  }
  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Marked complete')));
}

/// Accept ("Hire") or reject an applicant after a confirmation dialog -
/// shared by the applicants list (17) and the worker profile (18). Uses
/// the real `PATCH /applications/{id}` via [ReviewApplicationController].
Future<void> reviewApplicant(
  BuildContext context,
  WidgetRef ref, {
  required ApplicantApplication applicant,
  required String status,
}) async {
  final worker = applicant.worker;
  final application = applicant.application;
  final accepting = status == ApplicationStatus.accepted;
  final firstName = worker.name.split(' ').first;

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(accepting ? 'Hire $firstName?' : 'Reject applicant?'),
      content: Text(
        accepting
            ? '${worker.name} will be told they got the job. This cannot be undone.'
            : "This will reject ${worker.name}'s application. This cannot be undone.",
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: Text(accepting ? 'Hire' : 'Reject')),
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
  ).showSnackBar(SnackBar(content: Text(accepting ? '$firstName hired' : 'Application rejected')));
}

/// Screen 18 - "Worker profile · hire" for one application.
class ApplicationDetailsScreen extends ConsumerWidget {
  const ApplicationDetailsScreen({super.key, required this.applicationId});

  final String applicationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final applicationAsync = ref.watch(applicationDetailsProvider(applicationId));

    return Scaffold(
      body: applicationAsync.when(
        loading: () => const SafeArea(child: LoadingIndicator(message: 'Loading application...')),
        error: (error, _) => SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: BackCircleButton(fallback: () => context.go(RoutePaths.businessJobs)),
              ),
              Expanded(
                child: ErrorState(
                  message: error is NotFoundException
                      ? 'This application could not be found.'
                      : error is AppException
                      ? error.message
                      : 'Something went wrong. Please try again.',
                  onRetry: () => ref.invalidate(applicationDetailsProvider(applicationId)),
                ),
              ),
            ],
          ),
        ),
        data: (applicant) => _WorkerHireView(applicant: applicant),
      ),
    );
  }
}

class _WorkerHireView extends ConsumerWidget {
  const _WorkerHireView({required this.applicant});

  final ApplicantApplication applicant;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final worker = applicant.worker;
    final application = applicant.application;
    final isReviewing = ref.watch(reviewApplicationControllerProvider).isLoading;
    final rating = double.tryParse(worker.rating ?? '');
    final firstName = worker.name.split(' ').first;
    final topInset = MediaQuery.paddingOf(context).top;

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Dark header card.
                Container(
                  padding: EdgeInsets.fromLTRB(22, topInset + 14, 22, 22),
                  decoration: const BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.vertical(bottom: Radius.circular(34)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      BackCircleButton(
                        background: Colors.white.withValues(alpha: 0.12),
                        foreground: Colors.white,
                        fallback: () => context.go(RoutePaths.businessJobs),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          InitialsAvatar(name: worker.name, size: 84, color: AppColors.inkSoft),
                          const SizedBox(width: 18),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  worker.name,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 26,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: -0.5,
                                  ),
                                ),
                                if (worker.skills.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    worker.skills.take(2).join(' · '),
                                    style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 13.5),
                                  ),
                                ],
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    if (worker.verifiedBadge)
                                      const StatusPill(label: 'Verified', tone: PillTone.accent),
                                    applicationStatusPill(application.status),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 18),
                        child: Divider(color: Colors.white24, height: 1),
                      ),
                      Row(
                        children: [
                          _HeaderStat(
                            value: rating != null && rating > 0 ? '${rating.toStringAsFixed(1)}★' : '—',
                            label: 'Rating',
                          ),
                          _HeaderStat(
                            value: '${worker.skills.length}',
                            label: worker.skills.length == 1 ? 'Skill' : 'Skills',
                          ),
                          _HeaderStat(value: _titleCase(worker.availability) ?? '—', label: 'Availability'),
                        ],
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 24, 22, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Skills', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 12),
                      if (worker.skills.isEmpty)
                        Text('No skills listed yet.', style: Theme.of(context).textTheme.bodyMedium)
                      else
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (var i = 0; i < worker.skills.length; i++)
                              StatusPill(
                                label: worker.skills[i],
                                tone: i == 0 ? PillTone.soft : PillTone.neutral,
                                fontSize: 13.5,
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const Divider(height: 1),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
            child: switch (application.status) {
              ApplicationStatus.pending => Row(
                children: [
                  CircleIconButton(
                    icon: Icons.close_rounded,
                    tooltip: 'Reject',
                    size: 58,
                    background: AppColors.background,
                    onTap: isReviewing
                        ? null
                        : () => reviewApplicant(context, ref, applicant: applicant, status: ApplicationStatus.rejected),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: AppPrimaryButton(
                      label: 'Hire $firstName',
                      trailingIcon: Icons.check_rounded,
                      isLoading: isReviewing,
                      onPressed: () =>
                          reviewApplicant(context, ref, applicant: applicant, status: ApplicationStatus.accepted),
                    ),
                  ),
                ],
              ),
              _ when isActiveHire(application.status) => _PostAcceptActions(applicant: applicant),
              _ => AppPrimaryButton(label: 'Not selected', showTrailing: false, onPressed: null),
            },
          ),
        ),
      ],
    );
  }

  static String? _titleCase(String? value) {
    if (value == null || value.isEmpty) return null;
    return value
        .split(RegExp(r'[_\s]+'))
        .where((w) => w.isNotEmpty)
        .map((w) => w[0].toUpperCase() + w.substring(1))
        .join(' ');
  }
}

class _HeaderStat extends StatelessWidget {
  const _HeaderStat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 4),
          Text(label, style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 12)),
        ],
      ),
    );
  }
}

/// Everything shown once an application is hired, covering the whole
/// post-hire lifecycle (`accepted` -> `payment_held` -> `in_progress` ->
/// `completed`) - which action is relevant is driven entirely by the
/// match's real status, never a locally-tracked step.
class _PostAcceptActions extends ConsumerWidget {
  const _PostAcceptActions({required this.applicant});

  final ApplicantApplication applicant;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final application = applicant.application;
    final worker = applicant.worker;
    final applicationId = application.matchId;
    final jobAsync = ref.watch(jobDetailsProvider(application.jobId));
    final jobTitle = jobAsync.value?.title ?? 'this job';

    final chatButton = CircleIconButton(
      icon: Icons.chat_bubble_outline_rounded,
      tooltip: 'Chat with ${worker.name.split(' ').first}',
      background: AppColors.background,
      onTap: () => context.push(RoutePaths.chatPath(worker.userId, jobId: application.jobId, otherUserName: worker.name)),
    );

    Widget action = switch (application.status) {
      ApplicationStatus.accepted => _PayAction(applicationId: applicationId, jobTitle: jobTitle),
      ApplicationStatus.paymentHeld => AppPrimaryButton(
        label: 'Share check-in PIN',
        trailingIcon: Icons.pin_outlined,
        onPressed: () => context.push(RoutePaths.checkInPinPath(applicationId)),
      ),
      ApplicationStatus.inProgress || ApplicationStatus.completed => _CompletionAction(applicationId: applicationId),
      _ => const SizedBox.shrink(),
    };

    return Row(
      children: [
        chatButton,
        const SizedBox(width: 12),
        Expanded(child: action),
      ],
    );
  }
}

class _PayAction extends ConsumerWidget {
  const _PayAction({required this.applicationId, required this.jobTitle});

  final String applicationId;
  final String jobTitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isPaying = ref.watch(paymentControllerProvider).isLoading;
    return AppPrimaryButton(
      label: 'Pay & confirm hire',
      trailingIcon: Icons.payments_outlined,
      isLoading: isPaying,
      onPressed: () => _payForHire(context, ref, applicationId: applicationId, jobTitle: jobTitle),
    );
  }
}

class _CompletionAction extends ConsumerWidget {
  const _CompletionAction({required this.applicationId});

  final String applicationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final completionAsync = ref.watch(completionStatusProvider(applicationId));
    final isConfirming = ref.watch(completionControllerProvider).isLoading;

    return completionAsync.when(
      loading: () => const AppPrimaryButton(label: 'Loading...', isLoading: true, onPressed: null),
      error: (_, _) => AppPrimaryButton(
        label: 'Confirm job complete',
        trailingIcon: Icons.check_circle_outline,
        isLoading: isConfirming,
        onPressed: () => _confirmCompletion(context, ref, applicationId),
      ),
      data: (completion) {
        if (completion.isComplete) {
          return const AppPrimaryButton(label: 'Completed · Payment released', showTrailing: false, onPressed: null);
        }
        if (completion.hiringPartyConfirmed) {
          return const AppPrimaryButton(
            label: 'Waiting for worker to confirm',
            showTrailing: false,
            onPressed: null,
          );
        }
        return AppPrimaryButton(
          label: 'Confirm job complete',
          trailingIcon: Icons.check_circle_outline,
          isLoading: isConfirming,
          onPressed: () => _confirmCompletion(context, ref, applicationId),
        );
      },
    );
  }
}
