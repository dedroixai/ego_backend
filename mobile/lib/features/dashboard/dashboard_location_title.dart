import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_spacing.dart';
import '../../core/theme/app_colors.dart';
import 'device_location_controller.dart';

/// The dashboard AppBar's title - the device's current "City, State"
/// (via [DeviceLocationController]), not the static "EGO" wordmark this
/// replaced. `AsyncData(null)` (permission denied/location off/geocoding
/// came back empty) and `AsyncError` (a genuinely unexpected exception)
/// both render the same neutral "Set your location" state.
///
/// Tapping (in any state) opens [_LocationDialog] - "use current
/// location" (re-resolves from the device) or type a city manually
/// (`DeviceLocationController.setManual`). This also drives "nearby
/// jobs"/"nearby workers" matching (see `NearbyJobsSection`/
/// `NearbyWorkersSection`), so a manual override matters beyond just
/// what's shown here - it's the same fix for "device location is
/// unavailable/wrong" either way.
class DashboardLocationTitle extends ConsumerWidget {
  const DashboardLocationTitle({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(deviceLocationControllerProvider);

    return GestureDetector(
      onTap: () => _showLocationDialog(context, ref),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.location_on, color: AppColors.accent, size: 20),
          const SizedBox(width: 6),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: switch (state) {
                AsyncLoading() => const [
                  Text(
                    'Detecting location…',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                AsyncData(:final value?) => [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          value,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const Icon(Icons.keyboard_arrow_down, size: 18),
                    ],
                  ),
                  const Text('INAIVU', style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                ],
                // "Set your location" (not "Location unavailable") - the
                // common case here is simply that the user hasn't picked
                // one yet (permission not granted, or denied once), not
                // an error condition, so the copy shouldn't read as one.
                // The trailing chevron makes this tappable state visually
                // consistent with the resolved-location row above.
                _ => const [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Set your location',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Icon(Icons.keyboard_arrow_down, size: 18),
                    ],
                  ),
                ],
              },
            ),
          ),
        ],
      ),
    );
  }

  void _showLocationDialog(BuildContext context, WidgetRef ref) {
    final currentValue = ref.read(deviceLocationControllerProvider).value;
    showDialog<void>(context: context, builder: (dialogContext) => _LocationDialog(currentValue: currentValue));
  }
}

class _LocationDialog extends ConsumerStatefulWidget {
  const _LocationDialog({required this.currentValue});

  final String? currentValue;

  @override
  ConsumerState<_LocationDialog> createState() => _LocationDialogState();
}

class _LocationDialogState extends ConsumerState<_LocationDialog> {
  late final _controller = TextEditingController(text: widget.currentValue ?? '');

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = ref.watch(deviceLocationControllerProvider).isLoading;

    return AlertDialog(
      title: const Text('Set your location'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _controller,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(hintText: "e.g. 'Kochi, Kerala'", labelText: 'City'),
          ),
          const SizedBox(height: AppSpacing.sm),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: isLoading
                  ? null
                  : () async {
                      await ref.read(deviceLocationControllerProvider.notifier).retry();
                      if (context.mounted) Navigator.of(context).pop();
                    },
              icon: isLoading
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.my_location, size: 18),
              label: const Text('Use current location'),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        TextButton(
          onPressed: () {
            final value = _controller.text.trim();
            if (value.isEmpty) return;
            ref.read(deviceLocationControllerProvider.notifier).setManual(value);
            Navigator.of(context).pop();
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
