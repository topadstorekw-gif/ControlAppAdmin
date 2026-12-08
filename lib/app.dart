import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'core/l10n.dart';
import 'core/nav.dart';
import 'core/push.dart';
import 'core/session.dart';
import 'screens/home_shell.dart';
import 'screens/login_screen.dart';

class AdminApp extends StatelessWidget {
  const AdminApp({super.key});

  static const brand = Color(0xFF0F766E);

  static ThemeData theme(Brightness b) {
    final scheme = ColorScheme.fromSeed(seedColor: brand, brightness: b);
    final dark = b == Brightness.dark;
    return ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      scaffoldBackgroundColor: dark ? const Color(0xFF0B0F14) : const Color(0xFFF4F6F8),
      appBarTheme: AppBarTheme(
        centerTitle: true,
        elevation: 0,
        scrolledUnderElevation: .5,
        backgroundColor: dark ? const Color(0xFF0B0F14) : const Color(0xFFF4F6F8),
        titleTextStyle: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: scheme.onSurface),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: dark ? const Color(0xFF151B23) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 50),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      listTileTheme: const ListTileThemeData(contentPadding: EdgeInsets.symmetric(horizontal: 16)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    return MaterialApp(
      title: 'TopadStore Admin',
      debugShowCheckedModeBanner: false,
      navigatorKey: navigatorKey,
      scaffoldMessengerKey: messengerKey,
      locale: s.locale,
      supportedLocales: L10n.supported,
      localizationsDelegates: const [L10n.delegate, ...GlobalMaterialLocalizations.delegates],
      theme: theme(Brightness.light),
      darkTheme: theme(Brightness.dark),
      home: !s.ready
          ? const _Splash()
          : s.signedIn
          ? HomeShell(key: ValueKey('home-${s.admin?['id']}'))
          : const LoginScreen(),
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) => const Scaffold(body: Center(child: CircularProgressIndicator.adaptive()));
}

/// يربط خدمة الإشعارات بالجلسة
class PushBinder extends StatefulWidget {
  const PushBinder({super.key, required this.child});

  final Widget child;

  @override
  State<PushBinder> createState() => _PushBinderState();
}

class _PushBinderState extends State<PushBinder> {
  @override
  void initState() {
    super.initState();
    context.read<PushService>().onForeground = (title, body, data) => toast('$title\n$body');
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
