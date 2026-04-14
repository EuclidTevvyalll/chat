// cubits/online_status/online_status_cubit.dart - упрощенная рабочая версия
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:my_chat_app/utils/constants.dart';

part 'online_status_state.dart';

class OnlineStatusCubit extends Cubit<OnlineStatusState> {
  OnlineStatusCubit() : super(OnlineStatusInitial());

  Timer? _heartbeatTimer;
  Timer? _refreshTimer;
  String? _currentUserId;
  bool _isClosed = false;

  Future<void> initialize() async {
    if (_isClosed) return;

    _currentUserId = supabase.auth.currentUser?.id;
    if (_currentUserId == null) return;

    print(
        '🟢 Инициализация OnlineStatusCubit для пользователя: $_currentUserId');

    await setUserOnline(true);
    _startHeartbeat();
    await _loadAllStatuses();
    _startPeriodicRefresh();
  }

  Future<void> _loadAllStatuses() async {
    if (_isClosed) return;

    try {
      print('📊 Загрузка всех статусов пользователей...');

      final data = await supabase
          .from('profiles')
          .select('id, username, is_online, last_seen');

      final profiles = <String, ProfileStatus>{};
      for (var map in data as List) {
        final userId = map['id'] as String;
        final username = map['username'] as String? ?? 'Unknown';

        // Загружаем всех пользователей, включая текущего для отладки
        profiles[userId] = ProfileStatus(
          userId: userId,
          username: username,
          isOnline: map['is_online'] as bool? ?? false,
          lastSeen: map['last_seen'] != null
              ? DateTime.parse(map['last_seen'] as String)
              : null,
        );

        if (userId != _currentUserId) {
          print(
              '📊 Статус пользователя $username: ${map['is_online'] == true ? "онлайн" : "оффлайн"}');
        }
      }

      if (!_isClosed) {
        emit(OnlineStatusUpdated(profiles));
        print('✅ Загружено ${profiles.length} статусов пользователей');
      }
    } catch (e) {
      print('❌ Ошибка загрузки статусов: $e');
    }
  }

  void _startHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer =
        Timer.periodic(const Duration(seconds: 30), (timer) async {
      if (_currentUserId != null && !_isClosed) {
        try {
          await supabase.from('profiles').update({
            'last_seen': DateTime.now().toIso8601String(),
            'is_online': true,
          }).eq('id', _currentUserId);
          print('🟢 Heartbeat: обновлен last_seen для $_currentUserId');
        } catch (e) {
          print('❌ Heartbeat ошибка: $e');
        }
      }
    });
  }

  void _startPeriodicRefresh() {
    _refreshTimer?.cancel();
    _refreshTimer = Timer.periodic(const Duration(seconds: 5), (timer) async {
      if (!_isClosed) {
        await _loadAllStatuses();
      }
    });
  }

  Future<void> setUserOnline(bool isOnline) async {
    if (_currentUserId == null || _isClosed) return;

    try {
      await supabase.from('profiles').update({
        'is_online': isOnline,
        'last_seen': DateTime.now().toIso8601String(),
      }).eq('id', _currentUserId);

      print(
          '${isOnline ? "🟢" : "🔴"} Статус пользователя $_currentUserId: ${isOnline ? "онлайн" : "оффлайн"}');
    } catch (e) {
      print('❌ Ошибка установки статуса: $e');
    }
  }

  Future<void> refreshUserStatus(String userId) async {
    if (_isClosed) return;

    try {
      print('🔄 Принудительное обновление статуса для пользователя: $userId');

      final data = await supabase
          .from('profiles')
          .select('id, username, is_online, last_seen')
          .eq('id', userId)
          .maybeSingle();

      if (data == null) {
        print('❌ Пользователь $userId не найден');
        return;
      }

      final status = ProfileStatus(
        userId: data['id'] as String,
        username: data['username'] as String? ?? 'Unknown',
        isOnline: data['is_online'] as bool? ?? false,
        lastSeen: data['last_seen'] != null
            ? DateTime.parse(data['last_seen'] as String)
            : null,
      );

      print(
          '📊 Получен статус: ${status.username} - ${status.isOnline ? "онлайн" : "оффлайн"}');

      if (state is OnlineStatusUpdated) {
        final currentState = state as OnlineStatusUpdated;
        final updatedStatuses =
            Map<String, ProfileStatus>.from(currentState.statuses);
        updatedStatuses[userId] = status;
        if (!_isClosed) {
          emit(OnlineStatusUpdated(updatedStatuses));
        }
      } else {
        final statuses = <String, ProfileStatus>{userId: status};
        if (!_isClosed) {
          emit(OnlineStatusUpdated(statuses));
        }
      }
    } catch (e) {
      print('❌ Ошибка обновления статуса пользователя $userId: $e');
    }
  }

  ProfileStatus? getUserStatus(String userId) {
    if (state is OnlineStatusUpdated) {
      final status = (state as OnlineStatusUpdated).statuses[userId];
      print(
          '🔍 getuserStatus для $userId: ${status?.isOnline == true ? "онлайн" : "оффлайн"}');
      return status;
    }
    print('🔍 getUserStatus: состояние не OnlineStatusUpdated');
    return null;
  }

  @override
  Future<void> close() async {
    _isClosed = true;
    _heartbeatTimer?.cancel();
    _refreshTimer?.cancel();
    await setUserOnline(false);
    return super.close();
  }
}
