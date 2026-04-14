import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Supabase client
final supabase = Supabase.instance.client;

const int maxMessageLength = 500;

/// Simple preloader inside a Center widget
const preloader =
    Center(child: CircularProgressIndicator(color: Colors.deepPurpleAccent));

/// Simple sized box to space out form elements
const spacer = SizedBox(width: 16, height: 16);

/// Some padding for all the forms to use
const formPadding = EdgeInsets.symmetric(vertical: 20, horizontal: 16);

/// Error message to display the user when unexpected error occurs.
const unexpectedErrorMessage = 'Произошла непредвиденная ошибка';

/// Basic theme to change the look and feel of the app
final appTheme = ThemeData.dark()
    .copyWith(scaffoldBackgroundColor: const Color.fromARGB(194, 38, 38, 38));

/// Set of extension methods to easily display a snackbar
extension ShowSnackBar on BuildContext {
  /// Displays a basic snackbar
  void showSnackBar({
    required String message,
    Color? backgroundColor,
  }) {
    ScaffoldMessenger.of(this).showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: backgroundColor,
    ));
  }

  /// Displays a red snackbar indicating error
  void showErrorSnackBar({required String message}) {
    showSnackBar(message: message, backgroundColor: Colors.red);
  }
}

// constants.dart - добавьте в конец файла

/// Глобальный ключ для навигации
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

/// Класс для доступа к глобальному контексту
class GlobalContext {
  static BuildContext get context => navigatorKey.currentContext!;
}
