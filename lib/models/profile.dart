import 'package:flutter/material.dart';

class Profile {
  Profile({
    required this.id,
    required this.username,
    required this.createdAt,
    this.lastSeen,
    this.isOnline = false,
  });

  final String id;
  final String username;
  final DateTime createdAt;
  final DateTime? lastSeen;
  final bool isOnline;

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'username': username,
      'createdAt': createdAt.millisecondsSinceEpoch,
      'last_seen': lastSeen?.toIso8601String(),
      'is_online': isOnline,
    };
  }

  factory Profile.fromMap(Map<String, dynamic> map) {
    return Profile(
      id: map['id'] as String,
      username: map['username'] as String,
      createdAt: DateTime.parse(map['created_at'] as String),
      lastSeen: map['last_seen'] != null
          ? DateTime.parse(map['last_seen'] as String)
          : null,
      isOnline: map['is_online'] as bool? ?? false,
    );
  }

  Profile copyWith({
    String? id,
    String? username,
    DateTime? createdAt,
    DateTime? lastSeen,
    bool? isOnline,
  }) {
    return Profile(
      id: id ?? this.id,
      username: username ?? this.username,
      createdAt: createdAt ?? this.createdAt,
      lastSeen: lastSeen ?? this.lastSeen,
      isOnline: isOnline ?? this.isOnline,
    );
  }

  // Вспомогательный метод для форматирования статуса
  String getStatusText() {
    if (isOnline) return 'В сети';
    if (lastSeen == null) return 'Был(а) недавно';

    final now = DateTime.now();
    final difference = now.difference(lastSeen!);

    if (difference.inMinutes < 5) {
      return 'Был(а) только что';
    } else if (difference.inHours < 1) {
      return 'Был(а) ${difference.inMinutes} мин. назад';
    } else if (difference.inDays < 1) {
      return 'Был(а) ${difference.inHours} ч. назад';
    } else if (difference.inDays == 1) {
      return 'Был(а) вчера';
    } else {
      return 'Был(а) ${difference.inDays} д. назад';
    }
  }

  Color getStatusColor() {
    if (isOnline) return Colors.green;
    if (lastSeen == null) return Colors.grey;

    final difference = DateTime.now().difference(lastSeen!);
    if (difference.inMinutes < 5) {
      return Colors.green.shade300;
    } else if (difference.inHours < 1) {
      return Colors.orange;
    } else {
      return Colors.grey;
    }
  }
}
