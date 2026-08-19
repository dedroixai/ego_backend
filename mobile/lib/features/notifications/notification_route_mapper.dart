import '../../models/app_notification.dart';
import '../../routing/route_paths.dart';

/// Maps a notification's `type`/`entity_type`/`entity_id` (the exact Step
/// 10 payload shape - `RemoteMessage.data` on tap, or an
/// `AppNotification` from `/notifications`) to where tapping it should
/// navigate (Step 11). A pure function, not a widget/controller - trivial
/// to unit test on its own.
///
/// Returns `null` when there's nowhere sensible to go (an unrecognized
/// type, or a required `entity_id` missing) - callers treat `null` as
/// "do nothing" (e.g. stay on the dashboard), never a crash.
String? notificationRoutePath({required String type, String? entityType, String? entityId}) {
  switch (type) {
    case NotificationType.applicationReceived:
      // Business side - the applicant/application screen. If this
      // specific application is gone by the time it's opened,
      // `ApplicationDetailsScreen` (Task 19) already renders a clean
      // "This application could not be found." state - no separate
      // fallback needed here (Step 11's "graceful fallback" requirement
      // is met by reusing that existing error handling, not duplicating it).
      if (entityId == null) return null;
      return RoutePaths.businessApplicationDetailPath(entityId);
    case NotificationType.applicationAccepted:
    case NotificationType.applicationRejected:
      // Worker side - Step 11's own example says "My Applications" (the
      // list), not a specific application detail screen - the status is
      // already visible directly in that list (Task 17/19), so no
      // per-application deep link is needed or was ever built.
      return RoutePaths.applications;
    default:
      return null;
  }
}
