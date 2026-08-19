import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/errors/storage_exception.dart';
import '../../core/providers.dart';
import '../../services/storage/storage_service.dart';
import 'business_profile_status_controller.dart';

/// Business profile image (logo) pick -> validate -> upload -> save flow
/// (Task 20 Steps 8/9) - identical shape to
/// `WorkerProfileImageController` (see its doc comment for the full
/// architecture diagram); the only difference is which repository/status
/// provider it updates and `ProfileImageOwner.business` as the Storage
/// path segment. Both reuse the SAME `StorageService` (Step 8: "Do not
/// duplicate Storage logic unnecessarily").
class BusinessProfileImageController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {
    // No initial async work - state starts as `AsyncData(null)` (idle).
  }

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
        owner: ProfileImageOwner.business,
        file: file!,
      );
      await ref.read(businessRepositoryProvider).updateMyProfile(profileImageUrl: imageUrl);
      await ref.read(businessProfileStatusProvider.notifier).refresh();
    });
    return !state.hasError;
  }

  void reset() {
    state = const AsyncData(null);
  }
}

final businessProfileImageControllerProvider = AsyncNotifierProvider<BusinessProfileImageController, void>(
  BusinessProfileImageController.new,
);
