/// Application-level error vocabulary. Every repository/service method
/// that can fail throws one of these - never a raw `DioException`,
/// `SocketException`, or Firebase exception. This is what Step 10 means by
/// "the UI should receive clean application-level errors": a widget only
/// ever needs to catch `AppException` and switch on its concrete type,
/// never learn anything about Dio, HTTP, or Firebase.
///
/// Mirrors the backend's actual status-code vocabulary
/// (docs/mvp-backend-audit.md section 4) one-to-one, plus the two
/// client-only cases (`NetworkException`, `TimeoutException`) that never
/// come from the backend at all.
sealed class AppException implements Exception {
  const AppException(this.message);

  /// A short, user-presentable message - never a raw backend/HTTP/stack
  /// trace string. For validation/server errors this is intentionally
  /// generic; the underlying detail (if any) belongs in a debug log, not
  /// in what's thrown here (see `docs/mvp-backend-audit.md`'s "no leaked
  /// internals" rule, mirrored here on the client for the same reason).
  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

/// No internet connection at all (DNS/connect failure) - distinct from a
/// slow-but-reachable server ([TimeoutException]).
final class NetworkException extends AppException {
  const NetworkException([super.message = 'No internet connection. Check your network and try again.']);
}

/// The request reached the network stack but did not complete in time.
final class TimeoutAppException extends AppException {
  const TimeoutAppException([super.message = 'The request timed out. Please try again.']);
}

/// HTTP 401 - no/invalid/expired credentials. The UI's standard response
/// is to route to sign-in (see `lib/routing/app_router.dart`).
final class UnauthorizedException extends AppException {
  const UnauthorizedException([super.message = 'Please sign in to continue.']);
}

/// HTTP 403 - authenticated, but not allowed to do this
/// (wrong owner, wrong Worker/Business profile, etc).
final class ForbiddenException extends AppException {
  const ForbiddenException([super.message = 'You do not have permission to do that.']);
}

/// HTTP 404.
final class NotFoundException extends AppException {
  const NotFoundException([super.message = 'Not found.']);
}

/// HTTP 409 - duplicate operation or invalid lifecycle transition.
final class ConflictException extends AppException {
  const ConflictException([super.message = 'This could not be completed due to a conflict.']);
}

/// HTTP 422 - request validation or business-rule violation. `fieldErrors`
/// carries the backend's `detail` list (see
/// `app/core/exceptions.py`'s `RequestValidationError` handler) when the
/// backend provided one, for a form to highlight individual fields with -
/// never rendered as a raw dump.
final class ValidationAppException extends AppException {
  const ValidationAppException([super.message = 'Please check your input and try again.', this.fieldErrors]);

  final List<dynamic>? fieldErrors;
}

/// HTTP 500 (or any other unmapped 5xx) - the backend's own generic
/// `{"detail": "Internal server error"}` shape
/// (`app/core/exceptions.py`) is intentionally uninformative; this
/// exception mirrors that on purpose.
final class ServerException extends AppException {
  const ServerException([super.message = 'Something went wrong on our end. Please try again shortly.']);
}

/// Anything that doesn't map to one of the above - kept last-resort and
/// generic rather than ever surfacing the underlying exception's message.
final class UnknownAppException extends AppException {
  const UnknownAppException([super.message = 'Something went wrong. Please try again.']);
}
