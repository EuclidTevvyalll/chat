import 'package:flutter/material.dart';

enum ReportType { direct, group, channel }

enum ReportStatus { pending, reviewed, resolved, rejected }

extension ReportTypeExtension on ReportType {
  String get tableName {
    switch (this) {
      case ReportType.direct:
        return 'messages';
      case ReportType.group:
        return 'group_messages';
      case ReportType.channel:
        return 'channel_messages';
    }
  }

  String get idField {
    switch (this) {
      case ReportType.direct:
        return 'message_id';
      case ReportType.group:
        return 'group_message_id';
      case ReportType.channel:
        return 'channel_message_id';
    }
  }

  // Для отображения в UI
  String get displayName {
    switch (this) {
      case ReportType.direct:
        return 'Личный чат';
      case ReportType.group:
        return 'Группа';
      case ReportType.channel:
        return 'Канал';
    }
  }

  // Для сохранения в базу данных (должны быть английские значения)
  String get name {
    switch (this) {
      case ReportType.direct:
        return 'direct';
      case ReportType.group:
        return 'group';
      case ReportType.channel:
        return 'channel';
    }
  }

  static ReportType fromString(String type) {
    switch (type) {
      case 'direct':
        return ReportType.direct;
      case 'group':
        return ReportType.group;
      case 'channel':
        return ReportType.channel;
      default:
        return ReportType.direct;
    }
  }
}

extension ReportStatusExtension on ReportStatus {
  String get displayName {
    switch (this) {
      case ReportStatus.pending:
        return 'В ожидании';
      case ReportStatus.reviewed:
        return 'Проверено';
      case ReportStatus.resolved:
        return 'Решено';
      case ReportStatus.rejected:
        return 'Отклонено';
    }
  }

  String get name {
    switch (this) {
      case ReportStatus.pending:
        return 'pending';
      case ReportStatus.reviewed:
        return 'reviewed';
      case ReportStatus.resolved:
        return 'resolved';
      case ReportStatus.rejected:
        return 'rejected';
    }
  }

  Color get color {
    switch (this) {
      case ReportStatus.pending:
        return Colors.orange;
      case ReportStatus.reviewed:
        return Colors.blue;
      case ReportStatus.resolved:
        return Colors.green;
      case ReportStatus.rejected:
        return Colors.red;
    }
  }

  static ReportStatus fromString(String status) {
    switch (status) {
      case 'pending':
        return ReportStatus.pending;
      case 'reviewed':
        return ReportStatus.reviewed;
      case 'resolved':
        return ReportStatus.resolved;
      case 'rejected':
        return ReportStatus.rejected;
      default:
        return ReportStatus.pending;
    }
  }
}

class MessageReport {
  final String id;
  final String reporterId;
  final String reportedUserId;
  final String messageId;
  final ReportType messageType;
  final String messageContent;
  final String reason;
  final ReportStatus status;
  final DateTime createdAt;
  final DateTime? reviewedAt;
  final String? reviewedBy;
  final String? adminNotes;

  MessageReport({
    required this.id,
    required this.reporterId,
    required this.reportedUserId,
    required this.messageId,
    required this.messageType,
    required this.messageContent,
    required this.reason,
    required this.status,
    required this.createdAt,
    this.reviewedAt,
    this.reviewedBy,
    this.adminNotes,
  });

  factory MessageReport.fromMap(Map<String, dynamic> map) {
    return MessageReport(
      id: map['id'] as String,
      reporterId: map['reporter_id'] as String,
      reportedUserId: map['reported_user_id'] as String,
      messageId: map['message_id'] as String,
      messageType: ReportTypeExtension.fromString(
          map['message_type'] as String? ?? 'direct'),
      messageContent: map['message_content'] as String? ?? '',
      reason: map['reason'] as String? ?? '',
      status: ReportStatusExtension.fromString(
          map['status'] as String? ?? 'pending'),
      createdAt: DateTime.parse(map['created_at'] as String),
      reviewedAt: map['reviewed_at'] != null
          ? DateTime.parse(map['reviewed_at'] as String)
          : null,
      reviewedBy: map['reviewed_by'] as String?,
      adminNotes: map['admin_notes'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'reporter_id': reporterId,
      'reported_user_id': reportedUserId,
      'message_id': messageId,
      'message_type':
          messageType.name, // Теперь возвращает 'direct', 'group', 'channel'
      'message_content': messageContent,
      'reason': reason,
      'status': status.name,
      'created_at': createdAt.toIso8601String(),
      'reviewed_at': reviewedAt?.toIso8601String(),
      'reviewed_by': reviewedBy,
      'admin_notes': adminNotes,
    };
  }
}
