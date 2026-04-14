import 'package:my_chat_app/models/message.dart';
import 'package:my_chat_app/models/room_type_enum.dart';

class Room {
  Room({
    required this.id,
    required this.createdAt,
    this.otherUserId,
    this.name,
    this.type = RoomType.direct,
    this.lastMessage,
  });

  /// ID of the room
  final String id;

  /// Date and time when the room was created
  final DateTime createdAt;

  /// ID of the user who the user is talking to (for direct chats)
  final String? otherUserId;

  /// Name of the room (for groups and channels)
  final String? name;

  /// Type of room (direct, group, channel)
  final RoomType type;

  /// Latest message submitted in the room
  final Message? lastMessage;

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'createdAt': createdAt.millisecondsSinceEpoch,
      'otherUserId': otherUserId,
      'name': name,
      'type': type.name,
    };
  }

  /// Creates a room object from room_participants table (direct chat)
  Room.fromRoomParticipants(Map map)
      : id = map['room_id'],
        otherUserId = map['profile_id'],
        createdAt = DateTime.parse(map['created_at']),
        name = null,
        type = RoomType.direct,
        lastMessage = null;

  /// Creates a room object from groups table
  Room.fromGroup(Map map)
      : id = map['id'],
        name = map['name'],
        createdAt = DateTime.parse(map['created_at']),
        otherUserId = null,
        type = RoomType.group,
        lastMessage = null;

  /// Creates a room object from channels table
  Room.fromChannel(Map map, {String? userRole})
      : id = map['id'],
        name = map['name'],
        createdAt = DateTime.parse(map['created_at']),
        otherUserId = null,
        type = RoomType.channel,
        lastMessage = null;

  Room copyWith({
    String? id,
    DateTime? createdAt,
    String? otherUserId,
    String? name,
    RoomType? type,
    Message? lastMessage,
  }) {
    return Room(
      id: id ?? this.id,
      createdAt: createdAt ?? this.createdAt,
      otherUserId: otherUserId ?? this.otherUserId,
      name: name ?? this.name,
      type: type ?? this.type,
      lastMessage: lastMessage ?? this.lastMessage,
    );
  }

  @override
  String toString() {
    return 'Room(id: $id, name: $name, type: ${type.name})';
  }
}
