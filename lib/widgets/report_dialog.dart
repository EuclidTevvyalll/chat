import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:my_chat_app/cubits/reports/reports_cubit.dart';
import 'package:my_chat_app/models/report.dart';

class ReportDialog extends StatefulWidget {
  final String messageId;
  final String reportedUserId;
  final String messageContent;
  final ReportType messageType;

  const ReportDialog({
    Key? key,
    required this.messageId,
    required this.reportedUserId,
    required this.messageContent,
    required this.messageType,
  }) : super(key: key);

  static Future<void> show({
    required BuildContext context,
    required String messageId,
    required String reportedUserId,
    required String messageContent,
    required ReportType messageType,
  }) {
    return showDialog(
      context: context,
      builder: (context) => ReportDialog(
        messageId: messageId,
        reportedUserId: reportedUserId,
        messageContent: messageContent,
        messageType: messageType,
      ),
    );
  }

  @override
  State<ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<ReportDialog> {
  final _reasonController = TextEditingController();
  String? _selectedReason;
  bool _isSubmitting = false;

  final List<String> _reportReasons = [
    'Спам',
    'Домогательство',
    'Неприемлемый контент',
    'Разжигание ненависти',
    'Насилие',
    'Другое',
  ];

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<ReportsCubit, ReportsState>(
      listener: (context, state) {
        if (state is ReportsSuccess) {
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(state.message)),
          );
        } else if (state is ReportsError) {
          setState(() => _isSubmitting = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(state.message),
              backgroundColor: Colors.red,
            ),
          );
        }
      },
      child: AlertDialog(
        title: const Text('Жалоба на сообщение'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Почему вы пожаловались на это сообщение?',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.grey[100],
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.grey[300]!),
              ),
              child: Text(
                widget.messageContent,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14),
              ),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              value: _selectedReason,
              hint: const Text('Выберите причину'),
              items: _reportReasons.map((reason) {
                return DropdownMenuItem(
                  value: reason,
                  child: Text(reason),
                );
              }).toList(),
              onChanged: (value) {
                setState(() {
                  _selectedReason = value;
                });
              },
              validator: (value) {
                if (value == null) return 'Пожалуйста выберите причину';
                return null;
              },
            ),
            if (_selectedReason == 'Другое') ...[
              const SizedBox(height: 16),
              TextField(
                controller: _reasonController,
                decoration: const InputDecoration(
                  hintText: 'Пожалуйста, опишите проблему',
                  border: OutlineInputBorder(),
                ),
                maxLines: 3,
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Отменить'),
          ),
          ElevatedButton(
            onPressed: _isSubmitting
                ? null
                : () async {
                    final reason = _selectedReason == 'Другое'
                        ? _reasonController.text.trim()
                        : _selectedReason;

                    if (reason == null || reason.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content:
                              Text('Пожалуйста, выберите или введите причину'),
                          backgroundColor: Colors.red,
                        ),
                      );
                      return;
                    }

                    setState(() => _isSubmitting = true);

                    context.read<ReportsCubit>().reportMessage(
                          messageId: widget.messageId,
                          reportedUserId: widget.reportedUserId,
                          messageContent: widget.messageContent,
                          messageType: widget.messageType,
                          reason: reason,
                        );
                  },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
            ),
            child: _isSubmitting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Пожаловаться'),
          ),
        ],
      ),
    );
  }
}
