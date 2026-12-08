import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../models/check_in.dart';
import 'application_details_controller.dart';

/// Regenerate the check-in PIN for a hire (business-only) - same
/// `AsyncNotifier<void>` confirm-then-mutate shape as
/// `ReviewApplicationController`. Issuing a fresh PIN is also how the
/// business first SEES the auto-generated one (see
/// `CheckInService.get_for_viewer`'s docstring) - there's no separate
/// "reveal" action, regenerate always returns the new PIN in the response.
class CheckInPinController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  Future<CheckIn?> regenerate(String applicationId) async {
    state = const AsyncLoading();
    CheckIn? result;
    state = await AsyncValue.guard(() async {
      result = await ref.read(checkInRepositoryProvider).regeneratePin(applicationId);
      ref.invalidate(checkInStatusProvider(applicationId));
      ref.invalidate(applicationDetailsProvider(applicationId));
    });
    return state.hasError ? null : result;
  }

  void reset() {
    state = const AsyncData(null);
  }
}

final checkInPinControllerProvider = AsyncNotifierProvider<CheckInPinController, void>(CheckInPinController.new);

/// The current check-in status for a hire - either party (PIN only
/// populated for the hiring party; see `CheckIn.pinCode`'s doc comment).
final checkInStatusProvider = FutureProvider.family<CheckIn, String>((ref, applicationId) {
  return ref.read(checkInRepositoryProvider).getForApplication(applicationId);
});
