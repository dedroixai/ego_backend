import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_spacing.dart';
import 'job_list_controller.dart';
import 'job_list_view.dart';

/// `GET /api/v1/jobs`, full list (Task 16 Step 9/10) - public, reachable
/// with no sign-in. The dashboard's job-discovery preview
/// (`DashboardScreen`) and this screen share the same
/// [jobListProvider] state, so navigating here after seeing the preview
/// doesn't re-fetch or show a different result. Job Details
/// (`/jobs/:id`) stays a placeholder - explicitly deferred to the next
/// task (Step 10's own instruction).
class JobsScreen extends ConsumerWidget {
  const JobsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Browse jobs')),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => ref.read(jobListProvider.notifier).refresh(),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(AppSpacing.md),
            child: const JobListView(),
          ),
        ),
      ),
    );
  }
}
