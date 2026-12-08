import 'package:inaivu_mobile/features/notifications/notification_route_mapper.dart';
import 'package:inaivu_mobile/models/app_notification.dart';
import 'package:inaivu_mobile/routing/route_paths.dart';
import 'package:flutter_test/flutter_test.dart';

/// Task 21 Step 20 case 14 ("Navigation from notification") - the pure
/// mapping function both the push-tap listener and the notification
/// center screen share.
void main() {
  test('APPLICATION_RECEIVED routes to the business application detail screen', () {
    final path = notificationRoutePath(
      type: NotificationType.applicationReceived,
      entityType: 'job_match',
      entityId: 'match-1',
    );
    expect(path, RoutePaths.businessApplicationDetailPath('match-1'));
  });

  test('APPLICATION_ACCEPTED routes to My Applications', () {
    final path = notificationRoutePath(
      type: NotificationType.applicationAccepted,
      entityType: 'job_match',
      entityId: 'match-1',
    );
    expect(path, RoutePaths.applications);
  });

  test('APPLICATION_REJECTED routes to My Applications', () {
    final path = notificationRoutePath(
      type: NotificationType.applicationRejected,
      entityType: 'job_match',
      entityId: 'match-1',
    );
    expect(path, RoutePaths.applications);
  });

  test('an unrecognized type returns null (graceful no-op, not a crash) - Step 11', () {
    expect(notificationRoutePath(type: 'SOMETHING_UNKNOWN'), isNull);
  });

  test('APPLICATION_RECEIVED with no entityId returns null rather than an unusable path', () {
    expect(notificationRoutePath(type: NotificationType.applicationReceived, entityId: null), isNull);
  });
}
