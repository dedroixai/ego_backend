import 'package:equatable/equatable.dart';

/// Mirrors `MessageResponse` (backend/app/schemas/message.py). `jobId`
/// nullable - `null` means a job-less "direct contact" message (see
/// backend/app/models/message.py's doc comment), not "unknown job".
class Message extends Equatable {
  const Message({
    required this.messageId,
    required this.senderId,
    required this.receiverId,
    required this.content,
    required this.timestamp,
    this.jobId,
  });

  factory Message.fromJson(Map<String, dynamic> json) {
    return Message(
      messageId: json['message_id'] as String,
      jobId: json['job_id'] as String?,
      senderId: json['sender_id'] as String,
      receiverId: json['receiver_id'] as String,
      content: json['content'] as String,
      timestamp: DateTime.parse(json['timestamp'] as String),
    );
  }

  final String messageId;
  final String? jobId;
  final String senderId;
  final String receiverId;
  final String content;
  final DateTime timestamp;

  @override
  List<Object?> get props => [messageId, jobId, senderId, receiverId, content, timestamp];
}

/// Mirrors `ConversationSummary` (backend/app/schemas/message.py) - one
/// row per distinct (counterpart, job) thread, for an inbox/thread-list
/// view.
class Conversation extends Equatable {
  const Conversation({required this.otherUserId, required this.lastMessage, this.jobId});

  factory Conversation.fromJson(Map<String, dynamic> json) {
    return Conversation(
      otherUserId: json['other_user_id'] as String,
      jobId: json['job_id'] as String?,
      lastMessage: Message.fromJson(json['last_message'] as Map<String, dynamic>),
    );
  }

  final String otherUserId;
  final String? jobId;
  final Message lastMessage;

  @override
  List<Object?> get props => [otherUserId, jobId, lastMessage];
}
