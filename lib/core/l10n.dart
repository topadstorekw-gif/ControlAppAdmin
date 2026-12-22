import 'package:material_ui/material_ui.dart';

/// نصوص التطبيق بالعربية والإنجليزية (نفس لغتي المتجر)
class L10n {
  L10n(this.locale);

  final Locale locale;

  bool get isAr => locale.languageCode == 'ar';

  static L10n of(BuildContext context) => Localizations.of<L10n>(context, L10n) ?? L10n(const Locale('ar'));

  static const supported = [Locale('ar'), Locale('en')];

  static const LocalizationsDelegate<L10n> delegate = _L10nDelegate();

  String t(String key) {
    final v = _strings[key];
    if (v == null) return key;
    return isAr ? v[0] : v[1];
  }

  String status(String s) => isAr ? (_status[s]?[0] ?? s) : (_status[s]?[1] ?? s);

  static const _status = {
    'new': ['تم الطلب', 'New'],
    'processing': ['جاري التجهيز', 'Processing'],
    'on_hold': ['معلّق', 'On hold'],
    'shipped': ['تم الشحن', 'Shipped'],
    'completed': ['مكتمل', 'Completed'],
    'cancelled': ['ملغي', 'Cancelled'],
    'refunded': ['مسترجع', 'Refunded'],
    'pending': ['بانتظار الدفع', 'Pending'],
    'paid': ['مدفوع', 'Paid'],
    'failed': ['فشل', 'Failed'],
  };

  static const _strings = <String, List<String>>{
    'app_name': ['إدارة توب اد ستور', 'TopadStore Admin'],
    'store_url': ['رابط المتجر', 'Store URL'],
    'gate': ['رابط الدخول السري (إن وُجد)', 'Secret login path (if any)'],
    'gate_hint': ['اتركه فارغاً إن كان الدخول من /admin', 'Leave empty if you sign in at /admin'],
    'login': ['اسم المستخدم أو البريد', 'Username or email'],
    'password': ['كلمة المرور', 'Password'],
    'sign_in': ['تسجيل الدخول', 'Sign in'],
    'sign_out': ['تسجيل الخروج', 'Sign out'],
    'sign_out_q': ['تسجيل الخروج من هذا الجهاز؟', 'Sign out from this device?'],
    'verify_title': ['رمز التحقق', 'Verification code'],
    'verify_body': ['أرسلنا رمزاً من 6 أرقام إلى بريدك', 'We sent a 6-digit code to'],
    'verify': ['تأكيد', 'Verify'],
    'resend': ['إعادة إرسال الرمز', 'Resend code'],
    'code_sent': ['تم إرسال رمز جديد.', 'A new code was sent.'],
    'secure_note': ['اتصال آمن HTTPS · بيانات الدخول محفوظة في Keychain', 'Secure HTTPS · credentials stored in Keychain'],
    'dashboard': ['الرئيسية', 'Dashboard'],
    'orders': ['الطلبات', 'Orders'],
    'products': ['المنتجات', 'Products'],
    'customers': ['العملاء', 'Customers'],
    'more': ['المزيد', 'More'],
    'reviews': ['التقييمات', 'Reviews'],
    'sales': ['المبيعات', 'Sales'],
    'avg_order': ['متوسط الطلب', 'Avg. order'],
    'new_customers': ['عملاء جدد', 'New customers'],
    'today': ['اليوم', 'Today'],
    'days': ['يوم', 'days'],
    'vs_prev': ['مقارنة بالفترة السابقة', 'vs previous period'],
    'latest_orders': ['آخر الطلبات', 'Latest orders'],
    'top_products': ['الأكثر مبيعاً', 'Top products'],
    'low_stock': ['مخزون منخفض', 'Low stock'],
    'out_of_stock': ['نفد', 'Out of stock'],
    'new_orders': ['طلبات جديدة', 'New orders'],
    'pending_reviews': ['تقييمات بانتظار الموافقة', 'Pending reviews'],
    'store_open': ['المتجر مفتوح', 'Store is open'],
    'store_closed': ['المتجر مغلق (صيانة)', 'Store closed (maintenance)'],
    'purchase_off': ['الشراء متوقف', 'Purchasing paused'],
    'store_status': ['حالة المتجر', 'Store status'],
    'site_enabled': ['فتح المتجر للزوار', 'Open store to visitors'],
    'site_enabled_sub': ['عند الإغلاق يظهر للزوار وضع الصيانة', 'When closed, visitors see the maintenance page'],
    'site_message': ['رسالة الصيانة', 'Maintenance message'],
    'purchase_enabled': ['السماح بالشراء', 'Allow purchasing'],
    'purchase_enabled_sub': ['إيقاف الشراء مع إبقاء المتجر للتصفح', 'Pause checkout but keep browsing'],
    'purchase_message': ['رسالة إيقاف الشراء', 'Purchase paused message'],
    'search': ['بحث', 'Search'],
    'search_orders': ['رقم الطلب، الاسم، الجوال، البريد', 'Order #, name, phone, email'],
    'search_products': ['اسم المنتج أو SKU', 'Product name or SKU'],
    'search_customers': ['الاسم، البريد، الجوال', 'Name, email, phone'],
    'all': ['الكل', 'All'],
    'retry': ['إعادة المحاولة', 'Retry'],
    'save': ['حفظ', 'Save'],
    'cancel': ['إلغاء', 'Cancel'],
    'delete': ['حذف', 'Delete'],
    'confirm': ['تأكيد', 'Confirm'],
    'close': ['إغلاق', 'Close'],
    'edit': ['تعديل', 'Edit'],
    'empty': ['لا توجد بيانات', 'Nothing here yet'],
    'no_results': ['لا توجد نتائج', 'No results'],
    'order': ['الطلب', 'Order'],
    'items': ['المنتجات', 'Items'],
    'customer': ['العميل', 'Customer'],
    'address': ['العنوان', 'Address'],
    'subtotal': ['المجموع', 'Subtotal'],
    'discount': ['الخصم', 'Discount'],
    'shipping_fee': ['التوصيل', 'Shipping'],
    'total': ['الإجمالي', 'Total'],
    'payment': ['الدفع', 'Payment'],
    'timeline': ['سجل الحالات', 'Status history'],
    'change_status': ['تغيير الحالة', 'Change status'],
    'new_status': ['الحالة الجديدة', 'New status'],
    'note_customer': ['رسالة للعميل (اختياري)', 'Message to customer (optional)'],
    'notify_customer': ['إشعار العميل (بريد / واتساب / التطبيق)', 'Notify customer (email / WhatsApp / app)'],
    'resend_email': ['إعادة إرسال الفاتورة للعميل', 'Resend invoice to customer'],
    'call': ['اتصال', 'Call'],
    'whatsapp': ['واتساب', 'WhatsApp'],
    'email': ['البريد', 'Email'],
    'admin_notes': ['ملاحظات الإدارة', 'Admin notes'],
    'customer_notes': ['ملاحظات العميل', 'Customer notes'],
    'delete_order_q': ['حذف الطلب نهائياً؟ ستُرجع الكميات للمخزون.', 'Delete this order? Quantities return to stock.'],
    'open_invoice': ['عرض الفاتورة', 'View invoice'],
    'stock': ['المخزون', 'Stock'],
    'add_stock': ['إضافة كمية', 'Add stock'],
    'subtract_stock': ['خصم كمية', 'Remove stock'],
    'set_stock': ['تحديد الكمية', 'Set quantity'],
    'quantity': ['الكمية', 'Quantity'],
    'low_threshold': ['حد التنبيه', 'Low-stock alert at'],
    'update_stock': ['تحديث المخزون', 'Update stock'],
    'visible': ['ظاهر', 'Visible'],
    'hidden': ['مخفي', 'Hidden'],
    'featured': ['مميز', 'Featured'],
    'price': ['السعر', 'Price'],
    'sale_price': ['سعر الخصم', 'Sale price'],
    'name_ar': ['الاسم بالعربي', 'Arabic name'],
    'name_en': ['الاسم بالإنجليزي', 'English name'],
    'short_desc': ['وصف مختصر', 'Short description'],
    'weight': ['الوزن (كجم)', 'Weight (kg)'],
    'sku': ['SKU', 'SKU'],
    'show_in_store': ['ظاهر في المتجر', 'Visible in store'],
    'product_details': ['تفاصيل المنتج', 'Product details'],
    'open_in_store': ['فتح في المتجر', 'Open in store'],
    'duplicate': ['نسخ المنتج', 'Duplicate'],
    'delete_product_q': ['حذف المنتج نهائياً؟', 'Delete this product permanently?'],
    'orders_count': ['طلبات', 'orders'],
    'spent': ['إجمالي المشتريات', 'Total spent'],
    'active': ['مفعّل', 'Active'],
    'unverified': ['غير مفعّل', 'Unverified'],
    'blocked': ['معطّل', 'Blocked'],
    'activate': ['تفعيل الحساب', 'Activate account'],
    'block': ['تعطيل الحساب', 'Block account'],
    'unblock': ['إعادة التفعيل', 'Unblock'],
    'resend_verify': ['إعادة إرسال رابط التفعيل', 'Resend verification'],
    'send_reset': ['إرسال رابط استعادة كلمة المرور', 'Send password reset'],
    'joined': ['تاريخ التسجيل', 'Joined'],
    'pending': ['بانتظار الموافقة', 'Pending'],
    'approved': ['منشور', 'Approved'],
    'rejected': ['مرفوض', 'Rejected'],
    'approve': ['نشر', 'Approve'],
    'reject': ['رفض', 'Reject'],
    'reply': ['رد المتجر', 'Store reply'],
    'reject_reason': ['سبب الرفض (اختياري)', 'Reason (optional)'],
    'store_settings': ['إعدادات المتجر', 'Store settings'],
    'shipping': ['الشحن والتوصيل', 'Shipping'],
    'payments': ['وسائل الدفع', 'Payments'],
    'mail': ['البريد الإلكتروني', 'Email (SMTP)'],
    'security': ['الأمان', 'Security'],
    'notifications': ['الإشعارات', 'Notifications'],
    'customer_push': ['إرسال إشعار للعملاء', 'Notify customers'],
    'activity': ['النشاط المباشر', 'Live activity'],
    'activity_log': ['سجل النشاط', 'Activity log'],
    'ip_blocks': ['حظر عناوين IP', 'Blocked IPs'],
    'returns': ['الإرجاع والاستبدال', 'Returns & exchanges'],
    'media_library': ['مكتبة الصور', 'Media library'],
    'backups': ['النسخ الاحتياطي', 'Backups'],
    'system': ['تحديث النظام', 'System update'],
    'language': ['اللغة', 'Language'],
    'management': ['الإدارة', 'Management'],
    'settings': ['الإعدادات', 'Settings'],
    'marketing': ['التسويق', 'Marketing'],
    'catalog': ['المتجر والمحتوى', 'Catalog & content'],
    'appearance': ['المظهر', 'Appearance'],
    'coupons': ['الكوبونات والعروض', 'Coupons & offers'],
    'bio_page': ['صفحة Bio (روابط إنستغرام)', 'Bio link page'],
    'seo': ['SEO وتسوق جوجل', 'SEO & Google Shopping'],
    'categories': ['الأقسام', 'Categories'],
    'brands': ['العلامات التجارية', 'Brands'],
    'pages_footer': ['الصفحات والفوتر', 'Pages & footer'],
    'pos': ['نقطة البيع', 'Point of sale'],
    'pos_shop': ['المحل', 'Shop'],
    'pos_sell': ['بيع جديد', 'New sale'],
    'pos_sales': ['فواتير المحل', 'Shop invoices'],
    'pos_customers': ['عملاء المحل والآجل', 'Shop customers & credit'],
    'home_slider': ['سلايدر الرئيسية', 'Home slider'],
    'delivery_hours': ['أوقات التوصيل', 'Delivery hours'],
    'whatsapp_settings': ['واتساب والرسائل', 'WhatsApp & messages'],
    'hero_banner': ['البنر الرئيسي', 'Hero banner'],
    'font': ['الخط', 'Font'],
    'theme_mode': ['الوضع', 'Mode'],
    'light': ['فاتح', 'Light'],
    'dark': ['داكن', 'Dark'],
    'auto': ['تلقائي', 'Auto'],
    'print_invoice': ['طباعة الفاتورة', 'Print invoice'],
    'share_invoice': ['مشاركة الفاتورة PDF', 'Share invoice PDF'],
    'invoice_failed': ['تعذّر إنشاء الفاتورة', 'Could not create the invoice'],
    'account': ['الحساب', 'Account'],
    'no_permission': ['ليست لديك صلاحية لهذا القسم.', 'You do not have access to this section.'],
    'read_only': ['عرض فقط حسب صلاحيتك', 'View only (your role)'],
    'saved': ['تم الحفظ', 'Saved'],
    'push_title': ['إشعارات الآيفون', 'iPhone notifications'],
    'push_events': ['أرسل لي إشعاراً عند', 'Notify me about'],
    'ev_order_new': ['وصول طلب جديد', 'New order'],
    'ev_order_status': ['تغيير حالة طلب', 'Order status change'],
    'ev_order_updated': ['تعديل طلب', 'Order updated'],
    'ev_low_stock': ['تنبيهات المخزون', 'Stock alerts'],
    'ev_review_new': ['تقييم جديد', 'New review'],
    'ev_pos_sale': ['بيعة في المحل', 'Shop sale'],
    'ev_pos_alert': ['تنبيهات المحل (خصم كبير، بيع بأقل من التكلفة…)', 'Shop alerts'],
    'push_test': ['إرسال إشعار تجريبي', 'Send test notification'],
    'push_enable': ['السماح بالإشعارات', 'Allow notifications'],
    'push_denied': ['الإشعارات غير مسموحة. فعّلها من إعدادات الآيفون ← الإشعارات.', 'Notifications are off. Enable them in iPhone Settings → Notifications.'],
    'push_registered': ['هذا الجهاز مسجّل لاستقبال الإشعارات', 'This device is registered for notifications'],
    'push_not_registered': ['الجهاز غير مسجّل بعد', 'Device not registered yet'],
    'apns_server': ['مفتاح APNs على السيرفر (المالك)', 'Server APNs key (owner)'],
    'refresh': ['تحديث', 'Refresh'],
    'view_all': ['عرض الكل', 'View all'],
    'role_owner': ['المالك', 'Owner'],
    'role_manager': ['مدير', 'Manager'],
    'role_staff': ['موظف', 'Staff'],
  };
}

class _L10nDelegate extends LocalizationsDelegate<L10n> {
  const _L10nDelegate();

  @override
  bool isSupported(Locale locale) => ['ar', 'en'].contains(locale.languageCode);

  @override
  Future<L10n> load(Locale locale) async => L10n(locale);

  @override
  bool shouldReload(_L10nDelegate old) => false;
}

extension L10nX on BuildContext {
  L10n get l => L10n.of(this);
  String tr(String key) => L10n.of(this).t(key);
}
