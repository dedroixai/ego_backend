import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../routing/route_paths.dart';

/// Pieces of the "My profile" screen (14) shared by the worker and
/// business profiles.

/// The ink stats strip ("48 Jobs done | 4.8★ Rating | ₹21k This month").
class DarkStatsRow extends StatelessWidget {
  const DarkStatsRow({super.key, required this.stats});

  final List<(String, String)> stats;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(22)),
      child: IntrinsicHeight(
        child: Row(
          children: [
            for (var i = 0; i < stats.length; i++) ...[
              if (i > 0) VerticalDivider(width: 1, color: Colors.white.withValues(alpha: 0.14)),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 10, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        stats[i].$1,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w900),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        stats[i].$2,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.72), fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class ProfileMenuItem {
  const ProfileMenuItem({required this.icon, required this.label, required this.onTap, this.value});

  final IconData icon;
  final String label;
  final String? value;
  final VoidCallback onTap;
}

/// Bordered list of settings rows with a value and chevron on the right.
class ProfileMenu extends StatelessWidget {
  const ProfileMenu({super.key, required this.items});

  final List<ProfileMenuItem> items;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: AppColors.background,
        child: Column(
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) const Divider(height: 1),
              InkWell(
                onTap: items[i].onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
                  child: Row(
                    children: [
                      Icon(items[i].icon, size: 22, color: AppColors.textPrimary),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          items[i].label,
                          style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                      if (items[i].value != null)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Text(
                            items[i].value!,
                            style: const TextStyle(fontSize: 13.5, color: AppColors.textSecondary),
                          ),
                        ),
                      const Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The red "Log out" link - same sign-out flow as `SignOutButton`
/// (Firebase sign-out, then back to the public dashboard).
class LogOutLink extends ConsumerWidget {
  const LogOutLink({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.accentDeep,
          padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 12),
        ),
        onPressed: () async {
          await ref.read(authRepositoryProvider).signOut();
          if (context.mounted) context.go(RoutePaths.dashboard);
        },
        child: const Text('Log out', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
      ),
    );
  }
}
