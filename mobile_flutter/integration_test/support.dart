import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sanad/app/router.dart';
import 'package:sanad/core/api.dart';
import 'package:sanad/core/audio.dart' show apiBase;
import 'package:sanad/core/session.dart';
import 'package:sanad/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

/*
  عُدّة رحلات المستخدم على جهاز حقيقي أو محاكٍ (docs/flutter-app-plan.md §9):
  التطبيق الحقيقي بإضافاته الأصلية، وخادم حقيقي في Development (حسابات العرض) على SANAD_API_BASE
  — من محاكي أندرويد: http://10.0.2.2:<port>، ومن محاكي iOS: http://127.0.0.1:<port>.
*/

const demoPassword = 'Demo-Pass-123';
const beneficiaryEmail = 'beneficiary@sanad.local';
const sheikhEmail = 'sheikh@sanad.local';

/// الشيخ التجريبي مختص، والتحقق الثنائي إلزامي له (ADR-0025). بذور التطوير تعدّ له مفتاحاً ثابتاً من هذا النص
/// (DevDataSeeder.DemoSheikhTotpSeed)، كما في frontend/e2e/helpers.ts.
const demoSheikhTotpSeed = 'sanad-dev-sheikh-totp';

/// رمز TOTP بست خانات (RFC 6238، SHA-1، 30 ثانية) — المفتاح هو بايتات النص نفسها.
String totp([String seed = demoSheikhTotpSeed, DateTime? at]) {
  final step = (at ?? DateTime.now()).millisecondsSinceEpoch ~/ 1000 ~/ 30;
  final counter = ByteData(8)..setInt64(0, step);
  final h = Hmac(sha1, ascii.encode(seed)).convert(counter.buffer.asUint8List()).bytes;
  final o = h[h.length - 1] & 0xf;
  final bin = ((h[o] & 0x7f) << 24) | (h[o + 1] << 16) | (h[o + 2] << 8) | h[o + 3];
  return (bin % 1000000).toString().padLeft(6, '0');
}

/// طلبات الاختبار نفسه إلى الخادم (التهيئة، وفعل الطرف الآخر كالشيخ)، من الجهاز.
class TestApiClient {
  final _http = HttpClient()..connectionTimeout = const Duration(seconds: 10);

  Future<dynamic> send(String method, String path, {Object? body, String? token}) async {
    final req = await _http.openUrl(method, Uri.parse('$apiBase$path'));
    req.headers.contentType = ContentType.json;
    if (token != null) req.headers.set('Authorization', 'Bearer $token');
    if (method == 'POST') req.headers.set('Idempotency-Key', '${DateTime.now().microsecondsSinceEpoch}-${path.hashCode}');
    if (body != null) req.write(jsonEncode(body));
    final res = await req.close();
    final text = await res.transform(utf8.decoder).join();
    if (res.statusCode >= 400) throw HttpException('$method $path → ${res.statusCode} $text');
    return text.isEmpty ? null : jsonDecode(text);
  }

  Future<({String access, String refresh})> login(String email, [String password = demoPassword]) async {
    var j = await send('POST', '/api/v1/auth/login/email', body: {'email': email, 'password': password}) as Map<String, dynamic>;
    // المختص يُطلب منه رمز التحقق الثنائي قبل الرموز
    if (j['stage'] == 'RequiresTwoFactorCode') {
      j = await send('POST', '/api/v1/auth/login/2fa/verify', body: {'ticket': j['ticket'], 'code': totp()}) as Map<String, dynamic>;
    }
    return (access: j['accessToken'] as String, refresh: j['refreshToken'] as String);
  }

  /// حساب جديد بموافقتيه — لرحلة الحذف، فلا يُحذف حساب عرض.
  Future<({String email, String access, String refresh})> register() async {
    final email = 'e2e-${DateTime.now().millisecondsSinceEpoch}@sanad.test';
    final j = await send('POST', '/api/v1/auth/register/email', body: {
      'email': email,
      'password': 'Strong-Pass-123',
      'displayName': 'مستفيد الرحلات',
      'acceptTerms': true,
      'acceptPrivacyPolicy': true,
    }) as Map<String, dynamic>;
    return (email: email, access: j['accessToken'] as String, refresh: j['refreshToken'] as String);
  }

  /// هل يقبل الخادم رمز التحديث؟ (بعد الخروج أو الحذف يجب ألا يقبله)
  Future<bool> refreshAccepted(String refresh) async {
    try {
      await send('POST', '/api/v1/auth/refresh', body: {'refreshToken': refresh});
      return true;
    } on HttpException {
      return false;
    }
  }
}

/// تشغيل نظيف: لا تفضيلات ولا جلسة محفوظة من رحلة سابقة، ثم [session] إن أُعطي (كأن المستخدم دخل قبل الإغلاق).
Future<void> boot(WidgetTester tester, {String? session, bool offline = false, bool clean = true}) async {
  if (clean) {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    // سؤال البداية مُجاب، لتبدأ الرحلات من «يومي» المعتاد؛ رحلة السؤال نفسه في اختبارات الواجهة
    await prefs.setString('sanad.onboarding.v1', 'skip');
    await SecureRefreshTokenStore().write(session);
  }
  await startApp(overrides: [
    // بلا شبكة: منفذ مغلق يرفض الاتصال فوراً — كوضع الطيران من منظور التطبيق
    if (offline)
      apiProvider.overrideWith((ref) => ApiClient(baseUrl: '${Platform.isIOS ? 'http://127.0.0.1' : 'http://10.0.2.2'}:9', session: ref.read(sessionProvider.notifier))),
  ]);
  // الموجّه كائن عام يبقى بين «إعادات الفتح» في العملية نفسها؛ الفتح الحقيقي يبدأ دائماً من «يومي»
  router.go('/today');
  await settle(tester);
}

/// شاشة الخطة (/plan): بداية البرنامج ومهام اليوم — في تصميم v2 لم تعد على «اليوم» نفسه.
Future<void> openPlan(WidgetTester tester) async {
  router.go('/plan');
  await settle(tester);
}

/// pumpAndSettle بزمن حقيقي محدود: الحركات المتكررة (السكينة، المصباح) لا تستقر أبداً.
Future<void> settle(WidgetTester tester, [Duration max = const Duration(seconds: 3)]) async {
  final end = DateTime.now().add(max);
  do {
    await tester.pump(const Duration(milliseconds: 100));
  } while (tester.binding.hasScheduledFrame && DateTime.now().isBefore(end));
}

/// ينتظر ظهور عنصر يأتي من الشبكة أو من الوقت الفعلي (SignalR) حتى [timeout].
/// [scroll]: العنصر في قائمة كسولة قد يقع تحت حافة الشاشة (كنتائج الدليل تحت المدينة والمرشّحات)،
/// فلا يُبنى حتى يُمرَّر إليه — فنمرّر القائمة العمودية نزولاً أثناء الانتظار.
Future<void> waitFor(WidgetTester tester, Finder finder, {Duration timeout = const Duration(seconds: 20), bool scroll = false}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 250));
    if (finder.evaluate().isNotEmpty) return;
    if (scroll && _mainScroll.evaluate().isNotEmpty) {
      await tester.drag(_mainScroll.first, const Offset(0, -250), warnIfMissed: false);
    }
  }
  // ما على الشاشة لحظة الفشل: يكفي غالباً لمعرفة السبب دون إعادة التشغيل
  throw TestFailure('لم يظهر خلال ${timeout.inSeconds} ث: $finder\n— الشاشة الآن —\n${screenText(tester)}');
}

final _mainScroll = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);

/// يمرّر القائمة العمودية حتى يظهر العنصر، ثم ينقر عليه.
Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  // على جهاز حقيقي تبقى لوحة المفاتيح بعد الكتابة فتغطي الأزرار أسفلها
  FocusManager.instance.primaryFocus?.unfocus();
  await settle(tester);
  if (finder.hitTestable().evaluate().isEmpty) {
    await tester.scrollUntilVisible(finder, 250, scrollable: _mainScroll.first, maxScrolls: 80);
    await settle(tester);
  }
  await tester.tap(finder.hitTestable().first);
  await settle(tester);
}

/// كل نص ظاهر على الشاشة الآن.
String screenText(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text))
    .map((t) => t.data ?? t.textSpan?.toPlainText() ?? '')
    .followedBy(tester.widgetList<RichText>(find.byType(RichText)).map((r) => r.text.toPlainText()))
    .join('\n');

ProviderContainer containerOf(WidgetTester tester) => ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));

/// كتابة في حقل على جهاز حقيقي: يُنقر الحقل ليأخذ التركيز أولاً (بعد إرسال سابق قد لا يكون مركَّزاً
/// فتضيع الكتابة)، ثم يُتحقق أن النص وصل فعلاً.
Future<void> typeInto(WidgetTester tester, Finder field, String text) async {
  final input = find.descendant(of: field, matching: find.byType(EditableText), matchRoot: true).first;
  await tester.tap(input);
  await settle(tester);
  await tester.enterText(input, text);
  await settle(tester);
  final actual = tester.widget<EditableText>(input).controller.text;
  if (actual != text) throw TestFailure('لم تصل الكتابة إلى الحقل: "$actual" بدل "$text"');
}
