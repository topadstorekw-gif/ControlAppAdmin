# ملاحظات تطبيق إدارة المتجر (Topad Admin)

- المالك لا يبرمج: الرد بالعربي وبخطوات بسيطة، commit + push بعد كل ميزة.
- الخادم (Laravel) في مستودع `topadstorekw-gif/matjari`. واجهات التطبيق تحت `/api/mobile/admin/*`، وهي نفس واجهات لوحة الويب
  (`routes/admin.php`) بتوكن Bearer. التفاصيل في CLAUDE.md داخل مستودع matjari.
- الوصف الكامل للتطبيق وبنيته في README.md.

## ما نُفِّذ (ديسمبر 2026)
- فاتورة PDF (طباعة AirPrint + مشاركة) عبر `ApiClient.getBytes`، و`invoice_warnings`، ونوع السجل `invoice`، ومفتاح `customer_invoice`.
- شاشة الكوبونات والعروض، صفحة البايو، SEO و Google Shopping، الأقسام، العلامات، الصفحات والفوتر وبانر الرئيسية.
- ثيم بألوان المتجر (`lib/core/theme.dart`)، خطوط مضمّنة (Cairo / IBM Plex Sans Arabic / Almarai) يختارها المستخدم من «المظهر»، ووضع داكن، وحركات.

## غير موجود في التطبيق (لوحة الويب فقط)
مكتبة الوسائط ورفع الصور، أقسام الصفحة الرئيسية، محتوى الصفحات (المحرر).
