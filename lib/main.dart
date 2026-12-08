import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'core/api_client.dart';
import 'core/push.dart';
import 'core/session.dart';
import 'core/storage.dart';
import 'core/sync.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('ar');
  await initializeDateFormatting('en');
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp, DeviceOrientation.portraitDown, DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
  final api = ApiClient();
  final session = Session(api: api, storage: DeviceStorage());
  final push = PushService(api);
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: session),
        ChangeNotifierProvider.value(value: push),
        ChangeNotifierProvider(create: (_) => SyncState(api)),
      ],
      child: const PushBinder(child: AdminApp()),
    ),
  );
  await session.load();
}
