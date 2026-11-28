# بناء نسخة Google Play في GitHub Actions

المسار `.github/workflows/android-release.yml` يبني `app-release.aab` موقّعاً بمفتاح الرفع، للإصدار بلا خادم
(`--dart-define=SANAD_SERVERLESS=true`)، بعد `flutter analyze` والاختبارات، ثم يتحقق أن التوقيع بمفتاح الرفع
لا بمفتاح التطوير، ويرفع الحزمة ملفاً للتنزيل (يبقى ١٤ يوماً). المفتاح يُكتب في مجلد مؤقت للتشغيل ويُحذف في آخره.

## مرة واحدة: أضف الأسرار الأربعة

في GitHub: المستودع ← **Settings** ← **Secrets and variables** ← **Actions** ← **New repository secret**.

| السر | قيمته |
|---|---|
| `ANDROID_UPLOAD_KEYSTORE_BASE64` | ملف `sanad-upload.jks` بترميز base64 (الأمر أدناه) |
| `ANDROID_UPLOAD_KEYSTORE_PASSWORD` | `storePassword` من `mobile_flutter/android/key.properties` |
| `ANDROID_UPLOAD_KEY_ALIAS` | `keyAlias` (عادة `upload`) |
| `ANDROID_UPLOAD_KEY_PASSWORD` | `keyPassword` |

ترميز الملف على Windows (PowerShell)، ثم الصق محتوى `sanad-upload.b64.txt` كاملاً في السر الأول واحذف الملف:

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("$HOME\sanad-upload.jks")) | Set-Content -NoNewline "$HOME\sanad-upload.b64.txt"
```

على macOS أو Linux:

```bash
base64 < ~/sanad-upload.jks | tr -d '\n' > ~/sanad-upload.b64.txt
```

لا تضع المفتاح ولا كلماته في الكود ولا في المحادثات. احتفظ بنسخة من `sanad-upload.jks` خارج GitHub أيضاً.

## كل إصدار

1. ارفع `version` في `mobile_flutter/pubspec.yaml` (رقم البناء بعد `+` أكبر من آخر رقم في Play) و`appVersion` في
   `mobile_flutter/lib/features/update/app_update.dart` بالإصدار نفسه، وادمج في `main`.
2. **Actions** ← **Android release** ← **Run workflow** على `main`. أو ادفع وسماً بالإصدار: `git tag v1.1.0 && git push origin v1.1.0`
   (يُرفض الوسم إن لم يطابق pubspec).
3. حين ينتهي التشغيل: افتح صفحته ← **Artifacts** ← نزّل `sanad-<الإصدار>-<رقم البناء>-aab` (ملف zip فيه `app-release.aab`).
4. Play Console ← الإصدار ← مسار الاختبار ← **Create new release** ← ارفع `app-release.aab`.

## إن فشل

- **«أسرار ناقصة»**: أضف المذكور في رسالة الخطأ.
- **«تعذّر فتح المفتاح»**: الترميز ناقص أو الكلمة أو الاسم خطأ.
- **فشل كل المهام خلال ثوانٍ قبل أن تبدأ**: GitHub Actions نفسه لا يعمل على الحساب (حد الإنفاق أو الفوترة):
  Settings ← Billing and plans.
