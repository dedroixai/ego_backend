import 'package:flutter/material.dart';

import '../../core/constants/app_spacing.dart';
import '../../core/theme/app_colors.dart';
import '../../models/worker.dart';

/// Detailed worker profile card ("nearby workers" on the business
/// dashboard) - a squared avatar with a verified badge, name/rating,
/// availability, skill chips, and a row of real stat tiles (experience,
/// wage, rating). Every value shown comes straight from
/// `WorkerListResponse` (backend/app/schemas/worker.py) - no phone
/// number, no bank details, and no invented stats (e.g. no fake
/// "completed jobs" count or live "available now" presence - this app
/// has no backend data source for either, so this card never claims to
/// show them). A stat tile is simply omitted when its field is null,
/// rather than shown as a fake zero/placeholder.
class WorkerCard extends StatelessWidget {
  const WorkerCard({super.key, required this.worker, this.onTap, this.onChatTap});

  final Worker worker;
  // Optional - there is no single-worker detail screen/endpoint yet
  // (only the public LIST endpoint, `GET /api/v1/workers` - no
  // `GET /api/v1/workers/{id}` counterpart), so `NearbyWorkersSection`
  // deliberately doesn't wire this to a route that doesn't exist.
  final VoidCallback? onTap;
  // "Contact this worker directly" - a real, job-less chat thread (see
  // `ChatController`'s doc comment). Optional so this card stays usable
  // anywhere a `NearbyWorkersSection`-style list appears without one
  // (e.g. a future read-only context).
  final VoidCallback? onChatTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final card = Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(color: AppColors.primary.withValues(alpha: 0.06), blurRadius: 10, offset: const Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Avatar(worker: worker),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            worker.name,
                            style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (worker.rating != null) ...[
                          const SizedBox(width: 6),
                          const Icon(Icons.star, size: 16, color: AppColors.orange),
                        ],
                      ],
                    ),
                    if (worker.availability != null) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(color: AppColors.success, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 6),
                          Text(_formatAvailability(worker.availability!), style: textTheme.bodySmall),
                        ],
                      ),
                    ],
                    if (worker.serviceLocations.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(Icons.location_on_outlined, size: 14, color: AppColors.textSecondary),
                          const SizedBox(width: 2),
                          Expanded(
                            child: Text(
                              worker.serviceLocations.join(', '),
                              style: textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              if (worker.verifiedBadge)
                const Padding(padding: EdgeInsets.only(left: AppSpacing.xs), child: _VerifiedPill()),
            ],
          ),
          if (worker.skills.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              'SKILLS',
              style: textTheme.labelSmall?.copyWith(color: AppColors.textSecondary, letterSpacing: 0.5),
            ),
            const SizedBox(height: AppSpacing.xs),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: worker.skills
                  .map(
                    (skill) => Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(999)),
                      child: Text(skill, style: textTheme.bodySmall),
                    ),
                  )
                  .toList(),
            ),
          ],
          if (worker.experience != null || worker.expectedWage != null || worker.rating != null) ...[
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                if (worker.experience != null)
                  Expanded(child: _StatTile(value: '${worker.experience}', label: 'YEARS EXP')),
                if (worker.experience != null && worker.expectedWage != null) const SizedBox(width: AppSpacing.xs),
                if (worker.expectedWage != null)
                  Expanded(child: _StatTile(value: '₹${worker.expectedWage}', label: 'PER DAY')),
                if (worker.expectedWage != null && worker.rating != null) const SizedBox(width: AppSpacing.xs),
                if (worker.rating != null) Expanded(child: _StatTile(value: worker.rating!, label: 'RATING')),
              ],
            ),
          ],
          if (onChatTap != null) ...[
            const SizedBox(height: AppSpacing.md),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: onChatTap,
                icon: const Icon(Icons.chat_bubble_outline, size: 18),
                label: const Text('Chat'),
              ),
            ),
          ],
        ],
      ),
    );

    if (onTap == null) return card;
    return InkWell(onTap: onTap, borderRadius: BorderRadius.circular(20), child: card);
  }

  static String _formatAvailability(String availability) {
    return availability
        .split('_')
        .where((word) => word.isNotEmpty)
        .map((word) => word[0].toUpperCase() + word.substring(1))
        .join(' ');
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.worker});

  final Worker worker;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 64,
      height: 64,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.accent, width: 1.5),
              image: worker.profileImageUrl != null
                  ? DecorationImage(image: NetworkImage(worker.profileImageUrl!), fit: BoxFit.cover)
                  : null,
            ),
            child: worker.profileImageUrl == null
                ? const Icon(Icons.person_outline, size: 28, color: AppColors.accent)
                : null,
          ),
          if (worker.verifiedBadge)
            Positioned(
              bottom: -4,
              right: -4,
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: AppColors.success,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.background, width: 2),
                ),
                child: const Icon(Icons.check, size: 12, color: Colors.white),
              ),
            ),
        ],
      ),
    );
  }
}

class _VerifiedPill extends StatelessWidget {
  const _VerifiedPill();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: AppColors.orange, borderRadius: BorderRadius.circular(999)),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.star, size: 12, color: Colors.white),
          SizedBox(width: 3),
          Text(
            'VERIFIED',
            style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.3),
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14)),
      child: Column(
        children: [
          Text(
            value,
            style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: textTheme.labelSmall?.copyWith(color: AppColors.textSecondary, letterSpacing: 0.3),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
