import 'package:material_ui/material_ui.dart';

/// مفتاح التنقل العام: لفتح الشاشات من الإشعارات
final navigatorKey = GlobalKey<NavigatorState>();
final messengerKey = GlobalKey<ScaffoldMessengerState>();

Future<T?> push<T>(BuildContext context, Widget page) => Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));

void toast(String message, {bool error = false}) {
  final m = messengerKey.currentState;
  if (m == null || message.isEmpty) return;
  m
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: error ? const Color(0xFFB91C1C) : null,
        duration: Duration(seconds: error ? 5 : 3),
      ),
    );
}
