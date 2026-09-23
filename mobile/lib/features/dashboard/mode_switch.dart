import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import 'app_mode.dart';
import 'app_mode_controller.dart';

/// The Worker Mode / Business Mode toggle - bound to [appModeProvider].
/// Switching modes never calls the backend or checks auth state; see
/// `app_mode_controller.dart`'s doc comment.
///
/// A plain segmented pill (selected = solid black, unselected = white) -
/// replaced an earlier large diagonal-seam switcher that a live design
/// pass flagged as "visually interesting but slightly busy" for something
/// this frequently used; a standard segmented control reads faster at a
/// glance and needs no custom clipping.
class ModeSwitch extends ConsumerWidget {
  const ModeSwitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(appModeProvider);
    final isWorker = mode.isWorker;

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(999)),
      child: Row(
        children: [
          Expanded(
            child: _SegmentTab(
              icon: Icons.handyman_outlined,
              label: 'Worker',
              selected: isWorker,
              onTap: () => ref.read(appModeProvider.notifier).setMode(AppMode.worker),
            ),
          ),
          Expanded(
            child: _SegmentTab(
              icon: Icons.storefront_outlined,
              label: 'Business',
              selected: !isWorker,
              onTap: () => ref.read(appModeProvider.notifier).setMode(AppMode.business),
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentTab extends StatelessWidget {
  const _SegmentTab({required this.icon, required this.label, required this.selected, required this.onTap});

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = selected ? AppColors.background : AppColors.textSecondary;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            color: selected ? AppColors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: foreground, size: 18),
              const SizedBox(width: 6),
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 200),
                style: TextStyle(color: foreground, fontWeight: selected ? FontWeight.w700 : FontWeight.w600, fontSize: 14),
                child: Text(label),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
