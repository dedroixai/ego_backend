import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../routing/app_router.dart';
import 'notification_route_mapper.dart';

/// Wraps the whole app (`main.dart`) to handle push notifications
/// regardless of which screen is currently showing (Task 21 Steps 11-13) -
/// deliberately NOT scoped to any one screen (Step 19: "Do not put
/// notification logic inside individual screens").
///
/// - **Foreground** (Step 12): shows a non-blocking `SnackBar` via
///   [scaffoldMessengerKey] - never depends on the OS notification tray,
///   which `NotificationService.initialize()` has already suppressed on
///   iOS for exactly this reason.
/// - **Tap while running** (Step 11/13): `FirebaseMessaging.onMessageOpenedApp`.
/// - **Tap that launched the app from terminated** (Step 11/13):
///   `getInitialMessage()`, checked once at startup.
///
/// Both tap paths funnel through the same [notificationRoutePath] mapper
/// and the same navigation call - one code path, not two.
class PushNotificationListener extends ConsumerStatefulWidget {
  const PushNotificationListener({super.key, required this.scaffoldMessengerKey, required this.child});

  final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey;
  final Widget child;

  @override
  ConsumerState<PushNotificationListener> createState() => _PushNotificationListenerState();
}

class _PushNotificationListenerState extends ConsumerState<PushNotificationListener> {
  StreamSubscription<RemoteMessage>? _foregroundSubscription;
  StreamSubscription<RemoteMessage>? _tapSubscription;
  bool _checkedInitialMessage = false;

  @override
  void initState() {
    super.initState();
    final notificationService = ref.read(notificationServiceProvider);
    _foregroundSubscription = notificationService.onForegroundMessage.listen(_showForegroundBanner);
    _tapSubscription = notificationService.onNotificationTap.listen(_handleTap);
  }

  @override
  void dispose() {
    _foregroundSubscription?.cancel();
    _tapSubscription?.cancel();
    super.dispose();
  }

  void _showForegroundBanner(RemoteMessage message) {
    final text = message.notification?.body ?? message.notification?.title;
    if (text == null) return;
    widget.scaffoldMessengerKey.currentState?.showSnackBar(
      SnackBar(
        content: Text(text),
        action: SnackBarAction(label: 'View', onPressed: () => _handleTap(message)),
      ),
    );
  }

  void _handleTap(RemoteMessage message) {
    final data = message.data;
    final type = data['type'] as String?;
    if (type == null) return;
    final path = notificationRoutePath(
      type: type,
      entityType: data['entity_type'] as String?,
      entityId: data['entity_id'] as String?,
    );
    if (path == null) return;
    ref.read(goRouterProvider).push(path);
  }

  @override
  Widget build(BuildContext context) {
    // Checked once per widget lifetime, on the first build - `initState`
    // itself is too early to safely trigger navigation (no route tree
    // exists to push onto yet).
    if (!_checkedInitialMessage) {
      _checkedInitialMessage = true;
      ref.read(notificationServiceProvider).getInitialMessage().then((message) {
        if (message != null) _handleTap(message);
      });
    }
    return widget.child;
  }
}
