part of 'reports_cubit.dart';

abstract class ReportsState {}

class ReportsInitial extends ReportsState {}

class ReportsLoading extends ReportsState {}

class ReportsLoaded extends ReportsState {
  final List<MessageReport> reports;
  ReportsLoaded(this.reports);
}

class ReportsSuccess extends ReportsState {
  final String message;
  ReportsSuccess(this.message);
}

class ReportsError extends ReportsState {
  final String message;
  ReportsError(this.message);
}
