// ignore_for_file: avoid_print

import 'package:my_chat_app/models/channel_models.dart';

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
