# Topad Admin — تطبيق إدارة متجر TopadStore للآيفون

تطبيق iPhone احترافي (Flutter) لإدارة متجر **TopadStore** بدل لوحة تحكم الويب، بالعربية والإنجليزية مع دعم كامل للاتجاه من اليمين لليسار (RTL)، ويعمل على كل مقاسات الآيفون (من iPhone SE حتى Pro Max) والوضع الداكن.

> **Bundle ID:** `com.topadstore.admin` · **iOS 15+** · **Flutter 3.50.2**

---

## المميزات

| القسم | ما يمكنك فعله |
|---|---|
| **الرئيسية** | حالة المتجر، مبيعات اليوم، ما يحتاج انتباهك، مؤشرات 7/14/30 يوم، رسم بياني للمبيعات، آخر الطلبات، المخزون المنخفض، الأكثر مبيعاً |
| **الطلبات** | بحث وفلترة بالحالة، تفاصيل كاملة، **تغيير الحالة مع إشعار العميل**، تعديل/إنشاء طلب، حذف، **طباعة الفاتورة PDF (AirPrint) ومشاركتها** (واتساب/بريد/الملفات) مع تنبيهات الفاتورة، إعادة إرسال البريد، اتصال/واتساب/بريد للعميل، سجل الطلب |
| **المنتجات والمخزون** | بحث وفلترة (منخفض/نفد)، **إضافة أو خصم أو تعيين الكمية** بضغطة، حد التنبيه، إظهار/إخفاء، نسخ، تعديل كامل (الأسعار، الأقسام، العلامات، SEO)، حذف |
| **العملاء** | بحث، تفاصيل وطلبات العميل، تفعيل/حظر/فك الحظر، إعادة رابط التفعيل وكلمة المرور، تعديل |
| **التقييمات** | موافقة/رفض، رد المتجر، حذف |
| **فتح وإغلاق المتجر** | وضع الصيانة، إيقاف الشراء مؤقتاً، رسائل الزوار — يتزامن فوراً مع لوحة الويب |
| **الإعدادات** | إعدادات المتجر، الشحن والتوصيل والتتبع، الدفع والمعاملات، البريد (SMTP + رسالة اختبار)، الإشعارات (واتساب/بريد التاجر)، الأمان (الحساب، الرابط السري، جلسات التطبيق، الأجهزة الموثوقة)، النسخ الاحتياطي، تحديث النظام |
| **الكوبونات والعروض** | تشغيل/إيقاف خانة الكود والعروض التلقائية، تبويبات الحالة، كوبون بنسبة أو مبلغ أو شحن مجاني، على منتجات/أقسام/علامات، استثناءات، شروط (الدول، العملاء، أقل مبلغ/قطع)، حد الاستخدام والمدة، نسخ وحذف |
| **صفحة البايو** | الروابط وترتيبها بالسحب، نصوص عربي/إنجليزي، المميزات، المتجر والتطبيقات |
| **SEO و Google Shopping** | فحوصات SEO، عنوان ووصف الرئيسية، أكواد التحقق و GA4/GTM، خلاصة Google Merchant وسياسة الإرجاع |
| **الكتالوج** | الأقسام (شجرة، أقسام فرعية، ترتيب، SEO)، العلامات التجارية (ألوان وترتيب)، الصفحات والفوتر وبانر الرئيسية |
| **المظهر** | ألوان المتجر نفسها، وضع فاتح/داكن/تلقائي، اختيار الخط: Cairo أو IBM Plex Sans Arabic أو Almarai (المزيد ← المظهر) |
| **إشعارات للعملاء** | إرسال إشعار لتطبيق العملاء (فوري أو مجدول) وسجل الإرسال |
| **النشاط المباشر** | الزوار الحاليون وسجل الأحداث وحظر IP |
| **إشعارات APNs** | طلب جديد، تغيّر حالة طلب، تحديث طلب، تنبيه مخزون، تقييم جديد — تصل والتطبيق مغلق، والضغط عليها يفتح القسم المرتبط |

### الصلاحيات
يقرأ التطبيق دور المدير من الخادم (مالك / مدير / موظف) ويُخفي أو يعطّل ما لا يملك صلاحيته، والخادم يتحقق من كل طلب بنفس قواعد لوحة الويب (`admin.role`). مثال: الموظف يغيّر حالة الطلبات لكنه لا يحذفها ولا يغيّر المخزون أو الإعدادات.

---

## البنية

```
lib/
├── main.dart                 # نقطة البداية + Providers
├── app.dart                  # الثيم، اللغة، التوجيه (دخول / الرئيسية)
├── core/
│   ├── api_client.dart       # HTTPS فقط، Bearer token، رسائل أخطاء عربية
│   ├── session.dart          # الدخول، رمز التحقق، الصلاحيات، اللغة، الخط والوضع الداكن
│   ├── theme.dart            # ألوان المتجر + الخطوط (Cairo / IBM Plex / Almarai)
│   ├── storage.dart          # Keychain للتوكن (لا يُحفظ كلمة المرور أبداً)
│   ├── push.dart             # جسر APNs (MethodChannel مع AppDelegate.swift)
│   ├── sync.dart             # مزامنة دورية مع لوحة الويب (عدادات + تغييرات)
│   ├── l10n.dart             # العربية / English
│   ├── format.dart           # العملة، التواريخ، ألوان الحالات
│   └── nav.dart
├── screens/                  # الرئيسية، الطلبات، المنتجات، العملاء، التقييمات، المزيد
│   ├── settings/             # حالة المتجر، الإعدادات، الشحن، الدفع، البريد، الأمان، المظهر…
│   ├── marketing/            # الكوبونات، صفحة البايو، SEO
│   └── catalog/              # الأقسام، العلامات، الصفحات والفوتر
└── widgets/common.dart       # مكوّنات مشتركة + الحركات (ظهور متدرج، عدّاد، هيكل تحميل)
assets/fonts/                 # الخطوط مضمّنة في التطبيق (رخصة OFL)
ios/Runner/AppDelegate.swift  # تسجيل APNs، استلام الرمز، فتح الإشعار
test/                         # اختبارات الوحدة والواجهة
```

### كيف يتصل بالمتجر
كل الواجهات موجودة في مستودع المتجر (Laravel) تحت `https://<store>/api/mobile/…`:

| المسار | الوصف |
|---|---|
| `GET info` | اسم المتجر وشعاره (قبل الدخول) |
| `POST auth/login` · `auth/verify` · `auth/resend` | الدخول + رمز التحقق على البريد للأجهزة الجديدة + الرابط السري |
| `GET auth/me` · `POST auth/logout` · `GET sessions` · `DELETE sessions/{id}` | الجلسة والأجهزة |
| `GET dashboard` · `GET sync?since=` | الإحصائيات والمزامنة |
| `POST device` · `POST push/test` · `GET/PUT apns` | رمز APNs وتفضيلات الإشعارات وإعداد مفتاح APNs (المالك) |
| `POST products/{id}/stock` | إضافة/خصم/تعيين المخزون |
| `PUT store-status` | فتح/إغلاق المتجر وإيقاف الشراء |
| `/admin/*` | **نفس واجهات لوحة الويب تماماً** (الطلبات، المنتجات، العملاء، الإعدادات…) — لذلك البيانات متطابقة دائماً |

الأمان: اتصال HTTPS فقط، توكن عشوائي يُخزَّن في Keychain (`first_unlock_this_device`) والخادم يحفظ بصمته sha256 فقط، صلاحية 60 يوماً متجددة، قفل بعد 5 محاولات خاطئة، تغيير كلمة المرور يُلغي جلسات التطبيق الأخرى، وأي جلسة يمكن إلغاؤها من «الأمان».

---

## التشغيل محلياً

```bash
flutter pub get
flutter test          # 27 اختبار
flutter run           # على محاكي أو جهاز (يحتاج Mac + Xcode)
```

عند أول فتح: رابط المتجر الافتراضي `https://topadstore.com`. إذا فعّلت «رابط الدخول السري» في لوحة التحكم اكتبه في «خيارات متقدمة».

> **مهم:** يجب أن يكون المتجر محدّثاً بنسخة فيها واجهات التطبيق (`routes/mobile.php`) وأن تضغط «تحديث الآن» في لوحة التحكم لإنشاء جدول `admin_app_sessions`.

---

## بناء نسخة IPA

يبني **GitHub Actions** (`.github/workflows/ios.yml`) التطبيق تلقائياً على Mac مع كل تحديث:

1. أسهل طريقة: صفحة **[Releases](../../releases/latest)** — كل تحديث على `main` ينشر نسخة جديدة فيها ملف IPA.
2. أو من تبويب **Actions** ← آخر تشغيل لـ «iOS build (IPA)» ← حمّل `TopadAdmin-ipa-N` من Artifacts.

### أ) بدون حساب مطوّر — `TopadAdmin-unsigned.ipa`
ثبّتها عبر **Sideloadly** أو **AltStore** بحساب Apple ID العادي (تحتاج إعادة توقيع كل 7 أيام).
⚠️ إشعارات APNs **لا تعمل** بهذه الطريقة (Apple لا تسمح بها للحسابات المجانية)؛ باقي التطبيق يعمل كاملاً.

### ب) بحساب Apple Developer ($99/سنة) — `TopadAdmin.ipa` موقّعة + TestFlight
1. في developer.apple.com أنشئ App ID بالمعرف `com.topadstore.admin` وفعّل **Push Notifications**.
2. أنشئ شهادة **Apple Distribution** (صدّرها ‎.p12‎) وملف **App Store** (أو Ad Hoc) للتطبيق.
3. في المستودع: Settings ← Secrets and variables ← Actions، أضف:

| Secret | القيمة |
|---|---|
| `IOS_P12_BASE64` | `base64 -i cert.p12` |
| `IOS_P12_PASSWORD` | كلمة مرور ملف p12 |
| `IOS_PROFILE_BASE64` | `base64 -i profile.mobileprovision` |
| `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8_BASE64` | (اختياري) مفتاح App Store Connect API للرفع التلقائي إلى TestFlight |

4. شغّل الـ workflow من جديد (Actions ← Run workflow). مع ملف App Store تُرفع النسخة إلى TestFlight تلقائياً، ثبّتها من تطبيق TestFlight على الآيفون.

> لا تُرفع أي شهادة أو مفتاح إلى المستودع: كلها في GitHub Secrets، و`.gitignore` يمنع ملفات ‎.p8 / .p12 / .mobileprovision / .env‎.

---

## تفعيل إشعارات الآيفون (APNs)

1. developer.apple.com ← Keys ← **+** ← فعّل *Apple Push Notifications service* ← حمّل ملف `AuthKey_XXXX.p8` (مرة واحدة فقط) واحفظ **Key ID** و**Team ID**.
2. في التطبيق (كمالك): **المزيد ← الإشعارات ← إعداد APNs**: الصق محتوى ملف ‎.p8‎ و Key ID و Team ID، والمعرّف `com.topadstore.admin`، ثم فعّل. (يُحفظ المفتاح مشفّراً في قاعدة بيانات المتجر.)
   - أو بدلاً من ذلك في `.env` على السيرفر: `APNS_KEY_ID`, `APNS_TEAM_ID`, `APNS_BUNDLE_ID`, `APNS_KEY_PATH`.
3. اسمح بالإشعارات في التطبيق واضغط «إرسال إشعار تجريبي».

يمكن لكل مدير اختيار الأحداث التي تصله من نفس الشاشة، ولا يصله إشعار عن إجراء قام به بنفسه.

---

## الاختبارات

```bash
flutter test
```
تغطي: الدخول المباشر وبرمز التحقق، حفظ التوكن في Keychain فقط، انتهاء الجلسة، العمل بدون إنترنت، رفض الروابط غير الآمنة، المزامنة مع لوحة الويب، تسجيل رمز APNs والتفضيلات، فتح القسم الصحيح من الإشعار، العربية RTL والإنجليزية LTR، مقاسات الشاشات، إغلاق المتجر، الصلاحيات (موظف/مالك)، تحديث المخزون، تغيير حالة الطلب.

واجهات الخادم مختبرة في مستودع المتجر: `tests/Feature/MobileApiTest.php`.

---

## English summary

**Topad Admin** is a Flutter iPhone app for managing the TopadStore Laravel shop: dashboard & charts, orders (status changes with customer notification, edit, invoice), products & stock adjustments, customers, reviews, store open/close & maintenance mode, shipping, payments, mail, security, customer push campaigns, live activity, backups and system updates. Fully bilingual (Arabic RTL / English), role-aware (owner / manager / staff), HTTPS-only with Keychain-stored bearer tokens. Native APNs push (new order, order status/update, low stock, new review) with deep links. Backend endpoints live under `/api/mobile` and reuse the exact admin API of the web dashboard, so both stay in sync. IPA builds are produced by GitHub Actions (unsigned for sideloading, or signed + TestFlight when signing secrets are configured).
