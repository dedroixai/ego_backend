import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_spacing.dart';
import '../../core/errors/app_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../models/app_notification.dart';
import '../../widgets/cards/app_card.dart';
import '../../widgets/feedback/empty_state.dart';
import '../../widgets/feedback/error_state.dart';
import '../../widgets/feedback/loading_indicator.dart';
import 'notification_route_mapper.dart';
import 'notifications_controller.dart';

/// `/notifications` (Task 21 Step 14) - notification HISTORY, backed by
/// the now-real `GET /api/v1/notifications` (this task also built the
/// route; the underlying service/repository/table already existed - see
/// docs/notifications.md). Deliberately minimal per Step 14's own
/// instruction ("do NOT build a complex notification system") - a single
/// list, tap to mark read and navigate to the relevant entity (reusing
/// the exact same `notificationRoutePath` mapper a push tap uses - one
/// mapping, two entry points), pull to refresh. No filtering, no
/// pagination UI, no bulk actions.
class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notificationsState = ref.watch(notificationsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => ref.read(notificationsProvider.notifier).refresh(),
          child: notificationsState.when(
            loading: () => const LoadingIndicator(message: 'Loading notifications...'),
            error: (error, _) => SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xxl),
                child: ErrorState(
                  message: error is AppException ? error.message : 'Something went wrong. Please try again.',
                  onRetry: () => ref.read(notificationsProvider.notifier).refresh(),
                ),
              ),
            ),
            data: (notifications) {
              if (notifications.isEmpty) {
                return SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xxl),
                    child: const EmptyState(
                      icon: Icons.notifications_none_outlined,
                      message: "You don't have any notifications yet.",
                    ),
                  ),
                );
              }
              return ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(AppSpacing.md),
                itemCount: notifications.length,
                separatorBuilder: (context, index) => const SizedBox(height: AppSpacing.sm),
                itemBuilder: (context, index) => _NotificationTile(notification: notifications[index]),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _NotificationTile extends ConsumerWidget {
  const _NotificationTile({required this.notification});

  final AppNotification notification;

  Future<void> _handleTap(BuildContext context, WidgetRef ref) async {
    if (!notification.isRead) {
      await ref.read(notificationsProvider.notifier).markRead(notification.notificationId);
    }
    if (!context.mounted) return;
    final path = notificationRoutePath(
      type: notification.type,
      entityType: notification.entityType,
      entityId: notification.entityId,
    );
    if (path != null) context.push(path);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppCard(
      onTap: () => _handleTap(context, ref),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!notification.isRead) ...[
            const Padding(
              padding: EdgeInsets.only(top: 6, right: AppSpacing.sm),
              child: CircleAvatar(radius: 4, backgroundColor: AppColors.primary),
            ),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  notification.message,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: notification.isRead ? FontWeight.normal : FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(_relativeTime(notification.createdAt), style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _relativeTime(DateTime date) {
    final difference = DateTime.now().difference(date);
    if (difference.inDays >= 1) return '${difference.inDays}d ago';
    if (difference.inHours >= 1) return '${difference.inHours}h ago';
    if (difference.inMinutes >= 1) return '${difference.inMinutes}m ago';
    return 'just now';
  }
}
