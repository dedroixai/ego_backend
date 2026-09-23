import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../business/job_categories_provider.dart';
import 'job_list_controller.dart';

/// Real job categories (`GET /api/v1/job-categories`, via the same
/// `jobCategoriesProvider` the Create Job form already uses - Task 18)
/// as tappable filter chips - tapping one calls
/// `JobListController.filterByCategory`, a real backend `category_id`
/// filter (`JobRepository.listJobs`), not a client-side filter of
/// whatever page happens to already be loaded. Tapping the already-
/// selected chip clears the filter.
class CategoryChipsRow extends ConsumerWidget {
  const CategoryChipsRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categoriesAsync = ref.watch(jobCategoriesProvider);
    // Re-read on every rebuild (state changes whenever the filter
    // changes, so this is always current - see JobListController's doc
    // comment on `selectedCategoryId`).
    ref.watch(jobListProvider);
    final selectedCategoryId = ref.read(jobListProvider.notifier).selectedCategoryId;

    return categoriesAsync.when(
      loading: () => const SizedBox(height: 36),
      // Categories are secondary/decorative navigation, not core content
      // - if they fail to load, the job list itself (with its own error
      // handling) still works; this row just quietly disappears rather
      // than showing a second error state for the same page.
      error: (_, _) => const SizedBox.shrink(),
      data: (categories) {
        if (categories.isEmpty) return const SizedBox.shrink();
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final category in categories) ...[
                _CategoryChip(
                  label: category.name,
                  selected: category.categoryId == selectedCategoryId,
                  onTap: () => ref.read(jobListProvider.notifier).filterByCategory(category.categoryId),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.primary : AppColors.background,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: selected ? null : Border.all(color: AppColors.border, width: 1.2),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? AppColors.background : AppColors.textPrimary,
              fontWeight: FontWeight.w600,
              fontSize: 12.5,
            ),
          ),
        ),
      ),
    );
  }
}
