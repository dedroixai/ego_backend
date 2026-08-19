import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../core/providers.dart';

/// Resolves the device's current "City, State" for the dashboard's title
/// bar - also the value `NearbyJobsSection`/`NearbyWorkersSection` match
/// against (see `LocationService`'s doc comment for the substring-match
/// caveat, not a coordinate-radius query).
///
/// `AsyncData(null)` deliberately means "tried, but no location available"
/// (permission denied, location services off, or geocoding returned
/// nothing) - a clean, expected outcome, not an error. The dashboard must
/// stay fully usable either way (same "app remains usable if permission
/// is denied" principle `NotificationRegistrationController`, Task 21,
/// already established) - only a genuinely unexpected exception becomes
/// `AsyncError`.
///
/// Requests permission at most once per app session if the current status
/// is `denied` (never re-prompts after `deniedForever` - the OS itself
/// won't show the dialog again at that point anyway; [retry] instead
/// opens the app's Settings page so the user can grant it there).
class DeviceLocationController extends AsyncNotifier<String?> {
  @override
  FutureOr<String?> build() => _resolve();

  Future<void> retry() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(_resolve);
  }

  /// Overrides the resolved location with a user-typed value - the
  /// manual fallback for when device location is unavailable (denied
  /// permission, GPS off, a simulator with no location set) or simply
  /// wrong. Stays in effect until [retry] is called again, which
  /// discards it and re-resolves from the device.
  void setManual(String location) {
    state = AsyncData(location);
  }

  /// Opens the OS Settings app to this app's permission page - the only
  /// way forward once permission is `deniedForever`.
  Future<void> openSettings() async {
    await Geolocator.openAppSettings();
  }

  Future<String?> _resolve() async {
    final service = ref.read(locationServiceProvider);

    if (!await service.isLocationServiceEnabled()) return null;

    var status = await service.permissionStatus();
    if (status == LocationPermission.denied) {
      status = await service.requestPermission();
    }
    if (status != LocationPermission.whileInUse && status != LocationPermission.always) {
      return null;
    }

    final position = await service.getCurrentPosition();
    return service.placeName(latitude: position.latitude, longitude: position.longitude);
  }
}

final deviceLocationControllerProvider = AsyncNotifierProvider<DeviceLocationController, String?>(
  DeviceLocationController.new,
);
