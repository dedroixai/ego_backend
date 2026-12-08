import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../models/completion_verification.dart';
import '../business/application_details_controller.dart';
import 'my_applications_controller.dart';

/// Confirm a hire's work is done (either party - which side flips is
/// derived server-side from who's calling, not a parameter here; see
/// `CompletionVerificationService.confirm_completion`). Same
/// `AsyncNotifier<void>` confirm-then-mutate shape as
/// `ReviewApplicationController`. The instant both sides have confirmed,
/// the backend also marks the match `completed` and releases escrow - this
/// controller doesn't need to know that; it just re-fetches.
class CompletionController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  Future<bool> confirm(String applicationId) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref.read(completionVerificationRepositoryProvider).confirm(applicationId);
      ref.invalidate(completionStatusProvider(applicationId));
      ref.invalidate(applicationDetailsProvider(applicationId));
      ref.invalidate(myApplicationsProvider);
    });
    return !state.hasError;
  }

  void reset() {
    state = const AsyncData(null);
  }
}

final completionControllerProvider = AsyncNotifierProvider<CompletionController, void>(CompletionController.new);

/// The current dual-confirmation status for a hire - either party.
final completionStatusProvider = FutureProvider.family<CompletionVerification, String>((ref, applicationId) {
  return ref.read(completionVerificationRepositoryProvider).getForApplication(applicationId);
});
