import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../routing/route_paths.dart';
import 'app_mode.dart';
import 'app_mode_controller.dart';

/// Main mobile navigation (Task 16 Step 8) - a bottom nav bar whose
/// destinations depend on the current [AppMode]:
///
///   Worker:   Home | Jobs | Applications | Profile
///   Business: Home | My Jobs | Profile
///
/// (Business has no separate "Applicants" destination - viewing
/// applicants is inherently scoped to a specific job, reached from "My
/// Jobs", not a standalone screen this architecture has - Step 8: "Do not
/// create fake functionality" for a destination that doesn't exist.)
///
/// Every destination here routes to something REAL - either the actual
/// dashboard/jobs screens, or a `PlaceholderScreen` that's honestly
/// labeled "coming soon" (Step 8: "clearly mark as unavailable" is the
/// alternative to not exposing it at all - this app does the former).
/// "Home" is always index 0 because this bar is only shown on the
/// dashboard itself; tapping it while already there is a no-op.
class DashboardBottomNav extends ConsumerWidget {
  const DashboardBottomNav({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(appModeProvider);

    final destinations = switch (mode) {
      AppMode.worker => const [
        NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
        NavigationDestination(icon: Icon(Icons.work_outline), selectedIcon: Icon(Icons.work), label: 'Jobs'),
        NavigationDestination(
          icon: Icon(Icons.assignment_outlined),
          selectedIcon: Icon(Icons.assignment),
          label: 'Applications',
        ),
        NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Profile'),
      ],
      AppMode.business => const [
        NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
        NavigationDestination(
          icon: Icon(Icons.post_add_outlined),
          selectedIcon: Icon(Icons.post_add),
          label: 'My Jobs',
        ),
        NavigationDestination(icon: Icon(Icons.storefront_outlined), selectedIcon: Icon(Icons.storefront), label: 'Profile'),
      ],
    };

    final routesForMode = switch (mode) {
      AppMode.worker => const [RoutePaths.dashboard, RoutePaths.jobs, RoutePaths.applications, RoutePaths.workerProfile],
      AppMode.business => const [RoutePaths.dashboard, RoutePaths.businessJobs, RoutePaths.businessProfile],
    };

    // A floating rounded capsule (not an edge-to-edge bar) - Padding gives
    // it margin from the screen edges/bottom, the outer BoxShadow gives it
    // lift off the page, and ClipRRect keeps the NavigationBar's own
    // square corners from poking out past the capsule's rounded ones.
    // Colors/shapes are overridden locally (not in `app_theme.dart`) since
    // this is the only `NavigationBar` in the app.
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(32),
          boxShadow: [
            BoxShadow(color: AppColors.primary.withValues(alpha: 0.28), blurRadius: 24, offset: const Offset(0, 10)),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(32),
          child: Theme(
            data: Theme.of(context).copyWith(
              navigationBarTheme: NavigationBarThemeData(
                backgroundColor: AppColors.primary,
                surfaceTintColor: Colors.transparent,
                indicatorColor: AppColors.accent,
                indicatorShape: const StadiumBorder(),
                elevation: 0,
                height: 70,
                labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                iconTheme: WidgetStateProperty.resolveWith(
                  (states) => IconThemeData(
                    color: states.contains(WidgetState.selected) ? AppColors.primary : AppColors.cream.withValues(alpha: 0.6),
                    size: 22,
                  ),
                ),
                labelTextStyle: WidgetStateProperty.resolveWith(
                  (states) => TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: states.contains(WidgetState.selected) ? AppColors.cream : AppColors.cream.withValues(alpha: 0.6),
                  ),
                ),
              ),
            ),
            child: NavigationBar(
              selectedIndex: 0,
              destinations: destinations,
              onDestinationSelected: (index) {
                if (index == 0) return; // already home
                // push, not go - this bar is only ever shown ON the
                // dashboard (see class doc comment), so its destinations
                // are reached FROM home and need a way back TO it; `go()`
                // replaces the current route with no history to pop,
                // leaving every destination screen with no back button
                // and no nav bar of its own to return with - a real dead
                // end found live, not theoretical.
                context.push(routesForMode[index]);
              },
            ),
          ),
        ),
      ),
    );
  }
}
