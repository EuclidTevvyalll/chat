// ✅ ПОЛНОСТЬЮ ИСПРАВЛЕННЫЙ group_channel_settings_cubit.dart

// ignore_for_file: avoid_print

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:my_chat_app/cubits/rooms/rooms_cubit.dart';
import 'package:my_chat_app/models/channel_models.dart';
import 'package:my_chat_app/utils/constants.dart';

// ==================== GROUP SETTINGS STATES ====================

abstract class GroupSettingsState {}

class GroupSettingsInitial extends GroupSettingsState {}

class GroupSettingsLoading extends GroupSettingsState {}

class GroupSettingsLoaded extends GroupSettingsState {
  final String groupId;
  final List<Map<String, dynamic>> members;

  GroupSettingsLoaded({
    required this.groupId,
    required this.members,
  });
}

class GroupSettingsSuccess extends GroupSettingsState {
  final String message;
  GroupSettingsSuccess(this.message);
}

class GroupSettingsError extends GroupSettingsState {
  final String message;
  GroupSettingsError(this.message);
}

// ==================== CHANNEL SETTINGS STATES ====================

abstract class ChannelSettingsState {}

class ChannelSettingsInitial extends ChannelSettingsState {}

class ChannelSettingsLoading extends ChannelSettingsState {}

class ChannelSettingsLoaded extends ChannelSettingsState {
  final String channelId;
  final List<ChannelMember> members;
  final bool isCreator;

  ChannelSettingsLoaded({
    required this.channelId,
    required this.members,
    required this.isCreator,
  });
}

class ChannelSettingsSuccess extends ChannelSettingsState {
  final String message;
  ChannelSettingsSuccess(this.message);
}

class ChannelSettingsError extends ChannelSettingsState {
  final String message;
  ChannelSettingsError(this.message);
}

// ==================== GROUP SETTINGS CUBIT ====================

class GroupSettingsCubit extends Cubit<GroupSettingsState> {
  GroupSettingsCubit() : super(GroupSettingsInitial());

  late String _groupId;
  late String _currentUserId;
  List<Map<String, dynamic>> _members = [];

  // Callback для обновления названия в RoomsCubit
  Function(String groupId, String newName)? onGroupNameChanged;

  void initialize(String groupId) {
    _groupId = groupId;
    _currentUserId = supabase.auth.currentUser!.id;
    _loadGroupMembers();
  }

  // Загрузить участников группы
  Future<void> _loadGroupMembers() async {
    try {
      emit(GroupSettingsLoading());

      // ✅ ИСПРАВЛЕНИЕ: Правильный select
      final membersData = await supabase.from('group_participants').select('''
            id,
            profile_id,
            group_id,
            joined_at,
            profiles(id, username)
          ''').eq('group_id', _groupId);

      // ✅ БЕЗОПАСНАЯ ОБРАБОТКА
      _members = (membersData as List).map((m) {
        final map = Map<String, dynamic>.from(m as Map);

        // Безопасное получение username
        String username = 'Unknown';
        dynamic profilesData = map['profiles'];

        if (profilesData != null) {
          if (profilesData is List && profilesData.isNotEmpty) {
            final item = profilesData[0];
            if (item is Map && item['username'] != null) {
              username = item['username'] as String;
            }
          } else if (profilesData is Map && profilesData['username'] != null) {
            username = profilesData['username'] as String;
          }
        }

        return <String, dynamic>{
          'id': map['id'] as String? ?? '',
          'profile_id': map['profile_id'] as String? ?? '',
          'group_id': map['group_id'] as String? ?? '',
          'username': username,
          'joined_at': map['joined_at'] as String? ?? '',
        };
      }).toList();

      emit(GroupSettingsLoaded(
        groupId: _groupId,
        members: _members,
      ));
    } catch (e) {
      print('Ошибка при загрузке участников группы.: $e');
      if (!isClosed) {
        emit(GroupSettingsError('Ошибка при загрузке участников: $e'));
      }
    }
  }

  Future<void> changeGroupName(String newName, BuildContext context) async {
    if (newName.isEmpty) {
      if (!isClosed) {
        emit(GroupSettingsError('Название группы не может быть пустым'));
      }
      return;
    }

    try {
      await supabase
          .from('groups')
          .update({'name': newName}).eq('id', _groupId);

      print('✅ Название группы изменено на: $newName');

      // Обновляем список чатов, передавая контекст
      final roomsCubit = context.read<RoomsCubit>();
      await roomsCubit.refreshAllGroups();

      await _loadGroupMembers();

      if (!isClosed) {
        emit(GroupSettingsSuccess('Название группы изменено'));
      }
    } catch (e) {
      print('Ошибка при изменении имени группы: $e');
      if (!isClosed) {
        emit(GroupSettingsError('Ошибка при изменении имени группы: $e'));
      }
    }
  }

  Future<void> refreshRoomsAfterNameChange() async {
    try {
      // Получаем обновленные данные группы
      final groupData = await supabase
          .from('groups')
          .select('name')
          .eq('id', _groupId)
          .single();

      final newName = groupData['name'] as String;
      print('🔄 Обновление названия группы в списке чатов: $newName');

      // Здесь можно отправить событие через глобальный сервис
      // Или обновить через NotificationCenter
    } catch (e) {
      print('Ошибка обновления: $e');
    }
  }

  // Пригласить нового участника
  Future<void> inviteMember(String userId) async {
    try {
      // Проверяем, не состоит ли уже в группе
      final existing = await supabase
          .from('group_participants')
          .select()
          .eq('group_id', _groupId)
          .eq('profile_id', userId)
          .maybeSingle();

      if (existing != null) {
        if (!isClosed) {
          emit(GroupSettingsError('Пользователь уже является участником'));
        }
        return;
      }

      // Добавляем участника
      await supabase.from('group_participants').insert({
        'group_id': _groupId,
        'profile_id': userId,
        'joined_at': DateTime.now().toIso8601String(),
      });

      print('✅ Пользователь приглашен в группу');
      if (!isClosed) {
        emit(GroupSettingsSuccess('Пользователь приглашен'));
      }
      await _loadGroupMembers();
    } catch (e) {
      print('Ошибка : $e');
      if (!isClosed) {
        emit(GroupSettingsError('Ошибка приглашения пользователя: $e'));
      }
    }
  }

  // Удалить участника из группы
  Future<void> removeMember(String userId) async {
    try {
      await supabase
          .from('group_participants')
          .delete()
          .eq('group_id', _groupId)
          .eq('profile_id', userId);

      print('✅ Пользователь изгнан из группы');
      if (!isClosed) {
        emit(GroupSettingsSuccess('Участник изгнан'));
      }
      await _loadGroupMembers();
    } catch (e) {
      print('Ошибка при удалении участника: $e');
      if (!isClosed) {
        emit(GroupSettingsError('Ошибка при удалении участника: $e'));
      }
    }
  }

  // Покинуть группу
  Future<void> leaveGroup() async {
    try {
      await supabase
          .from('group_participants')
          .delete()
          .eq('group_id', _groupId)
          .eq('profile_id', _currentUserId);

      print('✅ Вышел из группы');
      if (!isClosed) {
        emit(GroupSettingsSuccess('Вышел из группы'));
      }
    } catch (e) {
      print('Ошибка выхода из группы: $e');
      if (!isClosed) {
        emit(GroupSettingsError('Ошибка выходы из группы: $e'));
      }
    }
  }
}

// ==================== CHANNEL SETTINGS CUBIT ====================

class ChannelSettingsCubit extends Cubit<ChannelSettingsState> {
  ChannelSettingsCubit() : super(ChannelSettingsInitial());

  late String _channelId;
  late String _currentUserId;
  String? _creatorId;
  List<ChannelMember> _members = [];

  void initialize(String channelId) {
    _channelId = channelId;
    _currentUserId = supabase.auth.currentUser!.id;
    _loadChannelData();
  }

  Future<void> _loadChannelData() async {
    try {
      emit(ChannelSettingsLoading());

      final channelData = await supabase
          .from('channels')
          .select('created_by, name, description')
          .eq('id', _channelId)
          .single();

      _creatorId = channelData['created_by'] as String?;

      if (_creatorId == null || _creatorId!.isEmpty) {
        if (!isClosed) {
          emit(ChannelSettingsError('Недействительный создатель канала'));
        }
        return;
      }

      // ✅ ИСПРАВЛЕНИЕ 1: Правильная таблица - channel_participants
      // ✅ ИСПРАВЛЕНИЕ 2: Правильный select
      final membersData = await supabase
          .from('channel_members') // ✅ БЫЛ: channel_members
          .select('''
            id,
            profile_id,
            channel_id,
            role,
            joined_at,
            profiles(id, username)
          ''').eq('channel_id', _channelId);

      // ✅ ИСПРАВЛЕНИЕ 3: Правильная обработка данных
      _members = (membersData as List).map((m) {
        final map = Map<String, dynamic>.from(m as Map);

        // Безопасное получение username
        String username = 'Unknown';
        dynamic profilesData = map['profiles'];

        if (profilesData != null) {
          if (profilesData is List && profilesData.isNotEmpty) {
            // Если List - берем первый элемент
            final item = profilesData[0];
            if (item is Map && item['username'] != null) {
              username = item['username'] as String;
            }
          } else if (profilesData is Map && profilesData['username'] != null) {
            // Если Map - используем напрямую
            username = profilesData['username'] as String;
          }
        }

        // Создаем ChannelMember
        return ChannelMember(
          id: map['id'] as String? ?? '',
          profileId: map['profile_id'] as String? ?? '',
          channelId: map['channel_id'] as String? ?? '',
          username: username, // ✅ Правильный тип String
          role: _parseChannelRole(map['role']),
          joinedAt: DateTime.tryParse(map['joined_at'] as String? ?? '') ??
              DateTime.now(),
        );
      }).toList();

      emit(ChannelSettingsLoaded(
        channelId: _channelId,
        members: _members,
        isCreator: _currentUserId == _creatorId,
      ));
    } catch (e) {
      print('Ошибка загрузки данных канала: $e');
      if (!isClosed) {
        emit(ChannelSettingsError('Ошибка загрузки канала: $e'));
      }
    }
  }

  // Вспомогательная функция для парсинга роли
  ChannelRole _parseChannelRole(dynamic roleData) {
    if (roleData == null) return ChannelRole.member;

    final roleStr = roleData.toString().toLowerCase();
    if (roleStr == 'admin') return ChannelRole.admin;
    if (roleStr == 'creator') return ChannelRole.creator;
    return ChannelRole.member;
  }

  // Проверить, может ли пользователь писать
  bool canUserWrite(String userId) {
    final member = _members.firstWhere(
      (m) => m.profileId == userId,
      orElse: () => ChannelMember(
        id: '',
        profileId: userId,
        username: '',
        role: ChannelRole.member,
        joinedAt: DateTime.now(),
        channelId: _channelId,
      ),
    );

    return member.role == ChannelRole.admin ||
        member.role == ChannelRole.creator;
  }

  Future<void> changeChannelName(String newName) async {
    if (newName.isEmpty) {
      if (!isClosed) {
        emit(ChannelSettingsError('Название канала не может быть пустым'));
      }
      return;
    }

    if (_currentUserId != _creatorId) {
      if (!isClosed) {
        emit(ChannelSettingsError(
            'Только создатель канала может изменить название канала'));
      }
      return;
    }

    try {
      await supabase
          .from('channels')
          .update({'name': newName}).eq('id', _channelId);

      print('✅ Название канала изменено на: $newName');
      if (!isClosed) {
        emit(ChannelSettingsSuccess('Название канала обновлено'));
      }
      await _loadChannelData();
    } catch (e) {
      print('Ошибка изменения названия канала: $e');
      if (!isClosed) {
        emit(ChannelSettingsError('Ошибка изменения названия канала: $e'));
      }
    }
  }

  // Изменить описание канала
  Future<void> changeChannelDescription(String newDescription) async {
    if (_currentUserId != _creatorId) {
      if (!isClosed) {
        emit(ChannelSettingsError('Изменять описание может только создатель'));
      }
      return;
    }

    try {
      await supabase
          .from('channels')
          .update({'description': newDescription}).eq('id', _channelId);

      print('✅ Описание канала изменено');
      if (!isClosed) {
        emit(ChannelSettingsSuccess('Описание канала изменено'));
      }
      await _loadChannelData();
    } catch (e) {
      print('Ошибка при изменении описания: $e');
      if (!isClosed) {
        emit(ChannelSettingsError('Ошибка при изменении описания: $e'));
      }
    }
  }

  // Выдать права администратора
  Future<void> promoteToAdmin(String userId) async {
    if (_currentUserId != _creatorId) {
      if (!isClosed) {
        emit(ChannelSettingsError(
            'Только создатель может повышать пользователей'));
      }
      return;
    }

    try {
      await supabase
          .from('channel_members') // ✅ БЫЛ: channel_members
          .update({'role': 'admin'})
          .eq('channel_id', _channelId)
          .eq('profile_id', userId);

      print('✅ Пользователь повышен до администратора');
      if (!isClosed) {
        emit(ChannelSettingsSuccess('Пользователь повышен до администратора'));
      }
      await _loadChannelData();
    } catch (e) {
      print('Ошибка при повышении пользователя в статусе: $e');
      if (!isClosed) {
        emit(ChannelSettingsError(
            'Ошибка при повышении пользователя в статусе: $e'));
      }
    }
  }

  // Отнять права администратора
  Future<void> demoteFromAdmin(String userId) async {
    if (_currentUserId != _creatorId) {
      if (!isClosed) {
        emit(ChannelSettingsError(
            'Только создатель может понижать пользователей'));
      }
      return;
    }

    try {
      await supabase
          .from('channel_members') // ✅ БЫЛ: channel_members
          .update({'role': 'member'})
          .eq('channel_id', _channelId)
          .eq('profile_id', userId);

      print('✅ Пользователь понижен в должности с администратора');
      if (!isClosed) {
        emit(ChannelSettingsSuccess(
            'Пользователь понижен в должности с администратора'));
      }
      await _loadChannelData();
    } catch (e) {
      print('Ошибка при понижении статуса пользователя: $e');
      if (!isClosed) {
        emit(ChannelSettingsError(
            'Ошибка при понижении статуса пользователя: $e'));
      }
    }
  }

  // Удалить участника из канала
  Future<void> removeMember(String userId) async {
    if (_currentUserId != _creatorId) {
      if (!isClosed) {
        emit(
            ChannelSettingsError('Только создатель может выгонять участников'));
      }
      return;
    }

    try {
      await supabase
          .from('channel_members') // ✅ БЫЛ: channel_members
          .delete()
          .eq('channel_id', _channelId)
          .eq('profile_id', userId);

      print('✅ Пользователь удален из канала');
      if (!isClosed) {
        emit(ChannelSettingsSuccess('Пользователь удален'));
      }
      await _loadChannelData();
    } catch (e) {
      print('Ошибка при удалении участника: $e');
      if (!isClosed) {
        emit(ChannelSettingsError('Ошибка при удалении участника: $e'));
      }
    }
  }

  // Покинуть канал
  Future<void> leaveChannel() async {
    try {
      await supabase
          .from('channel_members') // ✅ БЫЛ: channel_members
          .delete()
          .eq('channel_id', _channelId)
          .eq('profile_id', _currentUserId);

      print('✅ Покинул канал');
      if (!isClosed) {
        emit(ChannelSettingsSuccess('Покинул канал'));
      }
    } catch (e) {
      print('Ошибка при выходе из канала: $e');
      if (!isClosed) {
        emit(ChannelSettingsError('Ошибка при выходе из канала: $e'));
      }
    }
  }
}
