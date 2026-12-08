import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/providers.dart';
import '../../features/business/job_categories_provider.dart';
import '../../models/job.dart';
import '../../models/job_category.dart';
import '../inaivu/inaivu_kit.dart';

/// Category name for a job, or `null` while categories load / if unknown.
String? categoryNameFor(WidgetRef ref, String categoryId) {
  final categories = ref.watch(jobCategoriesProvider).value;
  return categories
      ?.cast<JobCategory?>()
      .firstWhere((category) => category?.categoryId == categoryId, orElse: () => null)
      ?.name;
}

/// The image to show for a job: its real photo, else the backend's
/// generated default (`default_image_url`, a path relative to the API
/// base URL), else `null`.
String? jobDisplayImageUrl(WidgetRef ref, Job job) {
  if (job.imageUrl != null) return job.imageUrl;
  final fallback = job.defaultImageUrl;
  if (fallback == null) return null;
  if (fallback.startsWith('http')) return fallback;
  final base = ref.watch(appConfigProvider).apiBaseUrl.replaceAll(RegExp(r'/+$'), '');
  return '$base$fallback';
}

/// "Plumbing · Andheri East" - the job's category and area.
String jobSubtitle(String? categoryName, Job job) {
  final place = shortPlace(job.location);
  return categoryName == null ? place : '$categoryName · $place';
}

/// A job as a list row (screens 03/10) - blush letter tile, title,
/// "category · area", and pay on the right with its duration beneath.
class JobCard extends ConsumerWidget {
  const JobCard({super.key, required this.job, required this.onTap});

  final Job job;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categoryName = categoryNameFor(ref, job.categoryId);
    return SurfaceCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 14, 16, 14),
      child: Row(
        children: [
          TradeTile(label: categoryName ?? job.title),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  job.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  jobSubtitle(categoryName, job),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(formatRupees(job.budget), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              if (job.duration != null) ...[
                const SizedBox(height: 4),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 90),
                  child: Text(
                    job.duration!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                  ),
                ),
              ],
              if (!job.isOpen) ...[const SizedBox(height: 4), StatusPill(label: job.status, fontSize: 10.5)],
            ],
          ),
        ],
      ),
    );
  }
}

/// The big dark photo card from the guest home carousel (screen 03).
class FeaturedJobCard extends ConsumerWidget {
  const FeaturedJobCard({super.key, required this.job, required this.onTap, required this.onApply});

  final Job job;
  final VoidCallback onTap;
  final VoidCallback onApply;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categoryName = categoryNameFor(ref, job.categoryId);
    final imageUrl = jobDisplayImageUrl(ref, job);
    return Material(
      color: AppColors.inkSoft,
      borderRadius: BorderRadius.circular(28),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (imageUrl != null)
              CachedNetworkImage(
                imageUrl: imageUrl,
                fit: BoxFit.cover,
                errorWidget: (context, url, error) => const SizedBox.shrink(),
              )
            else
              Center(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 70),
                  child: Icon(
                    iconForTrade(categoryName ?? job.title),
                    size: 64,
                    color: Colors.white.withValues(alpha: 0.12),
                  ),
                ),
              ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x0018191E), Color(0xCC18191E), AppColors.primary],
                  stops: [0.25, 0.65, 1.0],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (categoryName != null) StatusPill(label: categoryName, tone: PillTone.accent, icon: Icons.bolt),
                  const Spacer(),
                  Text(
                    job.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800, height: 1.1),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    shortPlace(job.location),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 13),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            text: formatRupees(job.budget),
                            style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900),
                            children: [
                              if (job.duration != null)
                                TextSpan(
                                  text: ' ${job.duration}',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                                ),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                      Material(
                        color: Colors.white,
                        shape: const StadiumBorder(),
                        child: InkWell(
                          customBorder: const StadiumBorder(),
                          onTap: onApply,
                          child: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                            child: Text('Apply', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
