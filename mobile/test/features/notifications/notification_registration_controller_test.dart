import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../test_support/test_app.dart';

/// Task 21 Step 20 cases 10 ("token registration") and 11 ("token
/// refresh"), plus Step 6's "do not repeatedly request permission."
/// `NotificationRegistrationController` is watched by rebuilding the
/// real app (`buildTestApp`) - the same "the app, minus a network and a
/// Firebase project" philosophy as every other widget test in this
/// project, not an isolated unit test, since its whole job is reacting
/// to `authStateProvider` exactly as `main.dart` wires it.
void main() {
  testWidgets('10. Signing in with permission already authorized registers the current token, without prompting', (
    tester,
  ) async {
    final notificationService = MockNotificationService();
    when(() => notificationService.initialize()).thenAnswer((_) async {});
    when(() => notificationService.permissionStatus()).thenAnswer((_) async => AuthorizationStatus.authorized);
    when(() => notificationService.getToken()).thenAnswer((_) async => 'token-abc');
    when(() => notificationService.onTokenRefresh).thenAnswer((_) => const Stream.empty());
    when(() => notificationService.onForegroundMessage).thenAnswer((_) => const Stream.empty());
    when(() => notificationService.onNotificationTap).thenAnswer((_) => const Stream.empty());
    when(() => notificationService.getInitialMessage()).thenAnswer((_) async => null);

    final deviceTokenApiService = MockDeviceTokenApiService();
    when(
      () => deviceTokenApiService.registerToken(
        token: any(named: 'token'),
        platform: any(named: 'platform'),
      ),
    ).thenAnswer((_) async => {'device_token_id': 'id-1'});

    await tester.pumpWidget(
      buildTestApp(
        firebaseAuth: signedInFirebaseAuth().$1,
        notificationService: notificationService,
        deviceTokenApiService: deviceTokenApiService,
      ),
    );
    await tester.pumpAndSettle();

    verifyNever(() => notificationService.requestPermission()); // already authorized - never prompted (Step 6)
    verify(
      () => deviceTokenApiService.registerToken(
        token: 'token-abc',
        platform: any(named: 'platform'),
      ),
    ).called(1);
  });

  testWidgets('Signing in with permission not yet determined prompts once, then registers on success', (tester) async {
    final notificationService = MockNotificationService();
    when(() => notificationService.initialize()).thenAnswer((_) async {});
    when(() => notificationService.permissionStatus()).thenAnswer((_) async => AuthorizationStatus.notDetermined);
    when(() => notificationService.requestPermission()).thenAnswer((_) async => AuthorizationStatus.authorized);
    when(() => notificationService.getToken()).thenAnswer((_) async => 'token-xyz');
    when(() => notificationService.onTokenRefresh).thenAnswer((_) => const Stream.empty());
    when(() => notificationService.onForegroundMessage).thenAnswer((_) => const Stream.empty());
    when(() => notificationService.onNotificationTap).thenAnswer((_) => const Stream.empty());
    when(() => notificationService.getInitialMessage()).thenAnswer((_) async => null);

    final deviceTokenApiService = MockDeviceTokenApiService();
    when(
      () => deviceTokenApiService.registerToken(
        token: any(named: 'token'),
        platform: any(named: 'platform'),
      ),
    ).thenAnswer((_) async => {'device_token_id': 'id-1'});

    await tester.pumpWidget(
      buildTestApp(
        firebaseAuth: signedInFirebaseAuth().$1,
        notificationService: notificationService,
        deviceTokenApiService: deviceTokenApiService,
      ),
    );
    await tester.pumpAndSettle();

    verify(() => notificationService.requestPermission()).called(1);
    verify(
      () => deviceTokenApiService.registerToken(
        token: 'token-xyz',
        platform: any(named: 'platform'),
      ),
    ).called(1);
  });

  testWidgets('Denied permission registers no token and the app remains usable (Step 6)', (tester) async {
    final notificationService = MockNotificationService();
    when(() => notificationService.initialize()).thenAnswer((_) async {});
    when(() => notificationService.permissionStatus()).thenAnswer((_) async => AuthorizationStatus.denied);
    when(() => notificationService.onTokenRefresh).thenAnswer((_) => const Stream.empty());
    when(() => notificationService.onForegroundMessage).thenAnswer((_) => const Stream.empty());
    when(() => notificationService.onNotificationTap).thenAnswer((_) => const Stream.empty());
    when(() => notificationService.getInitialMessage()).thenAnswer((_) async => null);

    final deviceTokenApiService = MockDeviceTokenApiService();

    await tester.pumpWidget(
      buildTestApp(
        firebaseAuth: signedInFirebaseAuth().$1,
        notificationService: notificationService,
        deviceTokenApiService: deviceTokenApiService,
      ),
    );
    await tester.pumpAndSettle();

    verifyNever(() => notificationService.requestPermission());
    verifyNever(
      () => deviceTokenApiService.registerToken(
        token: any(named: 'token'),
        platform: any(named: 'platform'),
      ),
    );
    // The app itself is still up and showing the real dashboard - not
    // stuck on an error screen because notifications are off.
    expect(find.text('Find work'), findsOneWidget);
  });

  testWidgets('11. A token refresh event re-registers the new token', (tester) async {
    final notificationService = MockNotificationService();
    when(() => notificationService.initialize()).thenAnswer((_) async {});
    when(() => notificationService.permissionStatus()).thenAnswer((_) async => AuthorizationStatus.authorized);
    when(() => notificationService.getToken()).thenAnswer((_) async => 'token-original');
    final refreshController = StreamController<String>();
    addTearDown(refreshController.close);
    when(() => notificationService.onTokenRefresh).thenAnswer((_) => refreshController.stream);
    when(() => notificationService.onForegroundMessage).thenAnswer((_) => const Stream.empty());
    when(() => notificationService.onNotificationTap).thenAnswer((_) => const Stream.empty());
    when(() => notificationService.getInitialMessage()).thenAnswer((_) async => null);

    final deviceTokenApiService = MockDeviceTokenApiService();
    when(
      () => deviceTokenApiService.registerToken(
        token: any(named: 'token'),
        platform: any(named: 'platform'),
      ),
    ).thenAnswer((_) async => {'device_token_id': 'id-1'});

    await tester.pumpWidget(
      buildTestApp(
        firebaseAuth: signedInFirebaseAuth().$1,
        notificationService: notificationService,
        deviceTokenApiService: deviceTokenApiService,
      ),
    );
    await tester.pumpAndSettle();
    verify(
      () => deviceTokenApiService.registerToken(
        token: 'token-original',
        platform: any(named: 'platform'),
      ),
    ).called(1);

    refreshController.add('token-refreshed');
    await tester.pumpAndSettle();

    verify(
      () => deviceTokenApiService.registerToken(
        token: 'token-refreshed',
        platform: any(named: 'platform'),
      ),
    ).called(1);
  });
}
