import 'package:firebase_core/firebase_core.dart';

import 'storage_exception.dart';

/// Translates a Firebase Storage [FirebaseException] into this app's own
/// [StorageException] vocabulary (the same "one place decides the
/// vocabulary" discipline as `lib/core/network/error_mapper.dart` for
/// Dio). Codes per the `firebase_storage` SDK's own documented set.
StorageException mapFirebaseStorageException(FirebaseException exception) {
  switch (exception.code) {
    case 'unauthorized':
    case 'unauthenticated':
      return const StoragePermissionDeniedException();
    case 'retry-limit-exceeded':
    case 'cancelled':
    case 'canceled':
      return const StorageNetworkException();
    default:
      return const StorageUnknownException();
  }
}
