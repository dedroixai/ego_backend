import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/errors/storage_exception.dart';
import '../../core/providers.dart';
import '../../services/storage/storage_service.dart';
import 'worker_profile_status_controller.dart';

/// Worker profile image pick -> validate -> upload -> save flow (Task 20
/// Steps 7/9):
///
///     Avatar tap -> WorkerProfileImageController.pickAndUpload()
///     -> StorageService.pickProfileImage() + .uploadProfileImage()
///     -> Firebase Storage
///     -> WorkerRepository.updateMyProfile(profileImageUrl: ...)
///     -> ApiClient -> PATCH /api/v1/workers/me -> FastAPI -> Supabase
///
/// The backend is never touched until the Storage upload has actually
/// succeeded (Step 5: "The database should not be updated until the
/// Storage upload succeeds") - `uploadProfileImage` either returns a real
/// download URL or throws, and the `updateMyProfile` call is the very
/// next line after it, not before.
class WorkerProfileImageController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {
    // No initial async work - state starts as `AsyncData(null)` (idle).
  }

  /// Returns `true` on a real success (safe to show a confirmation),
  /// `false` otherwise - which includes the user cancelling the picker,
  /// deliberately NOT treated as an error (`state` is left untouched in
  /// that case, not set to `AsyncError`).
  Future<bool> pickAndUpload() async {
    final firebaseUid = ref.read(firebaseAuthProvider).currentUser?.uid;
    if (firebaseUid == null) return false; // unreachable in practice - this screen is auth-protected

    final storage = ref.read(storageServiceProvider);
    final XFile? file;
    try {
      file = await storage.pickProfileImage();
    } on StorageException catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      return false;
    }
    if (file == null) return false; // user cancelled - silent no-op

    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final imageUrl = await storage.uploadProfileImage(
        firebaseUid: firebaseUid,
        owner: ProfileImageOwner.worker,
        file: file!,
      );
      await ref.read(workerRepositoryProvider).updateMyProfile(profileImageUrl: imageUrl);
      await ref.read(workerProfileStatusProvider.notifier).refresh();
    });
    return !state.hasError;
  }

  void reset() {
    state = const AsyncData(null);
  }
}

final workerProfileImageControllerProvider = AsyncNotifierProvider<WorkerProfileImageController, void>(
  WorkerProfileImageController.new,
);
