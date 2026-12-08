import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/errors/app_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../models/check_in.dart';
import '../../routing/route_paths.dart';
import '../../widgets/buttons/app_primary_button.dart';
import '../../widgets/feedback/error_state.dart';
import '../../widgets/feedback/loading_indicator.dart';
import '../../widgets/inaivu/inaivu_kit.dart';
import 'check_in_pin_controller.dart';

/// Business's view of a hire's check-in PIN - share it with the worker
/// when they arrive; they enter it in their own app to check in. Payment
/// must already be secured (`payment_held`) before a PIN exists at all -
/// see `PaymentService._after_payment_captured`, which auto-generates it.
class CheckInPinScreen extends ConsumerWidget {
  const CheckInPinScreen({super.key, required this.applicationId});

  final String applicationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final checkInAsync = ref.watch(checkInStatusProvider(applicationId));

    return Scaffold(
      appBar: AppBar(
        leading: BackCircleButton(fallback: () => context.go(RoutePaths.businessJobs)),
        title: const Text('Check-in PIN'),
      ),
      body: checkInAsync.when(
        loading: () => const LoadingIndicator(message: 'Loading check-in status...'),
        error: (error, _) => ErrorState(
          message: error is NotFoundException
              ? 'Payment must be secured before a check-in PIN is ready.'
              : error is AppException
              ? error.message
              : 'Something went wrong. Please try again.',
          onRetry: () => ref.invalidate(checkInStatusProvider(applicationId)),
        ),
        data: (checkIn) => _CheckInPinBody(applicationId: applicationId, checkIn: checkIn),
      ),
    );
  }
}

class _CheckInPinBody extends ConsumerWidget {
  const _CheckInPinBody({required this.applicationId, required this.checkIn});

  final String applicationId;
  final CheckIn checkIn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isRegenerating = ref.watch(checkInPinControllerProvider).isLoading;
    final pin = checkIn.pinCode ?? '------';

    final (statusLabel, statusTone) = switch (checkIn.status) {
      CheckInStatus.verified => ('Checked in', PillTone.accent),
      CheckInStatus.locked => ('Locked - regenerate to continue', PillTone.soft),
      CheckInStatus.expired => ('Expired - regenerate to continue', PillTone.soft),
      _ => ('Waiting for the worker to arrive', PillTone.neutral),
    };

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Spacer(),
            Center(
              child: Column(
                children: [
                  Text(
                    'Share this PIN with the worker',
                    style: Theme.of(context).textTheme.titleMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'They enter it in their app when they arrive.',
                    style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 28),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Text(
                      checkIn.status == CheckInStatus.verified
                          ? '✓'
                          : pin.split('').join('  '),
                      style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w900, letterSpacing: 2),
                    ),
                  ),
                  const SizedBox(height: 18),
                  StatusPill(label: statusLabel, tone: statusTone),
                  if (checkIn.status == CheckInStatus.pending) ...[
                    const SizedBox(height: 10),
                    Text(
                      '${checkIn.attempts}/5 incorrect attempts so far',
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                    ),
                  ],
                ],
              ),
            ),
            const Spacer(),
            if (checkIn.status != CheckInStatus.verified)
              AppPrimaryButton(
                label: checkIn.status == CheckInStatus.pending ? 'Regenerate PIN' : 'Get a new PIN',
                trailingIcon: Icons.refresh_rounded,
                isLoading: isRegenerating,
                onPressed: () => _regenerate(context, ref),
              )
            else
              AppPrimaryButton(
                label: 'Done',
                showTrailing: false,
                onPressed: () => context.pop(),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _regenerate(BuildContext context, WidgetRef ref) async {
    final result = await ref.read(checkInPinControllerProvider.notifier).regenerate(applicationId);
    if (!context.mounted) return;

    if (result == null) {
      final error = ref.read(checkInPinControllerProvider).error;
      ref.read(checkInPinControllerProvider.notifier).reset();
      final message = error is AppException ? error.message : 'Something went wrong. Please try again.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('New PIN ready')));
  }
}
