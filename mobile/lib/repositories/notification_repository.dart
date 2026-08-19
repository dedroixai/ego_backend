import '../models/app_notification.dart';
import '../services/api/notification_api_service.dart';

class NotificationRepository {
  NotificationRepository(this._notificationApiService);

  final NotificationApiService _notificationApiService;

  Future<List<AppNotification>> listMyNotifications({bool unreadOnly = false, int limit = 20, int offset = 0}) async {
    final jsonList = await _notificationApiService.listMyNotifications(
      unreadOnly: unreadOnly,
      limit: limit,
      offset: offset,
    );
    return jsonList.map((json) => AppNotification.fromJson(json as Map<String, dynamic>)).toList();
  }

  Future<AppNotification> markRead(String notificationId, {required bool isRead}) async {
    final json = await _notificationApiService.markRead(notificationId, isRead: isRead);
    return AppNotification.fromJson(json);
  }

  Future<void> dismiss(String notificationId) async {
    await _notificationApiService.dismiss(notificationId);
  }
}
