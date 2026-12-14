import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// تنسيق المبالغ (دينار كويتي بثلاث خانات) والتواريخ وألوان الحالات
class Fmt {
  static String money(num? v, {bool ar = true}) {
    final s = NumberFormat('#,##0.000', 'en').format(v ?? 0);
    return ar ? '$s د.ك' : 'KWD $s';
  }

  static String compact(num? v) => NumberFormat.compact(locale: 'en').format(v ?? 0);

  static DateTime? parse(dynamic s) {
    if (s == null) return null;
    final str = s.toString().trim();
    // تاريخ بدون وقت (مثل بداية/نهاية الكفالة 2026-12-14): يوم كما هو بدون تحويل منطقة زمنية
    if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(str)) return DateTime.tryParse(str);
    // تواريخ قاعدة البيانات بدون منطقة زمنية = UTC
    final d = DateTime.tryParse(str.contains('T') || str.endsWith('Z') ? str : '${str.replaceFirst(' ', 'T')}Z');
    return d?.toLocal();
  }

  static String date(dynamic s, {bool ar = true, bool time = true}) {
    final d = parse(s);
    if (d == null) return '—';
    return DateFormat(time ? 'yyyy/MM/dd  h:mm a' : 'yyyy/MM/dd', ar ? 'ar' : 'en').format(d);
  }

  static String ago(dynamic s, {bool ar = true}) {
    final d = parse(s);
    if (d == null) return '—';
    final diff = DateTime.now().difference(d);
    if (diff.inSeconds < 60) return ar ? 'الآن' : 'now';
    if (diff.inMinutes < 60) return ar ? 'قبل ${diff.inMinutes} د' : '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return ar ? 'قبل ${diff.inHours} س' : '${diff.inHours}h ago';
    if (diff.inDays < 7) return ar ? 'قبل ${diff.inDays} يوم' : '${diff.inDays}d ago';
    return date(s, ar: ar, time: false);
  }

  static Color statusColor(String s) => switch (s) {
    'new' => const Color(0xFF2563EB),
    'processing' => const Color(0xFFD97706),
    'on_hold' => const Color(0xFF7C3AED),
    'shipped' => const Color(0xFF0891B2),
    'completed' || 'approved' || 'paid' || 'active' => const Color(0xFF16A34A),
    'cancelled' || 'rejected' || 'failed' || 'blocked' => const Color(0xFFDC2626),
    'refunded' => const Color(0xFF6B7280),
    'pending' || 'unverified' => const Color(0xFFD97706),
    _ => const Color(0xFF6B7280),
  };

  static IconData statusIcon(String s) => switch (s) {
    'new' => Icons.fiber_new_rounded,
    'processing' => Icons.inventory_2_rounded,
    'on_hold' => Icons.pause_circle_rounded,
    'shipped' => Icons.local_shipping_rounded,
    'completed' => Icons.check_circle_rounded,
    'cancelled' => Icons.cancel_rounded,
    'refunded' => Icons.undo_rounded,
    _ => Icons.circle,
  };

  static const statuses = ['new', 'processing', 'on_hold', 'shipped', 'completed', 'cancelled', 'refunded'];

  static String countryFlag(String? code) {
    if (code == null || code.length != 2) return '🌐';
    return String.fromCharCodes(code.toUpperCase().codeUnits.map((c) => 0x1F1E6 + c - 65));
  }
}
