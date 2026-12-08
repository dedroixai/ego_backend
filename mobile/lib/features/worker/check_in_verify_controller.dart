import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../applications/my_applications_controller.dart';

/// Enter the check-in PIN (worker-only) - same `AsyncNotifier<void>`
/// confirm-then-mutate shape as `ReviewApplicationController`. On success
/// the match moves `payment_held -> in_progress` server-side; invalidates
/// `myApplicationsProvider` so the worker's own application list picks up
/// the new status without a manual pull.
class CheckInVerifyController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  Future<bool> verify(String applicationId, String pinCode) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref.read(checkInRepositoryProvider).verifyPin(applicationId, pinCode: pinCode);
      ref.invalidate(myApplicationsProvider);
    });
    return !state.hasError;
  }

  void reset() {
    state = const AsyncData(null);
  }
}

final checkInVerifyControllerProvider = AsyncNotifierProvider<CheckInVerifyController, void>(
  CheckInVerifyController.new,
);
