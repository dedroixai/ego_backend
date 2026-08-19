import '../models/message.dart';
import '../services/api/message_api_service.dart';

class MessageRepository {
  MessageRepository(this._messageApiService);

  final MessageApiService _messageApiService;

  Future<Message> sendMessage({required String receiverId, required String content, String? jobId}) async {
    final json = await _messageApiService.sendMessage(receiverId: receiverId, content: content, jobId: jobId);
    return Message.fromJson(json);
  }

  Future<List<Message>> listThread(String otherUserId, {String? jobId}) async {
    final jsonList = await _messageApiService.listThread(otherUserId, jobId: jobId);
    return jsonList.map((json) => Message.fromJson(json as Map<String, dynamic>)).toList();
  }

  Future<List<Conversation>> listConversations() async {
    final jsonList = await _messageApiService.listConversations();
    return jsonList.map((json) => Conversation.fromJson(json as Map<String, dynamic>)).toList();
  }
}
