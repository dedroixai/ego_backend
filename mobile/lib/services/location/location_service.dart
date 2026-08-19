import 'package:geocoding/geocoding.dart' as geocoding;
import 'package:geolocator/geolocator.dart';

/// The ONLY file in this app that imports `package:geolocator` or
/// `package:geocoding` directly - every other layer depends on this
/// service, never on the plugins themselves (same principle
/// `FirebaseAuthService`/`NotificationService` already follow).
///
/// Resolves a device position to a human-readable place name - used for
/// the dashboard's title bar, and (via `DeviceLocationController`, which
/// can also be overridden manually when this fails) as the `location`
/// text passed to `NearbyJobsSection`/`NearbyWorkersSection`. That is
/// still a plain text substring match against `Job.location`/
/// `Worker.service_locations` (see `JobRepository.listJobs`'s `location`
/// param), never a coordinate-radius query - true distance-based
/// filtering would need backend changes this app doesn't have.
class LocationService {
  /// Current permission state, without prompting - callers check this
  /// before deciding whether to call [requestPermission].
  Future<LocationPermission> permissionStatus() => Geolocator.checkPermission();

  Future<LocationPermission> requestPermission() => Geolocator.requestPermission();

  Future<bool> isLocationServiceEnabled() => Geolocator.isLocationServiceEnabled();

  Future<Position> getCurrentPosition() {
    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.low),
    );
  }

  /// Forward-geocodes a free-text address (e.g. a `Job.location` string)
  /// to coordinates, for the Job Details embedded map. Returns a plain
  /// `(latitude, longitude)` record rather than a `latlong2` `LatLng` -
  /// this stays the only file that imports `package:geocoding`, and
  /// callers that need a map-library type build it themselves, the same
  /// boundary this class already keeps for [placeName]. Returns `null`
  /// (never throws) if the address doesn't resolve to anything - a job's
  /// free-text location isn't guaranteed to be geocodable, and the map
  /// widget treats that as "no map to show", not an error.
  Future<(double, double)?> coordinatesForAddress(String address) async {
    try {
      final locations = await geocoding.locationFromAddress(address);
      if (locations.isEmpty) return null;
      return (locations.first.latitude, locations.first.longitude);
    } on Exception {
      return null;
    }
  }

  /// Reverse-geocodes coordinates to a short "City, State" label - falls
  /// back to just whichever of locality/administrativeArea is non-empty
  /// if only one is available, and to `null` if the platform returns
  /// nothing usable (never throws a raw geocoding error up to the UI).
  Future<String?> placeName({required double latitude, required double longitude}) async {
    final placemarks = await geocoding.placemarkFromCoordinates(latitude, longitude);
    if (placemarks.isEmpty) return null;
    final placemark = placemarks.first;
    final city = placemark.locality?.trim();
    final state = placemark.administrativeArea?.trim();
    if (city != null && city.isNotEmpty && state != null && state.isNotEmpty) {
      return '$city, $state';
    }
    return (city?.isNotEmpty ?? false) ? city : (state?.isNotEmpty ?? false ? state : null);
  }
}
