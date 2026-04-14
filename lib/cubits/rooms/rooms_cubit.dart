// ignore_for_file: avoid_print

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:my_chat_app/cubits/profiles/profiles_cubit.dart';
import 'package:my_chat_app/models/profile.dart';
import 'package:my_chat_app/models/message.dart';
import 'package:my_chat_app/models/room.dart';
import 'package:my_chat_app/models/room_type_enum.dart';
import 'package:my_chat_app/pages/chat_page.dart';
import 'package:my_chat_app/utils/constants.dart';

part 'rooms_state.dart';

class RoomsCubit extends Cubit<RoomsState> {
  RoomsCubit() : super(const RoomsLoading());

  final Map<String, StreamSubscription> _messageSubscriptions = {};
  final Map<String, StreamSubscription> _groupMessageSubscriptions = {};
  final Map<String, StreamSubscription> _channelMessageSubscriptions = {};

  late final String _myUserId;
  late BuildContext _context;
  List<Profile> _newUsers = [];
  List<Room> _rooms = [];

  StreamSubscription? _rawRoomsSubscription;
  StreamSubscription? _groupsSubscription;
  StreamSubscription? _channelsSubscription;
  bool _haveCalledGetRooms = false;

  Future<void> initializeRooms(BuildContext context) async {
    if (_haveCalledGetRooms) return;
    _haveCalledGetRooms = true;

    _context = context;
    _myUserId = supabase.auth.currentUser!.id;
    _newUsers = await _loadNewUsers();

    _listenToDirectRooms();
    _listenToGroups();
    _listenToChannels();

    Future.delayed(const Duration(milliseconds: 500), () {
      _loadParticipantsProfiles();
    });
  }

  Future<List<Profile>> _loadNewUsers() async {
    try {
      final existingChatUserIds = _rooms
          .where((room) => room.type == RoomType.direct)
          .map((room) => room.otherUserId)
          .whereType<String>()
          .toSet();

      final data = await supabase.from('profiles').select();
      final List<Profile> allProfiles =
          (data as List).map((map) => Profile.fromMap(map)).toList();

      return allProfiles.where((profile) {
        final isNotMe = profile.id != _myUserId;
        final isNotExistingContact = !existingChatUserIds.contains(profile.id);
        return isNotMe && isNotExistingContact;
      }).toList();
    } catch (e) {
      print('Ошибка при загрузке новых пользователей: $e');
      return [];
    }
  }

  Future<void> createNewDirectChat(String otherUserId) async {
    try {
      final roomData =
          await supabase.from('rooms').insert({}).select().single();

      final roomId = roomData['id'] as String;

      await supabase.from('room_participants').insert([
        {'room_id': roomId, 'profile_id': _myUserId},
        {'room_id': roomId, 'profile_id': otherUserId},
      ]);

      Navigator.of(_context).push(ChatPage.route(roomId));
    } catch (e) {
      print('Ошибка при создании чата: $e');
    }
  }

  Future<void> _loadParticipantsProfiles() async {
    final Set<String> userIds = {};

    for (final room in _rooms) {
      if (room.type == RoomType.direct && room.otherUserId != null) {
        userIds.add(room.otherUserId!);
      }
    }

    for (final userId in userIds) {
      BlocProvider.of<ProfilesCubit>(_context).getProfile(userId);
    }
  }

  void _listenToDirectRooms() {
    // ✅ ИСПРАВЛЕНИЕ: Подписываемся ТОЛЬКО на комнаты, где участвует текущий пользователь
    _rawRoomsSubscription = supabase
        .from('room_participants')
        .stream(primaryKey: ['room_id', 'profile_id'])
        .eq('profile_id',
            _myUserId) // ✅ КЛЮЧЕВОЕ ИСПРАВЛЕНИЕ - фильтруем по текущему пользователю
        .listen(_handleDirectRooms);
  }

  void _listenToGroups() {
    _groupsSubscription?.cancel();

    _groupsSubscription = supabase
        .from('group_participants')
        .stream(primaryKey: ['id'])
        .eq('profile_id', _myUserId)
        .listen((events) async {
          print('📢 Получено событие ГРУПП, количество: ${events.length}');

          final groupIds = (events as List)
              .map((e) => e['group_id'] as String)
              .toSet()
              .toList();

          print('📢 ID групп: $groupIds');

          if (groupIds.isNotEmpty) {
            final groupsData =
                await supabase.from('groups').select().in_('id', groupIds);

            print('📊 Загружено групп из БД: ${groupsData.length}');

            for (var group in groupsData as List) {
              print('   - Группа: ${group['id']} -> "${group['name']}"');
            }

            _handleGroups(groupsData);
          } else {
            print('⚠️ Нет ID групп, очищаем список групп');
            _handleGroups([]);
          }
        });
  }

  void _listenToChannels() {
    _channelsSubscription?.cancel();

    _channelsSubscription = supabase
        .from('channel_members')
        .stream(primaryKey: ['id'])
        .eq('profile_id', _myUserId)
        .listen((events) async {
          print('📢 Получено событие КАНАЛОВ, количество: ${events.length}');

          final channelIds = (events as List)
              .map((e) => e['channel_id'] as String)
              .toSet()
              .toList();

          print('📢 ID каналов: $channelIds');

          if (channelIds.isNotEmpty) {
            final channelsData =
                await supabase.from('channels').select().in_('id', channelIds);

            print('📊 Загружено каналов из БД: ${channelsData.length}');

            for (var channel in channelsData as List) {
              print('   - Канал: ${channel['id']} -> "${channel['name']}"');
            }

            _handleChannels(channelsData);
          } else {
            print('⚠️ Нет ID каналов, очищаем список каналов');
            _handleChannels([]);
          }
        });
  }

  void _handleDirectRooms(List participantMaps) async {
    try {
      // ✅ Теперь participantMaps уже отфильтрованы по profile_id == _myUserId
      // Нам нужно получить информацию о втором участнике для каждой комнаты
      final Map<String, Room> uniqueRooms = {};

      for (var map in participantMaps) {
        final roomId = map['room_id'] as String;

        // Получаем второго участника комнаты
        final otherParticipant = await supabase
            .from('room_participants')
            .select('profile_id')
            .eq('room_id', roomId)
            .neq('profile_id', _myUserId)
            .maybeSingle();

        if (otherParticipant != null) {
          final otherUserId = otherParticipant['profile_id'] as String;

          if (!uniqueRooms.containsKey(roomId)) {
            uniqueRooms[roomId] = Room(
              id: roomId,
              createdAt: DateTime.parse(map['created_at'] as String),
              otherUserId: otherUserId,
              type: RoomType.direct,
              lastMessage: null,
            );
          }
        }
      }

      final directRooms = uniqueRooms.values.toList();

      _rooms = [
        ..._rooms.where((r) => r.type != RoomType.direct),
        ...directRooms
      ];

      for (final room in directRooms) {
        _getNewestMessage(room.id);
        if (room.otherUserId != null) {
          BlocProvider.of<ProfilesCubit>(_context)
              .getProfile(room.otherUserId!);
        }
      }

      _sortAndEmitRooms();
    } catch (e) {
      print('Ошибка загрузки личных чатов: $e');
      emit(const RoomsError('Ошибка загрузки личных чатов'));
    }
  }

  void _handleGroups(List groupMaps) async {
    try {
      print('🔄 _handleGroups: получено ${groupMaps.length} групп');

      final allGroups =
          groupMaps.map((g) => g as Map<String, dynamic>).toList();

      final Map<String, Room> uniqueGroups = {};

      for (var group in allGroups) {
        final groupId = group['id'] as String;
        final groupName = group['name'] as String;
        print('📝 Группа: $groupId - "$groupName"');

        if (!uniqueGroups.containsKey(groupId)) {
          uniqueGroups[groupId] = Room.fromGroup(group);
        }
      }

      final myGroups = uniqueGroups.values.toList();
      print('📊 Уникальных групп: ${myGroups.length}');

      final existingNonGroups =
          _rooms.where((r) => r.type != RoomType.group).toList();
      print('📊 Существующих не-групп: ${existingNonGroups.length}');

      _rooms = [
        ...existingNonGroups,
        ...myGroups,
      ];

      print('📊 Всего комнат после добавления групп: ${_rooms.length}');

      for (final group in myGroups) {
        _getNewestGroupMessage(group.id);
      }

      _sortAndEmitRooms();
      print('✅ Группы загружены, всего комнат: ${_rooms.length}');
    } catch (e) {
      print('Ошибка загрузки групп: $e');
      if (!isClosed) {
        emit(const RoomsError('Ошибка загрузки групп'));
      }
    }
  }

  void _handleChannels(List channelMaps) async {
    try {
      print('🔄 _handleChannels: получено ${channelMaps.length} каналов');

      final allChannels =
          channelMaps.map((c) => c as Map<String, dynamic>).toList();

      final Map<String, Room> uniqueChannels = {};

      for (var channel in allChannels) {
        final channelId = channel['id'] as String;
        final channelName = channel['name'] as String;
        print('📝 Канал: $channelId - "$channelName"');

        if (!uniqueChannels.containsKey(channelId)) {
          uniqueChannels[channelId] = Room.fromChannel(channel);
        }
      }

      final channels = uniqueChannels.values.toList();
      print('📊 Уникальных каналов: ${channels.length}');

      final existingNonChannels =
          _rooms.where((r) => r.type != RoomType.channel).toList();
      print('📊 Существующих не-каналов: ${existingNonChannels.length}');

      _rooms = [
        ...existingNonChannels,
        ...channels,
      ];

      print('📊 Всего комнат после добавления каналов: ${_rooms.length}');

      for (final channel in channels) {
        _getNewestChannelMessage(channel.id);
      }

      _sortAndEmitRooms();
      print('✅ Каналы загружены, всего комнат: ${_rooms.length}');
    } catch (e) {
      print('Ошибка загрузки каналов: $e');
      if (!isClosed) {
        emit(const RoomsError('Ошибка загрузки каналов'));
      }
    }
  }

  void _getNewestMessage(String roomId) {
    _messageSubscriptions[roomId]?.cancel();
    _messageSubscriptions[roomId] = supabase
        .from('messages')
        .stream(primaryKey: ['id'])
        .eq('room_id', roomId)
        .order('created_at', ascending: false)
        .limit(1)
        .map((data) => data.isEmpty
            ? null
            : Message.fromMap(map: data.first, myUserId: _myUserId))
        .listen((message) => _updateRoomMessage(roomId, message));
  }

  void _getNewestGroupMessage(String groupId) {
    _groupMessageSubscriptions[groupId]?.cancel();
    _groupMessageSubscriptions[groupId] = supabase
        .from('group_messages')
        .stream(primaryKey: ['id'])
        .eq('group_id', groupId)
        .order('created_at', ascending: false)
        .limit(1)
        .map((data) => data.isEmpty
            ? null
            : Message.fromMap(map: data.first, myUserId: _myUserId))
        .listen((message) => _updateRoomMessage(groupId, message));
  }

  void _getNewestChannelMessage(String channelId) {
    _channelMessageSubscriptions[channelId]?.cancel();
    _channelMessageSubscriptions[channelId] = supabase
        .from('channel_messages')
        .stream(primaryKey: ['id'])
        .eq('channel_id', channelId)
        .order('created_at', ascending: false)
        .limit(1)
        .map((data) => data.isEmpty
            ? null
            : Message.fromMap(map: data.first, myUserId: _myUserId))
        .listen((message) => _updateRoomMessage(channelId, message));
  }

  void _updateRoomMessage(String roomId, Message? message) {
    final index = _rooms.indexWhere((room) => room.id == roomId);
    if (index >= 0) {
      _rooms[index] = _rooms[index].copyWith(lastMessage: message);
      _sortAndEmitRooms();
    }
  }

  void _sortAndEmitRooms() {
    final uniqueRooms = <String, Room>{};
    for (final room in _rooms) {
      if (!uniqueRooms.containsKey(room.id)) {
        uniqueRooms[room.id] = room;
      }
    }

    final sortedRooms = uniqueRooms.values.toList();

    sortedRooms.sort((a, b) {
      final aTime = a.lastMessage?.createdAt ?? a.createdAt;
      final bTime = b.lastMessage?.createdAt ?? b.createdAt;
      return bTime.compareTo(aTime);
    });

    _rooms = sortedRooms;
    _emitRooms();
  }

  void _emitRooms() {
    if (!isClosed) {
      if (_rooms.isEmpty) {
        emit(RoomsEmpty(newUsers: _newUsers));
      } else {
        emit(RoomsLoaded(rooms: _rooms, newUsers: _newUsers));
      }
    }
  }
// Добавьте этот метод в RoomsCubit

  Future<Profile?> findUserByExactUsernameWithAt(String usernameWithAt) async {
    // Убираем символ @ в начале, если он есть
    String username = usernameWithAt.trim();
    if (username.startsWith('@')) {
      username = username.substring(1);
    }

    username = username.trim();

    if (username.isEmpty) {
      return null;
    }

    final usernameRegex = RegExp(r'^[A-Za-z0-9_]{3,24}$');
    if (!usernameRegex.hasMatch(username)) {
      print('❌ Некорректное имя пользователя: $username');
      return null;
    }

    try {
      print('🔍 Поиск пользователя по точному совпадению: "$username"');

      final data = await supabase
          .from('profiles')
          .select()
          .eq('username', username) // Точное совпадение
          .limit(1);

      if (data.isEmpty) {
        print('❌ Пользователь "$username" не найден');
        return null;
      }

      final profile = Profile.fromMap(Map<String, dynamic>.from(data.first));

      if (profile.id == supabase.auth.currentUser!.id) {
        print('❌ Нельзя начать чат с самим собой');
        return null;
      }

      print('✅ Найден пользователь: ${profile.username} (${profile.id})');
      return profile;
    } catch (e) {
      print('❌ Ошибка при поиске пользователя: $e');
      return null;
    }
  }

  Future<Profile?> findUserByExactUsername(String username) async {
    return findUserByExactUsernameWithAt(username);
  }

  Future<void> searchChannels(String query) async {
    final q = query.trim();
    if (q.isEmpty) {
      _emitRooms();
      return;
    }

    final profilesState = BlocProvider.of<ProfilesCubit>(_context).state;
    final Map<String, Profile?> profiles =
        profilesState is ProfilesLoaded ? profilesState.profiles : {};

    // 1. Фильтруем существующие комнаты
    final myRoomsResult = _rooms.where((room) {
      if (room.type == RoomType.direct) {
        final otherUserId = room.otherUserId;
        if (otherUserId != null) {
          final profile = profiles[otherUserId];
          final username = profile?.username ?? '';
          return username.toLowerCase().contains(q.toLowerCase());
        }
        return false;
      } else if (room.type == RoomType.group) {
        return room.name?.toLowerCase().contains(q.toLowerCase()) == true;
      } else if (room.type == RoomType.channel) {
        return room.name?.toLowerCase().contains(q.toLowerCase()) == true;
      }
      return false;
    }).toList();

    // 2. Поиск публичных каналов
    final publicChannels = await _searchPublicChannels(q);

    // 3. Поиск новых пользователей - ТОЛЬКО при точном совпадении с @
    final newUsersResult = <SearchUserResult>[];

    // ✅ КЛЮЧЕВОЕ ИСПРАВЛЕНИЕ: Показываем пользователя ТОЛЬКО если запрос начинается с @
    if (q.startsWith('@') && q.length > 1) {
      final usernameToSearch = q.substring(1).trim();

      if (usernameToSearch.isNotEmpty) {
        try {
          final data = await supabase
              .from('profiles')
              .select()
              .eq('username', usernameToSearch) // ТОЧНОЕ совпадение
              .limit(1);

          if (data.isNotEmpty) {
            final profile =
                Profile.fromMap(Map<String, dynamic>.from(data.first));

            if (profile.id != supabase.auth.currentUser!.id) {
              final hasExistingChat = _rooms.any((r) =>
                  r.type == RoomType.direct && r.otherUserId == profile.id);

              if (!hasExistingChat) {
                newUsersResult.add(SearchUserResult(
                  profile: profile,
                  hasExistingChat: false,
                ));
              }
            }
          }
        } catch (e) {
          print('❌ Ошибка при поиске пользователя: $e');
        }
      }
    }
    // ❌ Убираем поиск пользователей без @ - теперь они НЕ показываются!

    emit(RoomsSearchResults(
      myRooms: myRoomsResult,
      publicChannels: publicChannels,
      newUsers: newUsersResult,
    ));
  }

  // В RoomsCubit, добавьте:

  Future<void> refreshGroupName(String groupId) async {
    try {
      print('🔄 Обновление названия группы: $groupId');

      // Получаем обновленные данные группы
      final groupData = await supabase
          .from('groups')
          .select('id, name')
          .eq('id', groupId)
          .maybeSingle();

      if (groupData != null) {
        final newName = groupData['name'] as String;
        print('📝 Новое название группы: $newName');

        // Обновляем название в списке комнат
        final index = _rooms.indexWhere((room) => room.id == groupId);
        if (index >= 0) {
          _rooms[index] = _rooms[index].copyWith(name: newName);
          _sortAndEmitRooms();
          print('✅ Название группы обновлено в списке');
        }
      }
    } catch (e) {
      print('❌ Ошибка обновления названия группы в списке: $e');
    }
  }

  // В rooms_cubit.dart

  Future<void> forceReloadRooms() async {
    print('🔄 Принудительная перезагрузка всех комнат...');

    // Проверяем, инициализирован ли _myUserId
    if (_myUserId.isEmpty) {
      print('⚠️ _myUserId не инициализирован, получаем из Supabase');
      _myUserId = supabase.auth.currentUser!.id;
    }

    // Очищаем текущие подписки
    _rawRoomsSubscription?.cancel();
    _groupsSubscription?.cancel();
    _channelsSubscription?.cancel();

    for (final sub in _messageSubscriptions.values) {
      sub.cancel();
    }
    for (final sub in _groupMessageSubscriptions.values) {
      sub.cancel();
    }
    for (final sub in _channelMessageSubscriptions.values) {
      sub.cancel();
    }

    _messageSubscriptions.clear();
    _groupMessageSubscriptions.clear();
    _channelMessageSubscriptions.clear();
    _rooms.clear();

    // Показываем состояние загрузки
    if (!isClosed) {
      emit(const RoomsLoading());
    }

    // Перезагружаем все заново
    _listenToDirectRooms();
    _listenToGroups();
    _listenToChannels();

    // Ждем загрузки
    await Future.delayed(const Duration(milliseconds: 500));

    // Загружаем профили участников
    _loadParticipantsProfiles();
  }

  // В rooms_cubit.dart

  Future<void> refreshChannelName(String channelId, String newName) async {
    print('🔄 refreshChannelName: $channelId -> $newName');

    // Пытаемся найти и обновить
    bool found = false;
    for (int i = 0; i < _rooms.length; i++) {
      if (_rooms[i].id == channelId) {
        _rooms[i] = _rooms[i].copyWith(name: newName);
        found = true;
        print('✅ Канал обновлен в списке');
        break;
      }
    }

    if (!found) {
      print('⚠️ Канал не найден, перезагружаем все каналы');
      await _reloadChannels();
    }

    _sortAndEmitRooms();
  }

  Future<void> _reloadChannels() async {
    try {
      print('🔄 Перезагрузка всех каналов...');

      final memberChannels = await supabase
          .from('channel_members')
          .select('channel_id')
          .eq('profile_id', _myUserId);

      final channelIds =
          memberChannels.map((m) => m['channel_id'] as String).toList();

      if (channelIds.isNotEmpty) {
        final channelsData =
            await supabase.from('channels').select().in_('id', channelIds);

        final newChannels =
            (channelsData as List).map((c) => Room.fromChannel(c)).toList();

        _rooms = [
          ..._rooms.where((r) => r.type != RoomType.channel),
          ...newChannels,
        ];

        print('✅ Перезагружено ${newChannels.length} каналов');
      }
    } catch (e) {
      print('❌ Ошибка перезагрузки каналов: $e');
    }
  }

  void updateChannelName(String channelId, String newName) {
    print('🔄 updateChannelName вызван: $channelId -> $newName');
    print('📊 Текущие комнаты (типы):');

    for (final room in _rooms) {
      print('  - ${room.id}: ${room.name} (${room.type})');
    }

    final index = _rooms.indexWhere(
        (room) => room.id == channelId && room.type == RoomType.channel);

    if (index >= 0) {
      print(
          '✅ Найден канал на индексе $index, старое имя: ${_rooms[index].name}');
      _rooms[index] = _rooms[index].copyWith(name: newName);
      _sortAndEmitRooms();
      print('✅ Название канала обновлено на: $newName');
    } else {
      print('❌ Канал $channelId не найден в списке комнат');
      print('🔍 Ищем среди всех комнат без проверки типа...');

      final anyIndex = _rooms.indexWhere((room) => room.id == channelId);
      if (anyIndex >= 0) {
        print('⚠️ Найден элемент с таким ID, но тип: ${_rooms[anyIndex].type}');
      }
    }
  }

  Future<void> refreshAllGroups() async {
    try {
      print('🔄 Обновление всех групп...');
      print('📊 Текущее количество комнат: ${_rooms.length}');

      if (_rooms.isEmpty) {
        print('⚠️ Список комнат пуст, выполняем принудительную перезагрузку');
        await forceReloadRooms();
        return;
      }

      final groupsData = await supabase.from('groups').select('id, name');

      bool hasChanges = false;

      for (var group in groupsData as List) {
        final groupId = group['id'] as String;
        final newName = group['name'] as String;

        final index = _rooms.indexWhere((room) => room.id == groupId);
        if (index >= 0) {
          if (_rooms[index].name != newName) {
            _rooms[index] = _rooms[index].copyWith(name: newName);
            hasChanges = true;
            print('✅ Обновлена группа $groupId: "$newName"');
          }
        } else {
          print('⚠️ Группа $groupId не найдена в списке комнат');
        }
      }

      if (hasChanges) {
        _sortAndEmitRooms();
        print('✅ Список комнат обновлен');
      } else {
        print('⚠️ Изменений не обнаружено, но все равно обновляем UI');
        _emitRooms();
      }
    } catch (e) {
      print('❌ Ошибка обновления всех групп: $e');
    }
  }

  Future<void> updateGroupName(String groupId, String newName) async {
    try {
      print('🔄 updateGroupName вызван: $groupId -> $newName');
      print(
          '📊 Текущие комнаты: ${_rooms.map((r) => '${r.id}: ${r.name}').toList()}');

      final index = _rooms.indexWhere((room) => room.id == groupId);
      if (index >= 0) {
        print(
            '✅ Найдена группа на индексе $index, старое имя: ${_rooms[index].name}');
        _rooms[index] = _rooms[index].copyWith(name: newName);
        _sortAndEmitRooms();
        print('✅ Название группы обновлено на: $newName');
      } else {
        print('❌ Группа $groupId не найдена в списке комнат');
      }
    } catch (e) {
      print('❌ Ошибка обновления названия группы в списке: $e');
    }
  }

  Future<List<Room>> _searchPublicChannels(String query) async {
    final allChannelsData = await supabase
        .from('channels')
        .select()
        .ilike('name', '%$query%')
        .limit(20)
        .order('created_at', ascending: false);

    final myChannelIds = await supabase
        .from('channel_members')
        .select('channel_id')
        .eq('profile_id', _myUserId);

    final myChannelIdSet =
        myChannelIds.map((m) => m['channel_id'] as String).toSet();

    final publicChannels = <Room>[];
    for (final channelData in allChannelsData as List) {
      final channelId = channelData['id'] as String;
      if (!myChannelIdSet.contains(channelId)) {
        publicChannels.add(Room(
          id: channelId,
          name: channelData['name'],
          type: RoomType.channel,
          lastMessage: null,
          createdAt: DateTime.parse(channelData['created_at']),
        ));
      }
    }
    return publicChannels;
  }

  Future<void> createChannel(String channelName, {String? description}) async {
    try {
      final userId = supabase.auth.currentUser!.id;
      final channelResponse = await supabase
          .from('channels')
          .insert({
            'name': channelName,
            'description': description ?? '',
            'created_by': userId,
            'created_at': DateTime.now().toIso8601String(),
          })
          .select()
          .single();

      final channelId = channelResponse['id'];
      print('✅ Канал создан: $channelId');

      await supabase.from('channel_members').insert({
        'channel_id': channelId,
        'profile_id': userId,
        'role': 'admin',
        'joined_at': DateTime.now().toIso8601String(),
      });

      _listenToChannels();
    } catch (e) {
      print('❌ Ошибка при создании канала: $e');
      if (!isClosed) emit(RoomsError('Ошибка при создании канала: $e'));
    }
  }

  Future<void> joinChannel(String channelId) async {
    try {
      final userId = supabase.auth.currentUser!.id;
      await supabase.from('channel_members').insert({
        'channel_id': channelId,
        'profile_id': userId,
        'role': 'member',
        'joined_at': DateTime.now().toIso8601String(),
      });
      print('✅ Присоединился к каналу: $channelId');
      _listenToChannels();
    } catch (e) {
      print('❌ Ошибка при подключении к каналу: $e');
      if (!isClosed) emit(RoomsError('Ошибка при подключении к каналу: $e'));
    }
  }

  Future<void> leaveChannel(String channelId) async {
    try {
      final userId = supabase.auth.currentUser!.id;
      await supabase
          .from('channel_members')
          .delete()
          .eq('channel_id', channelId)
          .eq('profile_id', userId);
      print('✅ Вышел из канала: $channelId');
      _listenToChannels();
    } catch (e) {
      print('❌ Ошибка при выходе из канала: $e');
      if (!isClosed) emit(RoomsError('Ошибка при выходе из канала: $e'));
    }
  }

  Future<void> createGroup(
      {required String groupName, required List<String> memberIds}) async {
    try {
      final userId = supabase.auth.currentUser!.id;
      final groupResponse = await supabase
          .from('groups')
          .insert({
            'name': groupName,
            'created_by': userId,
            'created_at': DateTime.now().toIso8601String(),
          })
          .select()
          .single();

      final groupId = groupResponse['id'];
      print('✅ Группа создана: $groupId');

      final allMemberIds = {...memberIds, userId}.toList();

      final groupParticipants = allMemberIds
          .map((memberId) => {
                'group_id': groupId,
                'profile_id': memberId,
                'joined_at': DateTime.now().toIso8601String(),
              })
          .toList();

      await supabase.from('group_participants').insert(groupParticipants);
      print('✅ Участник группы добавлен: ${allMemberIds.length}');

      _listenToGroups();
    } catch (e) {
      print('❌ Ошибка при создании группы: $e');
      if (!isClosed) emit(RoomsError('Ошибка при создании группы: $e'));
    }
  }

  Future<String> createRoom(String otherUserId) async {
    try {
      final userId = supabase.auth.currentUser!.id;

      final existingRooms = await supabase
          .from('room_participants')
          .select('room_id')
          .eq('profile_id', userId);

      for (var room in existingRooms) {
        final roomId = room['room_id'];
        final otherUserInRoom = await supabase
            .from('room_participants')
            .select()
            .eq('room_id', roomId)
            .eq('profile_id', otherUserId)
            .maybeSingle();

        if (otherUserInRoom != null) {
          print('✅ Найдена существующая комната: $roomId');
          return roomId;
        }
      }

      final roomResponse = await supabase
          .from('rooms')
          .insert({'created_at': DateTime.now().toIso8601String()})
          .select()
          .single();

      final roomId = roomResponse['id'];
      await supabase.from('room_participants').insert([
        {
          'room_id': roomId,
          'profile_id': userId,
          'created_at': DateTime.now().toIso8601String()
        },
        {
          'room_id': roomId,
          'profile_id': otherUserId,
          'created_at': DateTime.now().toIso8601String()
        },
      ]);

      print('✅ Новая комната создана: $roomId');
      return roomId;
    } catch (e) {
      print('❌ Ошибка при создании комнаты: $e');
      rethrow;
    }
  }

  void loadGroupsAndChannels(BuildContext context) {
    _listenToGroups();
    _listenToChannels();
  }

  void emitRooms() {
    _emitRooms();
  }

  void resetSearch() {
    _emitRooms();
  }

  @override
  Future<void> close() {
    _rawRoomsSubscription?.cancel();
    _groupsSubscription?.cancel();
    _channelsSubscription?.cancel();
    for (final sub in _messageSubscriptions.values) {
      sub.cancel();
    }
    for (final sub in _groupMessageSubscriptions.values) {
      sub.cancel();
    }
    for (final sub in _channelMessageSubscriptions.values) {
      sub.cancel();
    }
    return super.close();
  }

  Future<void> clearAndReinitialize(BuildContext context) async {
    try {
      _rawRoomsSubscription?.cancel();
      _groupsSubscription?.cancel();
      _channelsSubscription?.cancel();
      for (final sub in _messageSubscriptions.values) {
        sub.cancel();
      }
      for (final sub in _groupMessageSubscriptions.values) {
        sub.cancel();
      }
      for (final sub in _channelMessageSubscriptions.values) {
        sub.cancel();
      }

      _messageSubscriptions.clear();
      _groupMessageSubscriptions.clear();
      _channelMessageSubscriptions.clear();
      _rooms.clear();

      _haveCalledGetRooms = false;

      await initializeRooms(context);
    } catch (e) {
      print('Ошибка при переинициализации RoomsCubit: $e');
    }
  }
}
