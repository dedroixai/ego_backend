import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import 'worker_profile_status_controller.dart';

/// Worker Profile create/update submission (Task 20 prerequisite - see
/// `worker_profile_screen.dart`'s doc comment for why this screen didn't
/// exist before this task). Mirrors
/// `BusinessProfileFormController` exactly (`AsyncNotifier<void>`,
/// `AsyncLoading` -> `AsyncValue.guard`) - `WorkerRepository.createMyProfile`/
/// `.updateMyProfile` already existed (Task 14), unchanged here except for
/// the new optional `profileImageUrl` passthrough (Task 20).
///
/// On success, refreshes [workerProfileStatusProvider] (Task 16) so this
/// screen - and the dashboard's `WorkerCapabilitiesSection`, which reads
/// the same provider - immediately reflect the change.
class WorkerProfileFormController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {
    // No initial async work - state starts as `AsyncData(null)` (idle).
  }

  /// Returns the error on failure, `null` on success - lets the caller
  /// (`WorkerProfileScreen`'s form) learn the outcome without reading
  /// `.state` from outside the notifier (a `@protected` member - and,
  /// separately, unsafe to rely on anyway: a successful CREATE's own
  /// `workerProfileStatusProvider.refresh()` below can trigger the
  /// calling widget to be disposed before this returns, see
  /// `WorkerProfileScreen`'s `_submit` doc comment).
  Future<Object?> create({
    required String name,
    required List<String> skills,
    required List<String> serviceLocations,
    int? experience,
    String? expectedWage,
    String? availability,
    String? profileImageUrl,
  }) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref
          .read(workerRepositoryProvider)
          .createMyProfile(
            name: name,
            skills: skills,
            serviceLocations: serviceLocations,
            experience: experience,
            expectedWage: expectedWage,
            availability: availability,
            profileImageUrl: profileImageUrl,
          );
      await ref.read(workerProfileStatusProvider.notifier).refresh();
    });
    return state.error;
  }

  /// Named `updateProfile`, not `update` - see
  /// `BusinessProfileFormController`'s identical comment on why
  /// (`AsyncNotifier` already defines its own `update()`). Returns the
  /// error on failure, `null` on success - see [create]'s doc comment.
  Future<Object?> updateProfile({
    String? name,
    List<String>? skills,
    List<String>? serviceLocations,
    int? experience,
    String? expectedWage,
    String? availability,
  }) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref
          .read(workerRepositoryProvider)
          .updateMyProfile(
            name: name,
            skills: skills,
            serviceLocations: serviceLocations,
            experience: experience,
            expectedWage: expectedWage,
            availability: availability,
          );
      await ref.read(workerProfileStatusProvider.notifier).refresh();
    });
    return state.error;
  }

  void reset() {
    state = const AsyncData(null);
  }
}

final workerProfileFormControllerProvider = AsyncNotifierProvider<WorkerProfileFormController, void>(
  WorkerProfileFormController.new,
);
