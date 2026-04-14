// main.dart
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:my_chat_app/cubits/profiles/profiles_cubit.dart';
import 'package:my_chat_app/cubits/rooms/rooms_cubit.dart';
import 'package:my_chat_app/cubits/reports/reports_cubit.dart';
import 'package:my_chat_app/cubits/ban/ban_cubit.dart';
import 'package:my_chat_app/cubits/online_status/online_status_cubit.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:my_chat_app/pages/splash_page.dart';
import 'package:timeago/timeago.dart';
import 'package:timeago/timeago.dart' as timeago;

// Глобальный ключ для доступа к контексту из любого места
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

class GlobalContext {
  static BuildContext get context => navigatorKey.currentContext!;
}

class AppLifecycleObserver extends WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    try {
      final context = GlobalContext.context;
      final onlineStatusCubit = context.read<OnlineStatusCubit>();

      switch (state) {
        case AppLifecycleState.resumed:
          print('🟢 Приложение возобновлено');
          onlineStatusCubit.setUserOnline(true);
          break;
        case AppLifecycleState.paused:
          print('🔴 Приложение в фоне');
          onlineStatusCubit.setUserOnline(false);
          break;
        case AppLifecycleState.detached:
          print('🔴 Приложение закрыто');
          onlineStatusCubit.setUserOnline(false);
          onlineStatusCubit.close();
          break;
        case AppLifecycleState.inactive:
          print('🔴 Приложение неактивно');
          onlineStatusCubit.setUserOnline(false);
          break;
        case AppLifecycleState.hidden:
          // TODO: Handle this case.
          break;
      }
    } catch (e) {
      print('Ошибка при изменении состояния приложения: $e');
    }
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  timeago.setLocaleMessages('ru', RuMessages());
  timeago.setLocaleMessages('ru_short', RuShortMessages());

  await Supabase.initialize(
    url: 'https://svuhsgftrffvvostnqps.supabase.co',
    anonKey:
        'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InN2dWhzZ2Z0cmZmdnZvc3RucXBzIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NjM5MDgzNjMsImV4cCI6MjA3OTQ4NDM2M30.45k49KJjJFC0azl5MoAzwwdtX81KMq9R9E_6t32HGc0',
  );

  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({Key? key}) : super(key: key);

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final AppLifecycleObserver _lifecycleObserver = AppLifecycleObserver();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(_lifecycleObserver);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(_lifecycleObserver);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<ProfilesCubit>(
          create: (context) => ProfilesCubit(),
        ),
        BlocProvider<RoomsCubit>(
          create: (context) => RoomsCubit(),
        ),
        BlocProvider<ReportsCubit>(
          create: (context) => ReportsCubit(),
        ),
        BlocProvider<BanCubit>(
          create: (context) => BanCubit(),
        ),
        BlocProvider<OnlineStatusCubit>(
          create: (context) => OnlineStatusCubit(),
          lazy: false,
        ),
      ],
      child: MaterialApp(
        title: 'ForgeLink',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.light,
          primarySwatch: Colors.blue,
          useMaterial3: true,
        ),
        navigatorKey: navigatorKey,
        home: const SplashPage(),
      ),
    );
  }
}
