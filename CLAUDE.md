# ملاحظات تطبيق إدارة المتجر (Topad Admin)

- المالك لا يبرمج: الرد بالعربي وبخطوات بسيطة، commit + push بعد كل ميزة.
- الخادم (Laravel) في مستودع `topadstorekw-gif/matjari`. واجهات التطبيق تحت `/api/mobile/admin/*`، وهي نفس واجهات لوحة الويب
  (`routes/admin.php`) بتوكن Bearer. التفاصيل في CLAUDE.md داخل مستودع matjari.
- الوصف الكامل للتطبيق وبنيته في README.md.

## ابدأ من هنا (24 ديسمبر 2026)
- **اقرأ أيضاً «ابدأ من هنا» في CLAUDE.md بمستودع matjari:** طريقة التعامل مع المالك وذوقه وما لا يُلمس والمعلّق.
- **`docs/UPDATES.md` = سجل آخر التحديثات والمشاكل وأسبابها وإصلاحاتها.** راجعه قبل تعديل أي جزء مذكور فيه، وأضف مدخلاً فيه مع كل تحديث أو إصلاح.
- الحالة: البناء 117 (run 52817388356، 30 ديسمبر، خيارات المنتج) على TestFlight وحالته VALID، والكود كله مرفوع. قبله 116.
- **قبل أبريل 2027:** أبل تطلب البناء بـ Xcode 27 (iOS 27 SDK) لأي رفع جديد (تنبيه ITMS-90725 على 117 المبني بـ 26.5). ios.yml يختار Xcode_2[6-9] الأحدث، فيلزم runner فيه Xcode 27.
- كل رسالة commit فيها `[skip ci]`، والبناء فقط بطلب (ios.yml يرفع إلى TestFlight بنفسه).

## قواعد المالك (اقرأها أول كل محادثة)
- الريبو الجديد `topadstorekw-gif/FenesiPosAppAdmin` نسخة كاملة من `ControlAppAdmin` (16 ديسمبر 2026). الخادم `topadstorekw-gif/matjari` للقراءة فقط
  (جلسة أخرى تحدّثه): `git pull` فيه لمعرفة الواجهات الجديدة.
- commit + push بعد كل ميزة، ورسالة الـ commit فيها `[skip ci]` (حتى لا يُبنى IPA بدون طلب).
- **أي إصلاح أو تعديل لم يطلبه المالك: اعرضه عليه أولاً وانتظر موافقته** (لا تعدّل من نفسك).
- «ضيفها انك تسويها بشكل تلقائي في اي تحديث قادم اطلبه منك انك تعتمده سواء في تطبيق الادارة اذا يحتاج او لا او في المتجر» (2 يناير 2027): مع كل تحديث يطلبه راجع ما يرتبط به في المتجر وهذا التطبيق وكمّل الناقص ضمن نفس التحديث بدون سؤال (استثناء من السطر السابق)، وقل له ماذا أُكمل. ليس إذناً بميزة جديدة ولا بالبناء أو الرفع.
- **«دايما نبهني» (قاعدة أساسية، 18 ديسمبر):** إذا طلب المالك شيئاً قد يضر البيانات أو يخرب التقارير/الأرباح/المخزون (حذف، حظر، مسح، تغيير حسابات)،
  نبّهه واشرح السبب والأثر بكلام بسيط قبل التنفيذ، ونفّذ فقط بعد موافقته.
- لا تحذف ميزات أو إصلاحات سابقة، ولا تُرجع شيئاً من قائمة «محذوف بطلب المالك».
- الأمان: لا كلمات مرور ولا مفاتيح سرية ولا .env في git، لا خدمات خارجية، ولا تذكر بريد/بيانات المالك في أي خدمة خارجية.
- IPA فقط عند الطلب، و**نسخة واحدة فقط (22 ديسمبر):** تشغيل واحد لـ `gh workflow run ios.yml -R <الريبو> --ref main -f runner=macos-26-intel` (الأسرع حالياً؛ macos-15-intel ما كان يلقى جهاز 22 ديسمبر)، بدون 3 أجهزة وبدون إعادة تلقائية.
  إذا فشل: توقف وأخبر المالك. الملف من releases (`TopadAdmin-unsigned.ipa`). ملف zip فقط عند الطلب.
- **TestFlight (21 ديسمبر):** كل تشغيل لـ ios.yml يرفع أيضاً إلى TestFlight (خطوة «TestFlight (automatic signing)»، continue-on-error) إذا وُجدت Secrets:
  `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8` (نص ملف .p8، مفتاح App Store Connect API بصلاحية Admin و Full Access) و `APPLE_TEAM_ID`. بدون ماك وبدون شهادة:
  أرشيف بدون توقيع ← توقيع محلي «-» بـ Runner.entitlements (aps-environment) ← exportArchive (app-store-connect، automatic، cloud signing بالمفتاح) ← فحص aps-environment ← altool.
  Apple تقبل فقط Xcode 26+ (الخطوة تختار أحدث /Applications/Xcode_2[6-9]*؛ macos-15-intel فيه Xcode 26.3؛ من أبريل 2027 لازم Xcode 27).
  لا تُلغِ باقي التشغيلات قبل ما تتأكد من «UPLOAD SUCCEEDED» في سجل الخطوة (أجهزة arm64 أحياناً ما تتوفر وتُلغى). أول نسخة مرفوعة: 1.0.0 (95).
- قبل الـ push: `dart format -l 200 lib test` و `flutter analyze` نظيف و `flutter test` كله ناجح.

## ما نُفِّذ (ديسمبر 2026)
- فاتورة PDF (طباعة AirPrint + مشاركة) عبر `ApiClient.getBytes`، و`invoice_warnings`، ونوع السجل `invoice`، ومفتاح `customer_invoice`.
- شاشة الكوبونات والعروض، صفحة البايو، SEO و Google Shopping، الأقسام، العلامات، الصفحات والفوتر وبانر الرئيسية.
- ثيم بألوان المتجر (`lib/core/theme.dart`)، خطوط مضمّنة (Cairo / IBM Plex Sans Arabic / Almarai) يختارها المستخدم من «المظهر»، ووضع داكن، وحركات.

- الشحن ورقم التتبع (`lib/screens/shipment.dart`: بطاقة في الطلب + PUT orders/{id}/shipment، و shipment مع تغيير الحالة إلى shipped)،
  تنبيه خارج أوقات التوصيل (الإعدادات ← الشحن، `delivery_hours` ضمن PUT admin/settings)، سلايدر الرئيسية (`catalog/slider_screen.dart`، GET/PUT admin/slider).
- واتساب والرسائل كاملة (`settings/whatsapp_screen.dart`، GET/PUT admin/notifications + evolution status/connect/logout + test-whatsapp)،
  وشاشة مستقلة لأوقات التوصيل (`settings/delivery_hours_screen.dart`) في قائمة الإعدادات ورابط لها من الشحن.
- **نقطة البيع كاملة** (`lib/screens/pos/`، واجهات `admin/systempos/*` — المرجع `docs/POS_API.md` في مستودع matjari):
  `pos_core.dart` (Pos.get/post…: 423 `pin_required` ← نافذة PIN ثم `X-POS-User` في `ApiClient.extraHeaders`؛ 503 `systempos_not_ready` ← «تحديث الآن»)،
  `pos_hub_screen.dart` (الصفحة الرئيسية للمحل + `PosDashCard` في الرئيسية للمالك والمدير)، `sell_screen.dart` (Cart، الدفع: shop/cod × مدفوع/غير مدفوع،
  `unpaid`/`cod`، below_cost ← override للمشرف، المعلّقة)، `sales_screen.dart`، `pos_customers_screen.dart`، `purchases_screen.dart` (الموردين + المشتريات)،
  `expenses_screen.dart`، `reports_screen.dart`، `stock_screen.dart`، `pos_settings_screen.dart` (الإعدادات، الكاشيرية، النشاط، البحث). نصوص نقطة البيع عربية فقط.
  في القائمة: المزيد ← «المحل». + التحرير السريع للمنتج (PATCH admin/products/{id}/quick مع SKU) من أيقونة القلم في قائمة المنتجات.
  **محذوف بطلب المالك ولا يُضاف:** الصيانة، الاستلام والتوصيل (عدا «توصيل مع مندوب» عند الاستلام — أعاده المالك)، المناديب كشاشة، الوردية والدرج، صفحة الحسابات، تقرير Z، ملصقات الرف، الجملة، عروض الأسعار،
  الحجز والعربون، الشحنات القادمة، اقتراح الطلب، الجرد، سعر محل منفصل. كل فاتورة `kind=sale`.
  قارئ الباركود بالكاميرا: `scan_screen.dart` (`scanCode()`، mobile_scanner = Apple Vision على iOS) مستخدم في حوار SKU بمحرر الشراء، SKU المنتج، الأجهزة المستعملة، وبحث شاشة البيع؛ القارئ البلوتوث يعمل في خانة البحث.

- **ديسمبر 2026 (طلبات المالك):** الرئيسية: مبيعات/طلبات اليوم = المتجر + المحل (من `admin/systempos/reports/today` ‏today.pos إذا لم يجمعها الخادم)، وزر «بيع جديد» مكان
  حالة المتجر (حالة المتجر في المزيد). الطلبات: `with_pos=1` (فواتير المحل `kind=pos` تفتح SaleDetailScreen)، فلتر المصدر store/android/ios/pos، وفلتر الدفع
  مدفوعة/غير مدفوعة (`pay=paid|due` يُرسل للخادم ويُفلتر أيضاً في التطبيق لأن الخادم الحالي لا يدعمه). نقطة البيع: المنتج النافد لا يُضاف ولا تزيد الكمية عن المخزون،
  اختيار 80mm/A4 (`?paper=` للـ PDF و`paper` في `sales/{id}/whatsapp`) عند الطباعة/المشاركة/واتساب و«تم البيع»، صفحة الفاتورة بتصميم جديد،
  حقل الجوال برمز الدولة (`PhoneInput` في pos_core، الرقم الدولي بدون +)، والفاتورة غير المدفوعة تتطلب اختيار عميل (حتى تظهر في «عليهم آجل»)
  + بطاقة «فواتير مستحقة بدون عميل» (`no_customer_due`).
- بعد التحصيل (فاتورة صارت مدفوعة، أو تحصيل آجل العميل): `paidThanksSheet` في pos_core — رسالة «تم الدفع، شكراً لك» قابلة للتعديل تُفتح في واتساب (wa.me)
  مع رابط الفاتورة (receipt_url، و`?paper=a4`) أو بدونها (الخادم لا يقبل نصاً مخصصاً في sales/{id}/whatsapp). صفحة عميل المحل: قسم «الفواتير» بفلتر
  الكل/غير مدفوعة/مدفوعة ومجموع كل منها، وبطاقة لكل فاتورة بلون حالتها.
  (ملاحظة: جلسة أخرى أضافت في الخادم sales/{id}/thanks و customers/{id}/thanks — يمكن لاحقاً استخدامها للإرسال التلقائي بدل wa.me.)
- الطلبات: زر «طلب جديد» يفتح شاشة البيع (SellScreen) بدل OrderEditScreen.
- الرئيسية: `PosDashCard(data, today, storeDue)` مربعان: «مبيعات اليوم» = المتجر + المحل (today.sales المجمّعة) ← `OrdersScreen(todayOnly: true)`
  (فلترة اليوم بتوقيت الكويت في التطبيق، الخادم يحفظ UTC ولا يدعم فلتر التاريخ)، و«المستحق» = آجل المحل (receivables) + طلبات المتجر غير المدفوعة
  (`_storeDue` في dashboard_screen: آخر 8 صفحات من admin/orders بالتوازي، `OrdersScreen.isDue`؛ لا يوجد رقم جاهز من الخادم) ← `OrdersScreen(initialPay: 'due')`.
  زر «بيع جديد» في الأعلى بدون نص فرعي.
- الرئيسية: بطاقة «إدارة المحل» (`PosShortcuts` في pos_hub_screen، شبكة 4 أعمدة بنفس مربعات نقطة البيع + المستعمل، للمالك والمدير) تحت PosDashCard.
- الرئيسية: مربعا «طلبات جديدة» و«تقييمات بانتظار الموافقة» يأخذان الأرقام الحية من SyncState (كل دقيقة) بدل رقم وقت الفتح، والرجوع يحدّث الرئيسية.
  «طلبات جديدة» = طلبات المتجر بانتظار التجهيز: جديد + قيد التجهيز + معلّق (counts من admin/orders الصفحة 1 في `_storeDue` + sync new/processing_orders)
  لأن طلبات الدفع عند الاستلام قد تبدأ «قيد التجهيز» (إعداد cod.order_status) فكان المربع 0. يفتح `OrdersScreen(initialStatus: OrdersScreen.open)`:
  فلتر «بانتظار التجهيز» يُفلتر في التطبيق (الخادم يقبل حالة واحدة).
- الرئيسية: حُذفت بطاقة قائمة «مخزون منخفض» (بطلب المالك، الرقم موجود في المربعات أعلى الصفحة).
- تحرير المنتج: حقل «تكلفة الشراء» (`cost` في POST admin/products/{id}، للمالك والمدير فقط؛ فارغ = يمسح) + الربح للقطعة ونسبته تحت الحقل.

- فحص شامل (ديسمبر 2026): حُذفت الحزم غير المستخدمة (cupertino_icons، mocktail) ومفاتيح ترجمة لا تُستخدم؛ الخروج يمسح جلسة الكاشير (extraHeaders)؛
  ملفات PDF المؤقتة تُحذف بعد المشاركة؛ الرئيسية تمرّر reports/today لـ PosDashCard (طلب واحد). الأمان: التوكن في Keychain (this_device)، HTTPS إجباري،
  لا طباعة سجلات، لا استثناءات ATS ولا أذونات زائدة في Info.plist، لا أسرار في المستودع.

- **مزامنة مع تحديثات المتجر (13 ديسمبر 2026):**
  - تقارير الشركة مختصرة مثل الويب (`reports_screen.dart`): من/إلى (`DateRangeBar`، الافتراضي أول الشهر) + 6 تبويبات: رأس المال (`equity.capital`)، الأرباح
    (الربح بعد التوصيل = gross_profit + delivery.net − المصاريف والعمولات = net_profit)، حسب المنتج (breakdown by=product ← `ProductSalesScreen`)، حسب الفاتورة
    (reports/invoices source=all)، المستحقات (customers?due=1 + no_customer_due)، حركة المخزون (`MovesView` في stock_screen: مجموعات `moveGroups`، party/ref).
    حُذفت: اليوم، الأقسام/العلامات/المصدر، الرقابة، الميزانية.
  - المخزون: بدون «القيمة بسعر البيع» و«الربح المتوقع» وبدون تبويب «الانتهاء» (وحُذف تاريخ الانتهاء من استلام الشراء).
  - الموردين: `supplierBalance()` ← «مطلوب منك للمورد / مطلوب من المورد لك / خالص» + قيمة المشتريات كاملة والمدفوع.
  - التوصيل: في الدفع «عند الاستلام» ← «🛵 توصيل مع مندوب» (`dlv_box`: رسوم على العميل تنضاف للإجمالي + أجرة المندوب، الافتراضي من sell/boot settings.delivery)
    ← `POST sales delivery {enabled, fee, cost}`؛ الفاتورة تعرض delivery_fee وأجرة المندوب والربح بعد التوصيل؛ طلب المتجر: بطاقة «أجرة التوصيل عليك»
    (`order.delivery_cost` + PUT admin/orders/{id}/delivery-cost)؛ إعدادات الشحن: kw.courier_cost و countries.XX.carrier_cost و min_order (كانت تُمسح عند الحفظ من التطبيق).
  - رسالة الشكر بعد التحصيل يرسلها المتجر: `paidThanksSheet(path: 'sales/{id}/thanks' | 'customers/{id}/thanks')` ← `{sent}` أو `{wa_link}`.
  - حذف للمالك: sales/bulk-delete (شريط التحديد)، customers/bulk-delete (ضغط مطوّل + تحديد الكل) و DELETE customers/{id}، purchases/{id}/purge و purchases/bulk-delete.
  - المنتجات: فلتر «فيها تكلفة»/«بدون تكلفة» (`filter=has_cost|no_cost`) + `cost_summary` + التكلفة تحت السعر؛ زر «مبيعات المنتج» في صفحة المنتج.
  - مرفقات فاتورة الشراء (`purchase_files.dart`: `PurchaseAttachments` + `PurchaseFileView`): تصوير/من الصور (image_picker) أو PDF (file_picker)،
    رفع `POST purchases/files` (multipart حقل file، ≤10MB) ثم `POST purchases/{id}/files {attachments:[{file,name}]}` بالقائمة كاملة (حد 10)،
    العرض من `GET purchases/files/{file}` (خاص بالتوكن). في صفحة الفاتورة يُحفظ فوراً، وفي المحرر بعد حفظ الفاتورة. أذونات الكاميرا والصور في Info.plist.
  - تصفّح المنتجات في فاتورة الشراء (`purchase_browse.dart`: `PurchaseProductPicker`، زر `pu_browse` في المحرر): فلتر العلامة والقسم (من sell/boot)
    + بحث + تمرير لا نهائي (`sell/products?brand&category&q&page&per=60`)، اختيار متعدد و«تحديد الكل» (يحمّل باقي الصفحات حتى 600)، المضاف مسبقاً معطّل.
  - بطاقة المنتج في محرر الشراء مضغوطة (صورة 40، ± صغيرة داخل إطار، حقول isDense) + شارة SKU (`pl_sku_<vid>`) ← GET admin/products/{id} ثم
    PATCH admin/products/{id}/quick بالسعر والكمية الحالية + sku (للمنتج بدون خيارات فقط؛ quick يعدّل أول variant). إخفاء الكيبورد: `builder` في app.dart
    (ضغطة في مكان فارغ ← unfocus) + `keyboardDismissBehavior.onDrag` في المحرر. زر `sku_scan` في حوار SKU يفتح الكاميرا (`skuScanner` بديل للاختبارات).
  - فحص «التعديل لا يُحفظ» (13 ديسمبر): التحرير السريع يرسل `cost: ''` لمسح التكلفة؛ `NumInput`/`numInput`/`numFmt()` في common.dart تحوّل الأرقام العربية/الفارسية
    و«٫» في كل خانات الأرقام (و`dbl()` يستخدم `NumInput.norm`)؛ العلامة: لا تُرسل meta_* الفارغة عند التعديل (الخادم لا يرجعها في present() فكانت تُمسح)؛
    الكاشير: يُرسل admin_id (كان يُفك ربطه)؛ عميل المحل: الرقم للعرض فقط عند التعديل (الخادم يعرّف العميل برقمه)؛ SKU لا يُمسح (الخادم يتجاهل الفارغ) ← رسالة.
    حدود في الخادم لم تُعالج: حقول عميل المحل (الاسم/البريد/الملاحظات) لا تُمسح، delivery_label للطلب، رسائل حالة المتجر، مفاتيح واتساب المحفوظة.
  - الأجهزة المستعملة (`used_screen.dart`: `UsedDevicesScreen` + `UsedDeviceEditor`، مربع `hub_used`/`sc_used`): GET used?status=in|sold|all&q
    ({devices, summary}) و POST used / used/{id} {name, ram, cost, price, qty, serials (نص بسطر لكل سيريال), media_id | remove_image} و DELETE used/{id}
    (الحفظ والحذف للمالك والمدير). مسح السيريال بالكاميرا، وصورة (تصوير/من الصور ← رفع POST admin/media حقل file ← file.id). مخفية من المتجر وتُباع من شاشة البيع.
  - مسح SKU بالكاميرا في إضافة/تحرير المنتج (`pe_sku_scan`) والتحرير السريع (`quick_sku_scan`)؛ `productSkuScanner` بديل للاختبارات.
  - شاشة البيع: أيقونة الباركود في البحث (`sell_scan`) تفتح الكاميرا ← sell/lookup (`sellScanner` للاختبارات)؛ عميل الفاتورة: زر تعديل (`cust_edit` في بطاقة السلة
    و`co_cust_edit` في الدفع) ← `editCartCustomer` (GET customers/{id} ثم editPosCustomer ← POST customers) ويُحدّث العنوان في السلة فيُرسل مع الفاتورة.
  - المنتجات: بطاقة «رأس المال» (`products_capital`) من `capital {value, units, missing_cost}` في admin/products (كل الصفحات حسب البحث/الفلتر، للمالك والمدير)
    + رابط «⚠️ N بدون تكلفة» (`capital_missing`) يفتح فلتر no_cost. (متجر matjari b2d11f1)
  - صور المنتج في الإضافة/التعديل (`catalog/product_images.dart`: `ProductImagesEditor` أعلى ProductEditScreen): تصوير / من الصور (عدة) / من مكتبة الوسائط
    (`MediaLibraryScreen(select)`: GET admin/media?folder=). قبل الرفع `pickMediaFolder` متصفّح مجلدات (من all_folders: ضغطة = دخول، مسار للرجوع، «مجلد جديد هنا» ← POST admin/media/folders
    {name, parent_id = المجلد الحالي}، «ارفع هنا» يختار الحالي)، والمجلد الأخير يُتذكّر؛ ومكتبة الوسائط فيها «مجلد جديد هنا» (`media_new_folder`). الرفع POST admin/media (multipart file + folder_id + alt = اسم المنتج) ← {url, thumb, media_id, alt}؛ الأولى رئيسية،
    ضغطة ← «اجعلها الرئيسية»/إزالة، سحب مطوّل لإعادة الترتيب، حد 20. `ApiClient.upload(..., fields:)`. `ProductImagesEditor.debugPicker` للاختبارات.
  - المنتجات: فلتر العلامة التجارية (`brand_bar` تحت فلاتر الحالة): زر «كل العلامات ▾» (`brand_filter`) يفتح قائمة بالبحث والشعار وعدد المنتجات،
    + شرائح سريعة لأكثر 12 علامة منتجات (ضغطة ثانية تلغي) ← `brand=` في admin/products (يعمل مع البحث والفلاتر الأخرى وبطاقة رأس المال).
  - المالك: لا منتج مخفي من قائمة اللوحة. `in_dashboard=false` (الخادم لا يرجعه في admin/products إلا بالبحث أو filter=hidden_dash) ← عند فتح
    المنتجات `_showHidden()` يجلب hidden_dash ويعيدها للقائمة (POST systempos/products/{id}/flags {in_dashboard:true}) عدا الأجهزة المستعملة (systempos/used).
    لا تُضف واجهة «مخفي من اللوحة» (رفضها المالك). شريط العلامات ظاهر دائماً (يعيد تحميل العلامات عند الضغط إذا فشلت).
  - التقارير: تبويب «رأس المال حسب المنتج» (`CapitalProducts`، الثاني) ← GET systempos/reports/capital-products {items[{name, variant, qty, cost, capital, used, ram, image}],
    total, units, used_total, missing_cost}: ملخص علوي (الكلي، المنتجات، المستعمل، القطع) + بطاقة لكل منتج «الكمية × سعر الشراء = المجموع» ونسبته من الكل + شريط «المجموع النهائي لرأس المال» (يشمل المخفي والمستعمل)،
    بحث + فلتر الكل/المنتجات/الأجهزة المستعملة (المجموع حسب الفلتر). باقي التبويبات انزاحت (_ranged = {2,3,4,6}).
  - المنتجات: زر الباركود في البحث (`SearchField(onScan:)` ← `search_scan`، يظهر والخانة فارغة) يفتح الكاميرا ويبحث بالرمز (`q` يطابق SKU والباركود في الخادم).
  - اختيار الصور المشترك (`catalog/product_images.dart`): `chooseImageSource` (تصوير / من صور الجوال / من مكتبة الصور + حذف) ← `obtainMedia`:
    الجهاز ← `pickMediaFolder` (شبكة مجلدات مثل ويندوز `FolderTile`، رجوع/مجلد جديد/«ارفع هنا») ← `uploadMedia`؛ أو `MediaLibraryScreen(select, single, max)`:
    مجلدات شبكة 4 أعمدة + الصور، «رفع هنا» (`media_upload_here`) داخل المجلد المفتوح، single = ضغطة على الصورة ترجعها. `MediaPrefs.lastFolder` يتذكّر المجلد.
    مستخدم في صور المنتج (+ «تغيير الصورة» `img_replace`) وصورة الجهاز المستعمل. `mediaDevicePicker` بديل للاختبارات (حلّ محل usedImagePicker و debugPicker).
  - IMEI والضمان (متجر matjari 14 ديسمبر): المستعمل: ضمان (`used_warranty` + `used_wm_1/3/6/12` + `used_warranty_months`) ← `warranty` bool و`warranty_months` (1–120)،
    شارة «🛡️ ضمان» (`warrantyText`)، البحث بـ IMEI يشمل المباع (`match[]` + `sold_in{serial:{id,number}}` ← `used_match_<sn>` و`used_sale_<sn>` تفتح SaleDetailScreen).
    فاتورة الشراء: شارة `pl_imei_<vid>` ← حوار `imei_field`/`imei_scan`/`imei_save` (العدد ≤ الكمية) ← `items[].serials`؛ التفاصيل: حالة كل IMEI (`pu_sn_<sn>`:
    مباع ← فاتورة (SaleDetailScreen) / مباع ← طلب (`order: true` ← OrderDetailScreen) / في المخزون / لم يُستلم من `serial_sales`). بحث المشتريات والمبيعات يقبل IMEI (زر مسح) ويعرض `hits` تحت الفاتورة (`sale_hit_*`).
    المنتجات: فلتر «بدون وصف بحث» (`seo=no_desc`) + شارة `no_desc_<id>`.
  - IMEI في طلبات المتجر (matjari e93fcdf/0a7806b): تحت كل منتج في صفحة الطلب أرقام IMEI + «🛡️ ضمان … من ← إلى» (من order.items: serials, warranty_months,
    warranty_start/until بنفس id في edit_items) + زر `oi_imei_<id>` (لمن عنده orders_status) ← `editImeiList` ← PUT admin/orders/{id}/serials {items:[{id, serials}]}.
    `editImeiList` (scan_screen.dart، بديل الكاميرا `imeiScanner`) مشترك مع فاتورة الشراء. تعديل المنتج: «مدة الضمان بالأشهر» (`pe_warranty` ← warranty_months 0–240، فارغ = بدون).
    «المنتج الخارق» (بلوكات صفحة المنتج) يبقى من لوحة الويب فقط بطلب المالك.
  - `Fmt.parse`: التاريخ بدون وقت (`YYYY-MM-DD`: بداية/نهاية الكفالة، تاريخ الشراء، موعد السداد…) يُقرأ كيوم كما هو — كان يظهر «—».
  - فحص شامل مقابل الخادم (14 ديسمبر): sell/lookup يرجع `serial` ككائن {id, serial, status} ← يُقرأ `serial.serial`؛ تقريب الإجمالي `posRound` (sell/boot settings.rounding
    مثل PosConfig::round، قبل رسوم التوصيل) + سطر «التقريب»؛ صفحة المحل: واجهة `overview` محذوفة من الخادم ← reports/today و suppliers/dues كل واحد لحاله؛
    محرر الشراء: `variant_id` فقط للمنتج بخيارات (الخادم ما يحدّث سعر البيع إذا وصله)؛ استرجاع المعلّقة يجلب المنتج من sell/products بالاسم (track_serial/المخزون)؛
    reports no_cost رقم؛ بحث IMEI: المباع في طلب ← «طلب #» ويفتح الطلب؛ الرئيسية: آخر الطلبات src=pos ← SaleDetailScreen، ومنحنى الفترة السابقة معكوس مثل الحالية؛
    إشعارات `pos_sale`/`pos_alert` (sale_id ← الفاتورة + مفاتيح في الإعدادات)؛ عناوين العميل: country_code/city/floor/apartment.
    متبقي في الخادم فقط: BrandController::present بدون meta_title/meta_description؛ sales/held بدون track_serial؛ سعر البيع لا يتحدث للمنتج بخيارات من الشراء؛
    تعديل طلب «استلام من المحل» يرفض بدون area/block.
  - طلب محذوف (404، مثلاً إشعار قديم لطلب حُذف من اللوحة): OrderDetailScreen يعرض «هذا الطلب انحذف» (`order_gone`) + زر قائمة الطلبات، ويحدّث الأرقام. أرقام الطلبات عشوائية فريدة (OrderNumber).
  - اختبارات: `test/store_sync_test.dart`.
- **مزامنة 17 ديسمبر (طلب المالك: 1، 2، 3، 6 من تحديثات المتجر):** رأس المال حسب المنتج: زر «جرد المخزون PDF» (`cp_stocktake` ← ورقة A4 طولي/عرضي `st_orientation`
  + طباعة `st_print` / مشاركة `st_share`) ← GET systempos/reports/stocktake.pdf?orientation&kind (all|new|used من الفلتر)&q (من البحث) عبر Pos.pdf.
  نافذة رمز الكاشير: «نسيت الرمز؟» (`pin_forgot`، للمالك فقط) ← كلمة مرور اللوحة (`pin_reset_pass`/`pin_reset_ok`) ← POST systempos/pin/reset {password} يوقف «الرمز الإلزامي»
  ثم يُعاد الطلب بدون X-POS-User. المستعمل: شارة الباركود (`used_barcode_<id>`، ضغطة = نسخ؛ المتجر يضبطه من أول سيريال). الجوال: قائمة الدول في PhoneInput
  دول الخليج فقط `gccCodes` (+ دولة الرقم المحفوظ)، العلم + الاسم؛ صفحة عميل المحل: `PhoneBadge` الرقم المحلي + شارة «🇰🇼 +965» (`pc_phone_badge`، ضغطة = اتصال).
  اختبارات: `test/store_sync2_test.dart`. لم يُنفّذ بطلب المالك: تشغيل/إيقاف رمز البريد وقفل اللوحة (أمان الويب)، قائمة المبيعات المجمّعة باليوم.
- **تقييم التوصيل و«قيّم طلبك» (17 ديسمبر، متجر matjari 276c8ab/fd03442/a5c7282؛ `lib/screens/delivery_feedback.dart`):** الرئيسية: بطاقة «المتجر» `StoreShortcuts`
  (تحت «إدارة المحل»، لكل الأدوار، مربعات مثلها: `ss_feedback` تقييم التوصيل، `ss_feedback_bad` توصيل سيئ، و للمالك/المدير `ss_review_push` قيّم طلبك و`ss_customer_push` إشعارات العملاء).
  الطلبات: إيموجي `delivery_rating` (3 😊 / 2 😐 / 1 😞) بجانب الطلب (`order_fb_<id>`) + `FeedbackSummary` من `delivery_feedback {total, days, 3, 2, 1}` في admin/orders
  (ضغطة ← DeliveryFeedbackScreen(rating)). صفحة الطلب: `DeliveryFeedbackCard` من `order.delivery_feedback {rating, label, emoji, note, at}`.
  `DeliveryFeedbackScreen`: الخادم لا يفلتر بالتقييم ← آخر 8 صفحات admin/orders?status=completed بالتوازي ثم فلتر الكل/😊/😐/😞.
  `ReviewPushScreen`: GET admin/app-push ‏settings.review_request/review_hours ← PUT admin/app-push/settings {enabled, order_status (الحالية، مطلوبة)، review_request, review_hours 1–168}.
  إشعار التقييم السيئ يصل `review_new` مع order_id ← PushTarget يفتح الطلب (بدون order_id ← التقييمات).
- **«🛵 المندوب طالع لك» (18 ديسمبر، متجر matjari f52b966؛ المالك طلب رقم 1 فقط):** بطاقة `CourierOutCard` (delivery_feedback.dart) أعلى صفحة الطلب
  من `order.courier_out {ready, devices, sent_at, pickup}`؛ تختفي للاستلام من المحل والمكتمل/الملغي/المسترجع، والزر `courier_send` معطّل إذا الإشعارات مطفية
  أو العميل بدون تطبيق (devices=0) أو الموظف staff (مثل الويب) ← POST admin/orders/{id}/courier-out ← {order, ok, message} (422/429 رسالة). 
  لم يُنفّذ بقرار المالك: الحسابات المحذوفة (admin/deleted-customers)، تنبيه «مطابق لحساب محذوف» (fraud)، إعداد الدخول بواتساب.
- **أسئلة المنتجات (18 ديسمبر، طلب المالك):** `lib/screens/questions_screen.dart` ‏`QuestionsScreen` (مثل الويب dashboard-questions.js): GET admin/questions?status=pending|published|hidden|all&q&page
  ({questions[{id, name, question, answer, status, created_at, answered_at, product, product_id, customer}], counts, pages, enabled}) + فلتر `qa_filter` + بحث + تنبيه `qa_off` إذا enabled=false.
  بطاقة `qa_<id>`: «رد ونشر»/«تعديل الجواب» (`qa_answer_btn_<id>` ← `answerDialog` ‏`qa_answer`/`qa_answer_ok`، الفارغ مرفوض) ← PUT admin/questions/{id} {answer} (ينشر ويرسل إشعار للعميل)،
  `qa_hide_<id>` {status: hidden}، `qa_show_<id>` (المخفي اللي له جواب) {status: published}، `qa_delete_<id>` بعد تأكيد ← DELETE. اسم المنتج يفتح ProductDetailScreen. لكل الأدوار.
  مربع `ss_questions` في بطاقة «المتجر» (StoreShortcuts صار Stateful) مع رقم بانتظار الرد `ss_questions_count` (counts.pending، يتحدث بعد الرجوع).
  الخادم لا يرسل إشعاراً للإدارة عند سؤال جديد (يحتاج إضافة في matjari).
- **حماية الكمية + حجز مسبق (21 ديسمبر، متجر matjari dd01df4/235bdc1، طلب المالك 1 و 2):** التحرير السريع (`showQuickEdit`) والمحرر الكامل (`ProductEditScreen`، المنتج الموجود فقط)
  وتعديل SKU في فاتورة الشراء ترسل `stock_seen` (الكمية اللي ظهرت عند الفتح): لم تتغير ← الخادم لا يلمس المخزون؛ تغيّرت والمخزون تغيّر بعد الفتح ← 409 `stock_changed`
  ← `currentStock()` (GET admin/products/{id} ‏product.stock_qty، أو الرقم من الرسالة `stockFromMessage`) يحدّث الخانة و stock_seen: السريع يعيد فتح النافذة بنفس القيم، المحرر يعرض الخطأ.
  حركة المخزون: نوع `preorder` «حجز مسبق» ضمن مجموعة «بيع». لم يُنفّذ (بانتظار المالك): إخفاء الحذف مع رمز الكاشير.
- **«منتج خارجي» للبيع فقط (22 ديسمبر، متجر matjari 9b689e8…7ebd884، طلب المالك):** `isExternal(p)` / `ExternalChip` / `ExternalSwitch` / `availableLabel` في common.dart
  (`is_external` في admin/products و sell/products، و`external` في edit_items وبحث الطلب). كميته في الخادم 9999 (متوفر) أو 0 (متوقف) فلا تُعرض كعدد.
  القائمة: شارة `ext_<id>` + متوفر/غير متوفر، بدون تكلفة وبدون زر إضافة المخزون. التحرير السريع `quick_ext_on` والمحرر `pe_ext_on`: «متوفر للبيع» بدل الكمية والتكلفة، ويُرسل `externalQty()`
  (نفس الرقم إذا لم يتغير التوفر، وإلا 1/0). صفحة المنتج `ext_available` ← POST products/{id}/stock {mode: set, qty: 1|0}. المحرر يرسل `is_external` **فقط إذا غيّره المستخدم** (وإلا الخادم يُبقي الحالة)،
  و409 stock_changed يعني أنه رجع عادياً. صفحة الطلب `oi_ext_<id>`؛ تعديل الطلب يرسل `items[].id` (الخارجي المحذوف يبقى خارجياً). فاتورة الشراء: لا يُختار (الخادم يرفضه).
  تحديد فواتير المحل: المجموع من `net` (بدون الخارجي). شاشة البيع: متوفر/غير متوفر وبدون حد كمية. 
  خيار `pe_external` في إضافة/تحرير المنتج (طلب المالك 22 ديسمبر؛ يظهر إذا الخادم يدعمه: `is_external` في المنتج، أو `external` في admin/products للجديد). تحويل منتج محفوظ ← `_confirmExternal`
  (الكمية الحالية اللي تطلع من المخزون)، والرجوع إلى عادي يفرّغ خانة الكمية حتى تُكتب من جديد. اختبارات: `test/external_product_test.dart`.
- **شعار العلامة وصورة القسم (22 ديسمبر، طلب المالك):** `SingleImageField` (`single_image`، في product_images.dart) أعلى نموذج الإضافة/التعديل في brands_screen و categories_screen: تصوير / صور الجوال
  (← مجلد ← رفع) / مكتبة الصور / حذف. يُرسل مع POST admin/brands|categories[/{id}]: `media_id` للصورة الجديدة، أو `remove_image: true` للحذف، ولا شيء إذا لم تُلمس. زر الحفظ معطّل أثناء الرفع.
  اختبارات: `test/catalog_image_test.dart`.
- **أنواع الأجهزة «شنو جهازك؟» (23 ديسمبر، طلب المالك):** `catalog/fit_devices_screen.dart` (المزيد ← أنواع الأجهزة، مثل العلامات): GET/POST admin/fit-devices، POST /{id} (+ `remove_image`)،
  PATCH /{id}/active، POST /{id}/move {dir}، DELETE /{id} (المنتجات تبقى وتفقد الجهاز فقط). 404 = المتجر أقدم ← رسالة «حدّث المتجر».
  محرر المنتج: «يناسب أي جهاز؟» (`pe_device_<id>`) بطلب مستقل عن الأقسام والعلامات. `device_ids` تُرسل فقط إذا الحقل ظاهر **وتغيّر الاختيار**: بدونها الخادم يُبقي المحفوظ، و`[]` تمسحه.
  منتج محفوظ بدون مفتاح `device_ids` (خادم أقدم) ← الحقل مخفي. اختبارات: `test/fit_devices_test.dart`.
- **ميزات لوحة الويب الناقصة (22 ديسمبر، طلب المالك 1–5 و7 و9؛ اختبارات `test/store_gaps_test.dart`):**
  - `returns_screen.dart` الإرجاع والاستبدال (مربع `ss_returns` + المزيد): GET admin/returns?status، PUT returns/{id} {status, admin_note, notify}، PUT returns-settings (مالك/مدير).
    الخادم **لا** يرجّع المخزون ولا المبلغ مع الحالة ← تنبيه `rt_warn`.
  - محرر المنتج (`product_extras.dart`): الوصف `DescriptionScreen` نص بسيط ↔ HTML (`descriptionToText` ترجع null لأي تنسيق متقدم ← لا يُعدّل، فقط إضافة في آخره أو استبدال بتأكيد)،
    `HighlightsEditor`، `SpecsEditor` (يحافظ على icon)، `_salesSection`: باركود (+ `barcode/new`)، IMEI، خدمة بدون مخزون، حجز مسبق. الباركود/IMEI/خدمة تظهر فقط إذا `posReady`.
    المحرر SingleChildScrollView وليس ListView (وإلا تضيع كتابة الخانات عند التمرير).
  - `product_grid_screen.dart` المقاسات والألوان (`pd_grid` في صفحة المنتج): systempos/products/{id}/grid و /cells (المتغيّر فقط). الخادم بدون stock_seen ← نقرأ الشبكة قبل الحفظ ونوقف إذا تغيّرت الكمية.
    الخيار لا يُحذف (يُوقف فقط)، والسعر لا يتغير من هنا إذا عليه خصم.
  - `customer_info_screen.dart` معلومات العميل (من العميل أو الطلب `od_info`)، `customer_addresses.dart` عناوين العميل (إضافة/تعديل/افتراضي/حذف).
  - المنتجات: تحديد عدة (ضغطة مطوّلة أو `bulk_start`) ← POST admin/products/bulk {show|hide|delete}، والحذف بتأكيد يذكر الكمية ورأس المال.
  - `settings/ip_blocks_screen.dart`: `ActivityLogScreen` (السجل الكامل)، `IpBlocksScreen` (المحظورة / كل العناوين)، `showIpSheet`، `blockIp` بتحذير الشبكات المشتركة.
  - مكتبة الصور (المزيد ← مكتبة الصور): اسم/نص بديل، نقل، حذف (فردي أو تحديد)، إعادة تسمية وحذف المجلد (محتواه يصعد للأعلى). `used` في الخادم للأقسام والعلامات فقط ← التحذير يذكر المنتجات دائماً.
  - لم يُنفّذ (بانتظار المالك، رقم 8): الاستلام من المحل، مفتاح أسئلة المنتجات، الدخول بواتساب. ولم يطلب: 6 و10 و11 و12.
- **«خيارات المنتج» (30 ديسمبر، متجر matjari 8aa9a40؛ `lib/screens/product_options.dart`، مثل الويب dashboard-options.js؛ اختبارات `test/product_options_test.dart`):**
  `ProductOptions` (الموديل) + `ProductOptionsEditor` (بطاقة في المحرر `po_*`) + `ProductOptionsSummary` (صفحة المنتج `pd_options`). GET admin/products/{id} ← `option_set` (null = عادي) / `option_grid` / `option_left`،
  وPOST يقبل `option_set {groups, rows[{id,key,price,qty,seen,cost?}]}` و`images[].v`. القواعد: `seen` يُرسل دائماً مع الصف (409 `option_stock_changed` ← `ApiException.data` فيه key و stock)؛
  منتج عادي بقي عادياً ← **لا** يُرسل `option_set` (null تمسح الخيارات)؛ المحرر يُفتح دائماً من `openProductEditor` (بيانات حديثة من الخادم)؛ 9999 للخارجي ليست كمية.
  الخادم يرفض للمنتج بخيارات: التحرير السريع، POST stock، شبكة نقطة البيع ← أزرارها مخفية. فاتورة شراء محفوظة: الأسطر بدون `variant` ← `_checkOptions` يعرف الخيار من sell/products.
- **البيع: منتج الخيارات بطاقة واحدة (2 يناير):** `option_picker.dart` ‏(`pickSellOption`، مفاتيح `sg_<product_id>` و`so_<نوع>_<قيمة>`) من `sell/products?group=1`. المشتريات واسترجاع المعلّقة تبقى بدون `group`.
- **كلمة مرور المالك (30 ديسمبر):** `runOwner(context, (extra) => …)` في common.dart لأي طلب قد يرد `password_required` / `password_wrong` (PUT settings للبريد، PUT notifications، evolution connect/logout) ← `current_password`.
  رمز المشرف والمدير في نقطة البيع 6 أرقام (الخادم يرفض الأقصر).
- Keychain لكل تطبيق (16 ديسمبر): `DeviceStorage` يحفظ token/device_id/trust_token في `accountName` عشوائي (`keychain_ns` في SharedPreferences)، لأن نسخة ثانية
  من التطبيق بنفس شهادة التوقيع كانت تشارك نفس التوكن (خروج واحد يُخرج الثاني). عند التحديث تُنقل القيم القديمة مرة واحدة (إذا فيه إعدادات محفوظة).
- **برنامج الويندوز «TopadStore» (desktop/، 17 ديسمبر):** نسخة من برنامج فينيسا (ريبو FenesiPos ‏desktop/) لمتجرنا: Electron يفتح لوحة الويب في نافذة خاصة
  ويطبع مباشرة: الإيصال 80mm (#rcptFrame ‏/r/… `mm auto`)، A4 (`size: A4`)، ملصقات الباركود (#printArea lbl-*) على الطابعة المختارة لكل نوع (src/preload.js
  يستبدل window.print؛ window.TopadDesktop). الإعدادات في config.json على الجهاز (أول تشغيل = صفحة الإعدادات؛ الرابط = رابط الدخول السري للوحة، لا يُحفظ في الكود).
  البناء يدوي فقط: `gh workflow run desktop.yml -R topadstorekw-gif/ControlAppAdmin --ref main` (windows-latest) ← Release ‏desktop-latest ‏TopadStore-Setup.exe.
  ارفع "version" في desktop/package.json مع كل تحديث. تجربة محلية: `TOPAD_PRINT_PDF=<مجلد> xvfb-run -a node_modules/electron/dist/electron . --no-sandbox` يحفظ الطباعة PDF.

## غير موجود في التطبيق (لوحة الويب فقط)
إضافة شرائح جديدة للسلايدر (رفع صور المنتج موجود)، أقسام الصفحة الرئيسية، محتوى الصفحات (المحرر).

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

## مصدر الطلب (نُفِّذ — `lib/screens/order_origin.dart`: ChannelBadge + OriginCard، وفلتر القناة في orders_screen؛ متجر matjari 558335e يحتاج «تحديث الآن»)
- GET admin/orders: كل صف فيه `source` (web|android|ios)، `channel`، `channel_label` (null للتطبيق والمباشر). فلتر جديد `?channel=` يقبل android|ios أو قناة
  (google, google_ads, tiktok, instagram, snapchat, facebook, whatsapp, x, youtube, bio, referral, direct…). الاستجابة فيها `channels` [{code,label,count}] لآخر 30 يوماً
  لبناء قائمة الفلتر. `q` يقبل رقم IP.
- GET admin/orders/{id}: `order.origin` = {platform, platform_label, channel, channel_label, first_channel_label, referrer, utm{source,medium,campaign…}, click, landing,
  source_at, ip, ip_country, ip_blocked, device (نص عربي جاهز)، device_type, model, in_app, bot, app{version,model,os_version}, lang, ua, other_orders_same_ip,
  visits{count,first_at,pages,minutes,visitor}}. للموظف (staff) فقط platform/platform_label/channel/channel_label. أي حقل قد يكون null للطلبات القديمة.
- مقترح: بطاقة «مصدر الطلب وجهاز العميل» في صفحة الطلب + شارة القناة في قائمة الطلبات + فلتر المصدر.
- **مصفوفات PHP بمفاتيح 0..n أو الفارغة تصل List وليست Map** ← لا تستخدم `as Map` مباشرة (كانت سبب الصفحة البيضا في «الصفحات والفوتر»: `columns`؛ الحل `footerColumns`). حفظ الفوتر من التطبيق يرسل المعروض في الشاشة فقط: إرسال `style` بدون `devices` يغيّر شكل الفوتر على كل الأجهزة.
