class MessageReaction {
  MessageReaction({
    required this.id,
    required this.messageId,
    required this.profileId,
    required this.emoji,
    required this.createdAt,
  });

  final String id;
  final String messageId;
  final String profileId;
  final String emoji;
  final DateTime createdAt;

  Map toMap() {
    return {
      'message_id': messageId,
      'emoji': emoji,
    };
  }

  MessageReaction.fromMap({required Map map})
      : id = map['id'],
        messageId = map['message_id'],
        profileId = map['profile_id'],
        emoji = map['emoji'],
        createdAt = DateTime.parse(
            map['created_at'] as String? ?? DateTime.now().toIso8601String());
}

class Message {
  Message({
    required this.id,
    required this.roomId,
    required this.profileId,
    required this.content,
    required this.createdAt,
    required this.isMine,
    this.replyToMessageId,
    this.replyToContent,
    this.replyToAuthorUsername,
    this.reactions = const [],
  });

  final String id;

  final String profileId;

  final String roomId;

  final String content;

  final DateTime createdAt;

  final bool isMine;

  final String? replyToMessageId;

  final String? replyToContent;

  final String? replyToAuthorUsername;

  final List reactions;

  Map toMap() {
    return {
      'profile_id': profileId,
      'room_id': roomId,
      'content': content,
      'reply_to_message_id': replyToMessageId,
    };
  }

  Message.fromMap({
    required Map map,
    required String myUserId,
  })  : id = (map['id'] as String?) ?? '',
        roomId = (map['room_id'] as String?) ?? '',
        profileId = (map['profile_id'] as String?) ?? '',
        content = (map['content'] as String?) ?? '',
        createdAt = _parseDateTime(map['created_at']),
        isMine = myUserId == (map['profile_id'] as String?),
        replyToMessageId = map['reply_to_message_id'] as String?,
        replyToContent = null,
        replyToAuthorUsername = null,
        reactions = const [];

  Message.fromMapWithReply({
    required Map map,
    required String myUserId,
    required Map? replyToMessage,
    required String? replyAuthorUsername,
    List reactions = const [],
  })  : id = (map['id'] as String?) ?? '',
        roomId = (map['room_id'] as String?) ?? '',
        profileId = (map['profile_id'] as String?) ?? '',
        content = (map['content'] as String?) ?? '',
        createdAt = _parseDateTime(map['created_at']),
        isMine = myUserId == (map['profile_id'] as String?),
        replyToMessageId = map['reply_to_message_id'] as String?,
        replyToContent = replyToMessage?['content'] as String?,
        replyToAuthorUsername = replyAuthorUsername,
        // ignore: prefer_initializing_formals
        reactions = reactions;

  static DateTime _parseDateTime(dynamic dateStr) {
    try {
      if (dateStr == null) {
        return DateTime.now();
      }
      return DateTime.parse(dateStr as String);
    } catch (e) {
      return DateTime.now();
    }
  }

  Message copyWith({
    String? id,
    String? userId,
    String? roomId,
    String? text,
    DateTime? createdAt,
    bool? isMine,
    String? replyToMessageId,
    String? replyToContent,
    String? replyToAuthorUsername,
    List? reactions,
  }) {
    return Message(
      id: id ?? this.id,
      profileId: userId ?? profileId,
      roomId: roomId ?? this.roomId,
      content: text ?? content,
      createdAt: createdAt ?? this.createdAt,
      isMine: isMine ?? this.isMine,
      replyToMessageId: replyToMessageId ?? this.replyToMessageId,
      replyToContent: replyToContent ?? this.replyToContent,
      replyToAuthorUsername:
          replyToAuthorUsername ?? this.replyToAuthorUsername,
      reactions: reactions ?? this.reactions,
    );
  }
}
