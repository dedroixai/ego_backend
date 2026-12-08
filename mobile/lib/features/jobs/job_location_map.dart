import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';

/// Embedded map for Job Details - forward-geocodes the job's free-text
/// `location` (`LocationService.coordinatesForAddress`) to a point and
/// renders it with OpenStreetMap tiles (`flutter_map` - free, no API key,
/// see the "map provider" decision made when this was built). A job has
/// no stored coordinates (`Job.location` is plain text - see
/// `JobRepository.listJobs`'s doc comment), so this is always an
/// approximation of where the geocoder resolves that text to, not a
/// precise pin the business placed.
class JobLocationMap extends ConsumerStatefulWidget {
  const JobLocationMap({super.key, required this.location});

  final String location;

  @override
  ConsumerState<JobLocationMap> createState() => _JobLocationMapState();
}

class _JobLocationMapState extends ConsumerState<JobLocationMap> {
  late final Future<LatLng?> _pointFuture = _resolve();

  Future<LatLng?> _resolve() async {
    final coordinates = await ref.read(locationServiceProvider).coordinatesForAddress(widget.location);
    if (coordinates == null) return null;
    return LatLng(coordinates.$1, coordinates.$2);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<LatLng?>(
      future: _pointFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return _shell(child: const CircularProgressIndicator());
        }

        final point = snapshot.data;
        if (point == null) {
          return _shell(
            child: const Text(
              'Map unavailable for this location',
              style: TextStyle(color: AppColors.textSecondary),
              textAlign: TextAlign.center,
            ),
          );
        }

        return ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(
            height: 180,
            child: IgnorePointer(
              // The map is a "where this is" preview, not an interactive
              // navigation tool this app has no other use for - static
              // avoids a job details page accidentally capturing the
              // page's own scroll gesture inside a small embedded map.
              child: FlutterMap(
                options: MapOptions(initialCenter: point, initialZoom: 13),
                children: [
                  TileLayer(
                    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.inaivu.inaivuMobile',
                  ),
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: point,
                        width: 40,
                        height: 40,
                        child: const Icon(Icons.location_on, color: AppColors.accent, size: 40),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _shell({required Widget child}) {
    return Container(
      height: 180,
      width: double.infinity,
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16)),
      alignment: Alignment.center,
      child: child,
    );
  }
}
