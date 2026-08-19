import '../../core/network/api_client.dart';

/// `POST/GET /api/v1/messages...` - see backend/app/api/v1/endpoints/messages.py.
/// All three routes require auth; `sender_id`/`requester_id` are always
/// derived server-side from the authenticated user, never sent from here.
class MessageApiService {
  MessageApiService(this._client);

  final ApiClient _client;

  /// `POST /api/v1/messages`. `jobId` omitted -> a job-less "direct
  /// contact" message; `jobId` given -> the backend requires an
  /// *accepted* JobMatch between sender and receiver for that job (403
  /// otherwise - see the backend service's docstring).
  Future<Map<String, dynamic>> sendMessage({required String receiverId, required String content, String? jobId}) async {
    final data = await _client.post(
      '/api/v1/messages',
      body: {'receiver_id': receiverId, 'content': content, 'job_id': ?jobId},
    );
    return data as Map<String, dynamic>;
  }

  /// `GET /api/v1/messages/thread/{otherUserId}` - pass `jobId` for that
  /// job's thread, omit it for the general (job-less) thread with this
  /// person - these are separate conversations.
  Future<List<dynamic>> listThread(String otherUserId, {String? jobId, int limit = 200, int offset = 0}) async {
    final data = await _client.get(
      '/api/v1/messages/thread/$otherUserId',
      queryParameters: {'job_id': ?jobId, 'limit': limit, 'offset': offset},
    );
    return data as List<dynamic>;
  }

  /// `GET /api/v1/messages/conversations` - every distinct (counterpart,
  /// job) thread this user has, most-recently-active first.
  Future<List<dynamic>> listConversations() async {
    final data = await _client.get('/api/v1/messages/conversations');
    return data as List<dynamic>;
  }
}
