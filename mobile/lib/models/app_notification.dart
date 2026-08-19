import 'package:equatable/equatable.dart';

/// Backend-adopted notification type vocabulary (Task 21 -
/// backend/app/services/job_match_service.py's `NOTIFICATION_*`
/// constants) - see `JobStatus`/`ApplicationStatus`'s doc comments
/// (lib/models/job.dart, lib/models/application.dart) for why this is
/// plain constants, not a Dart `enum`: the backend is the source of
/// truth and could add a type later without every `switch` in this app
/// needing to be revisited.
abstract final class NotificationType {
  static const applicationReceived = 'APPLICATION_RECEIVED';
  static const applicationAccepted = 'APPLICATION_ACCEPTED';
  static const applicationRejected = 'APPLICATION_REJECTED';
}

/// Mirrors `NotificationResponse` (backend/app/schemas/notification.py).
/// Named `AppNotification`, not `Notification` - `Notification` collides
/// with `firebase_admin`... no, actually with nothing in Dart, but WOULD
/// collide with a common Flutter widget-tree concept
/// (`NotificationListener`/`Notification` base class in
/// `package:flutter/widgets.dart`) if this file were ever imported
/// alongside Material - avoided entirely by not reusing that name.
class AppNotification extends Equatable {
  const AppNotification({
    required this.notificationId,
    required this.userId,
    required this.type,
    required this.message,
    required this.isRead,
    required this.createdAt,
    this.entityType,
    this.entityId,
  });

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    return AppNotification(
      notificationId: json['notification_id'] as String,
      userId: json['user_id'] as String,
      type: json['type'] as String,
      message: json['message'] as String,
      isRead: json['is_read'] as bool,
      createdAt: DateTime.parse(json['created_at'] as String),
      entityType: json['entity_type'] as String?,
      entityId: json['entity_id'] as String?,
    );
  }

  final String notificationId;
  final String userId;
  final String type;
  final String message;
  final bool isRead;
  final DateTime createdAt;
  final String? entityType;
  final String? entityId;

  @override
  List<Object?> get props => [
    notificationId,
    userId,
    type,
    message,
    isRead,
    createdAt,
    entityType,
    entityId,
  ];
}
