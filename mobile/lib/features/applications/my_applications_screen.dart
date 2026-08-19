import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_spacing.dart';
import '../../core/errors/app_exception.dart';
import '../../widgets/feedback/empty_state.dart';
import '../../widgets/feedback/error_state.dart';
import '../../widgets/feedback/loading_indicator.dart';
import '../auth/sign_out_button.dart';
import 'application_card.dart';
import 'my_applications_controller.dart';

/// `GET /api/v1/applications/me` (Task 17 Step 11) - Worker-only,
/// protected by `app_router.dart`'s redirect (already in
/// `RoutePaths.protectedPaths` since Task 14 - Step 12 needed no new
/// wiring, only this real screen to replace the placeholder).
///
/// `ConsumerStatefulWidget` (not a plain `ConsumerWidget`, Task 19 Step
/// 14) specifically to refresh on entry: `myApplicationsProvider` is a
/// normal cached `AsyncNotifierProvider`, so simply `ref.watch`-ing it
/// would keep showing whatever was fetched the last time this screen (or
/// `ApplyButton`, which shares the same provider) built it - stale if a
/// Business accepted/rejected the application in the meantime. A real
/// user only has one way to learn about that: come back to this screen
/// and see the current status, not go hunting for a manual pull-to-refresh
/// gesture ("The Worker should NOT need to manually refresh").
class MyApplicationsScreen extends ConsumerStatefulWidget {
  const MyApplicationsScreen({super.key});

  @override
  ConsumerState<MyApplicationsScreen> createState() => _MyApplicationsScreenState();
}

class _MyApplicationsScreenState extends ConsumerState<MyApplicationsScreen> {
  @override
  void initState() {
    super.initState();
    // Post-frame, not a direct call here - `refresh()` touches provider
    // state, which Riverpod disallows synchronously during a widget's
    // own `initState`/`build`.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(myApplicationsProvider.notifier).refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final applicationsState = ref.watch(myApplicationsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('My applications'), actions: const [SignOutButton()]),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => ref.read(myApplicationsProvider.notifier).refresh(),
          child: applicationsState.when(
            loading: () => const LoadingIndicator(message: 'Loading your applications...'),
            error: (error, _) => SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xxl),
                child: ErrorState(
                  message: error is AppException ? error.message : 'Something went wrong. Please try again.',
                  onRetry: () => ref.read(myApplicationsProvider.notifier).refresh(),
                ),
              ),
            ),
            data: (applications) {
              if (applications.isEmpty) {
                return SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xxl),
                    child: const EmptyState(
                      icon: Icons.assignment_outlined,
                      message: "You haven't applied to any jobs yet. Browse jobs from the dashboard to get started.",
                    ),
                  ),
                );
              }
              return ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(AppSpacing.md),
                itemCount: applications.length,
                separatorBuilder: (context, index) => const SizedBox(height: AppSpacing.sm),
                itemBuilder: (context, index) => ApplicationCard(application: applications[index]),
              );
            },
          ),
        ),
      ),
    );
  }
}
