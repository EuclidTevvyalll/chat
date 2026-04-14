// ignore_for_file: avoid_print

import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:my_chat_app/models/message.dart';
import 'package:my_chat_app/models/room_type_enum.dart';
import 'package:my_chat_app/utils/constants.dart';

part 'chat_state.dart';

class ChatCubit extends Cubit<ChatState> {
  ChatCubit() : super(ChatInitial());

  StreamSubscription? _messagesSubscription;
  List<Message> _messages = [];

  late final String _roomId;
  late final String _myUserId;
  late final RoomType _roomType;

  void setMessagesListener(String roomId,
      {RoomType roomType = RoomType.direct}) {
    _roomId = roomId;
    _myUserId = supabase.auth.currentUser!.id;
    _roomType = roomType;

    _messagesSubscription?.cancel();

    final messagesTable = _getMessagesTableName(roomType);
    final idFieldName = _getIdFieldName(roomType);

    print(
        'Настройка обработчика сообщений для $messagesTable, поля: $idFieldName, номер комнаты: $roomId');

    _loadMessageHistory(messagesTable, idFieldName, roomId);
  }

  Future<void> _loadMessageHistory(
    String messagesTable,
    String idFieldName,
    String roomId,
  ) async {
    try {
      print('Загрузка истории сообщений из $messagesTable');

      final data = await supabase
          .from(messagesTable)
          .select()
          .eq(idFieldName, roomId)
          .order('created_at', ascending: false);

      print('Загружено ${data.length} сообщение из истории');

      final messages = await _parseMessages(data as List);

      _messages = messages;
      print('Успешно обработано ${_messages.length} сообщение');

      await _loadReactionsForMessages();

      // Проверяем, не закрыт ли Cubit перед emit
      if (!isClosed) {
        if (_messages.isEmpty) {
          final title = await _buildTitle();
          final canWrite = await _canWrite();
          emit(ChatEmpty(title: title, canWrite: canWrite));
        } else {
          final title = await _buildTitle();
          final canWrite = await _canWrite();
          emit(ChatLoaded(_messages, title: title, canWrite: canWrite));
        }
      }

      _setupRealtimeListener(messagesTable, idFieldName, roomId);
    } catch (e) {
      print('Ошибка загрузки истории сообщений: $e');
      if (!isClosed) {
        emit(ChatError('Ошибка загрузки истории сообщений: $e'));
      }
    }
  }

  /// Парсить список сообщений
  Future<List<Message>> _parseMessages(List data) async {
    final List<Message> messages = [];

    for (final row in data) {
      try {
        final rowData = Map<String, dynamic>.from(row as Map);
        final message = await _buildMessageFromData(rowData);
        if (message != null) {
          messages.add(message);
        }
      } catch (e) {
        print('Ошибка при разборе сообщения: $e');
        continue;
      }
    }

    return messages;
  }

  Future<Message?> _buildMessageFromData(Map<String, dynamic> rowData) async {
    try {
      final id = rowData['id'] as String? ?? '';
      final content = rowData['content'] as String? ?? '';
      final profileId = rowData['profile_id'] as String? ?? '';

      DateTime createdAt = DateTime.now();
      final createdAtStr = rowData['created_at'];
      if (createdAtStr != null && createdAtStr.toString().isNotEmpty) {
        try {
          final utcDate = DateTime.parse(createdAtStr.toString());

          createdAt = utcDate.toLocal();

          print(
              'Разобранная дата: $createdAtStr -> UTC: $utcDate -> Местность: $createdAt');
        } catch (e) {
          print('Ошибка при разборе даты: $createdAtStr, ошибка: $e');
          createdAt = DateTime.now();
        }
      }

      final replyToMessageId = rowData['reply_to_message_id'] as String?;

      if (id.isEmpty || profileId.isEmpty) {
        return null;
      }

      String? replyToAuthorUsername;
      Map<String, dynamic>? replyToMessage;
      String? replyToContent;

      if (replyToMessageId != null && replyToMessageId.isNotEmpty) {
        replyToMessage = await _getMessageById(replyToMessageId);
        if (replyToMessage != null) {
          replyToAuthorUsername = replyToMessage['username'] as String?;
          replyToContent = replyToMessage['content'] as String?;
        }
      }

      final message = Message(
        id: id,
        roomId: (rowData['room_id'] as String?) ?? _roomId,
        profileId: profileId,
        content: content,
        createdAt: createdAt,
        isMine: _myUserId == profileId,
        replyToMessageId: replyToMessageId,
        replyToContent: replyToContent,
        replyToAuthorUsername: replyToAuthorUsername,
        reactions: const [],
      );

      return message;
    } catch (e) {
      print('Ошибка при формировании сообщения: $e');
      return null;
    }
  }

  void _setupRealtimeListener(
    String messagesTable,
    String idFieldName,
    String roomId,
  ) {
    _messagesSubscription = supabase
        .from(messagesTable)
        .stream(primaryKey: ['id'])
        .eq(idFieldName, roomId)
        .order('created_at', ascending: false)
        .listen((event) async {
          try {
            print('Обновление в реальном времени: ${event.length} сообщения');

            final messages = await _parseMessages(event);
            _messages = messages;

            await _loadReactionsForMessages();

            if (!isClosed) {
              if (_messages.isEmpty) {
                final title = await _buildTitle();
                final canWrite = await _canWrite();
                emit(ChatEmpty(title: title, canWrite: canWrite));
              } else {
                final title = await _buildTitle();
                final canWrite = await _canWrite();
                emit(ChatLoaded(_messages, title: title, canWrite: canWrite));
              }
            }
          } catch (e) {
            print('Ошибка в обработчике событий в реальном времени: $e');
            if (!isClosed) {
              emit(ChatError('Ошибка: $e'));
            }
          }
        }, onError: (error) {
          print('Ошибка потока: $error');
          if (!isClosed) {
            emit(ChatError('Ошибка подключения: $error'));
          }
        });
  }

  // ✅ Исправленный метод refreshTitle с проверкой isClosed
  Future<void> refreshTitle() async {
    if (isClosed) return;

    final title = await _buildTitle();
    final canWrite = await _canWrite();

    if (!isClosed) {
      if (_messages.isEmpty) {
        emit(ChatEmpty(title: title, canWrite: canWrite));
      } else {
        emit(ChatLoaded(_messages, title: title, canWrite: canWrite));
      }
    }
  }

  // ✅ Исправленный метод refreshGroupTitle с проверкой isClosed
  Future<void> refreshGroupTitle() async {
    if (isClosed) return;

    if (_roomType == RoomType.group) {
      final title = await _buildTitle();
      final canWrite = await _canWrite();

      if (!isClosed) {
        if (_messages.isEmpty) {
          emit(ChatEmpty(title: title, canWrite: canWrite));
        } else {
          emit(ChatLoaded(_messages, title: title, canWrite: canWrite));
        }
      }
    }
  }

  Future<String> _buildTitle() async {
    switch (_roomType) {
      case RoomType.group:
        final groupData = await supabase
            .from('groups')
            .select('name')
            .eq('id', _roomId)
            .maybeSingle();
        final groupName = (groupData?['name'] as String?)?.trim();
        return (groupName == null || groupName.isEmpty) ? 'Группа' : groupName;

      case RoomType.channel:
        final channelData = await supabase
            .from('channels')
            .select('name')
            .eq('id', _roomId)
            .maybeSingle();
        final channelName = (channelData?['name'] as String?)?.trim();
        return (channelName == null || channelName.isEmpty)
            ? 'Канал'
            : channelName;

      case RoomType.direct:
        String? otherId;

        otherId = _messages
            .where((m) => m.profileId != _myUserId)
            .map((m) => m.profileId)
            .cast<String>()
            // ignore: sdk_version_since
            .firstOrNull;

        if (otherId == null) {
          try {
            final participants = await supabase
                .from('room_participants')
                .select('profile_id')
                .eq('room_id', _roomId);

            for (var p in participants as List) {
              final participantId = p['profile_id'] as String;
              if (participantId != _myUserId) {
                otherId = participantId;
                break;
              }
            }
          } catch (e) {
            print('Ошибка получения участников комнаты: $e');
          }
        }

        if (otherId == null) return 'Чат';

        try {
          final profile = await supabase
              .from('profiles')
              .select('username')
              .eq('id', otherId)
              .maybeSingle();
          final username = (profile?['username'] as String?)?.trim();
          return (username == null || username.isEmpty)
              ? 'Пользователь'
              : username;
        } catch (e) {
          print('Ошибка получения профиля: $e');
          return 'Пользователь';
        }
    }
  }

  Future<void> _loadReactionsForMessages() async {
    try {
      final reactionsTable = _getReactionsTableName();

      for (var message in _messages) {
        try {
          final reactions = await supabase
              .from(reactionsTable)
              .select()
              .eq('message_id', message.id);

          final reactionList = (reactions as List)
              .map((r) => MessageReaction.fromMap(
                  map: Map<String, dynamic>.from(r as Map)))
              .toList();

          final index = _messages.indexWhere((m) => m.id == message.id);
          if (index >= 0) {
            _messages[index] = message.copyWith(reactions: reactionList);
          }
        } catch (e) {
          print('Ошибка загрузки реакций для сообщения ${message.id}: $e');
          continue;
        }
      }
    } catch (e) {
      print('Ошибки при загрузке реакций: $e');
    }
  }

  String _getReactionsTableName() {
    switch (_roomType) {
      case RoomType.direct:
        return 'message_reactions';
      case RoomType.group:
        return 'group_message_reactions';
      case RoomType.channel:
        return 'channel_message_reactions';
    }
  }

  Future<Map<String, dynamic>?> _getMessageById(String messageId) async {
    try {
      final messagesTable = _getMessagesTableName(_roomType);
      final messageData = await supabase
          .from(messagesTable)
          .select('content, profile_id')
          .eq('id', messageId)
          .single();

      if (messageData != null) {
        try {
          final profileData = await supabase
              .from('profiles')
              .select('username')
              .eq('id', messageData['profile_id'])
              .single();

          messageData['username'] = profileData['username'];
        } catch (_) {
          messageData['username'] = 'Unknown';
        }
      }

      return messageData;
    } catch (e) {
      print('Ошибка при получении сообщения $messageId: $e');
      return null;
    }
  }

  String _getMessagesTableName(RoomType type) {
    switch (type) {
      case RoomType.direct:
        return 'messages';
      case RoomType.group:
        return 'group_messages';
      case RoomType.channel:
        return 'channel_messages';
    }
  }

  String _getIdFieldName(RoomType type) {
    switch (type) {
      case RoomType.direct:
        return 'room_id';
      case RoomType.group:
        return 'group_id';
      case RoomType.channel:
        return 'channel_id';
    }
  }

  Future<void> sendMessage(String text, {String? replyToMessageId}) async {
    if (isClosed) return;

    if (text.trim().isEmpty) return;

    if (_roomType == RoomType.channel) {
      final canWrite = await _canWriteToChannel();
      if (!canWrite) {
        if (!isClosed) {
          emit(ChatError('Вам запрещено отправлять сообщения в этом канале'));
        }
        return;
      }
    }

    final tempId = 'temp_${DateTime.now().millisecondsSinceEpoch}';

    final message = Message(
      id: tempId,
      roomId: _roomId,
      profileId: _myUserId,
      content: text,
      createdAt: DateTime.now(),
      isMine: true,
      replyToMessageId: replyToMessageId,
      replyToContent: null,
      replyToAuthorUsername: null,
    );

    _messages.insert(0, message);

    if (!isClosed) {
      final title = await _buildTitle();
      final canWrite = await _canWrite();

      if (_messages.isEmpty) {
        emit(ChatEmpty(title: title, canWrite: canWrite));
      } else {
        emit(ChatLoaded(
          _messages,
          title: title,
          canWrite: canWrite,
        ));
      }
    }

    try {
      final messagesTable = _getMessagesTableName(_roomType);
      final idFieldName = _getIdFieldName(_roomType);

      final insertData = {
        idFieldName: _roomId,
        'profile_id': _myUserId,
        'content': text,
        if (replyToMessageId != null && !replyToMessageId.startsWith('temp_'))
          'reply_to_message_id': replyToMessageId,
      };

      print('Вставка сообщения в $messagesTable с данными: $insertData');

      await supabase.from(messagesTable).insert(insertData);

      _messages.removeWhere((m) => m.id == tempId);
    } catch (e) {
      print('Ошибка при отправке сообщения: $e');
      if (!isClosed) {
        emit(ChatError('Ошибка при отправке сообщения: $e'));
      }
      _messages.removeWhere((message) => message.id == tempId);

      if (!isClosed) {
        if (_messages.isEmpty) {
          final title = await _buildTitle();
          final canWrite = await _canWrite();
          emit(ChatEmpty(title: title, canWrite: canWrite));
        } else {
          final title = await _buildTitle();
          final canWrite = await _canWrite();
          emit(ChatLoaded(_messages, title: title, canWrite: canWrite));
        }
      }
    }
  }

  Future<void> addReaction(String messageId, String emoji) async {
    if (isClosed) return;

    if (messageId.startsWith('temp_') || messageId == 'new') {
      emit(
          ChatError('Невозможно добавить реакцию на неотправленное сообщение'));
      return;
    }

    try {
      final reactionsTable = _getReactionsTableName();

      final existing = await supabase
          .from(reactionsTable)
          .select()
          .eq('message_id', messageId)
          .eq('profile_id', _myUserId)
          .eq('emoji', emoji);

      if ((existing as List).isNotEmpty) {
        await removeReaction(messageId, emoji);
        return;
      }

      await supabase.from(reactionsTable).insert({
        'message_id': messageId,
        'profile_id': _myUserId,
        'emoji': emoji,
      });

      final messageIndex = _messages.indexWhere((m) => m.id == messageId);
      if (messageIndex >= 0) {
        final reaction = MessageReaction(
          id: 'temp_${DateTime.now().millisecondsSinceEpoch}',
          messageId: messageId,
          profileId: _myUserId,
          emoji: emoji,
          createdAt: DateTime.now(),
        );

        final updatedReactions = [
          ..._messages[messageIndex].reactions,
          reaction
        ];

        _messages[messageIndex] =
            _messages[messageIndex].copyWith(reactions: updatedReactions);

        if (!isClosed) {
          final title = await _buildTitle();
          final canWrite = await _canWrite();

          if (_messages.isEmpty) {
            emit(ChatEmpty(title: title, canWrite: canWrite));
          } else {
            emit(ChatLoaded(
              _messages,
              title: title,
              canWrite: canWrite,
            ));
          }
        }
      }
    } catch (e) {
      print('Ошибка при добавлении реакции: $e');
      if (!isClosed) {
        emit(ChatError('Ошибка при добавлении реакции: $e'));
      }
    }
  }

  Future<bool> _canWriteToChannel() async {
    if (_roomType != RoomType.channel) return true;

    try {
      final data = await supabase
          .from('channel_members')
          .select('role')
          .eq('channel_id', _roomId)
          .eq('profile_id', _myUserId)
          .maybeSingle();

      if (data == null) return false;
      final role = (data['role'] as String?)?.toLowerCase() ?? 'member';
      return role == 'admin' || role == 'creator';
    } catch (e) {
      print('Ошибка при проверке прав доступа к каналу: $e');
      return false;
    }
  }

  Future<bool> _canWrite() async {
    if (_roomType != RoomType.channel) return true;

    try {
      final data = await supabase
          .from('channel_members')
          .select('role')
          .eq('channel_id', _roomId)
          .eq('profile_id', _myUserId)
          .maybeSingle();

      if (data == null) return false;
      final role = (data['role'] as String?)?.toLowerCase() ?? 'member';
      return role == 'admin' || role == 'creator';
    } catch (_) {
      return false;
    }
  }

  Future<void> removeReaction(String messageId, String emoji) async {
    if (isClosed) return;

    try {
      final reactionsTable = _getReactionsTableName();

      final reactions = await supabase
          .from(reactionsTable)
          .select('id')
          .eq('message_id', messageId)
          .eq('profile_id', _myUserId)
          .eq('emoji', emoji);

      if ((reactions as List).isNotEmpty) {
        final reactionId = reactions[0]['id'];
        await supabase.from(reactionsTable).delete().eq('id', reactionId);
      }

      final messageIndex = _messages.indexWhere((m) => m.id == messageId);
      if (messageIndex >= 0) {
        final updatedReactions = _messages[messageIndex]
            .reactions
            .where((r) => !(r.emoji == emoji && r.profileId == _myUserId))
            .toList();

        _messages[messageIndex] =
            _messages[messageIndex].copyWith(reactions: updatedReactions);

        if (!isClosed) {
          final title = await _buildTitle();
          final canWrite = await _canWrite();

          if (_messages.isEmpty) {
            emit(ChatEmpty(title: title, canWrite: canWrite));
          } else {
            emit(ChatLoaded(
              _messages,
              title: title,
              canWrite: canWrite,
            ));
          }
        }
      }
    } catch (e) {
      print('Ошибка при удалении реакции: $e');
      if (!isClosed) {
        emit(ChatError('Ошибка при удалении реакции: $e'));
      }
    }
  }

  @override
  Future<void> close() async {
    await _messagesSubscription?.cancel();
    return super.close();
  }
}
