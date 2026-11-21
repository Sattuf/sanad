# نشر خادم سند على الخطة المجانية (Supabase + استضافة حاويات)

Supabase يقدّم **قاعدة PostgreSQL وتخزين الملفات** فقط. خادمنا ASP.NET يعمل في حاوية على منصة استضافة (Fly.io أو Render أو غيرهما) من `Dockerfile` في جذر المستودع.

| الجزء | أين | ملاحظة |
|---|---|---|
| القاعدة | مشروع Supabase `sanad` (eu-central-1، المرجع `scufljqeomwdaocgawix`) | الترحيلات تُطبَّق عند الإقلاع (`Database__ApplyMigrationsOnStartup=true`) |
| الملفات | Supabase Storage عبر واجهة S3 | القرص المحلي في الحاوية يُمحى عند كل نشر، فلا تُستعمل `Storage__Provider=Local` |
| الخادم | حاوية بنسخة واحدة | `Deployment__SingleInstance=true` يغني عن Redis |
| الإشعارات المحلية | على الجهاز | لا تحتاج Firebase |
| إشعار الختمة | FCM من الخادم | اختياري (`Fcm__ServiceAccountJson`) |

## الخطوات
1. من لوحة Supabase: Project Settings ← Database ← **Reset database password**، ثم انسخ سلسلة **Session pooler**.
2. Storage ← أنشئ حاوية خاصة `sanad-media`، ثم Settings ← S3 Connection ← أنشئ مفتاح وصول.
3. Google Cloud: أنشئ عميل OAuth من نوع Web (للتحقق في الخادم) وعميل Android بالبصمة SHA-1، ثم ضع معرّف عميل الويب في `Auth__Google__NativeClientIds__0` (جمهور رمز الهوية للتطبيق). لا تضع `Auth__Google__ClientId` إلا إن فعّلت جوجل للويب، لأنه يشترط سرّ العميل.
4. انسخ `deploy/sanad-api.env.example` كأسرار في المنصة واملأ القيم.
5. انشر الحاوية، وتحقق من `GET /health/ready` ثم `GET /api/v1/auth/providers` (يجب أن يظهر `emailSignUp:false` و`phoneSignIn:false`).
6. ابنِ التطبيق بعنوان الخادم: `--dart-define=SANAD_API_BASE=https://<عنوان-الخادم>` و`--dart-define=GOOGLE_SERVER_CLIENT_ID=<معرّف عميل الويب نفسه>`.

## ملاحظات
- الخطط المجانية قد تُنيم الخادم عند الخمول فيبطؤ أول طلب بعد توقف.
- تسجيل الدخول بجوجل فقط: إغلاق البريد والهاتف يتم بالإعدادين `Auth__EmailSignUp__Enabled` و`Auth__PhoneSignIn__Enabled`؛ دخول الموظفين بالبريد وكلمة المرور والتحقق الثنائي يبقى.
- Sign in with Apple مطلوب في App Store إن عُرض جوجل؛ لا يخص Google Play.
