import 'package:flutter/material.dart';

import '../../core/constants/app_spacing.dart';
import '../../core/theme/app_colors.dart';
import '../cards/app_card.dart';

/// Shown in [JobListView]'s loading state instead of a bare spinner - a
/// live design pass called the old "spinner + 'Loading jobs...' text"
/// state "probably the weakest part of the current UI", leaving a large
/// empty area beneath it. A few cards shaped like the real thing (with a
/// gentle pulse, not static grey boxes) reads as "content is arriving",
/// not "the page is stuck".
class SkeletonJobList extends StatefulWidget {
  const SkeletonJobList({super.key, this.count = 3});

  final int count;

  @override
  State<SkeletonJobList> createState() => _SkeletonJobListState();
}

class _SkeletonJobListState extends State<SkeletonJobList> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(duration: const Duration(milliseconds: 900), vsync: this)
    ..repeat(reverse: true);
  late final _pulse = Tween(
    begin: 0.5,
    end: 1.0,
  ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _pulse,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < widget.count; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.sm),
            const _SkeletonJobCard(),
          ],
        ],
      ),
    );
  }
}

class _SkeletonJobCard extends StatelessWidget {
  const _SkeletonJobCard();

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16)),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _Bar(width: 140, height: 14),
                const SizedBox(height: AppSpacing.sm),
                const _Bar(width: 90, height: 11),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    // Flexible (not a bare fixed-width child) - a Row
                    // gives its children unbounded main-axis space unless
                    // they're flex-wrapped, so at narrow widths these
                    // otherwise render at their full requested size and
                    // overflow instead of shrinking (found live).
                    const Flexible(child: _Bar(width: 64, height: 18, radius: 999)),
                    const SizedBox(width: AppSpacing.xs),
                    const Flexible(child: _Bar(width: 60, height: 11)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.width, required this.height, this.radius = 6});

  final double width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(radius)),
    );
  }
}
