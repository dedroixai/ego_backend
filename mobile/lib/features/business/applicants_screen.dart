import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_spacing.dart';
import '../../core/errors/app_exception.dart';
import '../../routing/route_paths.dart';
import '../../widgets/cards/applicant_card.dart';
import '../../widgets/feedback/empty_state.dart';
import '../../widgets/feedback/error_state.dart';
import '../../widgets/feedback/loading_indicator.dart';
import 'applicants_controller.dart';

/// `/business/jobs/:jobId/applications` (Task 19 Steps 2-4) -
/// `GET /jobs/{jobId}/applications` via `applicantsProvider(jobId)`. The
/// backend is the actual authorization boundary here (Step 3: "Do not
/// rely only on Flutter UI restrictions") - a non-owner business reaching
/// this route (e.g. a stale/guessed link) gets a real `403` from the
/// server, mapped by the existing centralized error handling to a clean
/// "You do not have permission to do that." `ErrorState` below, same as
/// any other error - no separate client-side ownership check duplicates
/// that here.
class ApplicantsScreen extends ConsumerWidget {
  const ApplicantsScreen({super.key, required this.jobId});

  final String jobId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final applicantsAsync = ref.watch(applicantsProvider(jobId));

    return Scaffold(
      appBar: AppBar(title: const Text('Applicants')),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async => ref.invalidate(applicantsProvider(jobId)),
          child: applicantsAsync.when(
            loading: () => const LoadingIndicator(message: 'Loading applicants...'),
            error: (error, _) => SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xxl),
                child: ErrorState(
                  message: error is AppException ? error.message : 'Something went wrong. Please try again.',
                  onRetry: () => ref.invalidate(applicantsProvider(jobId)),
                ),
              ),
            ),
            data: (applicants) {
              if (applicants.isEmpty) {
                return SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xxl),
                    child: const EmptyState(icon: Icons.people_outline, message: 'No applications yet.'),
                  ),
                );
              }
              return ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(AppSpacing.md),
                itemCount: applicants.length,
                separatorBuilder: (context, index) => const SizedBox(height: AppSpacing.sm),
                itemBuilder: (context, index) {
                  final applicant = applicants[index];
                  return ApplicantCard(
                    applicant: applicant,
                    onTap: () => context.push(
                      RoutePaths.businessApplicationDetailPath(applicant.application.matchId),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}
