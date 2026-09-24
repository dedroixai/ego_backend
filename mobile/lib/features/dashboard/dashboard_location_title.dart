import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../widgets/buttons/app_primary_button.dart';
import 'device_location_controller.dart';

/// The home header's location control - the device's current area (via
/// [DeviceLocationController]) or "Set location" when none is known.
/// Tapping opens [showLocationPicker] ("use current location" or type an
/// area manually - `DeviceLocationController.setManual`). This value also
/// drives "nearby jobs"/"nearby workers" matching.
///
/// [pill] = the guest header's grey pill (screens 03/04); otherwise the
/// compact inline "📍 Andheri East ▾" under the greeting (screens 10/15).
class DashboardLocationTitle extends ConsumerWidget {
  const DashboardLocationTitle({super.key, this.pill = true});

  final bool pill;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(deviceLocationControllerProvider);
    final label = switch (state) {
      AsyncLoading() => 'Detecting…',
      AsyncData(:final value?) => value.split(',').first.trim(),
      _ => 'Set location',
    };

    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.location_on_outlined, color: AppColors.accent, size: pill ? 19 : 17),
        SizedBox(width: pill ? 6 : 3),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontWeight: pill ? FontWeight.w700 : FontWeight.w800, fontSize: pill ? 14 : 16.5),
          ),
        ),
        const SizedBox(width: 4),
        const Icon(Icons.keyboard_arrow_down_rounded, size: 19),
      ],
    );

    if (!pill) {
      return InkWell(onTap: () => showLocationPicker(context), borderRadius: BorderRadius.circular(8), child: content);
    }
    return Material(
      color: AppColors.chip,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () => showLocationPicker(context),
        child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11), child: content),
      ),
    );
  }
}

/// Bottom sheet for choosing the area: detect from the device, or type it.
Future<void> showLocationPicker(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) => const _LocationSheet(),
  );
}

class _LocationSheet extends ConsumerStatefulWidget {
  const _LocationSheet();

  @override
  ConsumerState<_LocationSheet> createState() => _LocationSheetState();
}

class _LocationSheetState extends ConsumerState<_LocationSheet> {
  late final _controller = TextEditingController(text: ref.read(deviceLocationControllerProvider).value ?? '');

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    final value = _controller.text.trim();
    if (value.isEmpty) return;
    ref.read(deviceLocationControllerProvider.notifier).setManual(value);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = ref.watch(deviceLocationControllerProvider).isLoading;

    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Set your location', style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 6),
          Text('Used to show nearby work and workers.', style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 20),
          Material(
            color: AppColors.accentSoft,
            borderRadius: BorderRadius.circular(20),
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: isLoading
                  ? null
                  : () async {
                      await ref.read(deviceLocationControllerProvider.notifier).retry();
                      if (context.mounted) Navigator.of(context).pop();
                    },
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: const BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
                      child: isLoading
                          ? const Padding(
                              padding: EdgeInsets.all(11),
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.my_location_rounded, color: Colors.white, size: 20),
                    ),
                    const SizedBox(width: 14),
                    const Expanded(
                      child: Text('Use current location', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                    ),
                    const Icon(Icons.chevron_right_rounded),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _save(),
            decoration: const InputDecoration(
              hintText: 'Search area or city',
              prefixIcon: Padding(
                padding: EdgeInsets.only(left: 16, right: 8),
                child: Icon(Icons.location_on_outlined, color: AppColors.accent),
              ),
            ),
          ),
          const SizedBox(height: 16),
          AppPrimaryButton(label: 'Save', onPressed: _save),
        ],
      ),
    );
  }
}
