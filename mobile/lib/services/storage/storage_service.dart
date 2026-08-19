import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/errors/storage_error_mapper.dart';
import '../../core/errors/storage_exception.dart';

/// Which profile this image belongs to - part of the Storage path (Step
/// 4), never a free-text string, so a typo can't create an uncontrolled
/// path.
enum ProfileImageOwner { worker, business }

extension on ProfileImageOwner {
  String get pathSegment => switch (this) {
    ProfileImageOwner.worker => 'worker',
    ProfileImageOwner.business => 'business',
  };
}

/// The ONE place image selection/validation/Firebase Storage upload
/// happens in this app (Step 9: "Do not put Storage upload logic
/// directly into widgets" - and, per Step 8, "Create a reusable Storage
/// service" rather than duplicating this for Worker and Business
/// separately). Both `WorkerProfileImageController` and
/// `BusinessProfileImageController` call this same class.
///
///     Widget -> Profile Image Controller -> StorageService -> Firebase Storage
///                                        \-> Profile Repository -> FastAPI -> Supabase
///
/// Path structure (Step 4, documented in full in
/// docs/storage-architecture.md):
///
///     users/{firebase_uid}/profile/{worker|business}/avatar.{ext}
///
/// Fixed and owner-scoped (never a random/generated path) - this is what
/// lets Firebase Storage security rules key off `request.auth.uid`
/// matching the `{firebase_uid}` path segment (Step 3/13), and it means
/// "replacing" a photo is just uploading to the SAME path again - Storage
/// overwrites it atomically, so there is no separate "delete the old
/// image" step in the normal replace flow (Step 12 - see this class's
/// upload method for the one case where an explicit `deleteProfileImage`
/// IS useful: removing a photo entirely, going back to no-image).
class StorageService {
  StorageService(this._storage, this._picker);

  final FirebaseStorage _storage;
  final ImagePicker _picker;

  /// Step 6's "reasonable limit for a mobile MVP" - 5 MB. `image_picker`'s
  /// own `imageQuality`/`maxWidth`/`maxHeight` (used in [pickProfileImage])
  /// already re-encodes/resizes most camera-resolution photos to well
  /// under this before the file even reaches here, so this limit is a
  /// backstop against picking an already-large file from a gallery, not
  /// the primary compression mechanism (Step 19).
  static const int maxImageBytes = 5 * 1024 * 1024;

  static const Map<String, String> _mimeTypesByExtension = {
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'webp': 'image/webp',
  };

  Future<XFile?> pickProfileImage() => pickImage();

  /// Opens the OS image picker. Returns `null` if the user cancelled -
  /// callers must treat that as a silent no-op, not an error (Step 6 only
  /// asks for an error on an actually-invalid selection). Generic (not
  /// profile-specific) - shared by profile avatar selection and job
  /// photo selection, one implementation rather than two copies of the
  /// same `image_picker` call.
  ///
  /// `maxWidth`/`maxHeight`/`imageQuality` are `image_picker`'s own
  /// built-in resize/recompress - deliberately used instead of adding a
  /// separate image-compression package (Step 19: "optimize images before
  /// upload where practical" without over-engineering an MVP).
  Future<XFile?> pickImage() async {
    try {
      return await _picker.pickImage(source: ImageSource.gallery, maxWidth: 1024, maxHeight: 1024, imageQuality: 85);
    } on PlatformException catch (exception) {
      // image_picker's own permission-denial codes (gallery access
      // refused at the OS level) - distinguished from any other picker
      // failure so the user gets "you denied access" (Step 16: "permission
      // denied"), not a generic error.
      if (exception.code == 'photo_access_denied' || exception.code == 'camera_access_denied') {
        throw const StoragePermissionDeniedException('Photo access was denied. Please allow it in Settings.');
      }
      throw const StorageUnknownException('Could not open the image picker. Please try again.');
    }
  }

  /// Validates, then uploads to the fixed path for [owner], returning the
  /// download URL to save via the profile PATCH endpoint. Throws before
  /// ever calling Firebase Storage if validation fails (Step 6) - an
  /// invalid file never reaches the network at all.
  Future<String> uploadProfileImage({
    required String firebaseUid,
    required ProfileImageOwner owner,
    required XFile file,
  }) async {
    final bytes = await file.readAsBytes();
    final extension = _validate(file.name, bytes);

    final ref = _storage.ref('users/$firebaseUid/profile/${owner.pathSegment}/avatar.$extension');
    try {
      await ref.putData(bytes, SettableMetadata(contentType: _mimeTypesByExtension[extension]));
      return await ref.getDownloadURL();
    } on FirebaseException catch (exception) {
      throw mapFirebaseStorageException(exception);
    }
  }

  /// Validates, then uploads a job photo, returning the download URL to
  /// include in the job create/update request. Path is
  /// `users/{firebaseUid}/jobs/{timestamp}/photo.{ext}` - still scoped
  /// under the poster's own `firebaseUid` segment (same Storage rule
  /// this app already relies on for profile images), but keyed by upload
  /// time rather than a fixed `owner`/job ID: a job doesn't have an ID
  /// yet at the point its photo is picked in Create Job (the photo is
  /// uploaded first, then its URL is submitted as part of job creation -
  /// same "Storage succeeds before any database write" order
  /// `uploadProfileImage`'s callers already follow, just with the create
  /// request itself as that "database write" instead of a separate PATCH).
  Future<String> uploadJobImage({required String firebaseUid, required XFile file}) async {
    final bytes = await file.readAsBytes();
    final extension = _validate(file.name, bytes);

    final ref = _storage.ref('users/$firebaseUid/jobs/${DateTime.now().millisecondsSinceEpoch}/photo.$extension');
    try {
      await ref.putData(bytes, SettableMetadata(contentType: _mimeTypesByExtension[extension]));
      return await ref.getDownloadURL();
    } on FirebaseException catch (exception) {
      throw mapFirebaseStorageException(exception);
    }
  }

  /// Removes the image at [owner]'s fixed path entirely (going back to
  /// no-image) - NOT part of the normal replace flow (see class doc
  /// comment), only for an explicit "remove my photo" action. Failing
  /// silently on "already doesn't exist" is intentional - the end state
  /// ("no image at this path") is what the caller actually wants, whether
  /// or not this specific call is what achieves it.
  Future<void> deleteProfileImage({required String firebaseUid, required ProfileImageOwner owner}) async {
    for (final extension in _mimeTypesByExtension.keys) {
      try {
        await _storage.ref('users/$firebaseUid/profile/${owner.pathSegment}/avatar.$extension').delete();
      } on FirebaseException catch (exception) {
        if (exception.code == 'object-not-found') continue;
        throw mapFirebaseStorageException(exception);
      }
    }
  }

  /// File type (Step 6) - checked TWICE, deliberately: the extension (a
  /// fast, cheap reject for an obviously-wrong file) and the actual bytes
  /// (a magic-number sniff - Step 6's "Do NOT accept arbitrary executable
  /// files" needs more than trusting a file's claimed name/extension,
  /// which any file can be renamed to). Also enforces [maxImageBytes] and
  /// rejects an empty file.
  String _validate(String fileName, Uint8List bytes) {
    final extension = fileName.split('.').last.toLowerCase();
    if (!_mimeTypesByExtension.containsKey(extension)) {
      throw const InvalidImageException();
    }
    if (bytes.isEmpty) {
      throw const InvalidImageException();
    }
    if (bytes.length > maxImageBytes) {
      throw const ImageTooLargeException();
    }
    if (!_looksLikeImage(bytes)) {
      throw const InvalidImageException();
    }
    return extension;
  }

  /// Checks the file's actual leading bytes against each format's magic
  /// number - JPEG (`FF D8 FF`), PNG (`89 50 4E 47`), WebP (a `RIFF`
  /// container with a `WEBP` fourCC at byte 8) - independent of whatever
  /// extension the file claims to have.
  bool _looksLikeImage(Uint8List bytes) {
    if (bytes.length < 12) return false;
    if (bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) return true; // JPEG
    if (bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4E && bytes[3] == 0x47) return true; // PNG
    if (bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return true; // WebP ("RIFF"...."WEBP")
    }
    return false;
  }
}
