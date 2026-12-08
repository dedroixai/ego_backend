import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/providers.dart';
import '../features/applications/application_sent_screen.dart';
import '../features/applications/my_applications_screen.dart';
import '../features/auth/kyc_placeholder_screen.dart';
import '../features/auth/location_permission_screen.dart';
import '../features/auth/role_selection_screen.dart';
import '../features/auth/sign_in_screen.dart';
import '../features/auth/welcome_screen.dart';
import '../features/business/applicants_screen.dart';
import '../features/business/application_details_screen.dart';
import '../features/business/business_profile_screen.dart';
import '../features/business/check_in_pin_screen.dart';
import '../features/business/create_job_screen.dart';
import '../features/business/edit_job_screen.dart';
import '../features/business/job_management_screen.dart';
import '../features/business/my_jobs_screen.dart';
import '../features/chat/chat_screen.dart';
import '../features/dashboard/dashboard_screen.dart';
import '../features/jobs/job_details_screen.dart';
import '../features/jobs/jobs_screen.dart';
import '../features/notifications/notifications_screen.dart';
import '../features/worker/active_hire_screen.dart';
import '../features/worker/worker_profile_screen.dart';
import 'go_router_refresh_stream.dart';
import 'route_paths.dart';

/// The app's single `GoRouter` instance (Step 8, Task 14). Route-protection
/// is implemented entirely in
/// [redirect] below - individual screens never check "am I signed in"
/// themselves before rendering; the router either lets a route through or
/// bounces to [RoutePaths.signIn] before the screen is ever built. This
/// is what "The Flutter application is NOT the security boundary" (Task
/// 15 Step 14) implies for routing too: this redirect is a UX convenience
/// (don't show a form the user can't submit yet), not a security boundary
/// - the backend's own `401`/`403` responses
/// (`docs/mvp-backend-audit.md`) are the actual authorization boundary,
/// enforced independently of whatever this router decided.
///
/// Reads `AuthRepository` (not `FirebaseAuthService` directly) - matching
/// Step 4's diagram: Firebase Auth State -> Auth Repository -> Auth State
/// -> Router/UI. `authRepository.isSignedIn`/`.authStateChanges` are used
/// here directly rather than the richer `authStateProvider`
/// (`AuthState`/`AuthStatus`) deliberately: `go_router`'s `redirect`
/// needs a synchronous, always-current answer on every navigation, and a
/// `refreshListenable` to know when to re-ask - which is exactly what the
/// repository's synchronous `isSignedIn` getter and `authStateChanges`
/// stream already are. `authStateProvider`'s three-state `AuthState`
/// (including `initializing`) is what a widget renders (e.g. a future
/// splash/loading treatment), not what this redirect branches on.
/// Where a cold launch starts - the redesign's welcome/role picker.
/// Overridable so widget tests can start on another route.
final initialLocationProvider = Provider<String>((ref) => RoutePaths.welcome);

final goRouterProvider = Provider<GoRouter>((ref) {
  final authRepository = ref.watch(authRepositoryProvider);

  return GoRouter(
    // A cold launch opens on the redesign's welcome/role picker; a
    // signed-in user is bounced straight past it to the dashboard (see
    // `redirect` below).
    initialLocation: ref.watch(initialLocationProvider),
    // Re-run `redirect` whenever Firebase's auth state actually changes
    // (sign-in completes elsewhere, token expires and sign-out fires,
    // etc.) - not just on the next manual navigation.
    refreshListenable: GoRouterRefreshStream(authRepository.authStateChanges),
    redirect: (context, state) {
      final isSignedIn = authRepository.isSignedIn;
      final targetPath = state.matchedLocation;
      final isProtected =
          RoutePaths.protectedPaths.contains(targetPath) ||
          RoutePaths.protectedPrefixes.any((prefix) => targetPath.startsWith(prefix));
      final isAuthRoute = targetPath == RoutePaths.signIn;

      if (isProtected && !isSignedIn) {
        // "redirect the user to authentication" (Step 8/11) - carry the
        // originally intended path along so sign-in can return there.
        return '${RoutePaths.signIn}?redirect=${Uri.encodeComponent(targetPath)}';
      }

      if (targetPath == RoutePaths.welcome && isSignedIn) {
        return RoutePaths.dashboard;
      }

      if (isAuthRoute && isSignedIn) {
        // Already signed in - no reason to show sign-in; honor a pending
        // `redirect` param if present, else go to the dashboard.
        final redirectPath = state.uri.queryParameters['redirect'];
        return redirectPath ?? RoutePaths.dashboard;
      }

      return null; // no redirect - proceed as requested
    },
    routes: [
      GoRoute(path: RoutePaths.welcome, builder: (context, state) => const WelcomeScreen()),
      GoRoute(path: RoutePaths.dashboard, builder: (context, state) => const DashboardScreen()),
      GoRoute(
        path: RoutePaths.signIn,
        builder: (context, state) => SignInScreen(redirectPath: state.uri.queryParameters['redirect']),
      ),
      GoRoute(path: RoutePaths.jobs, builder: (context, state) => const JobsScreen()),
      GoRoute(
        path: RoutePaths.jobDetail,
        builder: (context, state) => JobDetailsScreen(jobId: state.pathParameters['jobId']!),
      ),
      GoRoute(
        path: RoutePaths.workerProfile,
        builder: (context, state) => WorkerProfileScreen(redirectPath: state.uri.queryParameters['redirect']),
      ),
      GoRoute(
        path: RoutePaths.businessProfile,
        builder: (context, state) => BusinessProfileScreen(redirectPath: state.uri.queryParameters['redirect']),
      ),
      GoRoute(path: RoutePaths.businessJobs, builder: (context, state) => const MyJobsScreen()),
      // Registered before `businessJobDetail` (`/business/jobs/:jobId`) -
      // same static-before-dynamic ordering pitfall the backend's
      // `GET /jobs/me` route hit (see
      // backend/app/api/v1/endpoints/jobs.py's module docstring) - a
      // `:jobId` route matched first would treat "create" as a job ID.
      GoRoute(path: RoutePaths.businessJobCreate, builder: (context, state) => const CreateJobScreen()),
      GoRoute(
        path: RoutePaths.businessJobEdit,
        builder: (context, state) => EditJobScreen(jobId: state.pathParameters['jobId']!),
      ),
      // Also registered before `businessJobDetail` - `/business/jobs/:jobId`
      // would otherwise swallow `/business/jobs/:jobId/applications` as
      // an unmatched extra path segment on some go_router versions; same
      // static-vs-dynamic-first discipline as `businessJobCreate` above.
      GoRoute(
        path: RoutePaths.businessJobApplicants,
        builder: (context, state) => ApplicantsScreen(jobId: state.pathParameters['jobId']!),
      ),
      GoRoute(
        path: RoutePaths.businessJobDetail,
        builder: (context, state) => JobManagementScreen(jobId: state.pathParameters['jobId']!),
      ),
      GoRoute(
        path: RoutePaths.businessApplicationDetail,
        builder: (context, state) => ApplicationDetailsScreen(applicationId: state.pathParameters['applicationId']!),
      ),
      GoRoute(
        path: RoutePaths.checkInPin,
        builder: (context, state) => CheckInPinScreen(applicationId: state.pathParameters['applicationId']!),
      ),
      GoRoute(path: RoutePaths.applications, builder: (context, state) => const MyApplicationsScreen()),
      GoRoute(
        path: RoutePaths.activeHire,
        builder: (context, state) => ActiveHireScreen(applicationId: state.pathParameters['applicationId']!),
      ),
      GoRoute(
        path: RoutePaths.applicationSent,
        builder: (context, state) => ApplicationSentScreen(jobId: state.pathParameters['jobId']!),
      ),
      GoRoute(path: RoutePaths.notifications, builder: (context, state) => const NotificationsScreen()),
      GoRoute(
        path: RoutePaths.chat,
        builder: (context, state) => ChatScreen(
          otherUserId: state.pathParameters['otherUserId']!,
          jobId: state.uri.queryParameters['jobId'],
          otherUserName: state.uri.queryParameters['name'],
        ),
      ),
      GoRoute(
        path: RoutePaths.roleSelection,
        builder: (context, state) => RoleSelectionScreen(redirectPath: state.uri.queryParameters['redirect']),
      ),
      GoRoute(
        path: RoutePaths.locationPermission,
        builder: (context, state) => LocationPermissionScreen(redirectPath: state.uri.queryParameters['redirect']),
      ),
      GoRoute(
        path: RoutePaths.kyc,
        builder: (context, state) => KycPlaceholderScreen(redirectPath: state.uri.queryParameters['redirect']),
      ),
    ],
  );
});
