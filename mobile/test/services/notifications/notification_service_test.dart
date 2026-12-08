import 'package:inaivu_mobile/services/notifications/notification_service.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockFirebaseMessaging extends Mock implements FirebaseMessaging {}

class MockNotificationSettings extends Mock implements NotificationSettings {}

/// Task 21 Step 20 case 8 ("FCM initialization") and case 9 ("permission
/// handling") - `NotificationService` unit tested directly against a
/// mocked `FirebaseMessaging`, WITHOUT a real Firebase project (mocktail
/// stands in, the same substitute `firebase_auth_service_test.dart`
/// established for `FirebaseAuth` in Task 15).
void main() {
  late MockFirebaseMessaging messaging;
  late NotificationService service;

  setUp(() {
    messaging = MockFirebaseMessaging();
    service = NotificationService(messaging);
  });

  test('initialize() suppresses the OS foreground presentation (Step 12 - the in-app banner is the only UI)', () async {
    when(
      () => messaging.setForegroundNotificationPresentationOptions(
        alert: any(named: 'alert'),
        badge: any(named: 'badge'),
        sound: any(named: 'sound'),
      ),
    ).thenAnswer((_) async {});

    await service.initialize();

    verify(
      () => messaging.setForegroundNotificationPresentationOptions(alert: false, badge: true, sound: false),
    ).called(1);
  });

  test('permissionStatus() reads the CURRENT status without prompting', () async {
    final settings = MockNotificationSettings();
    when(() => settings.authorizationStatus).thenReturn(AuthorizationStatus.authorized);
    when(() => messaging.getNotificationSettings()).thenAnswer((_) async => settings);

    final status = await service.permissionStatus();

    expect(status, AuthorizationStatus.authorized);
    verifyNever(() => messaging.requestPermission());
  });

  test('permissionStatus() reports notDetermined so a caller knows whether to prompt (Step 6)', () async {
    final settings = MockNotificationSettings();
    when(() => settings.authorizationStatus).thenReturn(AuthorizationStatus.notDetermined);
    when(() => messaging.getNotificationSettings()).thenAnswer((_) async => settings);

    expect(await service.permissionStatus(), AuthorizationStatus.notDetermined);
  });

  test('requestPermission() actually prompts and returns the resulting status', () async {
    final settings = MockNotificationSettings();
    when(() => settings.authorizationStatus).thenReturn(AuthorizationStatus.denied);
    when(
      () => messaging.requestPermission(
        alert: any(named: 'alert'),
        badge: any(named: 'badge'),
        sound: any(named: 'sound'),
      ),
    ).thenAnswer((_) async => settings);

    final status = await service.requestPermission();

    expect(status, AuthorizationStatus.denied);
    verify(() => messaging.requestPermission(alert: true, badge: true, sound: true)).called(1);
  });

  test('getToken() delegates to FirebaseMessaging and can return null (Step 6: app stays usable)', () async {
    when(() => messaging.getToken()).thenAnswer((_) async => null);

    expect(await service.getToken(), isNull);
  });

  test('getToken() returns the real token when available', () async {
    when(() => messaging.getToken()).thenAnswer((_) async => 'a-real-fcm-token');

    expect(await service.getToken(), 'a-real-fcm-token');
  });

  test('onTokenRefresh proxies the underlying stream (Step 5)', () {
    when(() => messaging.onTokenRefresh).thenAnswer((_) => Stream.value('new-token'));

    expect(service.onTokenRefresh, emits('new-token'));
  });

  test('getInitialMessage() delegates for cold-start tap handling (Step 11/13)', () async {
    when(() => messaging.getInitialMessage()).thenAnswer((_) async => null);

    expect(await service.getInitialMessage(), isNull);
  });
}
