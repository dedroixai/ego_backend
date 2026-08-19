import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import 'app_mode.dart';
import 'app_mode_controller.dart';

/// The Worker Mode / Business Mode toggle (Step 9) - bound to
/// [appModeProvider]. Switching modes never calls the backend or checks
/// auth state; see `app_mode_controller.dart`'s doc comment.
///
/// A large, full-width diagonal-seam switcher (icon over label, one side
/// bold-filled and "active," the other muted) rather than a standard
/// Material `SegmentedButton` - the visual language asked for explicitly,
/// built with our own palette (`app_colors.dart`, sampled from the "Ego
/// for Work" decks), not the reference screenshot's own colors.
///
/// Deliberately does NOT round its own corners - `DashboardScreen` wraps
/// this together with the search bar in one shared `ClipRRect` so the two
/// blend into a single continuous rounded panel (matching the reference
/// UI's tabs+search-bar card), rather than reading as two separate boxes
/// stacked with a gap. Rounding here too would show a seam where this
/// widget's own rounded bottom corners meet the search bar right below.
class ModeSwitch extends ConsumerWidget {
  const ModeSwitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(appModeProvider);
    final isWorker = mode.isWorker;

    return SizedBox(
      height: 84,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipPath(
            clipper: const _DiagonalClipper(isLeft: true),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              color: isWorker ? AppColors.primary : AppColors.surface,
            ),
          ),
          ClipPath(
            clipper: const _DiagonalClipper(isLeft: false),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              color: isWorker ? AppColors.surface : AppColors.primary,
            ),
          ),
          Row(
            children: [
              Expanded(
                child: _ModeTab(
                  icon: Icons.handyman_outlined,
                  label: 'Worker',
                  active: isWorker,
                  onTap: () => ref.read(appModeProvider.notifier).setMode(AppMode.worker),
                ),
              ),
              Expanded(
                child: _ModeTab(
                  icon: Icons.storefront_outlined,
                  label: 'Business',
                  active: !isWorker,
                  onTap: () => ref.read(appModeProvider.notifier).setMode(AppMode.business),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The angled seam between the two halves - both clippers reference the
/// FULL container width so the diagonal edges line up exactly, each
/// covering its own half plus a [_skew]-wide overlap toward the middle.
const _skew = 28.0;

class _DiagonalClipper extends CustomClipper<Path> {
  const _DiagonalClipper({required this.isLeft});

  final bool isLeft;

  @override
  Path getClip(Size size) {
    final midX = size.width / 2;
    final path = Path();
    if (isLeft) {
      path
        ..moveTo(0, 0)
        ..lineTo(midX + _skew, 0)
        ..lineTo(midX - _skew, size.height)
        ..lineTo(0, size.height);
    } else {
      path
        ..moveTo(midX + _skew, 0)
        ..lineTo(size.width, 0)
        ..lineTo(size.width, size.height)
        ..lineTo(midX - _skew, size.height);
    }
    return path..close();
  }

  @override
  bool shouldReclip(covariant _DiagonalClipper oldClipper) => oldClipper.isLeft != isLeft;
}

class _ModeTab extends StatelessWidget {
  const _ModeTab({required this.icon, required this.label, required this.active, required this.onTap});

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = active ? AppColors.background : AppColors.textSecondary;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        // No splash/highlight - each tab's InkWell sits in a plain
        // rectangular half, but the color underneath it is clipped to a
        // DIAGONAL shape (ClipPath, in the parent) - an unclipped
        // circular ink splash spilling past that diagonal seam into the
        // other tab's visual region is exactly the "selection highlight
        // not matching" bug found live. The color/weight transition
        // already in this widget is enough tap feedback on its own.
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        child: AnimatedDefaultTextStyle(
          duration: const Duration(milliseconds: 200),
          style: TextStyle(
            color: foreground,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            fontSize: active ? 16 : 14,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: foreground, size: active ? 26 : 22),
              const SizedBox(height: 4),
              Text(label),
            ],
          ),
        ),
      ),
    );
  }
}
