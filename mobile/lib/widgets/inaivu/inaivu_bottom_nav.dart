import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../features/dashboard/app_mode.dart';
import '../../features/dashboard/app_mode_controller.dart';
import '../../routing/route_paths.dart';

/// Every destination the floating nav can highlight.
enum NavTab { home, jobs, applied, profile, post, applicants }

class _NavItem {
  const _NavItem(this.tab, this.icon, this.label, this.path, {this.push = false});

  final NavTab tab;
  final IconData icon;
  final String label;
  final String path;

  /// Flows (posting a job) are pushed on top so they can be backed out of;
  /// tab roots are swapped in with `go`.
  final bool push;
}

const _workerItems = [
  _NavItem(NavTab.home, Icons.home_outlined, 'Home', RoutePaths.dashboard),
  _NavItem(NavTab.jobs, Icons.work_outline_rounded, 'Jobs', RoutePaths.jobs),
  _NavItem(NavTab.applied, Icons.assignment_outlined, 'Applied', RoutePaths.applications),
  _NavItem(NavTab.profile, Icons.person_outline_rounded, 'Profile', RoutePaths.workerProfile),
];

const _businessItems = [
  _NavItem(NavTab.home, Icons.home_outlined, 'Home', RoutePaths.dashboard),
  _NavItem(NavTab.post, Icons.add_rounded, 'Post job', RoutePaths.businessJobCreate, push: true),
  _NavItem(NavTab.applicants, Icons.people_outline_rounded, 'Applicants', RoutePaths.businessJobs),
  _NavItem(NavTab.profile, Icons.person_outline_rounded, 'Profile', RoutePaths.businessProfile),
];

/// The redesign's floating ink capsule nav - the active destination is a
/// red pill with its label, the rest are icon-only. Destinations follow
/// the current [AppMode] (Worker: Home/Jobs/Applied/Profile, Business:
/// Home/Post/Applicants/Profile).
class InaivuBottomNav extends ConsumerWidget {
  const InaivuBottomNav({super.key, required this.current});

  final NavTab current;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(appModeProvider);
    final items = mode == AppMode.worker ? _workerItems : _businessItems;

    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 12),
      child: Center(
        heightFactor: 1,
        // A compact capsule (as designed) - it never stretches across a
        // tablet/desktop window, so the icons stay close together.
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Container(
              height: 66,
              padding: const EdgeInsets.symmetric(horizontal: 7),
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(40),
                boxShadow: [
                  BoxShadow(color: Colors.black.withValues(alpha: 0.22), blurRadius: 24, offset: const Offset(0, 10)),
                ],
              ),
              // Narrow phones (~320px) get slightly tighter pills so the
              // longest label ("Applicants") still fits on one line.
              child: LayoutBuilder(
                builder: (context, constraints) => Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (final item in items)
                      Flexible(
                        // Only the selected pill has a label; letting it shrink
                        // (with an ellipsis) means it can never overflow.
                        flex: item.tab == current ? 1 : 0,
                        child: _NavButton(
                          item: item,
                          compact: constraints.maxWidth < 300,
                          selected: item.tab == current,
                          onTap: () {
                            if (item.tab == current) return;
                            if (item.push) {
                              context.push(item.path);
                            } else {
                              context.go(item.path);
                            }
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({required this.item, required this.selected, required this.onTap, this.compact = false});

  final _NavItem item;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: item.label,
      child: Semantics(
        button: true,
        selected: selected,
        label: item.label,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              height: 52,
              constraints: BoxConstraints(minWidth: compact ? 44 : 52),
              padding: EdgeInsets.symmetric(horizontal: selected ? (compact ? 12 : 16) : 0),
              decoration: BoxDecoration(
                color: selected ? AppColors.accent : Colors.transparent,
                borderRadius: BorderRadius.circular(30),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(item.icon, size: 22, color: selected ? Colors.white : Colors.white.withValues(alpha: 0.78)),
                  if (selected) ...[
                    SizedBox(width: compact ? 5 : 7),
                    Flexible(
                      child: Text(
                        item.label,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: compact ? 13 : 14.5,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
