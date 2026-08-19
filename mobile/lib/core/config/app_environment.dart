/// The three deployment targets this app can be built for. Selected at
/// build/run time via `--dart-define=APP_ENV=...` - never hardcoded into
/// a source file that would need editing per-build.
enum AppEnvironment {
  development,
  staging,
  production;

  static AppEnvironment fromName(String name) {
    return AppEnvironment.values.firstWhere(
      (value) => value.name == name,
      orElse: () => AppEnvironment.development,
    );
  }
}
