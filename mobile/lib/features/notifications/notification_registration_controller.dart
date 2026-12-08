import 'dart:async';
import 'dart:io' show Platform;

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';

/// Device-token registration (Task 21 Steps 4-6) - the ONE place this
/// happens, mirroring `CurrentInaivuUserController`'s established
/// `ref.listen(authStateProvider, ...)` shape exactly (Task 15):
///
///     Firebase Auth State -> authenticated -> NotificationService
///     (permission, token) -> DeviceTokenRepository.registerToken()
///     -> POST /api/v1/device-tokens -> FastAPI -> Supabase
///
/// Watched once from `main.dart`'s app root (`InaivuApp`), so it activates
/// as soon as the app starts and reacts for the rest of the session -
/// no screen triggers registration itself.
///
/// Step 6: permission is only ever REQUESTED (prompting the OS dialog)
/// when [NotificationService.permissionStatus] is `notDetermined` - an
/// already-decided `authorized`/`denied` is never re-prompted, satisfying
/// "do not repeatedly request permission every time the app opens." A
/// `denied` status stops here (Step 6: "the application should remain
/// usable if notifications are disabled") - no token is registered, no
/// error is shown, nothing else in the app is blocked.
class NotificationRegistrationController extends AsyncNotifier<void> {
  StreamSubscription<String>? _tokenRefreshSubscription;

  @override
  FutureOr<void> build() {
    ref.listen(authStateProvider, (previous, next) {
      if (previous?.status == next.status && previous?.firebaseUser?.uid == next.firebaseUser?.uid) {
        return;
      }
      if (next.isAuthenticated) {
        unawaited(_registerAndListenForRefresh());
      } else {
        _tokenRefreshSubscription?.cancel();
        _tokenRefreshSubscription = null;
      }
    });
    ref.onDispose(() => _tokenRefreshSubscription?.cancel());

    // `ref.listen` above only fires on FUTURE transitions, never for the
    // value `authStateProvider` already holds the first time this
    // controller builds - the same pitfall `CurrentInaivuUserController`
    // (Task 15) avoids by also checking the current state directly. Most
    // app launches happen while already signed in from a previous
    // session, so without this, registration would never run at all for
    // the common case - only for a sign-in that happens to occur DURING
    // the current app session.
    if (ref.read(authStateProvider).isAuthenticated) {
      unawaited(_registerAndListenForRefresh());
    }
  }

  Future<void> _registerAndListenForRefresh() async {
    final notificationService = ref.read(notificationServiceProvider);
    await notificationService.initialize();

    var status = await notificationService.permissionStatus();
    if (status == AuthorizationStatus.notDetermined) {
      status = await notificationService.requestPermission();
    }
    if (status != AuthorizationStatus.authorized && status != AuthorizationStatus.provisional) {
      return;
    }

    final currentToken = await notificationService.getToken();
    if (currentToken != null) {
      await _registerToken(currentToken);
    }

    // Step 5 - a device's token can be invalidated/replaced by FCM at any
    // time, not just at sign-in; re-register whenever that happens for
    // as long as this controller (i.e. the signed-in session) is alive.
    await _tokenRefreshSubscription?.cancel();
    _tokenRefreshSubscription = notificationService.onTokenRefresh.listen((newToken) {
      unawaited(_registerToken(newToken));
    });
  }

  Future<void> _registerToken(String token) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() {
      return ref.read(deviceTokenRepositoryProvider).registerToken(token: token, platform: _currentPlatform());
    });
  }

  String _currentPlatform() {
    if (kIsWeb) return 'web';
    return Platform.isIOS ? 'ios' : 'android';
  }
}

final notificationRegistrationControllerProvider = AsyncNotifierProvider<NotificationRegistrationController, void>(
  NotificationRegistrationController.new,
);
