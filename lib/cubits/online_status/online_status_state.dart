part of 'online_status_cubit.dart';

abstract class OnlineStatusState {}

class OnlineStatusInitial extends OnlineStatusState {}

class OnlineStatusUpdated extends OnlineStatusState {
  final Map<String, ProfileStatus> statuses;

  OnlineStatusUpdated(this.statuses);
}

class ProfileStatus {
  final String userId;
  final String username;
  final bool isOnline;
  final DateTime? lastSeen;

  ProfileStatus({
    required this.userId,
    required this.username,
    required this.isOnline,
    this.lastSeen,
  });

  String getStatusText() {
    if (isOnline) return 'В сети';
    if (lastSeen == null) return 'Был(а) недавно';

    final now = DateTime.now();
    final difference = now.difference(lastSeen!);

    if (difference.inMinutes < 1) {
      return 'Был(а) только что';
    } else if (difference.inMinutes < 60) {
      return 'Был(а) ${difference.inMinutes} мин. назад';
    } else if (difference.inHours < 24) {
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
