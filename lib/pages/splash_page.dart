// splash_page.dart
// ignore_for_file: avoid_print

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:my_chat_app/cubits/ban/ban_cubit.dart';
import 'package:my_chat_app/cubits/online_status/online_status_cubit.dart';
import 'package:my_chat_app/cubits/rooms/rooms_cubit.dart';
import 'package:my_chat_app/pages/banned_page.dart';
import 'package:my_chat_app/pages/login_page.dart';
import 'package:my_chat_app/pages/rooms_page.dart';
import 'package:my_chat_app/utils/constants.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SplashPage extends StatefulWidget {
  const SplashPage({Key? key}) : super(key: key);

  @override
  SplashPageState createState() => SplashPageState();
}

class SplashPageState extends State<SplashPage> {
  bool _isChecking = false;

  @override
  void initState() {
    super.initState();
    _checkInitialSession();
  }

  Future<void> _checkInitialSession() async {
    if (_isChecking) return;
    _isChecking = true;

    await Future.delayed(Duration.zero);

    try {
      final session = await SupabaseAuth.instance.initialSession;

      if (session == null) {
        if (mounted) {
          _navigateToLogin();
        }
      } else {
        await _checkBanStatus(session.user.id);
      }
    } catch (e) {
      print('Ошибка при проверке сессии: $e');
      if (mounted) {
        context.showErrorSnackBar(
          message: 'Произошла ошибка во время обновления сессии',
        );
        _navigateToLogin();
      }
    } finally {
      _isChecking = false;
    }
  }

  Future<void> _checkBanStatus(String userId) async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();

      final response = await supabase
          .from('banned_users')
          .select()
          .eq('user_id', userId)
          .eq('is_active', true)
          .gte('expires_at', now)
          .maybeSingle();

      if (response != null && mounted) {
        final banCubit = context.read<BanCubit>();
        await banCubit.checkBanStatus(userId);
        _navigateToBanned();
      } else {
        if (mounted) {
          // ✅ Инициализируем статус онлайн перед переходом
          await context.read<OnlineStatusCubit>().initialize();
          _navigateToRooms();
        }
      }
    } catch (e) {
      print('Ошибка при проверке статуса блокировки: $e');
      if (mounted) {
        // ✅ Даже при ошибке инициализируем статус
        await context.read<OnlineStatusCubit>().initialize();
        _navigateToRooms();
      }
    }
  }

  void _navigateToLogin() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (context) => BlocProvider<BanCubit>(
          create: (context) => BanCubit(),
          child: const LoginPage(),
        ),
      ),
      (route) => false,
    );
  }

  void _navigateToRooms() async {
    // Инициализируем статус онлайн
    await context.read<OnlineStatusCubit>().initialize();

    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (context) => BlocProvider(
          create: (context) => RoomsCubit()..initializeRooms(context),
          child: const RoomsPage(),
        ),
      ),
      (route) => false,
    );
  }

  void _navigateToBanned() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (context) => const BannedPage()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text(
              'Загрузка...',
              style: TextStyle(fontSize: 16),
            ),
          ],
        ),
      ),
    );
  }
}
