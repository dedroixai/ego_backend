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
          child: Row(
            children: [
              for (final item in items)
                Expanded(
                  flex: item.tab == current ? 7 : 3,
                  child: _NavButton(
                    item: item,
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
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({required this.item, required this.selected, required this.onTap});

  final _NavItem item;
  final bool selected;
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
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              height: 52,
              padding: EdgeInsets.symmetric(horizontal: selected ? 14 : 0),
              decoration: BoxDecoration(
                color: selected ? AppColors.accent : Colors.transparent,
                borderRadius: BorderRadius.circular(30),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(item.icon, size: 22, color: selected ? Colors.white : Colors.white.withValues(alpha: 0.78)),
                  if (selected) ...[
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        item.label,
                        maxLines: 1,
                        overflow: TextOverflow.clip,
                        softWrap: false,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14.5),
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
