/// Every route path as a named constant - screens/widgets navigate via
/// `context.go(RoutePaths.jobs)` etc., never a raw string literal, so a
/// path typo is a compile error, not a silent dead link.
abstract final class RoutePaths {
  // Public
  //
  // `welcome` is the redesign's "Work today. Hire today." role picker -
  // the first thing a signed-out launch shows (after the splash). Picking
  // a role there lands on the public dashboard as a guest; it never
  // requires sign-in.
  static const welcome = '/welcome';
  static const dashboard = '/dashboard';
  static const jobs = '/jobs';
  static const jobDetail = '/jobs/:jobId';
  static String jobDetailPath(String jobId) => '/jobs/$jobId';

  // Auth - a single phone+OTP screen serves both sign-in and
  // registration (Firebase Phone Auth doesn't distinguish the two), so
  // there is no separate `/register` route.
  static const signIn = '/sign-in';

  // Onboarding - shown once, only to a brand-new user (no Worker AND no
  // Business profile yet - see `SignInScreen._goToDestination`'s
  // detection), right after their first successful sign-in:
  //
  //     roleSelection -> worker/business profile CREATE (redirect=kyc)
  //     -> kyc (redirect=<original destination>) -> original destination
  //
  // Each step's `redirect` query param is where IT should send the user
  // next - not the final destination directly - so returning users who
  // already have a profile never see any of this (they go straight
  // there, same as today).
  static const roleSelection = '/onboarding/role';
  // "See jobs close to home" - shown after OTP when no location has been
  // resolved yet; its `redirect` is the next onboarding step.
  static const locationPermission = '/onboarding/location';
  static const kyc = '/onboarding/kyc';

  // Protected - Worker
  static const workerProfile = '/worker/profile';
  static const applications = '/applications';
  // "Application sent" confirmation, reached right after a successful apply.
  static const applicationSent = '/applications/sent/:jobId';
  static String applicationSentPath(String jobId) => '/applications/sent/$jobId';

  // Protected - Notifications (Task 21)
  static const notifications = '/notifications';

  // Protected - Chat. `jobId` (job-scoped vs job-less thread) travels as
  // a query param, not a path segment - it's optional, and the same
  // counterpart can have both kinds of thread (see
  // `ChatController`'s doc comment).
  static const chat = '/chat/:otherUserId';
  static String chatPath(String otherUserId, {String? jobId, String? otherUserName}) {
    final params = <String, String>{'jobId': ?jobId, 'name': ?otherUserName};
    final query = params.isEmpty ? '' : '?${Uri(queryParameters: params).query}';
    return '/chat/$otherUserId$query';
  }

  // Protected - Business (Task 18)
  static const businessProfile = '/business/profile';
  static const businessJobs = '/business/jobs';
  static const businessJobCreate = '/business/jobs/create';
  static const businessJobDetail = '/business/jobs/:jobId';
  static String businessJobDetailPath(String jobId) => '/business/jobs/$jobId';
  static const businessJobEdit = '/business/jobs/:jobId/edit';
  static String businessJobEditPath(String jobId) => '/business/jobs/$jobId/edit';

  // Protected - Business Applicant Management (Task 19)
  static const businessJobApplicants = '/business/jobs/:jobId/applications';
  static String businessJobApplicantsPath(String jobId) => '/business/jobs/$jobId/applications';
  static const businessApplicationDetail = '/business/applications/:applicationId';
  static String businessApplicationDetailPath(String applicationId) => '/business/applications/$applicationId';

  // Protected - Post-hire lifecycle (payment, check-in, completion).
  // `applicationId` throughout is the hire's `match_id` - "application" is
  // the product-facing term used everywhere else in this app.
  static const checkInPin = '/business/applications/:applicationId/check-in';
  static String checkInPinPath(String applicationId) => '/business/applications/$applicationId/check-in';
  // Worker's view of an active (payment_held/in_progress/completed) hire -
  // PIN entry, then mark-complete.
  static const activeHire = '/applications/:applicationId/active';
  static String activeHirePath(String applicationId) => '/applications/$applicationId/active';

  /// Every EXACT path that requires a signed-in user - `app_router.dart`'s
  /// redirect logic checks membership in this list, so adding a new
  /// protected route later is a one-line change here, not a new
  /// `if`-branch in the redirect function itself.
  static const protectedPaths = <String>[
    workerProfile,
    applications,
    businessProfile,
    businessJobs,
    notifications,
    roleSelection,
    locationPermission,
    kyc,
  ];

  /// Path PREFIXES that require a signed-in user, for routes with a
  /// dynamic segment (`/business/jobs/:jobId`, `.../:jobId/edit`,
  /// `.../:jobId/applications`, `/business/applications/:applicationId`)
  /// that can't be listed as an exact string in [protectedPaths] - every
  /// concrete path under either prefix is business-management-only
  /// (there's nothing public under either, unlike `/jobs/:jobId`, which is
  /// deliberately public - see docs/flutter-worker-flow.md).
  static const protectedPrefixes = <String>['$businessJobs/', '/business/applications/', '/chat/', '/applications/'];
}
