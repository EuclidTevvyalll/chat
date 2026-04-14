// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:my_chat_app/cubits/group_channel_settings/group_channel_settings_cubit.dart';
import 'package:my_chat_app/cubits/profiles/profiles_cubit.dart';
import 'package:my_chat_app/pages/rooms_page.dart';
import 'package:my_chat_app/utils/constants.dart';

class GroupSettingsPage extends StatefulWidget {
  final String groupId;
  final String groupName;

  const GroupSettingsPage({
    Key? key,
    required this.groupId,
    required this.groupName,
  }) : super(key: key);

  static Route route(String groupId, String groupName) {
    return MaterialPageRoute(
      builder: (context) => BlocProvider(
        create: (context) => GroupSettingsCubit()..initialize(groupId),
        child: GroupSettingsPage(
          groupId: groupId,
          groupName: groupName,
        ),
      ),
    );
  }

  @override
  State<GroupSettingsPage> createState() => _GroupSettingsPageState();
}

class _GroupSettingsPageState extends State<GroupSettingsPage> {
  late TextEditingController _nameController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.groupName);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _updateGroupName(String newName) async {
    try {
      // Показываем индикатор загрузки
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(
          child: CircularProgressIndicator(),
        ),
      );

      // Обновляем название в базе
      await supabase
          .from('groups')
          .update({'name': newName}).eq('id', widget.groupId);

      print('✅ Название группы изменено на: $newName');

      // Закрываем диалог загрузки
      if (mounted) Navigator.pop(context);

      // Закрываем страницу настроек
      if (mounted) Navigator.of(context).pop();

      // Полностью перезагружаем список чатов
      if (mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          RoomsPage.route(),
          (route) => false,
        );
      }
    } catch (e) {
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
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
          tooltip: 'Назад',
        ),
        title: const Text('Настройки группы'),
      ),
      body: BlocConsumer<GroupSettingsCubit, GroupSettingsState>(
        listener: (context, state) {
          if (state is GroupSettingsSuccess) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(state.message)),
            );
          }
          if (state is GroupSettingsError) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(state.message),
                backgroundColor: Colors.red,
              ),
            );
          }
        },
        builder: (context, state) {
          if (state is GroupSettingsLoading) {
            return const Center(child: CircularProgressIndicator());
          }

          if (state is GroupSettingsLoaded) {
            return SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Card(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(
                        color: Colors.red[300]!,
                        width: 2,
                      ),
                    ),
                    child: ListTile(
                      leading: const Icon(Icons.exit_to_app, color: Colors.red),
                      title: const Text(
                        'Выйти из группы',
                        style: TextStyle(
                          color: Colors.red,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      subtitle: const Text(
                        'Вы больше не будете участником данной группы',
                      ),
                      trailing: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red,
                        ),
                        onPressed: () => _showLeaveGroupDialog(context),
                        child: const Text(
                          'Выйти',
                          style: TextStyle(color: Colors.white),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    'Изменить название группы',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _nameController,
                          decoration: const InputDecoration(
                            hintText: 'Новое название группы',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: () async {
                          final newName = _nameController.text.trim();
                          if (newName.isNotEmpty &&
                              newName != widget.groupName) {
                            await _updateGroupName(newName);
                          } else {
                            Navigator.of(context).pop();
                          }
                        },
                        child: const Text('Сохранить'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 32),
                  const Text(
                    'Пригласить пользователя',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: () => _showInviteDialog(context, state.members),
                    icon: const Icon(Icons.person_add),
                    label: const Text('Пригласить пользователя'),
                  ),
                  const SizedBox(height: 32),
                  Text(
                    'Участники (${state.members.length})',
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  _buildMembersList(context, state.members),
                ],
              ),
            );
          }

          if (state is GroupSettingsError) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(state.message),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () {
                      context
                          .read<GroupSettingsCubit>()
                          .initialize(widget.groupId);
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

  void _showLeaveGroupDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text(
          'Выйти из группы',
          style: TextStyle(color: Colors.red),
        ),
        content: const Text(
          'Вы уверены, что хотите выйти из группы. Вы больше не будете её участником.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Отмена'),
          ),
          TextButton(
            style: TextButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              try {
                await context.read<GroupSettingsCubit>().leaveGroup();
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
                  SnackBar(content: Text('Ошибка выхода из группы: $e')),
                );
              }
            },
            child: const Text(
              'Выйти',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  void _showInviteDialog(
    BuildContext context,
    List<Map<String, dynamic>> currentMembers,
  ) async {
    final groupSettingsCubit = context.read<GroupSettingsCubit>();

    await context.read<ProfilesCubit>().loadAllProfiles();

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Пригласить пользователей'),
        content: BlocBuilder<ProfilesCubit, ProfilesState>(
          builder: (context, state) {
            if (state is ProfilesLoaded) {
              final availableUsers = state.profiles.values
                  .where((p) =>
                      p != null &&
                      !currentMembers.any((m) => m['profile_id'] == p.id) &&
                      p.id != supabase.auth.currentUser!.id)
                  .toList();

              if (availableUsers.isEmpty) {
                return const Text('Не найдены пользователи для приглашения');
              }

              return SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: availableUsers
                      .map((user) => ListTile(
                            title: Text(user!.username),
                            onTap: () {
                              groupSettingsCubit.inviteMember(user.id);
                              Navigator.pop(dialogContext);
                            },
                          ))
                      .toList(),
                ),
              );
            }
            return const Center(child: CircularProgressIndicator());
          },
        ),
      ),
    );
  }

  Widget _buildMembersList(
    BuildContext context,
    List<Map<String, dynamic>> members,
  ) {
    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: members.length,
      itemBuilder: (context, index) {
        final member = members[index];

        final username = member['username'] as String? ?? 'Unknown';
        final memberId = member['profile_id'] as String;
        final isCurrentUser = memberId == supabase.auth.currentUser!.id;

        return Card(
          margin: const EdgeInsets.symmetric(vertical: 4),
          child: ListTile(
            leading: CircleAvatar(
              child: Text(
                username.isNotEmpty
                    ? username.substring(0, 1).toUpperCase()
                    : '?',
              ),
            ),
            title: Text(isCurrentUser ? '$username (Ты)' : username),
            trailing: null,
          ),
        );
      },
    );
  }
}
