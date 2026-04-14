// ✅ ИСПРАВЛЕННЫЙ ChannelMember класс
// Добавлен параметр channelId

enum ChannelRole { admin, member, creator }

extension ChannelRoleExtension on ChannelRole {
  String get displayName {
    switch (this) {
      case ChannelRole.admin:
        return 'Администратор';
      case ChannelRole.member:
        return 'Участник';
      case ChannelRole.creator:
        return 'Создатель';
    }
  }

  static ChannelRole fromString(String type) {
    switch (type) {
      case 'Администратор':
        return ChannelRole.admin;
      case 'Участник':
        return ChannelRole.member;
      case 'Создатель':
        return ChannelRole.creator;
      default:
        return ChannelRole.member;
    }
  }
}

class ChannelMember {
  final String id;
  final String profileId;
  final String channelId; // ✅ ДОБАВЛЕНО
  final String username;
  final ChannelRole role;
  final DateTime joinedAt;

  ChannelMember({
    required this.id,
    required this.profileId,
    required this.channelId, // ✅ ДОБАВЛЕНО
    required this.username,
    required this.role,
    required this.joinedAt,
  });

  factory ChannelMember.fromMap(Map<String, dynamic> map) {
    return ChannelMember(
      id: map['id'] as String,
      profileId: map['profile_id'] as String,
      channelId: map['channel_id'] as String, // ✅ ДОБАВЛЕНО
      username: map['username'] as String? ?? 'Unknown',
      role: _parseRole(map['role'] as String?),
      joinedAt: DateTime.parse(map['joined_at'] as String),
    );
  }

  static ChannelRole _parseRole(String? roleStr) {
    switch (roleStr?.toLowerCase()) {
      case 'Администратор':
        return ChannelRole.admin;
      case 'Создатель':
        return ChannelRole.creator;
      default:
        return ChannelRole.member;
    }
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'profile_id': profileId,
      'channel_id': channelId, // ✅ ДОБАВЛЕНО
      'username': username,
      'role': role.name,
      'joined_at': joinedAt.toIso8601String(),
    };
  }
}
