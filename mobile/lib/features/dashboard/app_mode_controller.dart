import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_mode.dart';

/// Holds the current [AppMode] - pure, in-memory Riverpod state, reset
/// every app launch (defaults to [AppMode.worker]). Deliberately NOT
/// persisted anywhere (not to Supabase via the backend, not even to local
/// device storage) - Step 9 explicitly asks for UI/application state
/// only, and persisting it would risk it being mistaken for something
/// backend-authoritative (see `AppMode`'s doc comment on why it's never a
/// security mechanism).
class AppModeController extends Notifier<AppMode> {
  @override
  AppMode build() => AppMode.worker;

  void setMode(AppMode mode) => state = mode;

  void toggle() => state = state.isWorker ? AppMode.business : AppMode.worker;
}

final appModeProvider = NotifierProvider<AppModeController, AppMode>(AppModeController.new);
