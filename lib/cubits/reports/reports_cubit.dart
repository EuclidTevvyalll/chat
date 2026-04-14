import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:my_chat_app/models/report.dart';
import 'package:my_chat_app/utils/constants.dart';

part 'reports_state.dart';

class ReportsCubit extends Cubit<ReportsState> {
  ReportsCubit() : super(ReportsInitial());

  Future<void> reportMessage({
    required String messageId,
    required String reportedUserId,
    required String messageContent,
    required ReportType messageType,
    required String reason,
  }) async {
    try {
      emit(ReportsLoading());

      final reporterId = supabase.auth.currentUser!.id;

      final existingReport = await supabase
          .from('message_reports')
          .select()
          .eq('reporter_id', reporterId)
          .eq('message_id', messageId)
          .maybeSingle();

      if (existingReport != null) {
        emit(ReportsError('Вы уже жаловались на это сообщение'));
        return;
      }

      // Создаем жалобу
      await supabase.from('message_reports').insert({
        'reporter_id': reporterId,
        'reported_user_id': reportedUserId,
        'message_id': messageId,
        'message_type': messageType.name,
        'message_content': messageContent,
        'reason': reason,
        'status': 'pending',
        'created_at': DateTime.now().toIso8601String(),
      });

      emit(ReportsSuccess('Жалоба успешно отправлена'));

      await loadUserReports();
    } catch (e) {
      emit(ReportsError('Ошибка отправки жалобы: $e'));
    }
  }

  Future<void> loadUserReports() async {
    try {
      emit(ReportsLoading());

      final userId = supabase.auth.currentUser!.id;
      final data = await supabase
          .from('message_reports')
          .select()
          .eq('reporter_id', userId)
          .order('created_at', ascending: false);

      final reports = (data as List)
          .map((report) =>
              MessageReport.fromMap(Map<String, dynamic>.from(report)))
          .toList();

      emit(ReportsLoaded(reports));
    } catch (e) {
      emit(ReportsError('Ошибка загрузки жалоб: $e'));
    }
  }

  // Для администраторов
  Future<void> loadAllReports() async {
    try {
      emit(ReportsLoading());

      final data = await supabase.from('message_reports').select('''
            *,
            reporter:profiles!message_reports_reporter_id_fkey(id, username),
            reported:profiles!message_reports_reported_user_id_fkey(id, username)
          ''').order('created_at', ascending: false);

      final reports = (data as List)
          .map((report) =>
              MessageReport.fromMap(Map<String, dynamic>.from(report)))
          .toList();

      emit(ReportsLoaded(reports));
    } catch (e) {
      emit(ReportsError('Ошибка загрузки жалоб: $e'));
    }
  }

  Future<void> updateReportStatus({
    required String reportId,
    required ReportStatus newStatus,
    String? adminNotes,
  }) async {
    try {
      await supabase.from('message_reports').update({
        'status': newStatus.name,
        'reviewed_at': DateTime.now().toIso8601String(),
        'reviewed_by': supabase.auth.currentUser!.id,
        if (adminNotes != null) 'admin_notes': adminNotes,
      }).eq('id', reportId);

      await loadAllReports();
    } catch (e) {
      emit(ReportsError('Ошибка обновления статуса жалобы: $e'));
    }
  }
}
