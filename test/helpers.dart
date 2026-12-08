import 'dart:convert';

import 'package:control_app_admin/core/api_client.dart';
import 'package:control_app_admin/core/l10n.dart';
import 'package:control_app_admin/core/nav.dart';
import 'package:control_app_admin/core/push.dart';
import 'package:control_app_admin/core/session.dart';
import 'package:control_app_admin/core/storage.dart';
import 'package:control_app_admin/core/sync.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// خادم وهمي: يسجّل كل الطلبات ويرد حسب (الطريقة + المسار)
class FakeServer {
  final List<http.Request> requests = [];
  final Map<String, dynamic Function(http.Request req)> routes = {};

  void on(String method, String path, dynamic Function(http.Request req) handler) => routes['$method $path'] = handler;

  late final MockClient client = MockClient((req) async {
    requests.add(req);
    final key = '${req.method} ${req.url.path}';
    final h = routes[key];
    if (h == null) {
      return http.Response(
        jsonEncode({
          'error': {'message': 'not found', 'code': 'not_found'},
        }),
        404,
      );
    }
    final r = h(req);
    if (r is http.Response) return r;
    return http.Response.bytes(utf8.encode(jsonEncode(r)), 200, headers: {'content-type': 'application/json'});
  });

  Map<String, dynamic> bodyOf(http.Request r) => r.body.isEmpty ? {} : jsonDecode(r.body) as Map<String, dynamic>;

  List<http.Request> calls(String method, String path) => requests.where((r) => r.method == method && r.url.path == path).toList();
}

Map<String, dynamic> perms(String role) {
  final manage = role == 'owner' || role == 'manager';
  return {
    'role': role,
    'orders_view': true,
    'orders_status': true,
    'orders_edit': manage,
    'orders_delete': manage,
    'products_view': true,
    'products_edit': manage,
    'stock_edit': manage,
    'customers_view': true,
    'customers_edit': manage,
    'reviews_view': true,
    'reviews_manage': manage,
    'settings_view': true,
    'settings_edit': manage,
    'payments_edit': manage,
    'store_status_edit': manage,
    'notifications_manage': manage,
    'app_push_send': manage,
    'activity_view': manage,
    'security_manage': role == 'owner',
    'backups': role == 'owner',
    'apns_manage': role == 'owner',
    'system_migrate': role == 'owner',
  };
}

class TestEnv {
  TestEnv({String role = 'owner', String lang = 'ar'}) {
    api = ApiClient(client: server.client)
      ..baseUrl = 'https://shop.test'
      ..token = 'tok'
      ..lang = lang;
    session = Session(api: api, storage: storage)
      ..ready = true
      ..admin = {'id': 1, 'name': 'Admin', 'role': role}
      ..permissions = perms(role)
      ..locale = Locale(lang);
    sync = SyncState(api);
    push = PushService(api);
  }

  final server = FakeServer();
  final storage = MemoryStorage();
  late final ApiClient api;
  late final Session session;
  late final SyncState sync;
  late final PushService push;

  Widget wrap(Widget child) => MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: session),
      ChangeNotifierProvider.value(value: push),
      ChangeNotifierProvider.value(value: sync),
    ],
    child: Consumer<Session>(
      builder: (_, s, _) => MaterialApp(
        navigatorKey: navigatorKey,
        scaffoldMessengerKey: messengerKey,
        locale: s.locale,
        supportedLocales: L10n.supported,
        localizationsDelegates: const [L10n.delegate, ...GlobalMaterialLocalizations.delegates],
        home: child,
      ),
    ),
  );
}
