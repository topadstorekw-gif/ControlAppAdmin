import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'core/l10n.dart';
import 'core/nav.dart';
import 'core/push.dart';
import 'core/session.dart';
import 'core/theme.dart';
import 'screens/home_shell.dart';
import 'screens/login_screen.dart';

class AdminApp extends StatelessWidget {
  const AdminApp({super.key});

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
      theme: AppTheme.build(Brightness.light, font: s.font),
      darkTheme: AppTheme.build(Brightness.dark, font: s.font),
      themeMode: s.themeMode,
      themeAnimationDuration: const Duration(milliseconds: 350),
      // إخفاء الكيبورد بالضغط في أي مكان فارغ (كيبورد الأرقام في الآيفون بدون زر «تم»)
      builder: (_, child) => GestureDetector(behavior: HitTestBehavior.translucent, onTap: () => FocusManager.instance.primaryFocus?.unfocus(), child: child),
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
