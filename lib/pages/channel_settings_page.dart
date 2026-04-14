import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:my_chat_app/cubits/group_channel_settings/group_channel_settings_cubit.dart';
import 'package:my_chat_app/models/channel_models.dart';
import 'package:my_chat_app/pages/rooms_page.dart';
import 'package:my_chat_app/utils/constants.dart';

class ChannelSettingsPage extends StatefulWidget {
  final String channelId;
  final String channelName;

  const ChannelSettingsPage({
    Key? key,
    required this.channelId,
    required this.channelName,
  }) : super(key: key);

  static Route route(String channelId, String channelName) {
    return MaterialPageRoute(
      builder: (context) => BlocProvider(
        create: (context) => ChannelSettingsCubit()..initialize(channelId),
        child: ChannelSettingsPage(
          channelId: channelId,
          channelName: channelName,
        ),
      ),
    );
  }

  @override
  State<ChannelSettingsPage> createState() => _ChannelSettingsPageState();
}

class _ChannelSettingsPageState extends State<ChannelSettingsPage> {
  late TextEditingController _nameController;
  late TextEditingController _descriptionController;
  String _currentDescription = '';

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.channelName);
    _descriptionController = TextEditingController();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  // Загружаем описание канала при открытии
  Future<void> _loadChannelDescription() async {
    try {
      final data = await supabase
          .from('channels')
          .select('description')
          .eq('id', widget.channelId)
          .maybeSingle();

      if (data != null && mounted) {
        final description = data['description'] as String? ?? '';
        setState(() {
          _currentDescription = description;
          _descriptionController.text = description;
        });
      }
    } catch (e) {
      print('Ошибка загрузки описания: $e');
    }
  }

  Future<void> _updateChannelName(String newName) async {
    try {
      print('🟡 ОБНОВЛЕНИЕ НАЗВАНИЯ КАНАЛА');
      print('🟡 channelId: ${widget.channelId}');
      print('🟡 newName: $newName');

      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(
          child: CircularProgressIndicator(),
        ),
      );

      await supabase
          .from('channels')
          .update({'name': newName}).eq('id', widget.channelId);

      print('✅ Название канала изменено в БД на: $newName');

      if (mounted) Navigator.pop(context);
      if (mounted) Navigator.of(context).pop();

      if (mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          RoomsPage.route(),
          (route) => false,
        );
      }
    } catch (e) {
      print('❌ Ошибка: $e');
      if (mounted) Navigator.pop(context);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Ошибка: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _updateChannelDescription(String newDescription) async {
    if (newDescription == _currentDescription) {
      print('⚠️ Описание не изменилось');
      return;
    }

    try {
      print('🟡 ОБНОВЛЕНИЕ ОПИСАНИЯ КАНАЛА');
      print('🟡 channelId: ${widget.channelId}');
      print('🟡 newDescription: $newDescription');

      // Показываем индикатор загрузки
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(
          child: CircularProgressIndicator(),
        ),
      );

      // Обновляем описание в базе
      await supabase.from('channels').update({
        'description': newDescription.isEmpty ? null : newDescription
      }).eq('id', widget.channelId);

      print('✅ Описание канала изменено в БД');

      // Обновляем локальное состояние
      setState(() {
        _currentDescription = newDescription;
      });

      if (mounted) Navigator.pop(context);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Описание канала обновлено'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      print('❌ Ошибка при обновлении описания: $e');
      if (mounted) Navigator.pop(context);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Ошибка: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Настройки канала')),
      body: BlocConsumer<ChannelSettingsCubit, ChannelSettingsState>(
        listener: (context, state) {
          if (state is ChannelSettingsSuccess) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(state.message)),
            );
          }
          if (state is ChannelSettingsError) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(state.message),
                backgroundColor: Colors.red,
              ),
            );
          }
        },
        builder: (context, state) {
          if (state is ChannelSettingsLoading) {
            return const Center(child: CircularProgressIndicator());
          }

          if (state is ChannelSettingsLoaded) {
            final bool isCreator = state.isCreator;

            // Загружаем описание при первом открытии
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (_currentDescription.isEmpty) {
                _loadChannelDescription();
              }
            });

            return SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!isCreator) ...[
                    Card(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(
                          color: Colors.red[300]!,
                          width: 2,
                        ),
                      ),
                      child: ListTile(
                        leading:
                            const Icon(Icons.exit_to_app, color: Colors.red),
                        title: const Text(
                          'Выйти из канала',
                          style: TextStyle(
                              color: Colors.red, fontWeight: FontWeight.bold),
                        ),
                        subtitle: const Text(
                            'Вы больше не будете получать сообщения'),
                        trailing: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.red,
                          ),
                          onPressed: () => _showLeaveChannelDialog(context),
                          child: const Text(
                            'Выйти',
                            style: TextStyle(color: Colors.white),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],

                  // Секция изменения названия канала (только для создателя)
                  if (isCreator) ...[
                    const Text(
                      'Название канала',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _nameController,
                            decoration: const InputDecoration(
                              hintText: 'Название канала',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: () async {
                            final newName = _nameController.text.trim();
                            if (newName.isNotEmpty &&
                                newName != widget.channelName) {
                              await _updateChannelName(newName);
                            } else {
                              Navigator.of(context).pop();
                            }
                          },
                          child: const Text('Сохранить'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // Секция изменения описания
                    const Text(
                      'Описание канала',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _descriptionController,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        hintText: 'Описание канала (необязательно)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerRight,
                      child: ElevatedButton(
                        onPressed: () async {
                          final newDescription =
                              _descriptionController.text.trim();
                          await _updateChannelDescription(newDescription);
                        },
                        child: const Text('Сохранить описание'),
                      ),
                    ),
                    const SizedBox(height: 32),
                  ] else ...[
                    // Для обычных участников показываем название (только для чтения)
                    const Text(
                      'Название канала',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.grey.shade300),
                      ),
                      child: Text(
                        _nameController.text,
                        style: const TextStyle(fontSize: 16),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Показываем описание для всех участников
                    const Text(
                      'Описание канала',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.grey.shade300),
                      ),
                      child: Text(
                        _currentDescription.isEmpty
                            ? 'Нет описания'
                            : _currentDescription,
                        style: TextStyle(
                          fontSize: 14,
                          color: _currentDescription.isEmpty
                              ? Colors.grey
                              : Colors.black,
                          fontStyle: _currentDescription.isEmpty
                              ? FontStyle.italic
                              : FontStyle.normal,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],

                  const Text(
                    'Участники',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  _buildMembersList(state.members, isCreator),
                ],
              ),
            );
          }

          if (state is ChannelSettingsError) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(state.message),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () {
                      context
                          .read<ChannelSettingsCubit>()
                          .initialize(widget.channelId);
                    },
                    child: const Text('Повторить попытку'),
                  ),
                ],
              ),
            );
          }

          return const SizedBox.shrink();
        },
      ),
    );
  }

  void _showLeaveChannelDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title:
            const Text('Выйти из канала', style: TextStyle(color: Colors.red)),
        content: const Text(
            'Вы уверены что хотите выйти из канала? Вы больше не получите обновления.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Отмена'),
          ),
          TextButton(
            style: TextButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              try {
                await context.read<ChannelSettingsCubit>().leaveChannel();
                if (!mounted) return;

                Navigator.of(dialogContext).pop();
                Navigator.of(context).pop();
                Navigator.of(context).pushAndRemoveUntil(
                  RoomsPage.route(),
                  (route) => false,
                );
              } catch (e) {
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Ошибка выхода из канала: $e')),
                );
              }
            },
            child: const Text('Выйти', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Widget _buildMembersList(List<ChannelMember> members, bool isCreator) {
    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: members.length,
      itemBuilder: (context, index) {
        final member = members[index];
        final isCurrentUser = member.profileId == supabase.auth.currentUser!.id;

        final bool canManage =
            isCreator && !isCurrentUser && member.role != ChannelRole.creator;

        return Card(
          margin: const EdgeInsets.symmetric(vertical: 4),
          child: ListTile(
            leading: CircleAvatar(
              child: Text(
                member.username.isNotEmpty
                    ? member.username.substring(0, 1).toUpperCase()
                    : '?',
              ),
            ),
            title: Text(
              isCurrentUser ? '${member.username} (Ты)' : member.username,
            ),
            subtitle: Text(member.role.displayName),
            trailing: canManage
                ? PopupMenuButton(
                    itemBuilder: (context) => [
                      if (member.role != ChannelRole.admin)
                        const PopupMenuItem(
                          value: 'promote',
                          child: Text('Сделать администратором'),
                        ),
                      if (member.role == ChannelRole.admin)
                        const PopupMenuItem(
                          value: 'demote',
                          child: Text('Отозвать права администратора'),
                        ),
                      const PopupMenuItem(
                        value: 'remove',
                        child: Text(
                          'Выгнать',
                          style: TextStyle(color: Colors.red),
                        ),
                      ),
                    ],
                    onSelected: (value) {
                      switch (value) {
                        case 'promote':
                          context
                              .read<ChannelSettingsCubit>()
                              .promoteToAdmin(member.profileId);
                          break;
                        case 'demote':
                          context
                              .read<ChannelSettingsCubit>()
                              .demoteFromAdmin(member.profileId);
                          break;
                        case 'remove':
                          context
                              .read<ChannelSettingsCubit>()
                              .removeMember(member.profileId);
                          break;
                      }
                    },
                  )
                : null,
          ),
        );
      },
    );
  }
}
