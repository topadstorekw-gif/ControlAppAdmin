# ملاحظات تطبيق إدارة المتجر (Topad Admin)

- المالك لا يبرمج: الرد بالعربي وبخطوات بسيطة، commit + push بعد كل ميزة.
- الخادم (Laravel) في مستودع `topadstorekw-gif/matjari`. واجهات التطبيق تحت `/api/mobile/admin/*`، وهي نفس واجهات لوحة الويب
  (`routes/admin.php`) بتوكن Bearer. التفاصيل في CLAUDE.md داخل مستودع matjari.
- الوصف الكامل للتطبيق وبنيته في README.md.

## ما نُفِّذ (ديسمبر 2026)
- فاتورة PDF (طباعة AirPrint + مشاركة) عبر `ApiClient.getBytes`، و`invoice_warnings`، ونوع السجل `invoice`، ومفتاح `customer_invoice`.
- شاشة الكوبونات والعروض، صفحة البايو، SEO و Google Shopping، الأقسام، العلامات، الصفحات والفوتر وبانر الرئيسية.
- ثيم بألوان المتجر (`lib/core/theme.dart`)، خطوط مضمّنة (Cairo / IBM Plex Sans Arabic / Almarai) يختارها المستخدم من «المظهر»، ووضع داكن، وحركات.

- الشحن ورقم التتبع (`lib/screens/shipment.dart`: بطاقة في الطلب + PUT orders/{id}/shipment، و shipment مع تغيير الحالة إلى shipped)،
  تنبيه خارج أوقات التوصيل (الإعدادات ← الشحن، `delivery_hours` ضمن PUT admin/settings)، سلايدر الرئيسية (`catalog/slider_screen.dart`، GET/PUT admin/slider).
- واتساب والرسائل كاملة (`settings/whatsapp_screen.dart`، GET/PUT admin/notifications + evolution status/connect/logout + test-whatsapp)،
  وشاشة مستقلة لأوقات التوصيل (`settings/delivery_hours_screen.dart`) في قائمة الإعدادات ورابط لها من الشحن.

## غير موجود في التطبيق (لوحة الويب فقط)
مكتبة الوسائط ورفع الصور (ومنها إضافة شرائح جديدة للسلايدر)، أقسام الصفحة الرئيسية، محتوى الصفحات (المحرر).

## مرجع واجهات الخادم للميزات الأخيرة

### أوقات عمل التوصيل (نُفِّذ)
`GET/PUT /api/mobile/admin/settings` فيها حقل جديد `delivery_hours`: `{enabled, from:"23:00", to:"14:00" (بتوقيت الكويت، قد تعبر منتصف الليل),
message (يدعم {from} و{to}), countries:["KW"] (فارغة = الكل), show_cart, show_checkout}`. الحقل اختياري في PUT، فالتطبيق الحالي لا يتأثر.
يظهر تنبيه أعلى السلة والدفع في المتجر خلال هذه الفترة فقط. أضف بطاقة في إعدادات الشحن مثل لوحة الويب (#dhCard).

### سلايدر الصفحة الرئيسية (نُفِّذ)
`GET /api/mobile/admin/slider` ← `{slider:{enabled, autoplay, interval, slides:[…]}, sizes, max, categories, brands, products}`، و `PUT admin/slider` بنفس شكل slider
(كل شريحة: active, alt, image.desktop.url مطلوبة + tablet/mobile اختيارية من مكتبة الوسائط، link_type none|category|product|brand|url, link_id, link_url, new_tab)،
و `GET admin/slider/products?q=` للبحث. الحفظ للمالك والمدير. مثل لوحة الويب: public/js/dashboard-slider.js.

### الشحن ورقم التتبع (نُفِّذ)
- GET admin/orders/{id} فيه `order.shipment` (نفس شكل تطبيق العملاء + tracking_url_manual) و `order.carriers` [{code, name, auto_url, url}].
- PUT admin/orders/{id}/shipment `{shipment: {carrier, name? (مطلوب لـ other), number? (مطلوب لغير courier إلا مع url), url?} | null, notify?}`.
- POST admin/orders/{id}/status يقبل `shipment` بنفس الشكل عند status=shipped. أخطاء التحقق في error.fields (shipment.number ...).
