part of 'ban_cubit.dart';

abstract class BanState {}

class BanInitial extends BanState {}

class BanLoading extends BanState {}

class BanActive extends BanState {
  final BanInfo banInfo;
  BanActive(this.banInfo);
}

class BanInactive extends BanState {}

class BanError extends BanState {
  final String message;
  BanError(this.message);
}
