import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../models/worker.dart';
import '../buttons/app_primary_button.dart';
import '../inaivu/inaivu_kit.dart';

/// "Electrician · ★ 4.8 · Andheri" - a worker's headline trade, rating
/// and area, skipping whatever the profile doesn't have.
String workerSubtitle(Worker worker) {
  final rating = double.tryParse(worker.rating ?? '');
  return [
    if (worker.skills.isNotEmpty) worker.skills.first,
    if (rating != null && rating > 0) '★ ${rating.toStringAsFixed(1)}',
    if (worker.serviceLocations.isNotEmpty) worker.serviceLocations.first,
  ].join(' · ');
}

/// A worker as a list row ("Top rated near you", screen 04) - initials or
/// photo, name, trade/rating/area, and expected daily wage on the right.
/// Tapping opens [showWorkerSheet] unless [onTap] overrides it.
class WorkerCard extends StatelessWidget {
  const WorkerCard({super.key, required this.worker, this.onTap, this.onChatTap});

  final Worker worker;
  final VoidCallback? onTap;
  final VoidCallback? onChatTap;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      onTap: onTap ?? () => showWorkerSheet(context, worker: worker, onChat: onChatTap),
      padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
      child: Row(
        children: [
          InitialsAvatar(name: worker.name, imageUrl: worker.profileImageUrl, size: 50),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        worker.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (worker.verifiedBadge) ...[
                      const SizedBox(width: 5),
                      const Icon(Icons.verified_rounded, size: 16, color: AppColors.accent),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  workerSubtitle(worker),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          if (worker.expectedWage != null) ...[
            const SizedBox(width: 10),
            Text(formatRupees(worker.expectedWage), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          ],
        ],
      ),
    );
  }
}

/// Worker details as a bottom sheet - skills, experience, wage, areas and
/// a Chat action.
Future<void> showWorkerSheet(BuildContext context, {required Worker worker, VoidCallback? onChat}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) {
      final rating = double.tryParse(worker.rating ?? '');
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  InitialsAvatar(name: worker.name, imageUrl: worker.profileImageUrl, size: 64),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(worker.name, style: Theme.of(sheetContext).textTheme.headlineMedium),
                        const SizedBox(height: 6),
                        if (worker.verifiedBadge) const StatusPill(label: 'Verified', tone: PillTone.soft),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(20)),
                child: Row(
                  children: [
                    _SheetStat(
                      value: rating != null && rating > 0 ? '${rating.toStringAsFixed(1)}★' : '—',
                      label: 'Rating',
                    ),
                    _SheetStat(
                      value: worker.experience != null ? '${worker.experience} yrs' : '—',
                      label: 'Experience',
                    ),
                    _SheetStat(
                      value: worker.expectedWage != null ? formatRupees(worker.expectedWage) : '—',
                      label: 'Expected pay',
                    ),
                  ],
                ),
              ),
              if (worker.skills.isNotEmpty) ...[
                const SizedBox(height: 18),
                const Text('Skills', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var i = 0; i < worker.skills.length; i++)
                      StatusPill(
                        label: worker.skills[i],
                        tone: i == 0 ? PillTone.soft : PillTone.neutral,
                        fontSize: 13,
                      ),
                  ],
                ),
              ],
              if (worker.serviceLocations.isNotEmpty) ...[
                const SizedBox(height: 16),
                Row(
                  children: [
                    const Icon(Icons.location_on_outlined, size: 18, color: AppColors.accent),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        worker.serviceLocations.join(', '),
                        style: Theme.of(sheetContext).textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ],
              if (onChat != null) ...[
                const SizedBox(height: 22),
                AppPrimaryButton(
                  label: 'Chat with ${worker.name.split(' ').first}',
                  trailingIcon: Icons.chat_bubble_outline_rounded,
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    onChat();
                  },
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}

class _SheetStat extends StatelessWidget {
  const _SheetStat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 3),
          Text(label, style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 12)),
        ],
      ),
    );
  }
}
