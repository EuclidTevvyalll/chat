// ignore_for_file: deprecated_member_use

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:my_chat_app/cubits/chat/chat_cubit.dart';
import 'package:my_chat_app/cubits/online_status/online_status_cubit.dart';
import 'package:my_chat_app/cubits/profiles/profiles_cubit.dart';
import 'package:my_chat_app/models/message.dart';
import 'package:my_chat_app/models/report.dart';
import 'package:my_chat_app/models/room_type_enum.dart';
import 'package:my_chat_app/pages/channel_settings_page.dart';
import 'package:my_chat_app/pages/group_settings_page.dart';
import 'package:my_chat_app/utils/constants.dart';
import 'package:my_chat_app/widgets/report_dialog.dart';
import 'package:timeago/timeago.dart';
import 'dart:math' as math;

double _measureTextWidth(
  String text,
  TextStyle style,
  double maxWidth,
) {
  final tp = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    maxLines: 10,
  )..layout(maxWidth: maxWidth);
  return tp.width;
}

class ChatPage extends StatefulWidget {
  final String roomId;
  final RoomType roomType;
  final String? roomName;

  const ChatPage({
    Key? key,
    required this.roomId,
    required this.roomType,
    this.roomName,
  }) : super(key: key);

  static Route route(
    String roomId, {
    RoomType roomType = RoomType.direct,
    String? roomName,
  }) {
    return MaterialPageRoute(
      builder: (context) => BlocProvider(
        create: (context) => ChatCubit()
          ..setMessagesListener(
            roomId,
            roomType: roomType,
          ),
        child: ChatPage(
          roomId: roomId,
          roomType: roomType,
          roomName: roomName,
        ),
      ),
    );
  }

  @override
  State createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  Message? _replyingTo;
  String? _openEmojiPickerId;
  final ScrollController _scrollController = ScrollController();
  final FocusNode _messageBarFocusNode = FocusNode();

  bool _showScrollToBottomButton = false;
  Timer? _buttonHideTimer;
  bool _isScrollingToBottom = false;

  // Для статуса
  String? _otherUserId;
  bool _isStatusLoading = true;
  Timer? _statusLoadTimeout;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);

    if (widget.roomType == RoomType.direct) {
      _loadOtherUserIdAndStatus();

      _statusLoadTimeout = Timer(const Duration(seconds: 5), () {
        if (mounted && _isStatusLoading) {
          print('⚠️ Таймаут загрузки статуса');
          setState(() {
            _isStatusLoading = false;
          });
        }
      });
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _buttonHideTimer?.cancel();
    _scrollController.dispose();
    _messageBarFocusNode.dispose();
    _statusLoadTimeout?.cancel();
    super.dispose();
  }

  // Получаем ID собеседника
  Future<void> _loadOtherUserIdAndStatus({int retryCount = 0}) async {
    print(
        '🔄 Загрузка ID собеседника для комнаты: ${widget.roomId} (попытка ${retryCount + 1})');

    try {
      final currentUserId = supabase.auth.currentUser!.id;

      // Получаем участников комнаты
      final participants = await supabase
          .from('room_participants')
          .select('profile_id')
          .eq('room_id', widget.roomId);

      for (var p in participants as List) {
        final participantId = p['profile_id'] as String;
        if (participantId != currentUserId) {
          _otherUserId = participantId;
          print('✅ Найден собеседник: $_otherUserId');
          break;
        }
      }

      if (_otherUserId != null) {
        // Загружаем статус собеседника
        await context
            .read<OnlineStatusCubit>()
            .refreshUserStatus(_otherUserId!);

        if (mounted) {
          setState(() {
            _isStatusLoading = false;
          });
        }
      } else if (retryCount < 3) {
        // Повторяем попытку через 1 секунду
        await Future.delayed(const Duration(seconds: 1));
        if (mounted) {
          await _loadOtherUserIdAndStatus(retryCount: retryCount + 1);
        }
      } else {
        print('❌ Не удалось найти собеседника после 3 попыток');
        if (mounted) {
          setState(() {
            _isStatusLoading = false;
          });
        }
      }
    } catch (e) {
      print('❌ Ошибка получения собеседника: $e');
      if (retryCount < 3) {
        await Future.delayed(const Duration(seconds: 1));
        if (mounted) {
          await _loadOtherUserIdAndStatus(retryCount: retryCount + 1);
        }
      } else {
        if (mounted) {
          setState(() {
            _isStatusLoading = false;
          });
        }
      }
    }
  }

  void _onScroll() {
    if (_isScrollingToBottom) return;

    final isAtBottom = _scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 50;

    _buttonHideTimer?.cancel();

    if (isAtBottom) {
      _buttonHideTimer = Timer(const Duration(milliseconds: 300), () {
        if (mounted && _showScrollToBottomButton) {
          setState(() {
            _showScrollToBottomButton = false;
          });
        }
      });
    } else {
      if (!_showScrollToBottomButton) {
        setState(() {
          _showScrollToBottomButton = true;
        });
      }
    }
  }

  void _scrollToBottom() {
    if (!_scrollController.hasClients) return;

    _isScrollingToBottom = true;

    setState(() {
      _showScrollToBottomButton = false;
    });

    _buttonHideTimer?.cancel();

    _scrollController
        .animateTo(
      _scrollController.position.maxScrollExtent,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    )
        .then((_) {
      _isScrollingToBottom = false;
    }).catchError((_) {
      _isScrollingToBottom = false;
    });
  }

  void _closeAllEmojiPickers() {
    setState(() {
      _openEmojiPickerId = null;
    });
  }

  // В _ChatPageState, добавьте:

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // Обновляем заголовок при возвращении на страницу
    if (widget.roomType == RoomType.group) {
      _refreshGroupTitle();
    }

    if (widget.roomType == RoomType.direct && _otherUserId != null) {
      _refreshDirectTitle();
    }
  }

  Future<void> _refreshGroupTitle() async {
    try {
      final groupData = await supabase
          .from('groups')
          .select('name')
          .eq('id', widget.roomId)
          .maybeSingle();

      if (groupData != null && mounted) {
        context.read<ChatCubit>().refreshTitle();
      }
    } catch (e) {
      print('Ошибка обновления названия группы: $e');
    }
  }

  Future<void> _refreshDirectTitle() async {
    await context.read<ChatCubit>().refreshTitle();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
          tooltip: 'Назад', // ✅ Добавьте эту строку
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BlocBuilder<ChatCubit, ChatState>(
              builder: (context, state) {
                String title;
                if (state is ChatLoaded) {
                  title = state.title;
                } else if (state is ChatEmpty) {
                  title = state.title;
                } else {
                  // Fallback для названия
                  if (widget.roomType == RoomType.direct) {
                    title = _otherUserId != null ? 'Загрузка...' : 'Чат';
                  } else {
                    title = widget.roomName ??
                        (widget.roomType == RoomType.group
                            ? 'Группа'
                            : 'Канал');
                  }
                }
                return Text(
                  title,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold),
                );
              },
            ),
            if (widget.roomType == RoomType.direct) _buildStatusWidget(),
          ],
        ),
        // В chat_page.dart, в AppBar actions

        actions: [
          if (widget.roomType == RoomType.direct && _otherUserId != null)
            IconButton(
              icon: const Icon(Icons.refresh, size: 20),
              onPressed: () async {
                print('🔄 Ручное обновление статуса');
                await context
                    .read<OnlineStatusCubit>()
                    .refreshUserStatus(_otherUserId!);
                await context.read<ChatCubit>().refreshTitle();
                setState(() {});
              },
            ),
          if (widget.roomType == RoomType.group ||
              widget.roomType == RoomType.channel)
            BlocBuilder<ChatCubit, ChatState>(
              builder: (context, state) {
                String title;
                if (state is ChatLoaded) {
                  title = state.title;
                } else if (state is ChatEmpty) {
                  title = state.title;
                } else {
                  title = widget.roomName ??
                      (widget.roomType == RoomType.group ? 'Группа' : 'Канал');
                }
                return IconButton(
                  icon: const Icon(Icons.settings),
                  onPressed: () async {
                    // ✅ Исправлено: проверяем тип комнаты и открываем нужную страницу настроек
                    if (widget.roomType == RoomType.group) {
                      final result = await Navigator.of(context).push(
                        GroupSettingsPage.route(widget.roomId, title),
                      );
                      if (result != null && result is String) {
                        context.read<ChatCubit>().refreshTitle();
                      }
                    } else if (widget.roomType == RoomType.channel) {
                      // ✅ Для каналов открываем ChannelSettingsPage
                      final result = await Navigator.of(context).push(
                        ChannelSettingsPage.route(widget.roomId, title),
                      );
                      if (result != null && result is String) {
                        context.read<ChatCubit>().refreshTitle();
                      }
                    }
                  },
                );
              },
            ),
        ],
      ),
      body: BlocConsumer<ChatCubit, ChatState>(
        listener: (context, state) {
          if (state is ChatError) {
            context.showErrorSnackBar(message: state.message);
          }
        },
        builder: (context, state) {
          if (state is ChatInitial) {
            return preloader;
          } else if (state is ChatLoaded) {
            final messages = state.messages;

            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!_showScrollToBottomButton && !_isScrollingToBottom) {
                _scrollToBottom();
              }
            });

            return GestureDetector(
              onTap: _closeAllEmojiPickers,
              child: Column(
                children: [
                  Expanded(
                    child: Stack(
                      children: [
                        ListView.builder(
                          controller: _scrollController,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          reverse: false,
                          itemCount: messages.length,
                          itemBuilder: (context, index) {
                            final actualIndex = messages.length - 1 - index;

                            if (actualIndex < 0 ||
                                actualIndex >= messages.length) {
                              return const SizedBox.shrink();
                            }

                            final message = messages[actualIndex];
                            return _ChatBubble(
                              message: message,
                              roomType: widget.roomType,
                              isEmojiPickerOpen:
                                  _openEmojiPickerId == message.id,
                              onReply: (msg) async {
                                if (msg.replyToAuthorUsername == null &&
                                    msg.profileId.isNotEmpty) {
                                  await BlocProvider.of<ProfilesCubit>(context)
                                      .getProfile(msg.profileId);
                                }
                                setState(() {
                                  _replyingTo = msg;
                                });
                              },
                              onEmojiPickerToggle: (messageId, isOpen) {
                                setState(() {
                                  if (isOpen) {
                                    _openEmojiPickerId = messageId;
                                  } else if (_openEmojiPickerId == messageId) {
                                    _openEmojiPickerId = null;
                                  }
                                });
                              },
                            );
                          },
                        ),
                        if (_showScrollToBottomButton && messages.isNotEmpty)
                          Positioned(
                            bottom: 20,
                            right: 20,
                            child: AnimatedOpacity(
                              opacity: _showScrollToBottomButton ? 1.0 : 0.0,
                              duration: const Duration(milliseconds: 200),
                              child: AnimatedScale(
                                scale: _showScrollToBottomButton ? 1.0 : 0.8,
                                duration: const Duration(milliseconds: 200),
                                child: Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    onTap: () {
                                      _scrollToBottom();
                                    },
                                    borderRadius: BorderRadius.circular(30),
                                    child: Container(
                                      width: 44,
                                      height: 44,
                                      decoration: BoxDecoration(
                                        color: Colors.grey.shade200
                                            .withOpacity(0.95),
                                        shape: BoxShape.circle,
                                        boxShadow: [
                                          BoxShadow(
                                            color:
                                                Colors.black.withOpacity(0.15),
                                            blurRadius: 12,
                                            offset: const Offset(0, 4),
                                          ),
                                        ],
                                      ),
                                      child: const Icon(
                                        Icons.arrow_downward,
                                        color: Colors.grey,
                                        size: 24,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (state.canWrite)
                    _MessageBar(
                      focusNode: _messageBarFocusNode,
                      replyingTo: _replyingTo,
                      onReplyCancel: () {
                        setState(() {
                          _replyingTo = null;
                        });
                        _messageBarFocusNode.requestFocus();
                      },
                      onSent: _scrollToBottom,
                    ),
                ],
              ),
            );
          } else if (state is ChatEmpty) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _messageBarFocusNode.requestFocus();
            });

            return Column(
              children: [
                Expanded(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            widget.roomType == RoomType.channel
                                ? Icons.campaign
                                : (widget.roomType == RoomType.group
                                    ? Icons.group
                                    : Icons.chat),
                            size: 64,
                            color: Colors.grey[400],
                          ),
                          const SizedBox(height: 16),
                          Text(
                            _getEmptyMessage(),
                            style: TextStyle(
                              fontSize: 16,
                              color: Colors.grey[600],
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (state.canWrite)
                  _MessageBar(
                    focusNode: _messageBarFocusNode,
                    replyingTo: _replyingTo,
                    onReplyCancel: () {
                      setState(() {
                        _replyingTo = null;
                      });
                      _messageBarFocusNode.requestFocus();
                    },
                    onSent: _scrollToBottom,
                  ),
              ],
            );
          } else if (state is ChatError) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(state.message),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () {
                      context.read<ChatCubit>().setMessagesListener(
                            widget.roomId,
                            roomType: widget.roomType,
                          );
                    },
                    child: const Text('Повторить попытку'),
                  ),
                ],
              ),
            );
          }

          return preloader;
        },
      ),
    );
  }

// Виджет статуса
  Widget _buildStatusWidget() {
    if (_isStatusLoading) {
      return const Row(
        children: [
          SizedBox(
            width: 12,
            height: 12,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          SizedBox(width: 4),
          Text(
            'Загрузка...',
            style: TextStyle(fontSize: 11, color: Colors.grey),
          ),
        ],
      );
    }

    if (_otherUserId == null) {
      return const Text(
        'Не удалось загрузить статус',
        style: TextStyle(fontSize: 11, color: Colors.grey),
      );
    }

    return BlocBuilder<OnlineStatusCubit, OnlineStatusState>(
      builder: (context, statusState) {
        ProfileStatus? status;
        if (statusState is OnlineStatusUpdated) {
          status = statusState.statuses[_otherUserId];
        }

        // Если статуса нет, показываем оффлайн
        if (status == null) {
          // Запрашиваем статус если его нет
          WidgetsBinding.instance.addPostFrameCallback((_) {
            context.read<OnlineStatusCubit>().refreshUserStatus(_otherUserId!);
          });

          return Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: Colors.grey,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 4),
              const Text(
                'Не в сети',
                style: TextStyle(fontSize: 11, color: Colors.grey),
              ),
            ],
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
    );
  }

  String _getEmptyMessage() {
    switch (widget.roomType) {
      case RoomType.channel:
        return 'В этом канале пока нет сообщений.';
      case RoomType.group:
        return 'В этой группе пока нет сообщений.\nНачните переписку прямо сейчас!';
      case RoomType.direct:
        return 'Начните переписку прямо сейчас!';
      default:
        return 'Начните переписку прямо сейчас!';
    }
  }
}

// MessageBar виджет
// MessageBar виджет
class _MessageBar extends StatefulWidget {
  const _MessageBar({
    Key? key,
    required this.focusNode,
    this.replyingTo,
    this.onReplyCancel,
    this.onSent,
  }) : super(key: key);

  final FocusNode focusNode;
  final Message? replyingTo;
  final VoidCallback? onReplyCancel;
  final VoidCallback? onSent;

  @override
  State<_MessageBar> createState() => _MessageBarState();
}

class _MessageBarState extends State<_MessageBar> {
  late final TextEditingController _textController;

  // Максимальная длина сообщения
  static const int maxMessageLength = 500;

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  void _submitMessage() {
    final text = _textController.text.trim();
    if (text.isEmpty) return;

    // Проверка длины
    if (text.length > maxMessageLength) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content:
              Text('Сообщение не может превышать $maxMessageLength символов'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    BlocProvider.of<ChatCubit>(context).sendMessage(
      text,
      replyToMessageId: widget.replyingTo?.id,
    );

    _textController.clear();
    widget.onReplyCancel?.call();
    widget.onSent?.call();

    widget.focusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    String? authorUsername;
    if (widget.replyingTo != null) {
      authorUsername = widget.replyingTo!.replyToAuthorUsername;

      if (authorUsername == null || authorUsername.isEmpty) {
        try {
          final profilesState = context.read<ProfilesCubit>().state;
          if (profilesState is ProfilesLoaded) {
            final profile =
                profilesState.profiles[widget.replyingTo!.profileId];
            authorUsername = profile?.username;
          }
        } catch (_) {}
      }

      authorUsername ??= widget.replyingTo!.profileId;
    }

    return Material(
      color: Theme.of(context).cardColor,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.replyingTo != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Theme.of(context).primaryColor.withOpacity(0.1),
                border: Border(
                  left: BorderSide(
                    color: Theme.of(context).primaryColor,
                    width: 3,
                  ),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          authorUsername!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          widget.replyingTo?.content ?? '',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: widget.onReplyCancel,
                    iconSize: 18,
                  ),
                ],
              ),
            ),
          Padding(
            padding: EdgeInsets.only(
              top: 8,
              bottom: MediaQuery.of(context).padding.bottom,
            ),
            child: Container(
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark
                    ? const Color.fromARGB(180, 38, 41, 48)
                    : const Color.fromARGB(12, 0, 0, 0),
                borderRadius: const BorderRadius.vertical(),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.05),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Stack(
                      children: [
                        TextFormField(
                          focusNode: widget.focusNode,
                          keyboardType: TextInputType.multiline,
                          textInputAction: TextInputAction.send,
                          maxLines: 3,
                          minLines: 1,
                          maxLength: maxMessageLength,
                          controller: _textController,
                          decoration: const InputDecoration(
                            hintText: 'Введите сообщение',
                            border: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding: EdgeInsets.all(16),
                            isDense: true,
                            counterText: '',
                          ),
                          onFieldSubmitted: (_) => _submitMessage(),
                        ),
                        Positioned(
                          right: 0,
                          top: 8,
                          child: ValueListenableBuilder<TextEditingValue>(
                            valueListenable: _textController,
                            builder: (context, value, child) {
                              final length = value.text.length;
                              final isNearLimit =
                                  length >= maxMessageLength - 50;
                              final isOverLimit = length > maxMessageLength;

                              return Text(
                                '$length/$maxMessageLength',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: isOverLimit
                                      ? Colors.red
                                      : (isNearLimit
                                          ? Colors.orange
                                          : Colors.grey),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                    child: TextButton(
                      onPressed: _submitMessage,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                      ),
                      child: const Text('Отправить'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// Chat bubble widget
class _ChatBubble extends StatefulWidget {
  const _ChatBubble({
    Key? key,
    required this.message,
    required this.roomType,
    required this.onReply,
    required this.isEmojiPickerOpen,
    required this.onEmojiPickerToggle,
  }) : super(key: key);

  final Message message;
  final RoomType roomType;
  final Function(Message) onReply;
  final bool isEmojiPickerOpen;
  final Function(String, bool) onEmojiPickerToggle;

  @override
  State<_ChatBubble> createState() => _ChatBubbleState();
}

class _ChatBubbleState extends State<_ChatBubble> {
  final List _emojiReactions = ['👍', '❤️', '😂', '😢', '🔥'];
  String? _senderUsername;

  @override
  void initState() {
    super.initState();
    _loadSenderInfo();
  }

  Future<void> _loadSenderInfo() async {
    if (widget.message.isMine) {
      final profilesState = context.read<ProfilesCubit>().state;
      if (profilesState is ProfilesLoaded) {
        final profile = profilesState.profiles[widget.message.profileId];
        if (profile != null) {
          _senderUsername = profile.username;
        }
      }
    } else {
      final profilesState = context.read<ProfilesCubit>().state;
      if (profilesState is ProfilesLoaded) {
        final profile = profilesState.profiles[widget.message.profileId];
        if (profile != null) {
          _senderUsername = profile.username;
        } else {
          await BlocProvider.of<ProfilesCubit>(context)
              .getProfile(widget.message.profileId);

          final updatedState = context.read<ProfilesCubit>().state;
          if (updatedState is ProfilesLoaded) {
            final profile = updatedState.profiles[widget.message.profileId];
            if (profile != null) {
              _senderUsername = profile.username;
            }
          }
        }
      }
    }
    setState(() {});
  }

  void _addReaction(String emoji) {
    BlocProvider.of<ChatCubit>(context).addReaction(
      widget.message.id,
      emoji,
    );
  }

  void _toggleEmojiPicker() {
    widget.onEmojiPickerToggle(widget.message.id, !widget.isEmojiPickerOpen);
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final maxBubbleWidth = screenWidth * 0.6;
    final textStyle = DefaultTextStyle.of(context).style;

    final bool showAvatarAndName =
        !widget.message.isMine && widget.roomType != RoomType.direct;
    final double avatarSize = showAvatarAndName ? 36 : 0;

    final mainTextWidth = _measureTextWidth(
      widget.message.content,
      textStyle,
      maxBubbleWidth,
    );

    double replyAuthorUsernameWidth = 0;
    if (widget.message.replyToAuthorUsername != null &&
        widget.message.replyToAuthorUsername!.isNotEmpty) {
      final authorUsernameStyle =
          textStyle.copyWith(fontWeight: FontWeight.bold, fontSize: 11);
      replyAuthorUsernameWidth = _measureTextWidth(
        widget.message.replyToAuthorUsername!,
        authorUsernameStyle,
        maxBubbleWidth,
      );
    }

    double replyTextWidth = 0;
    if (widget.message.replyToContent != null &&
        widget.message.replyToContent!.isNotEmpty) {
      final replyStyle = textStyle.copyWith(fontSize: 11);
      replyTextWidth = _measureTextWidth(
        widget.message.replyToContent!,
        replyStyle,
        maxBubbleWidth,
      );
    }

    final timeString = format(widget.message.createdAt, locale: 'ru');
    final timeStyle = textStyle.copyWith(
      fontSize: 10,
      color: Colors.grey.shade600,
    );
    final timeWidth = _measureTextWidth(
      timeString,
      timeStyle,
      maxBubbleWidth,
    );

    double minWidthByContent = math.max(
      mainTextWidth,
      math.max(
        math.max(replyAuthorUsernameWidth, replyTextWidth),
        timeWidth,
      ),
    );

    if (widget.message.replyToContent != null &&
        widget.message.replyToContent!.isNotEmpty &&
        widget.message.replyToAuthorUsername != null &&
        widget.message.replyToAuthorUsername!.isNotEmpty) {
      final minReplyWidthWithText =
          math.max(replyAuthorUsernameWidth, replyTextWidth) + 15;
      minWidthByContent = math.max(minWidthByContent, minReplyWidthWithText);
    }

    final minBubbleWidth = minWidthByContent + 24;
    final bubbleWidth = math.min(maxBubbleWidth, minBubbleWidth);

    return Padding(
      padding: EdgeInsets.only(
        left: widget.message.isMine ? 0 : 8,
        right: widget.message.isMine ? 8 : 0,
        top: 4,
        bottom: 4,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: widget.message.isMine
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        children: [
          if (showAvatarAndName)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: CircleAvatar(
                radius: avatarSize / 2,
                backgroundColor: _getUserColor(_senderUsername ?? ''),
                child: Text(
                  _senderUsername != null && _senderUsername!.isNotEmpty
                      ? _senderUsername![0].toUpperCase()
                      : '?',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          Flexible(
            child: Column(
              crossAxisAlignment: widget.message.isMine
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: [
                if (showAvatarAndName && _senderUsername != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 2),
                    child: Text(
                      _senderUsername!,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: Colors.grey.shade700,
                      ),
                    ),
                  ),
                GestureDetector(
                  onLongPress: _toggleEmojiPicker,
                  onSecondaryTapDown: (details) {
                    _showContextMenu(details);
                  },
                  child: Container(
                    constraints: BoxConstraints(
                      maxWidth: bubbleWidth,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: widget.message.isMine
                          ? const Color.fromARGB(239, 166, 139, 255)
                          : const Color.fromARGB(27, 0, 0, 0),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: widget.message.isMine
                          ? CrossAxisAlignment.end
                          : CrossAxisAlignment.start,
                      children: [
                        if (widget.message.replyToContent != null)
                          Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.message.replyToAuthorUsername ??
                                      'Unknown',
                                  maxLines: 1,
                                  softWrap: false,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 11,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  widget.message.replyToContent ?? '',
                                  maxLines: 2,
                                  softWrap: true,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11),
                                ),
                              ],
                            ),
                          ),
                        Text(
                          widget.message.content,
                          style: const TextStyle(fontSize: 14),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          timeString,
                          style: TextStyle(
                            fontSize: 10,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (widget.message.reactions.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Wrap(
                      spacing: 4,
                      alignment: widget.message.isMine
                          ? WrapAlignment.end
                          : WrapAlignment.start,
                      children: _buildReactionChips(),
                    ),
                  ),
                if (widget.isEmojiPickerOpen)
                  Container(
                    margin: const EdgeInsets.only(top: 4),
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Theme.of(context).cardColor,
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.1),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: _emojiReactions
                          .map((emoji) => GestureDetector(
                                onTap: () {
                                  _addReaction(emoji);
                                  Future.delayed(
                                      const Duration(milliseconds: 200), () {
                                    if (mounted) {
                                      _toggleEmojiPicker();
                                    }
                                  });
                                },
                                child: Padding(
                                  padding: const EdgeInsets.all(4),
                                  child: Text(emoji,
                                      style: const TextStyle(fontSize: 20)),
                                ),
                              ))
                          .toList(),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildReactionChips() {
    final reactionMap = <String, List<String>>{};
    for (final reaction in widget.message.reactions) {
      if (reactionMap[reaction.emoji] == null) {
        reactionMap[reaction.emoji] = [];
      }

      reactionMap[reaction.emoji]!.add(reaction.profileId);
    }

    return reactionMap.entries.map((entry) {
      final emoji = entry.key;
      final userIds = entry.value;
      final myReaction = userIds.contains(supabase.auth.currentUser!.id);

      return GestureDetector(
        onTap: () => _addReaction(emoji),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: myReaction
                ? Colors.blue.withOpacity(0.2)
                : Colors.grey.withOpacity(0.2),
            borderRadius: BorderRadius.circular(12),
            border: myReaction ? Border.all(color: Colors.blue) : null,
          ),
          child: Text(
            '$emoji ${userIds.length}',
            style: TextStyle(
              fontSize: 10,
              color: myReaction ? Colors.blue : Colors.grey.shade700,
            ),
          ),
        ),
      );
    }).toList();
  }

  void _showContextMenu(TapDownDetails details) {
    showMenu(
      context: context,
      position: RelativeRect.fromLTRB(
        details.globalPosition.dx,
        details.globalPosition.dy,
        details.globalPosition.dx,
        details.globalPosition.dy,
      ),
      items: [
        PopupMenuItem(
          child: const Text('Ответить'),
          onTap: () => widget.onReply(widget.message),
        ),
        PopupMenuItem(
          child: const Text('Отреагировать'),
          onTap: () {
            _toggleEmojiPicker();
          },
        ),
        if (!widget.message.isMine)
          PopupMenuItem(
            child: const Text(
              'Пожаловаться',
              style: TextStyle(color: Colors.red),
            ),
            onTap: () {
              _showReportDialog();
            },
          ),
      ],
    );
  }

  void _showReportDialog() {
    ReportType reportType;

    switch (widget.roomType) {
      case RoomType.group:
        reportType = ReportType.group;
        break;
      case RoomType.channel:
        reportType = ReportType.channel;
        break;
      case RoomType.direct:
      default:
        reportType = ReportType.direct;
        break;
    }

    ReportDialog.show(
      context: context,
      messageId: widget.message.id,
      reportedUserId: widget.message.profileId,
      messageContent: widget.message.content,
      messageType: reportType,
    );
  }

  Color _getUserColor(String username) {
    final colors = [
      Colors.blue.shade700,
      Colors.green.shade700,
      Colors.orange.shade700,
      Colors.purple.shade700,
      Colors.teal.shade700,
      Colors.pink.shade700,
    ];

    final hash = username.hashCode.abs();
    return colors[hash % colors.length];
  }
}
