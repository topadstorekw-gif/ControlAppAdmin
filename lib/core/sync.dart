import 'package:material_ui/material_ui.dart';

import 'api_client.dart';

/// مزامنة دورية مع المتجر: العدادات (طلبات جديدة، تقييمات) وإشارة للشاشات أن البيانات تغيّرت
class SyncState extends ChangeNotifier {
  SyncState(this.api);

  final ApiClient api;
  Map<String, dynamic> counts = {};
  Map<String, dynamic> storeStatus = {};
  DateTime? lastSync;
  String? since;
  int version = 0; // يزيد عند وجود تغييرات (الشاشات تعيد التحميل)

  int get newOrders => (counts['new_orders'] as num?)?.toInt() ?? 0;
  int get pendingReviews => (counts['pending_reviews'] as num?)?.toInt() ?? 0;

  Future<void> sync() async {
    try {
      final r = await api.get('sync', {'since': since});
      final changed = since != null && (((r['orders_changed'] as num?) ?? 0) > 0 || ((r['reviews_since'] as num?) ?? 0) > 0 || ((r['products_changed'] as num?) ?? 0) > 0);
      counts = Map<String, dynamic>.from((r['counts'] ?? {}) as Map);
      storeStatus = Map<String, dynamic>.from((r['store_status'] ?? {}) as Map);
      since = r['server_time']?.toString();
      lastSync = DateTime.now();
      if (changed) version++;
      notifyListeners();
    } on ApiException {
      // بدون إنترنت: نحاول في الدورة القادمة
    }
  }

  void bump() {
    version++;
    notifyListeners();
  }
}
