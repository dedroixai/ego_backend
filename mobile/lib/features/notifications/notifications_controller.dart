import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../models/app_notification.dart';

/// The signed-in user's own notification history (Task 21 Step 14) -
/// `GET /api/v1/notifications`. Same established shape as
/// `myApplicationsProvider`/`myJobsProvider` (Tasks 17/18).
class NotificationsController extends AsyncNotifier<List<AppNotification>> {
  @override
  FutureOr<List<AppNotification>> build() {
    if (!ref.read(authStateProvider).isAuthenticated) return const [];
    return ref.read(notificationRepositoryProvider).listMyNotifications();
  }

  Future<void> refresh() async {
    if (!ref.read(authStateProvider).isAuthenticated) {
      state = const AsyncData([]);
      return;
    }
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => ref.read(notificationRepositoryProvider).listMyNotifications());
  }

  /// Marks read, then refreshes so the list's unread indicator updates -
  /// deliberately not an optimistic local update (this project's
  /// established "never fabricate state the backend hasn't confirmed"
  /// discipline).
  Future<void> markRead(String notificationId) async {
    await ref.read(notificationRepositoryProvider).markRead(notificationId, isRead: true);
    await refresh();
  }
}

final notificationsProvider = AsyncNotifierProvider<NotificationsController, List<AppNotification>>(
  NotificationsController.new,
);
