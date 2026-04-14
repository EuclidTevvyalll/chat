class BanDuration {
  static const oneHour = BanDuration._('1 час', Duration(hours: 1));
  static const oneDay = BanDuration._('1 день', Duration(days: 1));
  static const threeDays = BanDuration._('3 дня', Duration(days: 3));
  static const oneWeek = BanDuration._('1 неделя', Duration(days: 7));
  static const oneMonth = BanDuration._('1 месяц', Duration(days: 30));
  static const permanent = BanDuration._('Навсегда', null);

  static final List<BanDuration> values = [
    oneHour,
    oneDay,
    threeDays,
    oneWeek,
    oneMonth,
    permanent,
  ];

  final String label;
  final Duration? duration;

  const BanDuration._(this.label, this.duration);
}

class BanInfo {
  final String id;
  final String userId;
  final String bannedBy;
  final String? reason;
  final DateTime expiresAt;
  final DateTime createdAt;
  final bool isActive;

  BanInfo({
    required this.id,
    required this.userId,
    required this.bannedBy,
    this.reason,
    required this.expiresAt,
    required this.createdAt,
    required this.isActive,
  });

  factory BanInfo.fromMap(Map<String, dynamic> map) {
    // Парсим даты из UTC в локальное время для отображения
    final expiresAt = DateTime.parse(map['expires_at'] as String).toLocal();
    final createdAt = DateTime.parse(map['created_at'] as String).toLocal();

    return BanInfo(
      id: map['id'] as String,
      userId: map['user_id'] as String,
      bannedBy: map['banned_by'] as String,
      reason: map['reason'] as String?,
      expiresAt: expiresAt,
      createdAt: createdAt,
      isActive: map['is_active'] as bool,
    );
  }

  // Проверяем истечение с учетом локального времени
  bool get isExpired => DateTime.now().isAfter(expiresAt);

  String getRemainingTime() {
    if (isExpired) return 'Истекла';

    final difference = expiresAt.difference(DateTime.now());

    if (difference.inDays > 0) {
      return '${difference.inDays} д. ${difference.inHours % 24} ч.';
    } else if (difference.inHours > 0) {
      return '${difference.inHours} ч. ${difference.inMinutes % 60} мин.';
    } else if (difference.inMinutes > 0) {
      return '${difference.inMinutes} мин.';
    } else {
      return 'Менее минуты';
    }
  }

  String getDurationLabel() {
    final diff = expiresAt.difference(createdAt);

    if (diff.inDays > 365) return 'Навсегда';
    if (diff.inDays > 30) return '${diff.inDays ~/ 30} мес.';
    if (diff.inDays > 0) return '${diff.inDays} д.';
    if (diff.inHours > 0) return '${diff.inHours} ч.';
    return '${diff.inMinutes} мин.';
  }
}
