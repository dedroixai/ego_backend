import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../widgets/inaivu/inaivu_bottom_nav.dart';
import '../../widgets/inaivu/inaivu_kit.dart';
import '../dashboard/worker_home.dart';
import 'job_list_controller.dart';
import 'job_list_view.dart';
import 'job_search_bar.dart';

/// `/jobs` - every open job, searchable and filterable by category. The
/// worker's "Jobs" tab and the home screen's "See all".
class JobsScreen extends ConsumerWidget {
  const JobsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(jobListProvider);
    final filtered = ref.read(jobListProvider.notifier).selectedCategoryId != null;

    return Scaffold(
      extendBody: true,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () => ref.read(jobListProvider.notifier).refresh(),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 120),
            children: [
              const AccentHeadline('Browse jobs'),
              const SizedBox(height: 18),
              SearchWithFilter(
                field: const JobSearchBar(),
                filterActive: filtered,
                onFilter: () => showJobFilterSheet(context, ref),
              ),
              const SizedBox(height: 18),
              const JobListView(shrinkWrap: true),
            ],
          ),
        ),
      ),
      bottomNavigationBar: const InaivuBottomNav(current: NavTab.jobs),
    );
  }
}
