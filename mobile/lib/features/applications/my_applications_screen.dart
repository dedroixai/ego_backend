import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/app_exception.dart';
import '../../models/application.dart';
import '../../widgets/feedback/empty_state.dart';
import '../../widgets/feedback/error_state.dart';
import '../../widgets/feedback/loading_indicator.dart';
import '../../widgets/inaivu/inaivu_bottom_nav.dart';
import '../../widgets/inaivu/inaivu_kit.dart';
import 'application_card.dart';
import 'my_applications_controller.dart';

/// Screen 13 - "My applications", split into Active (pending), Hired
/// (accepted) and Past (rejected/withdrawn). Refreshes on open so a status
/// change made by the business shows up without a manual pull.
class MyApplicationsScreen extends ConsumerStatefulWidget {
  const MyApplicationsScreen({super.key});

  @override
  ConsumerState<MyApplicationsScreen> createState() => _MyApplicationsScreenState();
}

class _MyApplicationsScreenState extends ConsumerState<MyApplicationsScreen> {
  int _segment = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(myApplicationsProvider.notifier).refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final applicationsState = ref.watch(myApplicationsProvider);
    final all = applicationsState.value ?? const <Application>[];
    final active = all.where((a) => a.status == ApplicationStatus.pending).toList();
    final hired = all.where((a) => a.status == ApplicationStatus.accepted).toList();
    final past = all
        .where((a) => a.status != ApplicationStatus.pending && a.status != ApplicationStatus.accepted)
        .toList();
    final visible = [active, hired, past][_segment];

    return Scaffold(
      extendBody: true,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () => ref.read(myApplicationsProvider.notifier).refresh(),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 120),
            children: [
              const AccentHeadline('My applications'),
              const SizedBox(height: 18),
              SegmentedPills(
                labels: ['Active · ${active.length}', 'Hired · ${hired.length}', 'Past'],
                selectedIndex: _segment,
                height: 44,
                onChanged: (index) => setState(() => _segment = index),
              ),
              const SizedBox(height: 18),
              ...applicationsState.when(
                loading: () => [
                  const Padding(
                    padding: EdgeInsets.only(top: 40),
                    child: LoadingIndicator(message: 'Loading your applications...'),
                  ),
                ],
                error: (error, _) => [
                  Padding(
                    padding: const EdgeInsets.only(top: 40),
                    child: ErrorState(
                      message: error is AppException ? error.message : 'Something went wrong. Please try again.',
                      onRetry: () => ref.read(myApplicationsProvider.notifier).refresh(),
                    ),
                  ),
                ],
                data: (_) {
                  if (all.isEmpty) {
                    return const [
                      Padding(
                        padding: EdgeInsets.only(top: 40),
                        child: EmptyState(
                          icon: Icons.assignment_outlined,
                          message:
                              "You haven't applied to any jobs yet. Browse jobs from the dashboard to get started.",
                        ),
                      ),
                    ];
                  }
                  if (visible.isEmpty) {
                    return [
                      Padding(
                        padding: const EdgeInsets.only(top: 40),
                        child: EmptyState(
                          icon: Icons.inbox_outlined,
                          message: ['No active applications.', 'No hires yet.', 'Nothing here yet.'][_segment],
                        ),
                      ),
                    ];
                  }
                  return [
                    for (final application in visible) ...[
                      ApplicationCard(application: application),
                      const SizedBox(height: 12),
                    ],
                  ];
                },
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: const InaivuBottomNav(current: NavTab.applied),
    );
  }
}
