import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/errors/app_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../models/application.dart';
import '../../routing/route_paths.dart';
import '../../widgets/buttons/app_primary_button.dart';
import '../../widgets/feedback/error_state.dart';
import '../../widgets/feedback/loading_indicator.dart';
import '../../widgets/inaivu/inaivu_kit.dart';
import '../applications/completion_controller.dart';
import '../business/application_details_controller.dart';
import '../jobs/job_details_controller.dart';
import 'check_in_verify_controller.dart';

/// Worker's view of an active hire (post-hire lifecycle) - check in with
/// the business's PIN once they've arrived, then mark the job complete
/// once it's done. One screen, three states driven entirely by the
/// match's real status (`payment_held` -> `in_progress` -> `completed`),
/// never a locally-tracked step.
class ActiveHireScreen extends ConsumerWidget {
  const ActiveHireScreen({super.key, required this.applicationId});

  final String applicationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final applicationAsync = ref.watch(applicationDetailsProvider(applicationId));

    return Scaffold(
      appBar: AppBar(
        leading: BackCircleButton(fallback: () => context.go(RoutePaths.applications)),
        title: const Text('Active job'),
      ),
      body: applicationAsync.when(
        loading: () => const LoadingIndicator(message: 'Loading...'),
        error: (error, _) => ErrorState(
          message: error is AppException ? error.message : 'Something went wrong. Please try again.',
          onRetry: () => ref.invalidate(applicationDetailsProvider(applicationId)),
        ),
        data: (applicant) {
          final jobAsync = ref.watch(jobDetailsProvider(applicant.application.jobId));
          return jobAsync.when(
            loading: () => const LoadingIndicator(message: 'Loading job...'),
            error: (error, _) => ErrorState(
              message: 'Could not load this job.',
              onRetry: () => ref.invalidate(jobDetailsProvider(applicant.application.jobId)),
            ),
            data: (job) => Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(job.title, style: Theme.of(context).textTheme.titleLarge, maxLines: 2),
                  const SizedBox(height: 4),
                  Text(
                    formatRupees(job.budget),
                    style: const TextStyle(color: AppColors.textSecondary, fontSize: 14),
                  ),
                  const SizedBox(height: 24),
                  Expanded(
                    child: switch (applicant.application.status) {
                      ApplicationStatus.paymentHeld => _CheckInStep(applicationId: applicationId),
                      ApplicationStatus.inProgress => _MarkCompleteStep(applicationId: applicationId),
                      ApplicationStatus.completed => const _CompletedStep(),
                      _ => const Center(child: Text('This hire is not currently active.')),
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _CheckInStep extends ConsumerStatefulWidget {
  const _CheckInStep({required this.applicationId});

  final String applicationId;

  @override
  ConsumerState<_CheckInStep> createState() => _CheckInStepState();
}

class _CheckInStepState extends ConsumerState<_CheckInStep> {
  String _pin = '';

  void _onDigit(String digit) {
    if (_pin.length >= 6) return;
    setState(() => _pin += digit);
    if (_pin.length == 6) _submit();
  }

  void _onBackspace() {
    if (_pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  Future<void> _submit() async {
    final pin = _pin;
    final ok = await ref.read(checkInVerifyControllerProvider.notifier).verify(widget.applicationId, pin);
    if (!mounted) return;

    if (!ok) {
      final error = ref.read(checkInVerifyControllerProvider).error;
      ref.read(checkInVerifyControllerProvider.notifier).reset();
      final message = error is AppException ? error.message : 'Something went wrong. Please try again.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      setState(() => _pin = '');
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Checked in - work away!')));
  }

  @override
  Widget build(BuildContext context) {
    final isVerifying = ref.watch(checkInVerifyControllerProvider).isLoading;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Enter the check-in PIN', style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
        const SizedBox(height: 4),
        const Text(
          'Ask the business for the 6-digit PIN they were given.',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 28),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < 6; i++)
              Container(
                width: 36,
                height: 46,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: i < _pin.length ? AppColors.primary : AppColors.border),
                ),
                child: Text(
                  i < _pin.length ? _pin[i] : '',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
              ),
          ],
        ),
        const Spacer(),
        if (isVerifying) const Center(child: CircularProgressIndicator()) else NumericKeypad(onDigit: _onDigit, onBackspace: _onBackspace),
      ],
    );
  }
}

class _MarkCompleteStep extends ConsumerWidget {
  const _MarkCompleteStep({required this.applicationId});

  final String applicationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final completionAsync = ref.watch(completionStatusProvider(applicationId));
    final isConfirming = ref.watch(completionControllerProvider).isLoading;

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.handyman_outlined, size: 56, color: AppColors.accent),
        const SizedBox(height: 18),
        Text('You checked in', style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
        const SizedBox(height: 6),
        const Text(
          'When the work is done, mark it complete.',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 28),
        completionAsync.when(
          loading: () => const CircularProgressIndicator(),
          error: (_, _) => AppPrimaryButton(
            label: 'Mark job complete',
            trailingIcon: Icons.check_circle_outline,
            isLoading: isConfirming,
            onPressed: () => _confirm(context, ref),
          ),
          data: (completion) {
            if (completion.workerConfirmed) {
              return const StatusPill(label: 'Waiting for the business to confirm', tone: PillTone.neutral);
            }
            return AppPrimaryButton(
              label: 'Mark job complete',
              trailingIcon: Icons.check_circle_outline,
              isLoading: isConfirming,
              onPressed: () => _confirm(context, ref),
            );
          },
        ),
      ],
    );
  }

  Future<void> _confirm(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Mark job complete?'),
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
}

class _CompletedStep extends StatelessWidget {
  const _CompletedStep();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.celebration_outlined, size: 56, color: AppColors.accent),
        const SizedBox(height: 18),
        Text('Job completed', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 6),
        const Text(
          'Your payment has been released.',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}
