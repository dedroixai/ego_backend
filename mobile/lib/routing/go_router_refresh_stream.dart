import 'dart:async';

import 'package:flutter/foundation.dart';

/// Adapts a `Stream` (here, Firebase's `authStateChanges()`) into the
/// `Listenable` `go_router`'s `refreshListenable` expects, so a redirect
/// decision (`app_router.dart`) is re-evaluated the moment sign-in state
/// actually changes - not just on the next manual navigation. Standard
/// go_router integration pattern, not project-specific.
class GoRouterRefreshStream extends ChangeNotifier {
  GoRouterRefreshStream(Stream<dynamic> stream) {
    _subscription = stream.asBroadcastStream().listen((_) => notifyListeners());
  }

  late final StreamSubscription<dynamic> _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
