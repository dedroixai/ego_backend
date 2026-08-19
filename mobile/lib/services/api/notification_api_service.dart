import '../../core/network/api_client.dart';

/// `GET/PATCH/DELETE /api/v1/notifications...` - see
/// backend/app/api/v1/endpoints/notifications.py. Always the
/// authenticated caller's own notifications - ownership enforced
/// server-side, never a client-supplied user ID.
class NotificationApiService {
  NotificationApiService(this._client);

  final ApiClient _client;

  Future<List<dynamic>> listMyNotifications({bool unreadOnly = false, int limit = 20, int offset = 0}) async {
    final data = await _client.get(
      '/api/v1/notifications',
      queryParameters: {'unread_only': unreadOnly, 'limit': limit, 'offset': offset},
    );
    return data as List<dynamic>;
  }

  Future<Map<String, dynamic>> markRead(String notificationId, {required bool isRead}) async {
    final data = await _client.patch('/api/v1/notifications/$notificationId', body: {'is_read': isRead});
    return data as Map<String, dynamic>;
  }

  Future<void> dismiss(String notificationId) async {
    await _client.delete('/api/v1/notifications/$notificationId');
  }
}
