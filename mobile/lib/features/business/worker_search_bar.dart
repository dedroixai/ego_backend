import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import 'nearby_workers_provider.dart';

/// Name/skill search for "Nearby workers" (business dashboard) - a real
/// backend search (`NearbyWorkersController.search()` -> `GET
/// /api/v1/workers?search=...`), mirroring `JobSearchBar` exactly (same
/// debounce-as-you-type behavior), just for hiring instead of finding
/// work.
class WorkerSearchBar extends ConsumerStatefulWidget {
  const WorkerSearchBar({super.key});

  @override
  ConsumerState<WorkerSearchBar> createState() => _WorkerSearchBarState();
}

class _WorkerSearchBarState extends ConsumerState<WorkerSearchBar> {
  final _controller = TextEditingController();
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      ref.read(nearbyWorkersProvider.notifier).search(value);
    });
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      onChanged: _onChanged,
      textInputAction: TextInputAction.search,
      onSubmitted: (value) {
        _debounce?.cancel();
        ref.read(nearbyWorkersProvider.notifier).search(value);
      },
      decoration: InputDecoration(
        hintText: "Search workers, e.g. 'Electrician'",
        prefixIcon: const Icon(Icons.search),
        suffixIcon: _controller.text.isEmpty
            ? null
            : IconButton(
                icon: const Icon(Icons.close, size: 20),
                color: AppColors.textSecondary,
                onPressed: () {
                  _controller.clear();
                  _debounce?.cancel();
                  ref.read(nearbyWorkersProvider.notifier).search('');
                  setState(() {});
                },
              ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: const BorderSide(color: AppColors.accent, width: 2),
        ),
      ),
      onTapOutside: (_) => FocusScope.of(context).unfocus(),
    );
  }
}
