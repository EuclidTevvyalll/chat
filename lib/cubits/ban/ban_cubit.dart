// ignore_for_file: avoid_print

import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:my_chat_app/models/ban.dart';
import 'package:my_chat_app/utils/constants.dart';

part 'ban_state.dart';

class BanCubit extends Cubit<BanState> {
  BanCubit() : super(BanInitial());

  StreamSubscription? _banSubscription;
  Timer? _refreshTimer;

  Future<void> checkBanStatus(String userId) async {
    try {
      emit(BanLoading());

      // Используем UTC для сравнения с базой данных
      final now = DateTime.now().toUtc().toIso8601String();

      final response = await supabase
          .from('banned_users')
          .select()
          .eq('user_id', userId)
          .eq('is_active', true)
          .gte('expires_at', now)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();

      if (response != null) {
        final banInfo = BanInfo.fromMap(response);

        if (banInfo.isExpired) {
          emit(BanInactive());
        } else {
          emit(BanActive(banInfo));
          _startPeriodicCheck(userId);
        }
      } else {
        emit(BanInactive());
      }
    } catch (e) {
      print('Ошибка проверки статуса: $e');
      emit(BanError('Ошибка проверки статуса: $e'));
    }
  }

  void _startPeriodicCheck(String userId) {
    _refreshTimer?.cancel();

    _refreshTimer = Timer.periodic(const Duration(seconds: 30), (timer) async {
      try {
        // Используем UTC для периодической проверки
        final now = DateTime.now().toUtc().toIso8601String();

        final response = await supabase
            .from('banned_users')
            .select()
            .eq('user_id', userId)
            .eq('is_active', true)
            .gte('expires_at', now)
            .order('created_at', ascending: false)
            .limit(1)
            .maybeSingle();

        if (response == null) {
          emit(BanInactive());
          timer.cancel();
          return;
        }

        final banInfo = BanInfo.fromMap(response);

        if (banInfo.isExpired) {
          emit(BanInactive());
          timer.cancel();
        }
      } catch (e) {
        print('Ошибка при периодической проверке: $e');
      }
    });
  }

  @override
  Future<void> close() {
    _banSubscription?.cancel();
    _refreshTimer?.cancel();
    return super.close();
  }
}
