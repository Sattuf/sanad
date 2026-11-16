# سند — تطبيق Flutter

تطبيق المستفيد على Android وiOS بواجهة الويب نفسها ([ADR-0023](../docs/adr/0023-mobile-app-flutter.md)، الخطة: [docs/flutter-app-plan.md](../docs/flutter-app-plan.md)).

## التشغيل

```bash
flutter pub get
flutter run
```

### إعدادات البناء (`--dart-define`)

| المتغيّر | الغرض | الافتراضي |
|---|---|---|
| `SANAD_API_BASE` | عنوان خادم سند (الحساب، المكتبة، التلاوات) | `http://localhost:5080` |
| `SANAD_SITE_HOST` | نطاق الموقع في بطاقات المشاركة وروابط الشروط والخصوصية | `sanad.app` |
| `GOOGLE_SERVER_CLIENT_ID` | معرّف **عميل الويب** في Google Cloud — جمهور رمز الهوية الذي يقبله الخادم (`Auth:Google:ClientId` أو `Auth:Google:NativeClientIds`). بدونه يظهر «الدخول بجوجل غير مُفعّل» | فارغ |
| `GOOGLE_IOS_CLIENT_ID` | معرّف عميل iOS | فارغ |

```bash
flutter run --dart-define=SANAD_API_BASE=https://api.example --dart-define=GOOGLE_SERVER_CLIENT_ID=xxxx.apps.googleusercontent.com
```

### بناء الإصدار للنشر

```bash
flutter build appbundle --release --obfuscate --split-debug-info=build/symbols --dart-define=SANAD_API_BASE=https://api.example
```

بناء الإصدار على أندرويد **يُرفض** بلا `android/key.properties` (مفتاح الرفع) أو بلا `SANAD_API_BASE` بعنوان `https`، حتى لا تخرج حزمة موقّعة
بمفتاح التطوير أو متجهة إلى `localhost`. لبناء إصدار غير منشور (قياس الحجم، فحص MobSF) عرّف `SANAD_DEV_RELEASE=1` في البيئة.
احفظ `build/symbols` مع كل إصدار منشور. التفاصيل وخطوات المتجر في [قائمة التجربة المغلقة](../docs/flutter-beta-checklist.md).

الدخول الأصلي يحتاج أيضاً (خارج المستودع — من حسابات المشروع):
- **أندرويد:** عميل OAuth من نوع Android في Google Cloud بالحزمة `app.sanad` وبصمة SHA-1 لمفتاح التوقيع (ومفتاح debug للتطوير).
- **iOS:** عميل OAuth من نوع iOS بمعرّف الحزمة `app.sanad`؛ معرّفه في `GOOGLE_IOS_CLIENT_ID`، ومعكوسه في `ios/Flutter/Config.xcconfig` (أدناه). ومعرّف الحزمة في `Auth:Apple:ClientIds` بالخادم للدخول بـ Apple.

## خطط الشيوخ

باب «الرقية» ← «خطط يعدّها شيوخ» (`lib/features/plans/`): خطط من 7 إلى 40 يوماً تنشرها الإدارة بعد المراجعة وإذن المعدّ المكتوب (من «الإدارة ← خطط تطبيق سند»).
- **التصفّح والقراءة بلا حساب:** التسجيل والتقدّم محليان أولاً، ونسخة الخطة تُحفظ فيعمل الورد بلا اتصال. لمن دخل: الأيام المكتملة تُدمج مع الحساب بالاتحاد (خطة جهاز بلا خطة تُتبنّى من الحساب، وخطة الجهاز المختلفة تغلب).
- **ورد اليوم:** بنود الخطة (آية بتلاوتها، ذكر بمصدره، ملاحظة) وعدّاد لكل بند، وورد واحد في اليوم التقويمي. الانقطاع يقابَل بـ«أكمل من حيث توقفت» ولا يُعرض عدد أيام فائتة.
- **غير مبني:** تذكير الخطة من الخادم (الحقل `reminder` يُرسل null)، ومراجعة يوم سابق.
- بطاقة «خطتك مع الشيخ …» في «اليوم» حين تكون لك خطة جارية.

## الختمة

باب «الرقية» ← «ختمة مع أسرتك» (`lib/features/khatma/`): فردية أو جماعية بثلاثين جزءاً. تحتاج حساباً (الدخول بجوجل من ورقة الدخول)، وبقية التطبيق بلا حساب.
- **الجماعية:** المنشئ يدعو برمز من عشرة أحرف يشاركه بأي تطبيق (واتساب مثلاً)، والمدعوّ يدخل «لدي رمز دعوة» ويلصق الرمز أو الرسالة كاملة (يُقترح رمز نُسخ للتوّ)؛ المعاينة بالعنوان وعدد الأعضاء فقط. كل عضو يقرأ جزءه أو جزءاً متاحاً فيصير له، والمنشئ يوزّع المتاح ويجدّد الرمز ويزيل عضواً.
- **للقراءة دون اتصال:** آخر نسخة محفوظة تُعرض مع تنبيه؛ لا كتابة دون اتصال حتى لا يختار عضوان الجزء نفسه. الشاشة تتحدّث كل 20 ثانية وهي ظاهرة وعند العودة من الخلفية.
- **الدعوة بالرابط:** رسالة المشاركة فيها رابط `https://sattuf.github.io/sanad/join/?code=…` (يُغيَّر بـ `SANAD_INVITE_BASE`)؛ الصفحة تعرض الرمز وزراً يفتح التطبيق بالمخطط `sanad://open/khatma/join?code=…`، وزر نسخ لمن لم يثبّته. روابط App Links/Universal Links المباشرة تحتاج نطاقاً نملكه (`assetlinks.json` و`apple-app-site-association`).
- **المواسم:** بطاقة «اليوم» في رمضان وأواخر شعبان تفتح ختمة جديدة بعنوان «ختمة رمضان».

## الأذكار والمواسم

- **أذكار بعد الصلاة** (`/ruqyah/after-prayer`، محتواها في `packages/shared` بتخريجها): في «مواقيت الصلاة» مفتاح لتذكير هادئ بعد كل صلاة بنحو 20 دقيقة لأسبوع قادم (قناة التذكير، بلا صوت منبّه)، ويُجدَّد مع كل فتح.
- **المواسم** (`lib/features/seasons/`): التاريخ الهجري بتقويم أم القرى (حزمة `hijri`) بجانب الميلادي، وبطاقة لموسم اليوم بحديث مخرَّج — الجمعة (الكهف، مع تذكير أسبوعي اختياري العاشرة صباحاً)، وأواخر شعبان ورمضان، وعشر ذي الحجة ويوم عرفة.
- **«استمع»:** مؤقّت نوم (15–60 دقيقة) في المشغّل المصغّر، وتنزيل المقطع للاستماع بلا إنترنت (يُمسح مع «مسح كل البيانات»).

## أداة الشاشة الرئيسية (أندرويد)

`android/app/src/main/kotlin/app/sanad/SanadWidgetProvider.kt` و`lib/features/widget/`: التاريخ الهجري والصلاة القادمة. التطبيق يكتب بيانات ثلاثة أيام عبر `home_widget` كلما حُدّثت المواقيت، والأداة تختار بحسب الساعة وتتحدّث كل نصف ساعة. نصها واسمها في قائمة الأدوات («التاريخ الهجري») محايدان فلا تكشف شيئاً في الوضع المتحفّظ.
- **iOS غير مبني:** يحتاج هدف Widget Extension وApp Group في Xcode (على Mac) — `HomeWidget.saveWidgetData` جاهز ويُتجاهل خطؤه حتى ذلك الحين.

## iOS (iPhone)

المشروع جاهز بنظير كل ما في أندرويد: التلاوة في الخلفية، والتذكيرات المحلية، والبصمة/Face ID، والوضع المتحفّظ (أيقونة «ملاحظاتي» البديلة)،
والموقع التقريبي، والدخول بجوجل وApple، وإشعارات الخادم. الحد الأدنى **iOS 15** (يفرضه Firebase).

| الملف | الغرض |
|---|---|
| `ios/Runner/Runner.entitlements` | الإشعارات (APNs)، والدخول بـ Apple، ومجموعة التطبيق `group.app.sanad` |
| `ios/NotificationService/` | امتداد يكتب نص إشعار الخادم على الجهاز (نظير `showPushNotification`)، محايداً في الوضع المتحفّظ |
| `ios/Runner/PrivacyInfo.xcprivacy` | بيان الخصوصية للمتجر: بلا تتبّع |
| `ios/Flutter/Config.xcconfig` | **محلي ومستثنى من Git** — انسخه من `Config.example.xcconfig`: رقم الفريق `DEVELOPMENT_TEAM` و`GOOGLE_REVERSED_CLIENT_ID` |

### بلا Mac: GitHub Actions (`.github/workflows/ios.yml`)

- **كل تعديل في `ios/`** يبني نسخة المحاكي ونسخة جهاز بلا توقيع على macOS، ويرفع `sanad-ios-simulator` (Runner.app) أثراً للتشغيل.
- **TestFlight:** من تبويب Actions ← iOS ← Run workflow ← فعّل «testflight». يحتاج أسرار المستودع:
  `APPLE_TEAM_ID` و`APPSTORE_KEY_ID` و`APPSTORE_ISSUER_ID` و`APPSTORE_KEY_P8` (مفتاح App Store Connect API بدور Admin أو App Manager،
  من Users and Access ← Integrations). Xcode يوقّع سحابياً، فلا شهادات ولا ملفات تزويد في المستودع.
  والمتغير `SANAD_API_BASE` (عنوان `https` للخادم) إلزامي للرفع، واختيارياً `GOOGLE_IOS_CLIENT_ID` و`GOOGLE_SERVER_CLIENT_ID` وأسرار Firebase أدناه.
  قبل أول رفع: أنشئ التطبيق في App Store Connect بمعرّف الحزمة `app.sanad`.

### على Mac

```bash
cp ios/Flutter/Config.example.xcconfig ios/Flutter/Config.xcconfig   # ثم املأ قيمك
flutter run -d <iPhone> --dart-define=SANAD_API_BASE=https://api.example
```

- **حساب Apple مجاني (Personal Team):** لا يدعم الإشعارات ولا الدخول بـ Apple ولا مجموعات التطبيق؛ للتجربة به احذف هذه القدرات
  من Signing & Capabilities في Xcode (لا تحفظ ذلك في Git). بقية التطبيق يعمل.
- **إشعارات الخادم على iOS:** في Firebase أضف تطبيق iOS بالحزمة `app.sanad` وارفع مفتاح APNs (.p8) في Cloud Messaging،
  ثم مرّر `FIREBASE_IOS_API_KEY` و`FIREBASE_IOS_APP_ID` (من `GoogleService-Info.plist`: ‏`API_KEY` و`GOOGLE_APP_ID`) مع
  `FIREBASE_SENDER_ID` و`FIREBASE_PROJECT_ID`. لا تضف `GoogleService-Info.plist` إلى المشروع.
- `setSecure` (منع لقطات الشاشة) لا مقابل له في iOS؛ «مذكّرتي» تُغطّى من Flutter عند الانتقال للخلفية.

## مصدر واحد — لا يُكتب محتوى أو لون يدوياً هنا

| ما في التطبيق | مصدره | أمر التوليد |
|---|---|---|
| `assets/content/*.json` (المصحف، الأذكار، البرامج، الميزان، الاختبار، أنماط الخطر) | `packages/shared/src` | `node packages/shared/scripts/export-dart.mjs` |
| `lib/theme/tokens.g.dart` (ألوان «سكينة الفجر» فاتح/ليلي) | `frontend/src/styles/index.css` | `node frontend/scripts/export-tokens.mjs` |

يحتاج المولّدان Node 24 (أو 22.18+). CI يعيد التوليد بـ `--check` ويفشل إن لم يطابق المصدر.

## الاختبارات

```bash
flutter test --exclude-tags screenshot
```

- `test/vectors_test.dart`: متجهات التطابق في `packages/shared/test-vectors` — نفسها يشغّلها Vitest على TypeScript.
- `test/today_screen_test.dart`: سلوك «يومي»، والحفظ بصيغة الويب نفسها (`sanad.companion.v1`).
- لقطات المراجعة البصرية بالخطوط الحقيقية (لا تُقارن في CI):

```bash
flutter test --tags screenshot --update-goldens
```

### رحلات المستخدم على جهاز حقيقي (`integration_test/`)

السيناريوهات السبعة في [خطة Flutter §9](../docs/flutter-app-plan.md): التطبيق الحقيقي بإضافاته الأصلية على محاكٍ أو جهاز،
وخادم حقيقي في Development (حسابات العرض). الدخول يتم عبر الـ API ثم يُفتح التطبيق بالجلسة، فيمر بمسار استعادة الجلسة الحقيقي
(دخول جوجل نفسه لا يعمل داخل اختبار). وتعمل أسبوعياً (الأحد) في CI على محاكي أندرويد 16 (`.github/workflows/flutter-e2e.yml`)،
ويمكن تشغيلها يدوياً من تبويب Actions.

```bash
# 1) الخادم (في مجلد المستودع) — المحاكي يصل إلى حاسوبك عبر 10.0.2.2
$env:ASPNETCORE_ENVIRONMENT="Development"; dotnet run --project src/Sanad.Api --urls http://localhost:5080
# 2) المحاكي مشغَّل، ثم من mobile_flutter (من PowerShell: Gradle يحتاج الكتابة في %USERPROFILE%\.gradle)
flutter test integration_test -d emulator-5554 --dart-define=SANAD_API_BASE=http://10.0.2.2:5080
```

- **التطبيق لا يُفتح والاختبار ينتظر بلا نهاية** (وفي `adb logcat`: `START ... DefaultLauncher ... result code=-92`): بقي الوضع المتحفّظ
  مفعّلاً من تجربة يدوية، فأيقونة التطبيق الأساسية معطّلة. أعِدها:
  `adb root; adb shell pm enable app.sanad/app.sanad.DefaultLauncher; adb shell pm disable app.sanad/app.sanad.NotesLauncher; adb unroot`.

## الخطوط
IBM Plex Sans Arabic وAmiri وAmiri Quran في `assets/fonts` برخصة SIL OFL 1.1 (نصوصها مع الملفات).
