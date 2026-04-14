part of 'chat_cubit.dart';

abstract class ChatState {}

class ChatInitial extends ChatState {}

class ChatLoaded extends ChatState {
  final List<Message> messages;
  final String title;
  final bool canWrite;

  ChatLoaded(this.messages, {required this.title, required this.canWrite});
}

class ChatEmpty extends ChatState {
  final String title;
  final bool canWrite;

  ChatEmpty({required this.title, required this.canWrite});
}

class ChatError extends ChatState {
  final String message;
  ChatError(this.message);
}
