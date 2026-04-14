// ignore_for_file: deprecated_member_use

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:my_chat_app/cubits/ban/ban_cubit.dart';
import 'package:my_chat_app/models/ban.dart';
import 'package:my_chat_app/utils/constants.dart';
import 'package:my_chat_app/pages/register_page.dart';

class BannedPage extends StatefulWidget {
  const BannedPage({Key? key}) : super(key: key);

  static Route<void> route() {
    return MaterialPageRoute(builder: (context) => const BannedPage());
  }

  @override
  State<BannedPage> createState() => _BannedPageState();
}

class _BannedPageState extends State<BannedPage> {
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    // Обновляем отображение каждую минуту для актуального времени
    _refreshTimer = Timer.periodic(const Duration(minutes: 1), (timer) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.red.shade900,
      body: BlocConsumer<BanCubit, BanState>(
        listener: (context, state) {
          if (state is BanInactive) {
            // Если блокировка снята, перенаправляем на главную
            Navigator.of(context).pushReplacementNamed('/rooms');
          }
        },
        builder: (context, state) {
          if (state is BanLoading) {
            return const Center(
              child: CircularProgressIndicator(color: Colors.white),
            );
          }

          if (state is BanActive) {
            return _buildBannedContent(context, state.banInfo);
          }

          if (state is BanError) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.error_outline,
                    size: 64,
                    color: Colors.white,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    state.message,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: () async {
                      final userId = supabase.auth.currentUser?.id;
                      if (userId != null) {
                        context.read<BanCubit>().checkBanStatus(userId);
                      } else {
                        await supabase.auth.signOut();
                        if (mounted) {
                          Navigator.of(context).pushAndRemoveUntil(
                            RegisterPage.route(),
                            (route) => false,
                          );
                        }
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.red.shade900,
                    ),
                    child: const Text('Повторить'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () async {
                      await supabase.auth.signOut();
                      if (mounted) {
                        Navigator.of(context).pushAndRemoveUntil(
                          RegisterPage.route(),
                          (route) => false,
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

          if (state is BanInitial) {
            // Если состояние начальное, пробуем загрузить информацию
            WidgetsBinding.instance.addPostFrameCallback((_) {
              final userId = supabase.auth.currentUser?.id;
              if (userId != null) {
                context.read<BanCubit>().checkBanStatus(userId);
              }
            });

            return const Center(
              child: CircularProgressIndicator(color: Colors.white),
            );
          }

          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.error_outline,
                  size: 64,
                  color: Colors.white,
                ),
                const SizedBox(height: 16),
                const Text(
                  'Неизвестная ошибка',
                  style: TextStyle(color: Colors.white, fontSize: 16),
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: () async {
                    await supabase.auth.signOut();
                    if (mounted) {
                      Navigator.of(context).pushAndRemoveUntil(
                        RegisterPage.route(),
                        (route) => false,
                      );
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: Colors.red.shade900,
                  ),
                  child: const Text('Выйти'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildBannedContent(BuildContext context, BanInfo banInfo) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Иконка блокировки
            Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.block,
                size: 60,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 32),

            // Заголовок
            const Text(
              'Аккаунт заблокирован',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 16),

            // Карточка с информацией
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.3),
                    blurRadius: 20,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildInfoRow(
                    icon: Icons.timer,
                    label: 'Срок блокировки',
                    value: banInfo.getDurationLabel(),
                  ),
                  _buildInfoRow(
                    icon: Icons.access_time,
                    label: 'Осталось',
                    value: banInfo.getRemainingTime(),
                    valueColor: Colors.red.shade700,
                  ),
                  if (banInfo.reason != null && banInfo.reason!.isNotEmpty)
                    _buildInfoRow(
                      icon: Icons.report_problem,
                      label: 'Причина',
                      value: banInfo.reason!,
                      isMultiline: true,
                    ),
                  _buildInfoRow(
                    icon: Icons.event,
                    label: 'Дата блокировки',
                    value: _formatDate(banInfo.createdAt),
                  ),
                  _buildInfoRow(
                    icon: Icons.event_busy,
                    label: 'Дата разблокировки',
                    value: _formatDate(banInfo.expiresAt),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // Кнопка выхода
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () async {
                  await supabase.auth.signOut();
                  if (mounted) {
                    Navigator.of(context).pushAndRemoveUntil(
                      RegisterPage.route(),
                      (route) => false,
                    );
                  }
                },
                icon: const Icon(Icons.logout),
                label: const Text('Выйти'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.red.shade900,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow({
    required IconData icon,
    required String label,
    required String value,
    Color? valueColor,
    bool isMultiline = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment:
            isMultiline ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        children: [
          Icon(icon, size: 20, color: Colors.grey.shade600),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey.shade600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: valueColor ?? Colors.grey.shade900,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime date) {
    return '${date.day}.${date.month}.${date.year} в ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  }
}
