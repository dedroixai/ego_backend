/// Worker Mode / Business Mode (Step 9). This is a UI/navigation concept
/// ONLY - it decides which part of the app the user is currently looking
/// at (e.g. which nav items/actions are shown), nothing more.
///
/// IMPORTANT: this is never a security boundary. Switching to
/// [AppMode.business] does not grant any permission - every protected
/// Business action still goes through the exact same backend
/// authorization the API always enforces (`get_current_business`,
/// docs/access-control.md). A user with no Business profile can freely
/// flip the UI to Business mode and will simply get a real `403` from the
/// backend the moment they try a protected action - the same as if this
/// mode concept didn't exist at all. See `AppModeController`'s doc
/// comment for why this is never persisted to the backend either.
enum AppMode {
  worker,
  business;

  bool get isWorker => this == AppMode.worker;
  bool get isBusiness => this == AppMode.business;
}
