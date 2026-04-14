/// Enum для типов комнат
enum RoomType { direct, group, channel }

extension RoomTypeExtension on RoomType {
  String get name {
    switch (this) {
      case RoomType.direct:
        return 'Личный чат';
      case RoomType.group:
        return 'Группа';
      case RoomType.channel:
        return 'Канал';
    }
  }

  static RoomType fromString(String type) {
    switch (type) {
      case 'Личный чат':
        return RoomType.direct;
      case 'Группа':
        return RoomType.group;
      case 'Канал':
        return RoomType.channel;
      default:
        return RoomType.direct;
    }
  }
}
