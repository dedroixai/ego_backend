import 'package:firebase_messaging/firebase_messaging.dart';

/// The ONE place this app talks to `firebase_messaging` (Task 21 Step
/// 19) - initialize Firebase Messaging, request permission, get/refresh
/// the FCM token, and expose foreground-message/notification-tap
/// streams. No screen imports `firebase_messaging` directly; every
/// consumer (the registration controller, the foreground-banner
/// listener, the tap-navigation listener) depends on this class instead.
///
/// This class deliberately does NOT decide what a notification MEANS or
/// where a tap should navigate - Step 2's architecture is explicit that
/// Flutter's job is obtain/receive/display/hand-off, never decide WHO
/// should be notified or WHAT it means; that's `RemoteMessage.data`
/// (produced by the backend's `NotificationService.notify`, Task 21
/// Step 10) being interpreted by a separate routing layer
/// (`lib/features/notifications/notification_tap_controller.dart`).
class NotificationService {
  NotificationService(this._messaging);

  final FirebaseMessaging _messaging;

  /// iOS-only in effect (Android has no equivalent call) - suppresses
  /// the OS's own foreground banner so THIS app's in-app banner (Step
  /// 12) is the only foreground UI, never a duplicate. Call once, early
  /// (`main.dart`), before any message can arrive.
  Future<void> initialize() async {
    await _messaging.setForegroundNotificationPresentationOptions(alert: false, badge: true, sound: false);
  }

  /// The current permission status, WITHOUT prompting - use this to
  /// decide whether [requestPermission] even needs to be called (Step 6:
  /// "Do not repeatedly request permission every time the app opens").
  Future<AuthorizationStatus> permissionStatus() async {
    final settings = await _messaging.getNotificationSettings();
    return settings.authorizationStatus;
  }

  /// Actually prompts the OS permission dialog - callers should check
  /// [permissionStatus] first and only call this when it's
  /// `notDetermined` (see `notification_registration_controller.dart`).
  Future<AuthorizationStatus> requestPermission() async {
    final settings = await _messaging.requestPermission(alert: true, badge: true, sound: true);
    return settings.authorizationStatus;
  }

  /// `null` if permission hasn't been granted, or no token is available
  /// yet (e.g. no real Firebase project configured - see
  /// docs/flutter-development.md) - callers must treat that as "nothing
  /// to register," not an error (Step 6: "the application should remain
  /// usable if notifications are disabled").
  Future<String?> getToken() => _messaging.getToken();

  /// Fires with a NEW token value whenever FCM invalidates the old one
  /// (Step 5) - there is no way to learn the OLD token's value from this
  /// API; re-registering the new one (same backend endpoint, an upsert)
  /// is the entire refresh flow.
  Stream<String> get onTokenRefresh => _messaging.onTokenRefresh;

  /// A notification arrived while the app was in the FOREGROUND (Step
  /// 12) - the OS tray was never involved.
  Stream<RemoteMessage> get onForegroundMessage => FirebaseMessaging.onMessage;

  /// The user tapped a notification and the app was already
  /// running (backgrounded, not terminated) - Step 11/13.
  Stream<RemoteMessage> get onNotificationTap => FirebaseMessaging.onMessageOpenedApp;

  /// The app was launched (cold start) BY tapping a notification - the
  /// `onNotificationTap` stream above only covers taps while already
  /// running, so this is checked once at startup to cover the terminated
  /// case too (Step 11/13).
  Future<RemoteMessage?> getInitialMessage() => _messaging.getInitialMessage();
}
