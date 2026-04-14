part of 'rooms_cubit.dart';

/// Base state for rooms
abstract class RoomsState {
  const RoomsState();
}

/// Initial loading state
class RoomsLoading extends RoomsState {
  const RoomsLoading();
}

/// Rooms loaded successfully
class RoomsLoaded extends RoomsState {
  final List<Room> rooms;
  final List<Profile> newUsers;

  const RoomsLoaded({
    required this.rooms,
    required this.newUsers,
  });
}

/// No rooms available
class RoomsEmpty extends RoomsState {
  final List<Profile> newUsers;

  const RoomsEmpty({
    required this.newUsers,
  });
}

/// Error occurred
class RoomsError extends RoomsState {
  final String message;

  const RoomsError(this.message);
}

// Модель для результатов поиска пользователя
class SearchUserResult {
  final Profile profile;
  final bool hasExistingChat;

  SearchUserResult({
    required this.profile,
    required this.hasExistingChat,
  });
}

class RoomsSearchResults extends RoomsState {
  final List<Room> myRooms;
  final List<Room> publicChannels;
  final List<SearchUserResult> newUsers;

  const RoomsSearchResults({
    required this.myRooms,
    required this.publicChannels,
    required this.newUsers,
  });
}
