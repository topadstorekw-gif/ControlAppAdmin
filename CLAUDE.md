# ملاحظات تطبيق إدارة المتجر (Topad Admin)

- المالك لا يبرمج: الرد بالعربي وبخطوات بسيطة، commit + push بعد كل ميزة.
- الخادم (Laravel) في مستودع `topadstorekw-gif/matjari`. واجهات التطبيق تحت `/api/mobile/admin/*`، وهي نفس واجهات لوحة الويب
  (`routes/admin.php`) بتوكن Bearer. التفاصيل في CLAUDE.md داخل مستودع matjari.
- الوصف الكامل للتطبيق وبنيته في README.md.

## مهام مطلوبة (لم تُنفَّذ بعد)

### 1. فاتورة PDF في صفحة الطلب (الخادم جاهز ومختبَر — ديسمبر 2026)
لوحة الويب صار فيها «🖨️ طباعة الفاتورة» و«تحميل PDF». المطلوب نفس الشيء في التطبيق:

- **الواجهة:** `GET /api/mobile/admin/orders/{id}/invoice.pdf` بتوكن Bearer نفسه (أي دور: مالك/مدير/موظف).
  - يرجع `application/pdf` (ملف A4 عربي، فيه الشعار وصور المنتجات والمجموع).
  - `?download=1` يغيّر `Content-Disposition` إلى attachment فقط، والمحتوى نفسه.
  - اسم الملف: `invoice-{رقم الطلب}.pdf`.
  - عند الخطأ يرجع 500 بصفحة HTML عربية فيها سبب المشكلة (مثل إضافة PHP ناقصة). اعرض للمستخدم «تعذّر إنشاء الفاتورة» مع النص إن أمكن.
- **في التطبيق** (`lib/screens/orders_screen.dart` — قائمة الطلب حالياً فيها `invoice` تفتح `view_url` في المتصفح):
  - أضف «طباعة الفاتورة» و«مشاركة الفاتورة PDF».
  - حمّل الملف بالتوكن (لا تفتح الرابط في Safari لأنه يحتاج التوكن)، احفظه مؤقتاً، ثم:
    - طباعة: حزمة `printing` (`Printing.layoutPdf(onLayout: (_) => bytes)`) — تفتح شاشة طباعة iOS (AirPrint) مباشرة.
    - مشاركة: `share_plus` (`Share.shareXFiles([XFile(path, mimeType: 'application/pdf')])`) — واتساب، بريد، حفظ في الملفات.
  - `api_client.dart` يرجع JSON فقط حالياً؛ أضف دالة `getBytes(path)` ترجع `Uint8List` بنفس رأس Authorization ورسائل الأخطاء العربية.
- استجابة `GET /api/mobile/admin/orders/{id}` فيها حقل جديد `invoice_warnings` (قائمة نصوص). إذا لم تكن فارغة اعرضها كتنبيه صغير
  تحت أزرار الفاتورة، مثل: صور المنتجات لا تظهر لأن السيرفر بدون دعم WebP.

### 2. سجل الطلب
سجل الإشعارات في تفاصيل الطلب (`order.whatsapp`) صار فيه نوع جديد `kind: "invoice"` = إرسال الفاتورة PDF على واتساب للعميل.
اعرضه باسم «الفاتورة PDF» مثل لوحة الويب.

### 3. (اختياري) إعدادات الإشعارات
في `notifications` خيار جديد `customer_invoice` (true/false): إرسال الفاتورة PDF على واتساب بعد رسالة تأكيد الطلب.
يعمل مع Evolution و UltraMsg فقط (لا يعمل مع Meta). أضفه كمفتاح في شاشة إعدادات الإشعارات تحت «تأكيد الطلب».
الخادم يقبل الحقل اختيارياً، فالتطبيق القديم لا يتأثر.

### 4. شاشة «الكوبونات والعروض» (الخادم جاهز ومختبَر — ديسمبر 2026)
مثل لوحة الويب (public/js/dashboard-coupons.js في مستودع المتجر). كل المسارات تحت `/api/mobile/admin/` بنفس التوكن.
العرض لكل الأدوار؛ الإنشاء والتعديل والحذف والإعدادات للمالك والمدير فقط (staff ← 403: أخفِ الأزرار).
- `GET coupons` ← `{coupons:[…], settings:{codes_enabled, offers_enabled}, countries:[{code,name}], categories:[{id,name_ar,parent_id}], brands:[{id,name_ar,name}]}`.
  كل كوبون: `id, code, title, note, is_auto, type (percent|fixed|free_shipping), value, max_discount, free_shipping, min_order, min_items,
  applies_to (all|products|categories|brands), target_ids[], exclude_ids[], exclude_sale, countries[], customer_scope (all|registered|new),
  usage_limit, per_customer_limit, used_count, starts_at, ends_at (ISO), is_active, state (active|scheduled|expired|used_up|off), label (نص جاهز مثل «خصم 10%»),
  stats:{orders, discount, sales}`.
- `GET coupons/products?q=نص` (أول 20) أو `?ids=1,2` ← `{products:[{id,name,sku,price,image}]}` لاختيار المنتجات.
- `POST coupons` (201) و `PUT coupons/{id}`: نفس الحقول أعلاه. `is_auto: true` = عرض تلقائي بدون كود (الكود يتولد تلقائياً، و title مطلوب).
  التواريخ تُرسل بتوقيت الكويت بصيغة `2026-12-31T23:59`. الأخطاء 422 بـ `error.message` و `error.fields`.
- `PATCH coupons/{id}/active {active: bool}`، `DELETE coupons/{id}`، `PUT coupons/settings {codes_enabled, offers_enabled}`.
- الشاشة المقترحة: مفتاحان أعلى الصفحة (خانة الكود في السلة / العروض التلقائية)، تبويبات الحالة، قائمة الكوبونات مع الاستخدام والمبيعات،
  ومفتاح تفعيل سريع، ونموذج بأقسام: الكود والاسم، الخصم، على ماذا يُطبّق (بحث منتجات / أقسام / علامات)، الاستثناءات، الشروط (الدول، العملاء، أقل مبلغ/قطع)،
  الاستخدام والمدة، ملاحظة داخلية. ضعها في القائمة تحت «التسويق».
