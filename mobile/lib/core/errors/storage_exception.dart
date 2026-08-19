/// Client-side error vocabulary for image selection/Firebase Storage
/// operations (Task 20) - mirrors `AppException`'s exact shape
/// (`lib/core/errors/app_exception.dart`) but is intentionally a SEPARATE
/// hierarchy: `AppException` documents itself as mirroring the backend's
/// HTTP status-code vocabulary, and none of these have one - they're
/// either a local validation failure (before any network request) or a
/// Firebase Storage SDK error, never a FastAPI response. A screen
/// combining both (pick/upload, then a backend profile PATCH) catches
/// each in its own `catch` clause.
sealed class StorageException implements Exception {
  const StorageException(this.message);

  /// A short, user-presentable message - never a raw `FirebaseException`/
  /// `PlatformException` string (same "no leaked internals" rule as
  /// `AppException`).
  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

/// The picked file isn't a real image (wrong extension, or - checked by
/// `StorageService`'s magic-byte sniff - content that doesn't actually
/// look like image data regardless of its extension/name).
final class InvalidImageException extends StorageException {
  const InvalidImageException([super.message = 'Please select a valid image file (JPG, PNG, or WebP).']);
}

/// Over `StorageService.maxImageBytes`.
final class ImageTooLargeException extends StorageException {
  const ImageTooLargeException([super.message = 'This image is too large. Please choose one under 5 MB.']);
}

/// The Storage bucket rejected the write (security rules - not this
/// user's own path, or not signed in at all per Storage's own auth check).
final class StoragePermissionDeniedException extends StorageException {
  const StoragePermissionDeniedException([super.message = 'You do not have permission to do that.']);
}

/// No connectivity, or the upload otherwise never reached/completed with
/// Firebase Storage.
final class StorageNetworkException extends StorageException {
  const StorageNetworkException([super.message = 'No internet connection. Check your network and try again.']);
}

/// Anything else from the Storage SDK or the image picker - kept generic
/// rather than ever surfacing the underlying exception's message.
final class StorageUnknownException extends StorageException {
  const StorageUnknownException([super.message = 'Could not upload the image. Please try again.']);
}
