// ignore_for_file: avoid_print

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:my_chat_app/cubits/ban/ban_cubit.dart';
import 'package:my_chat_app/cubits/online_status/online_status_cubit.dart';
import 'package:my_chat_app/cubits/profiles/profiles_cubit.dart';
import 'package:my_chat_app/cubits/rooms/rooms_cubit.dart';
import 'package:my_chat_app/models/profile.dart';
import 'package:my_chat_app/models/room.dart';
import 'package:my_chat_app/models/room_type_enum.dart';
import 'package:my_chat_app/pages/banned_page.dart';
import 'package:my_chat_app/pages/chat_page.dart';
import 'package:my_chat_app/pages/login_page.dart';
import 'package:my_chat_app/utils/constants.dart';
import 'package:timeago/timeago.dart';

class RoomsPage extends StatefulWidget {
  const RoomsPage({Key? key}) : super(key: key);

  static Route route() => MaterialPageRoute(
        builder: (context) => BlocProvider(
          create: (context) => RoomsCubit()..initializeRooms(context),
          child: const RoomsPage(),
        ),
      );

  @override
  State<RoomsPage> createState() => _RoomsPageState();
}

class _RoomsPageState extends State<RoomsPage> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  bool _isSearching = false;

  String _getAvatarText(String text, {int length = 2}) {
    if (text.isEmpty) return '?';
    return text
        .substring(0, text.length < length ? text.length : length)
        .toUpperCase();
  }

  List<Room> _filterRooms(List<Room> rooms, Map<String, Profile?> profiles) {
    if (_searchQuery.isEmpty) return rooms;
    return rooms.where((room) {
      final displayTitle = _getDisplayTitle(room, profiles);
      return displayTitle.toLowerCase().contains(_searchQuery.toLowerCase());
    }).toList();
  }

  Timer? _banCheckTimer;

  @override
  void initState() {
    super.initState();
    _startBanCheckTimer();
  }

  void _startBanCheckTimer() {
    _banCheckTimer = Timer.periodic(const Duration(seconds: 30), (timer) async {
      if (!mounted) {
        timer.cancel();
        return;
      }

      final userId = supabase.auth.currentUser?.id;
      if (userId == null) return;

      try {
        final now = DateTime.now().toUtc().toIso8601String();
        final response = await supabase
            .from('banned_users')
            .select()
            .eq('user_id', userId)
            .eq('is_active', true)
            .gte('expires_at', now)
            .maybeSingle();

        if (response != null && mounted) {
          timer.cancel();
          Navigator.of(context).pushReplacement(
            MaterialPageRoute(builder: (context) => const BannedPage()),
          );
        }
      } catch (e) {
        print('Ошибка проверки блокировки: $e');
      }
    });
  }

  @override
  void dispose() {
    _banCheckTimer?.cancel();
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _exitSearch() {
    setState(() {
      _searchQuery = '';
      _lastQuery = '';
      _isSearching = false;
    });
    _searchController.clear();
    context.read<RoomsCubit>().resetSearch();
    FocusScope.of(context).unfocus();
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: () async {
        final shouldExit = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Выход'),
            content: const Text('Вы уверены, что хотите выйти из приложения?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Отмена'),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  backgroundColor: Colors.red,
                  foregroundColor: Colors.white,
                ),
                onPressed: () async {
                  // Устанавливаем статус оффлайн перед выходом
                  try {
                    final onlineCubit = context.read<OnlineStatusCubit>();
                    await onlineCubit.setUserOnline(false);
                    await Future.delayed(const Duration(milliseconds: 300));
                    await onlineCubit.close();
                  } catch (e) {
                    print('Ошибка при установке статуса оффлайн: $e');
                  }
                  Navigator.pop(context, true);
                },
                child: const Text('Выйти'),
              ),
            ],
          ),
        );
        return shouldExit ?? false;
      },
      child: Scaffold(
        appBar: AppBar(
          leading: _isSearching
              ? IconButton(
                  icon: const Icon(Icons.arrow_back),
                  onPressed: _exitSearch,
                  tooltip: 'Назад',
                )
              : null,
          title: Text(_isSearching ? 'Поиск' : 'Список чатов'),
          actions: [
            TextButton(
              onPressed: () async {
                final shouldLogout = await showDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('Выход из аккаунта'),
                    content:
                        const Text('Вы уверены, что хотите выйти из аккаунта?'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('Отмена'),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(
                          backgroundColor: Colors.red,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('Выйти'),
                      ),
                    ],
                  ),
                );

                if (shouldLogout == true) {
                  // Показываем индикатор загрузки
                  showDialog(
                    context: context,
                    barrierDismissible: false,
                    builder: (context) => const Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          CircularProgressIndicator(),
                        ],
                      ),
                    ),
                  );

                  try {
                    final userId = supabase.auth.currentUser!.id;
                    print('🔍 Выход пользователя: $userId');

                    // 1. Сначала устанавливаем статус оффлайн напрямую
                    await supabase.from('profiles').update({
                      'is_online': false,
                      'last_seen': DateTime.now().toIso8601String(),
                    }).eq('id', userId);

                    print('✅ Статус оффлайн установлен');

                    // 2. Даем время на обновление в БД
                    await Future.delayed(const Duration(milliseconds: 500));

                    // 3. Закрываем OnlineStatusCubit
                    await context.read<OnlineStatusCubit>().close();

                    // 4. Выходим из Supabase
                    await supabase.auth.signOut();

                    // 5. Небольшая задержка перед переходом
                    await Future.delayed(const Duration(milliseconds: 300));

                    if (mounted) {
                      // Закрываем индикатор загрузки
                      Navigator.pop(context);

                      // Переходим на страницу входа
                      Navigator.of(context).pushAndRemoveUntil(
                        MaterialPageRoute(
                          builder: (context) => BlocProvider<BanCubit>(
                            create: (context) => BanCubit(),
                            child: const LoginPage(),
                          ),
                        ),
                        (route) => false,
                      );
                    }
                  } catch (e) {
                    print('❌ Ошибка при выходе: $e');
                    if (mounted) {
                      Navigator.pop(context); // Закрываем индикатор загрузки
                      context.showErrorSnackBar(
                          message: 'Ошибка при выходе: $e');
                    }
                  }
                }
              },
              child: const Text('Выйти'),
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton(
          onPressed: () => _showCreateOptions(context),
          child: const Icon(Icons.add),
        ),
        body: Column(
          children: [
            _buildSearchBar(),
            Expanded(child: _buildContent()),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchBar() => Container(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              onSubmitted: (value) => _handleSearchSubmit(value), // ✅ Добавлено
              decoration: InputDecoration(
                hintText: 'Поиск чатов, групп, каналов...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: _clearSearch,
                      )
                    : null,
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                filled: true,
              ),
            ),
            // Показываем подсказку ТОЛЬКО когда идет поиск
            if (_searchQuery.isNotEmpty)
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Text(
                  _searchQuery.startsWith('@')
                      ? '🔍 Поиск пользователя по точному имени...'
                      : '💡 Для точного поиска пользователя используйте @ (например: @john)',
                  style: TextStyle(
                    fontSize: 11,
                    color: _searchQuery.startsWith('@')
                        ? Colors.green.shade700
                        : Colors.blue.shade700,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
          ],
        ),
      );

  Timer? _debounce;
  String _lastQuery = '';

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    final query = value.trim();

    setState(() {
      _searchQuery = query;
      _isSearching = query.isNotEmpty;
    });

    _debounce = Timer(const Duration(milliseconds: 300), () async {
      if (query != _lastQuery && query.isNotEmpty) {
        _lastQuery = query;
        await context.read<RoomsCubit>().searchChannels(query);
      } else if (query.isEmpty) {
        context.read<RoomsCubit>().resetSearch();
      }
    });
  }

  // ✅ НОВЫЙ МЕТОД: обработка отправки формы поиска
  Future<void> _handleSearchSubmit(String query) async {
    final trimmed = query.trim();

    if (trimmed.isEmpty) return;

    // Если запрос начинается с @, ищем пользователя
    if (trimmed.startsWith('@')) {
      await _startDirectChatByUsername(trimmed);
    }
  }

  // ✅ НОВЫЙ МЕТОД: поиск пользователя и создание чата
  Future<void> _startDirectChatByUsername(String usernameWithAt) async {
    // Убираем @ для поиска
    String username = usernameWithAt;
    if (username.startsWith('@')) {
      username = username.substring(1);
    }
    username = username.trim();

    if (username.isEmpty) {
      context.showErrorSnackBar(message: 'Введите имя пользователя после @');
      return;
    }

    // Показываем индикатор загрузки
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final cubit = context.read<RoomsCubit>();

      // Ищем пользователя по точному совпадению
      final user = await cubit.findUserByExactUsername(username);

      // Закрываем диалог загрузки
      if (mounted) Navigator.pop(context);

      if (user == null) {
        _showUserNotFoundDialog(usernameWithAt);
        return;
      }

      // Проверяем, не создан ли уже чат
      final state = cubit.state;
      String? existingRoomId;

      if (state is RoomsLoaded) {
        existingRoomId = state.rooms
            .firstWhere(
              (room) =>
                  room.type == RoomType.direct && room.otherUserId == user.id,
              orElse: () => Room(id: '', createdAt: DateTime.now()),
            )
            .id;
      }

      if (existingRoomId != null && existingRoomId.isNotEmpty) {
        // Чат уже существует
        _clearSearch();
        if (mounted) {
          Navigator.of(context).push(
            ChatPage.route(
              existingRoomId,
              roomType: RoomType.direct,
              roomName: user.username,
            ),
          );
        }
      } else {
        // Создаем новый чат
        final roomId = await cubit.createRoom(user.id);
        if (!mounted) return;

        _clearSearch();
        if (mounted) {
          Navigator.of(context).push(
            ChatPage.route(
              roomId,
              roomType: RoomType.direct,
              roomName: user.username,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) Navigator.pop(context); // Закрываем диалог загрузки
      if (mounted) {
        context.showErrorSnackBar(
          message: 'Ошибка при поиске пользователя: $e',
        );
      }
    }
  }

  // ✅ НОВЫЙ МЕТОД: диалог "пользователь не найден"
  void _showUserNotFoundDialog(String usernameWithAt) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Пользователь не найден'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Пользователь "$usernameWithAt" не найден.',
              style: const TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 12),
            const Text(
              'Возможные причины:',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text('• Неправильно написано имя'),
            const Text('• Пользователь не зарегистрирован'),
            const Text('• Вы ищете самого себя'),
            const SizedBox(height: 12),
            const Text(
              'Пример правильного ввода: @john_doe',
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  void _clearSearch() {
    _debounce?.cancel();
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _lastQuery = '';
      _isSearching = false;
    });
    context.read<RoomsCubit>().resetSearch();
    FocusScope.of(context).unfocus();
  }

  Widget _buildContent() => BlocBuilder<RoomsCubit, RoomsState>(
        builder: (context, state) {
          if (state is RoomsLoading) return preloader;

          if (state is RoomsSearchResults) return _buildSearchResults(state);
          if (state is RoomsLoaded || state is RoomsEmpty) {
            return _buildNormalView(state);
          }
          if (state is RoomsError) return Center(child: Text(state.message));

          return preloader;
        },
      );

  Widget _buildNormalView(RoomsState state) =>
      BlocBuilder<ProfilesCubit, ProfilesState>(
        builder: (context, profileState) {
          if (profileState is! ProfilesLoaded) return preloader;

          final rooms = state is RoomsLoaded ? state.rooms : <Room>[];
          final profiles = profileState.profiles;
          final filteredRooms = _filterRooms(rooms, profiles);

          return _buildRoomsList(filteredRooms, profiles);
        },
      );

  Widget _buildSearchResults(RoomsSearchResults state) =>
      BlocBuilder<ProfilesCubit, ProfilesState>(
        builder: (context, profileState) {
          if (profileState is! ProfilesLoaded) return preloader;

          final profiles = profileState.profiles;

          return Column(
            children: [
              // Новые пользователи (только при точном совпадении с @)
              if (state.newUsers.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: Row(
                    children: [
                      Icon(Icons.person_add,
                          size: 18, color: Colors.green.shade600),
                      const SizedBox(width: 8),
                      Text(
                        _searchQuery.startsWith('@')
                            ? 'Найден пользователь:'
                            : 'Новые пользователи:',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
                ...state.newUsers.map((searchResult) => ListTile(
                      leading: CircleAvatar(
                        child:
                            Text(_getAvatarText(searchResult.profile.username)),
                      ),
                      title: Text(searchResult.profile.username),
                      subtitle: Text(
                        _searchQuery.startsWith('@')
                            ? 'Нажмите, чтобы начать чат'
                            : 'Новый пользователь (чатов пока нет)',
                        style: TextStyle(
                            fontSize: 12, color: Colors.grey.shade600),
                      ),
                      trailing: ElevatedButton(
                        onPressed: () async {
                          try {
                            final roomId = await context
                                .read<RoomsCubit>()
                                .createRoom(searchResult.profile.id);
                            if (!mounted) return;
                            _clearSearch();
                            Navigator.of(context).push(
                              ChatPage.route(
                                roomId,
                                roomType: RoomType.direct,
                                roomName: searchResult.profile.username,
                              ),
                            );
                          } catch (e) {
                            if (mounted) {
                              context.showErrorSnackBar(
                                message: 'Ошибка начала чата: $e',
                              );
                            }
                          }
                        },
                        child: const Text('Написать'),
                      ),
                    )),
                const Divider(height: 32),
              ],

              // Публичные каналы
              if (state.publicChannels.isNotEmpty) ...[
                Expanded(
                  flex: 1,
                  child: _buildPublicChannelsSection(state.publicChannels),
                ),
              ],

              // Мои комнаты
              Expanded(
                flex: state.publicChannels.isNotEmpty ? 3 : 1,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (state.myRooms.isNotEmpty) ...[
                      const Padding(
                        padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
                        child: Text(
                          'Мои чаты:',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      Expanded(
                        child: _buildRoomsList(state.myRooms, profiles),
                      ),
                    ] else if (state.newUsers.isEmpty &&
                        state.publicChannels.isEmpty) ...[
                      Expanded(
                        child: Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.search_off,
                                size: 64,
                                color: Colors.grey[400],
                              ),
                              const SizedBox(height: 16),
                              Text(
                                _searchQuery.startsWith('@')
                                    ? 'Пользователь не найден'
                                    : 'Ничего не найдено',
                                style: TextStyle(
                                  color: Colors.grey[600],
                                  fontSize: 16,
                                ),
                              ),
                              const SizedBox(height: 8),
                              if (_searchQuery.startsWith('@'))
                                Text(
                                  'Проверьте правильность написания имени',
                                  style: TextStyle(
                                    color: Colors.grey[500],
                                    fontSize: 14,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      );

  Widget _buildRoomsList(List<Room> rooms, Map<String, Profile?> profiles) =>
      rooms.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    _searchQuery.isEmpty ? Icons.inbox : Icons.search_off,
                    size: 64,
                    color: Colors.grey[400],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    _searchQuery.isEmpty ? 'Нет чатов' : 'Ничего не найдено',
                    style: TextStyle(color: Colors.grey[600], fontSize: 16),
                  ),
                  if (_searchQuery.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Попробуйте изменить запрос',
                      style: TextStyle(color: Colors.grey[500], fontSize: 14),
                    ),
                  ],
                ],
              ),
            )
          : ListView.builder(
              itemCount: rooms.length,
              itemBuilder: (context, index) =>
                  _buildRoomTile(rooms[index], profiles),
            );

  Widget _buildRoomTile(Room room, Map<String, Profile?> profiles) {
    final isDirectChat = room.type == RoomType.direct;
    final otherUserId = room.otherUserId;

    return ListTile(
      onTap: () => Navigator.of(context)
          .push(ChatPage.route(room.id, roomType: room.type)),
      leading: Stack(
        children: [
          CircleAvatar(
            backgroundColor: Colors.deepPurple.shade100,
            child: Text(
              isDirectChat
                  ? _getAvatarText(room.otherUserId ?? '')
                  : _getAvatarText(room.name ?? ''),
              style: const TextStyle(color: Colors.deepPurple),
            ),
          ),
          if (isDirectChat && otherUserId != null)
            BlocBuilder<OnlineStatusCubit, OnlineStatusState>(
              buildWhen: (previous, current) {
                // Перестраиваем только когда изменился статус нужного пользователя
                if (current is OnlineStatusUpdated &&
                    previous is OnlineStatusUpdated) {
                  final prevStatus = previous.statuses[otherUserId];
                  final currStatus = current.statuses[otherUserId];
                  return prevStatus?.isOnline != currStatus?.isOnline;
                }
                return true;
              },
              builder: (context, statusState) {
                ProfileStatus? status;
                if (statusState is OnlineStatusUpdated) {
                  status = statusState.statuses[otherUserId];
                }

                final isOnline = status?.isOnline ?? false;

                return Positioned(
                  bottom: 0,
                  right: 0,
                  child: Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: isOnline ? Colors.green : Colors.grey,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
      title: Text(_getDisplayTitle(room, profiles)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (room.lastMessage != null)
            Text(
              room.lastMessage!.content,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            )
          else
            const Text('Сообщений пока нет!'),
          if (isDirectChat && otherUserId != null)
            BlocBuilder<OnlineStatusCubit, OnlineStatusState>(
              builder: (context, statusState) {
                ProfileStatus? status;
                if (statusState is OnlineStatusUpdated) {
                  status = statusState.statuses[otherUserId];
                }

                if (status == null) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    context
                        .read<OnlineStatusCubit>()
                        .refreshUserStatus(otherUserId);
                  });
                  return const Text(
                    'Загрузка...',
                    style: TextStyle(fontSize: 11, color: Colors.grey),
                  );
                }

                return Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: status.getStatusColor(),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      status.getStatusText(),
                      style: TextStyle(
                        fontSize: 11,
                        color: status.getStatusColor(),
                      ),
                    ),
                  ],
                );
              },
            ),
        ],
      ),
      trailing: Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              format(room.lastMessage?.createdAt ?? room.createdAt,
                  locale: 'ru'),
              style: const TextStyle(fontSize: 12),
            ),
            if (room.type != RoomType.direct) _buildRoomTypeBadge(room.type),
          ],
        ),
      ),
    );
  }

  Widget _buildPublicChannelsSection(List<Room> channels) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(
              children: [
                const Icon(Icons.public, color: Colors.blue, size: 20),
                const SizedBox(width: 8),
                Text(
                  'Публичные каналы (${channels.length})',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              itemCount: channels.length,
              itemBuilder: (context, index) =>
                  _buildPublicChannelTile(channels[index]),
            ),
          ),
        ],
      );

  Widget _buildPublicChannelTile(Room channel) => Card(
        margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: InkWell(
          onTap: () async {
            try {
              await context.read<RoomsCubit>().joinChannel(channel.id);
              if (!mounted) return;
              _clearSearch();
              setState(() => _searchQuery = '');
              context.read<RoomsCubit>().resetSearch();
            } catch (e) {
              if (mounted) {
                context.showErrorSnackBar(message: 'Ошибка вступления: $e');
              }
            }
          },
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Icon(Icons.public, color: Colors.blue, size: 24),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        channel.name ?? 'Канал',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () async {
                    await context.read<RoomsCubit>().joinChannel(channel.id);
                  },
                  icon: const Icon(Icons.login, size: 16),
                  label: const Text('Вступить'),
                  style: TextButton.styleFrom(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _buildRoomTypeBadge(RoomType type) => Container(
        margin: const EdgeInsets.only(top: 4),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: _getRoomTypeColor(type),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          type == RoomType.group ? 'Группа' : 'Канал',
          style: const TextStyle(
              fontSize: 10, color: Colors.white, fontWeight: FontWeight.bold),
        ),
      );

  void _showCreateOptions(BuildContext context) {
    final roomsCubit = context.read<RoomsCubit>();
    final state = roomsCubit.state;

    final List<Profile> chatUsers;
    if (state is RoomsLoaded) {
      final profiles = context.read<ProfilesCubit>().state is ProfilesLoaded
          ? (context.read<ProfilesCubit>().state as ProfilesLoaded).profiles
          : <String, Profile?>{};

      chatUsers = state.rooms
          .where((r) => r.type == RoomType.direct && r.otherUserId != null)
          .map((r) => profiles[r.otherUserId])
          .whereType<Profile>()
          .toSet()
          .toList();
    } else {
      chatUsers = [];
    }

    showModalBottomSheet(
      context: context,
      builder: (bottomSheetContext) => Container(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // ListTile(
            //   leading: const Icon(Icons.person_add),
            //   title: const Text('Новый личный чат'),
            //   subtitle: const Text('Поиск по @username'),
            //   onTap: () {
            //     Navigator.pop(bottomSheetContext);
            //     _showQuickUserSearch(context);
            //   },
            // ),
            // const Divider(),
            ListTile(
              leading: const Icon(Icons.group_add),
              title: const Text('Создать группу'),
              onTap: () {
                Navigator.pop(bottomSheetContext);
                _showCreateGroupDialog(context, chatUsers);
              },
            ),
            ListTile(
              leading: const Icon(Icons.tag),
              title: const Text('Создать канал'),
              onTap: () {
                Navigator.pop(bottomSheetContext);
                _showCreateChannelDialog(context);
              },
            ),
          ],
        ),
      ),
    );
  }

  // ✅ НОВЫЙ МЕТОД: быстрый поиск пользователя через диалог
  void _showQuickUserSearch(BuildContext context) {
    final TextEditingController usernameController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Новый диалог'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Введите имя пользователя с @:',
              style: TextStyle(fontSize: 14),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: usernameController,
              autofocus: true,
              decoration: InputDecoration(
                hintText: '@username',
                prefixIcon: const Icon(Icons.person),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onSubmitted: (value) {
                Navigator.pop(context);
                _startDirectChatByUsername(value);
              },
            ),
            const SizedBox(height: 8),
            Text(
              'Пример: @john_doe',
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey.shade600,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            onPressed: () {
              final username = usernameController.text.trim();
              Navigator.pop(context);
              if (username.isNotEmpty) {
                _startDirectChatByUsername(username);
              }
            },
            child: const Text('Найти'),
          ),
        ],
      ),
    );
  }

  void _showCreateGroupDialog(
      BuildContext pageContext, List<Profile> chatUsers) {
    final nameController = TextEditingController();
    List<String> selectedUsers = [];

    showDialog(
      context: pageContext,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setState) => AlertDialog(
          title: const Text('Создание группы'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(
                    hintText: 'Название группы',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                const Text('Выберите участников группы:'),
                const SizedBox(height: 8),
                if (chatUsers.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(16.0),
                    child: Text(
                      'Только пользователи, с которыми вы знакомы',
                      style: TextStyle(color: Colors.grey),
                    ),
                  )
                else
                  Column(
                    children: chatUsers
                        .map((user) => CheckboxListTile(
                              title: Text(user.username),
                              value: selectedUsers.contains(user.id),
                              onChanged: (value) {
                                setState(() {
                                  if (value == true) {
                                    selectedUsers.add(user.id);
                                  } else {
                                    selectedUsers.remove(user.id);
                                  }
                                });
                              },
                            ))
                        .toList(),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Отмена'),
            ),
            TextButton(
              onPressed: () async {
                if (nameController.text.isEmpty || selectedUsers.isEmpty) {
                  if (dialogContext.mounted) {
                    dialogContext.showErrorSnackBar(
                      message: 'Пожалуйста выберите пользователей для группы',
                    );
                  }
                  return;
                }

                try {
                  await pageContext.read<RoomsCubit>().createGroup(
                        groupName: nameController.text,
                        memberIds: selectedUsers,
                      );

                  if (mounted) {
                    Navigator.pop(dialogContext);
                    pageContext.showSnackBar(message: 'Группа создана!');
                    await Future.delayed(const Duration(milliseconds: 500));
                    if (mounted) {
                      pageContext
                          .read<RoomsCubit>()
                          .loadGroupsAndChannels(pageContext);
                    }
                  }
                } catch (e) {
                  if (mounted) {
                    dialogContext.showErrorSnackBar(
                      message: 'Ошибка создания группы: $e',
                    );
                  }
                }
              },
              child: const Text('Создать'),
            ),
          ],
        ),
      ),
    );
  }

  void _showCreateChannelDialog(BuildContext pageContext) {
    final nameController = TextEditingController();
    final descriptionController = TextEditingController();

    showDialog(
      context: pageContext,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Создание канала'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                decoration: const InputDecoration(
                  hintText: 'Название канала',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descriptionController,
                decoration: const InputDecoration(
                  hintText: 'Описание канала (необязательно)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () async {
              if (nameController.text.isEmpty) {
                if (dialogContext.mounted) {
                  dialogContext.showErrorSnackBar(
                      message: 'Пожалуйста введите название канала');
                }
                return;
              }

              try {
                await pageContext.read<RoomsCubit>().createChannel(
                      nameController.text,
                      description: descriptionController.text,
                    );
                if (mounted) {
                  Navigator.pop(dialogContext);
                  pageContext.showSnackBar(message: 'Канал создан!');
                  await Future.delayed(const Duration(milliseconds: 500));
                  if (mounted) {
                    pageContext
                        .read<RoomsCubit>()
                        .loadGroupsAndChannels(pageContext);
                  }
                }
              } catch (e) {
                if (mounted) {
                  dialogContext.showErrorSnackBar(
                      message: 'Ошибка создания канала: $e');
                }
              }
            },
            child: const Text('Создать'),
          ),
        ],
      ),
    );
  }

  String _getDisplayTitle(Room room, Map<String, Profile?> profiles) {
    if (room.type == RoomType.direct) {
      final profile = profiles[room.otherUserId];
      if (profile != null && profile.username.isNotEmpty) {
        return profile.username;
      }
      return 'Загрузка...';
    } else {
      return room.name ?? 'Без имени ${room.type.name}';
    }
  }

  Color _getRoomTypeColor(RoomType type) {
    switch (type) {
      case RoomType.group:
        return Colors.green;
      case RoomType.channel:
        return Colors.blue;
      case RoomType.direct:
        return Colors.transparent;
    }
  }
}
