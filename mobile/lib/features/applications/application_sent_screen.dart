import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../routing/route_paths.dart';
import '../../widgets/buttons/app_primary_button.dart';
import '../../widgets/buttons/app_secondary_button.dart';
import '../../widgets/cards/job_card.dart';
import '../../widgets/inaivu/inaivu_kit.dart';
import '../jobs/job_details_controller.dart';

/// Screen 12 - "Application sent". Pushed by `ApplyButton` only after the
/// backend has confirmed the application.
class ApplicationSentScreen extends ConsumerWidget {
  const ApplicationSentScreen({super.key, required this.jobId});

  final String jobId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final job = ref.watch(jobDetailsProvider(jobId)).value;
    final categoryName = job == null ? null : categoryNameFor(ref, job.categoryId);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: CircleIconButton(
                      icon: Icons.close_rounded,
                      tooltip: 'Close',
                      onTap: () => context.go(RoutePaths.dashboard),
                    ),
                  ),
                  const Spacer(flex: 2),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: const BoxDecoration(color: AppColors.accentSoft, shape: BoxShape.circle),
                      child: Container(
                        width: 84,
                        height: 84,
                        decoration: const BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
                        child: const Icon(Icons.check_rounded, color: Colors.white, size: 44),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text('Application sent', style: Theme.of(context).textTheme.headlineLarge),
                  const SizedBox(height: 10),
                  Text(
                    "The employer can now see your profile. We'll notify you when they reply.",
                    style: Theme.of(
                      context,
                    ).textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary, height: 1.45),
                  ),
                  if (job != null) ...[
                    const SizedBox(height: 22),
                    SurfaceCard(
                      onTap: () => context.pop(),
                      child: Row(
                        children: [
                          TradeTile(label: categoryName ?? job.title),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(job.title, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
                                const SizedBox(height: 4),
                                Text(
                                  '${jobSubtitle(categoryName, job)} · ${formatRupees(job.budget)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const Spacer(flex: 3),
                  AppPrimaryButton(label: 'View my applications', onPressed: () => context.go(RoutePaths.applications)),
                  const SizedBox(height: 12),
                  AppSecondaryButton(label: 'Keep browsing', onPressed: () => context.go(RoutePaths.dashboard)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
