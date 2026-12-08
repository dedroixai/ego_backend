import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../features/applications/application_card.dart';
import '../../features/business/applicants_controller.dart';
import '../../models/application.dart';
import '../../models/job.dart';
import '../../routing/route_paths.dart';
import '../inaivu/inaivu_kit.dart';

/// Human label for a job status ("draft" -> "Draft").
String jobStatusLabel(String status) => status.isEmpty ? status : status[0].toUpperCase() + status.substring(1);

/// One of the business's own jobs ("Your jobs", screen 15) - title,
/// status · pay, a "N new" badge for pending applicants, and the
/// applicant avatars with "N applicants →". Applicant data comes from the
/// real per-job applications endpoint.
class BusinessJobCard extends ConsumerWidget {
  const BusinessJobCard({super.key, required this.job, required this.onTap});

  final Job job;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final applicants = ref.watch(applicantsProvider(job.jobId)).value;
    final pending = applicants?.where((a) => a.application.status == ApplicationStatus.pending).length ?? 0;
    final hired = applicants?.where((a) => isActiveHire(a.application.status)).length ?? 0;

    final badge = pending > 0
        ? StatusPill(label: '$pending new', tone: PillTone.accent)
        : StatusPill(label: hired > 0 && !job.isOpen ? 'Hired' : jobStatusLabel(job.status));

    final countLabel = applicants == null
        ? 'Applicants'
        : (hired > 0 && pending == 0 && !job.isOpen)
        ? '$hired hired'
        : '${applicants.length} ${applicants.length == 1 ? 'applicant' : 'applicants'}';

    return SurfaceCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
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
                    const SizedBox(height: 5),
                    Text(
                      '${shortPlace(job.location)} · ${formatRupees(job.budget)}${job.duration != null ? ' ${job.duration}' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              badge,
            ],
          ),
          const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Divider(height: 1)),
          InkWell(
            onTap: () => context.push(RoutePaths.businessJobApplicantsPath(job.jobId)),
            borderRadius: BorderRadius.circular(10),
            child: Row(
              children: [
                SizedBox(
                  height: 30,
                  width: 30.0 + 20.0 * ((applicants?.length ?? 1).clamp(1, 3) - 1),
                  child: Stack(
                    children: [
                      if (applicants == null || applicants.isEmpty)
                        _StackDot(index: 0, name: null)
                      else
                        for (var i = 0; i < applicants.length.clamp(0, 3); i++)
                          _StackDot(index: i, name: applicants[i].worker.name),
                    ],
                  ),
                ),
                const Spacer(),
                Text('$countLabel →', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StackDot extends StatelessWidget {
  const _StackDot({required this.index, required this.name});

  final int index;
  final String? name;

  static const _colors = [AppColors.inkSoft, AppColors.textTertiary, AppColors.accentLight];

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: index * 20.0,
      child: Container(
        width: 30,
        height: 30,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: name == null ? AppColors.chip : _colors[index % 3],
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.surface, width: 2),
        ),
      ),
    );
  }
}
