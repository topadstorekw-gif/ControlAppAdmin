import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// مفتاح التنقل العام: لفتح الشاشات من الإشعارات
final navigatorKey = GlobalKey<NavigatorState>();
final messengerKey = GlobalKey<ScaffoldMessengerState>();

Future<T?> push<T>(BuildContext context, Widget page) => Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));

void toast(String message, {bool error = false}) {
  error ? HapticFeedback.heavyImpact() : HapticFeedback.lightImpact();
  final m = messengerKey.currentState;
  if (m == null || message.isEmpty) return;
  m
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(error ? Icons.error_outline_rounded : Icons.check_circle_rounded, color: error ? Colors.white : const Color(0xFFFEBD69)),
            const SizedBox(width: 10),
            Expanded(child: Text(message)),
          ],
        ),
        behavior: SnackBarBehavior.floating,
        backgroundColor: error ? const Color(0xFFB12704) : null,
        duration: Duration(seconds: error ? 5 : 3),
      ),
    );
}
