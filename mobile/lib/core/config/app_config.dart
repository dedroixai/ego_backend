import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;

import 'app_environment.dart';

/// Central, single source of truth for "which backend does this build talk
/// to." Nothing else in the app should read `String.fromEnvironment` or
/// construct a base URL - every other layer gets it from here.
///
/// Resolution order for the API base URL:
///   1. `--dart-define=API_BASE_URL=...` - always wins if provided. This is
///      the ONLY way to reach a backend from a physical device (see the
///      platform-default note below) and the required way to point a
///      release build at production (see [_developmentDefaultBaseUrl]).
///   2. A platform-aware development default - convenience only, for
///      running against a backend on the same development machine.
///
/// IMPORTANT (Step 11): on a physical Android/iOS device, `localhost`
/// resolves to the device itself, not your development machine - there is
/// no platform default that can work correctly for a physical device
/// automatically. Running against a physical device always requires an
/// explicit `--dart-define=API_BASE_URL=http://<your-machine-LAN-IP>:8000`.
/// See docs/flutter-development.md.
class AppConfig {
  const AppConfig._({required this.environment, required this.apiBaseUrl, required this.apiTimeout});

  final AppEnvironment environment;
  final String apiBaseUrl;
  final Duration apiTimeout;

  static AppConfig? _instance;

  /// Reads the compile-time `--dart-define` values once and caches the
  /// result. Call this exactly once, before `runApp` (see `main.dart`).
  factory AppConfig.load() {
    return _instance ??= _resolve();
  }

  /// Test-only escape hatch - lets tests construct an [AppConfig] pointing
  /// at a fake base URL without depending on `--dart-define` flags or
  /// mutating the real singleton.
  factory AppConfig.forTesting({
    AppEnvironment environment = AppEnvironment.development,
    String apiBaseUrl = 'http://localhost:8000',
    Duration apiTimeout = const Duration(seconds: 10),
  }) {
    return AppConfig._(environment: environment, apiBaseUrl: apiBaseUrl, apiTimeout: apiTimeout);
  }

  static AppConfig _resolve() {
    const envName = String.fromEnvironment('APP_ENV', defaultValue: 'development');
    const explicitBaseUrl = String.fromEnvironment('API_BASE_URL');
    const timeoutSeconds = int.fromEnvironment('API_TIMEOUT_SECONDS', defaultValue: 15);

    final environment = AppEnvironment.fromName(envName);

    if (explicitBaseUrl.isNotEmpty) {
      return AppConfig._(
        environment: environment,
        apiBaseUrl: explicitBaseUrl,
        apiTimeout: Duration(seconds: timeoutSeconds),
      );
    }

    if (environment == AppEnvironment.production) {
      // Deliberately not a guessed/hardcoded production URL - a build that
      // claims to be "production" without an explicit API_BASE_URL is a
      // misconfiguration, not something to silently paper over with a
      // placeholder that might be wrong.
      throw StateError(
        'APP_ENV=production requires an explicit '
        '--dart-define=API_BASE_URL=https://your-production-api.example.com '
        '- there is no safe default for production. See docs/flutter-development.md.',
      );
    }

    return AppConfig._(
      environment: environment,
      apiBaseUrl: _developmentDefaultBaseUrl(),
      apiTimeout: Duration(seconds: timeoutSeconds),
    );
  }

  /// Best-effort default for local development ONLY - convenient for the
  /// emulator/simulator/desktop/web targets this was verified against.
  /// Always overridable (and, for a physical device, MUST be overridden)
  /// via `--dart-define=API_BASE_URL=...`.
  static String _developmentDefaultBaseUrl() {
    if (kIsWeb) {
      return 'http://localhost:8000';
    }
    if (Platform.isAndroid) {
      // 10.0.2.2 is the Android emulator's alias for the host machine's
      // localhost - NOT a real IP, and it does not work on a physical device.
      return 'http://10.0.2.2:8000';
    }
    // iOS simulator and desktop (macOS/Windows/Linux) can all reach the
    // host machine's localhost directly.
    return 'http://localhost:8000';
  }

  @override
  String toString() => 'AppConfig(environment: ${environment.name}, apiBaseUrl: $apiBaseUrl)';
}
