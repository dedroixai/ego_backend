import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_spacing.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../routing/route_paths.dart';
import '../business/business_capabilities_section.dart';
import '../business/nearby_workers_section.dart';
import '../business/worker_search_bar.dart';
import '../jobs/category_chips_row.dart';
import '../jobs/job_list_controller.dart';
import '../jobs/job_list_view.dart';
import '../jobs/job_search_bar.dart';
import '../jobs/nearby_jobs_section.dart';
import '../worker/worker_capabilities_section.dart';
import 'ad_space_banner.dart';
import 'app_mode.dart';
import 'app_mode_controller.dart';
import 'auth_indicator.dart';
import 'dashboard_bottom_nav.dart';
import 'dashboard_location_title.dart';
import 'mode_switch.dart';
import 'promo_banner.dart';

/// The app's entry landing screen (Task 16) - `/dashboard` is
/// [RoutePaths.dashboard] and the router's `initialLocation`
/// (`lib/routing/app_router.dart`), reachable with NO sign-in required.
/// "The application must NOT open on the login screen" - this screen (not
/// `SignInScreen`) is what a fresh launch shows, for both an
/// unauthenticated AND an authenticated user; only specific protected
/// actions trigger the router's sign-in redirect (Step 7/11).
///
/// Layout:
///   Top:  location title bar, notifications/profile actions
///   Body: a small "sign in" notice (only if signed out) -> the blended
///         mode-switch + search card -> mode-dependent content
///   Bottom: mode-dependent navigation (`DashboardBottomNav`)
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(appModeProvider);
    final authState = ref.watch(authStateProvider);
    final isSignedIn = authState.isAuthenticated;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        title: const DashboardLocationTitle(),
        actions: [
          // Notifications require sign-in (Task 21) - hidden rather than
          // shown-then-redirected, matching this app's established
          // "only real/reachable destinations" navigation principle.
          if (isSignedIn)
            IconButton(
              icon: const Icon(Icons.notifications_outlined),
              tooltip: 'Notifications',
              visualDensity: VisualDensity.compact,
              onPressed: () => context.push(RoutePaths.notifications),
            ),
          const Padding(padding: EdgeInsets.only(right: AppSpacing.xs), child: AuthIndicator()),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => ref.read(jobListProvider.notifier).refresh(),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // A small, auto-width notice directly under the title bar
                // - not the old full-width "Sign in to..." card, which
                // took up real estate mode-dependent content used to have
                // to compete with further down the page.
                if (!isSignedIn) ...[
                  Align(alignment: Alignment.centerLeft, child: _SignInNotice(mode: mode)),
                  const SizedBox(height: AppSpacing.sm),
                ],
                // ONE shared panel for the switch, search bar, ad space,
                // and promo chips (Worker mode) - matching the reference
                // UI, where all of these sit on a single continuous
                // color-blocked background (its blue), not as separate
                // cards with page-level gaps between them. Ours uses
                // `orange` for that shared background - AdSpaceBanner
                // switches to a cream fill (see its own file) so it still
                // reads as an independent card floating on top, rather
                // than disappearing into an identically-colored parent.
                // See ModeSwitch's doc comment for why it doesn't round
                // its own corners here.
                Container(
                  decoration: BoxDecoration(
                    color: AppColors.orange,
                    borderRadius: BorderRadius.circular(24),
                    // Plain neutral shadow, not orange-tinted - a
                    // colored glow behind a panel that's mostly
                    // black/cream (Business mode, where ModeSwitch is
                    // the only content) read as a mismatched artifact
                    // rather than a shadow, found from a live screenshot.
                    boxShadow: [
                      BoxShadow(color: AppColors.primary.withValues(alpha: 0.12), blurRadius: 12, offset: const Offset(0, 4)),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const ModeSwitch(),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(AppSpacing.sm, AppSpacing.sm, AppSpacing.sm, 0),
                          child: mode == AppMode.worker ? const JobSearchBar() : const WorkerSearchBar(),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(AppSpacing.sm, AppSpacing.md, AppSpacing.sm, 0),
                          child: AdSpaceBanner(mode: mode),
                        ),
                        const Padding(
                          padding: EdgeInsets.fromLTRB(AppSpacing.sm, AppSpacing.md, AppSpacing.sm, AppSpacing.md),
                          child: Align(alignment: Alignment.centerLeft, child: PromoBanner()),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                switch (mode) {
                  AppMode.worker => const _WorkerContent(),
                  AppMode.business => const _BusinessContent(),
                },
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: const DashboardBottomNav(),
    );
  }
}

/// The compact "you're not signed in" notice - a small pill, not a full-
/// width card, so it reads as a notice rather than a blocking wall.
class _SignInNotice extends StatelessWidget {
  const _SignInNotice({required this.mode});

  final AppMode mode;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () => context.go(RoutePaths.signIn),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.info_outline, size: 16, color: AppColors.accent),
              const SizedBox(width: 6),
              Text(
                mode == AppMode.worker ? 'Sign in to apply for jobs' : 'Sign in to post jobs',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right, size: 16),
            ],
          ),
        ),
      ),
    );
  }
}

class _WorkerContent extends ConsumerWidget {
  const _WorkerContent();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isSignedIn = ref.watch(authStateProvider).isAuthenticated;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isSignedIn) ...[const WorkerCapabilitiesSection(), const SizedBox(height: AppSpacing.lg)],
        const CategoryChipsRow(),
        const SizedBox(height: AppSpacing.lg),
        const NearbyJobsSection(),
        Text('Available jobs', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: AppSpacing.md),
        const JobListView(limit: 5),
      ],
    );
  }
}

class _BusinessContent extends ConsumerWidget {
  const _BusinessContent();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isSignedIn = ref.watch(authStateProvider).isAuthenticated;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isSignedIn) ...[const BusinessCapabilitiesSection(), const SizedBox(height: AppSpacing.lg)],
        const NearbyWorkersSection(),
      ],
    );
  }
}
