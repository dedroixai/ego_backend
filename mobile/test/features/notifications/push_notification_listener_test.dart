import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../test_support/test_app.dart';

/// Task 21 Step 20 cases 12 ("foreground notification handling") and 13
/// ("notification tap handling"). `PushNotificationListener` wraps the
/// real app (`main.dart`), so these render the real `TestApp` and drive
/// `MockNotificationService`'s streams directly - the same "the app,
/// minus a network and a Firebase project" approach as every other
/// widget test.
void main() {
  testWidgets('12. A foreground message shows a non-blocking SnackBar, not an OS-tray-only notification', (
    tester,
  ) async {
    final notificationService = MockNotificationService();
    when(() => notificationService.initialize()).thenAnswer((_) async {});
    when(() => notificationService.permissionStatus()).thenAnswer((_) async => AuthorizationStatus.denied);
    final foregroundController = StreamController<RemoteMessage>();
    addTearDown(foregroundController.close);
    when(() => notificationService.onForegroundMessage).thenAnswer((_) => foregroundController.stream);
    when(() => notificationService.onNotificationTap).thenAnswer((_) => const Stream.empty());
    when(() => notificationService.getInitialMessage()).thenAnswer((_) async => null);

    await tester.pumpWidget(
      buildTestApp(firebaseAuth: signedOutFirebaseAuth(), notificationService: notificationService),
    );
    await tester.pumpAndSettle();

    foregroundController.add(
      const RemoteMessage(
        notification: RemoteNotification(title: 'Application accepted', body: 'Your application was accepted.'),
        data: {'type': 'APPLICATION_ACCEPTED'},
      ),
    );
    await tester.pump(); // deliver the stream event
    await tester.pump(); // let the SnackBar animate in

    expect(find.text('Your application was accepted.'), findsOneWidget);
  });

  testWidgets('13. Tapping a notification while the app is running navigates via onMessageOpenedApp', (tester) async {
    final notificationService = MockNotificationService();
    when(() => notificationService.initialize()).thenAnswer((_) async {});
    when(() => notificationService.permissionStatus()).thenAnswer((_) async => AuthorizationStatus.denied);
    when(() => notificationService.onForegroundMessage).thenAnswer((_) => const Stream.empty());
    final tapController = StreamController<RemoteMessage>();
    addTearDown(tapController.close);
    when(() => notificationService.onNotificationTap).thenAnswer((_) => tapController.stream);
    when(() => notificationService.getInitialMessage()).thenAnswer((_) async => null);

    await tester.pumpWidget(
      buildTestApp(firebaseAuth: signedOutFirebaseAuth(), notificationService: notificationService),
    );
    await tester.pumpAndSettle();
    expect(find.text('Find work'), findsOneWidget); // starts on the dashboard

    tapController.add(
      const RemoteMessage(data: {'type': 'APPLICATION_ACCEPTED', 'entity_type': 'job_match', 'entity_id': 'match-1'}),
    );
    await tester.pumpAndSettle();

    // APPLICATION_ACCEPTED routes to My Applications (Step 11) - reached
    // here as an UNAUTHENTICATED user, so the router's own
    // redirect-and-return kicks in exactly like any other protected-route
    // attempt (Task 15/17) - proving the tap really did trigger real
    // navigation, not a no-op.
    expect(find.text('Enter your mobile number'), findsOneWidget);
  });

  testWidgets('14. A notification that launched the app from terminated navigates via getInitialMessage', (
    tester,
  ) async {
    final notificationService = MockNotificationService();
    when(() => notificationService.initialize()).thenAnswer((_) async {});
    when(() => notificationService.permissionStatus()).thenAnswer((_) async => AuthorizationStatus.denied);
    when(() => notificationService.onForegroundMessage).thenAnswer((_) => const Stream.empty());
    when(() => notificationService.onNotificationTap).thenAnswer((_) => const Stream.empty());
    when(() => notificationService.getInitialMessage()).thenAnswer(
      (_) async => const RemoteMessage(
        data: {'type': 'APPLICATION_ACCEPTED', 'entity_type': 'job_match', 'entity_id': 'match-1'},
      ),
    );

    await tester.pumpWidget(
      buildTestApp(firebaseAuth: signedOutFirebaseAuth(), notificationService: notificationService),
    );
    await tester.pumpAndSettle();

    expect(find.text('Enter your mobile number'), findsOneWidget); // navigated to the protected route, then redirected
  });
}
