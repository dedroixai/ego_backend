import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import 'job_list_controller.dart';

/// Title search for the job list - a real backend search (`JobListController
/// .search()` -> `JobRepository.listJobs(search: ...)` -> `GET
/// /api/v1/jobs?search=...`), not a client-side filter of whatever page
/// happens to already be loaded. Shared by the dashboard's job preview and
/// the full `/jobs` screen, same as `JobListView` itself, since both read
/// `jobListProvider`.
///
/// Submits on every keystroke change via `onChanged` debounced by a short
/// timer, rather than only on submit - the reference UI this was modeled
/// on searches as you type; a plain "search on submit" would mean tapping
/// the keyboard's search button every time, which reads as sluggish by
/// comparison.
class JobSearchBar extends ConsumerStatefulWidget {
  const JobSearchBar({super.key});

  @override
  ConsumerState<JobSearchBar> createState() => _JobSearchBarState();
}

class _JobSearchBarState extends ConsumerState<JobSearchBar> {
  final _controller = TextEditingController();
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    setState(() {}); // refresh the clear-icon's visibility immediately
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      ref.read(jobListProvider.notifier).search(value);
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
        ref.read(jobListProvider.notifier).search(value);
      },
      decoration: InputDecoration(
        hintText: "Search jobs, e.g. 'Electrician'",
        prefixIcon: const Icon(Icons.search),
        suffixIcon: _controller.text.isEmpty
            ? null
            : IconButton(
                icon: const Icon(Icons.close, size: 20),
                color: AppColors.textSecondary,
                onPressed: () {
                  _controller.clear();
                  _debounce?.cancel();
                  ref.read(jobListProvider.notifier).search('');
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
