import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sanad/app/router.dart';
import 'package:dio/dio.dart';
import 'package:sanad/core/api.dart';
import 'package:sanad/core/audio.dart';
import 'package:sanad/core/geo.dart';
import 'package:sanad/core/session.dart';
import 'package:sanad/features/account/auth.dart';
import 'package:sanad/core/platform_services.dart';
import 'package:sanad/core/vault.dart';
import 'package:sanad/features/journal/journal_store.dart';
import 'package:sanad/features/companion/companion_store.dart';
import 'package:sanad/theme/theme.dart';
import 'package:sanad/features/widget/home_widget_sync.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'vectors_test.dart' show loadContent;

/// يبني التطبيق كاملاً بالمسارات الحقيقية. [location] مسار البداية (الموجّه عام، فنحدده في كل اختبار)،
/// و[audio] صوت وهمي بدل just_audio، و[reduceMotion] يوقف نبض دائرة السكينة حتى يستقر الرسم.
/// حجم الشاشة المرسومة؛ لقطات المتجر (Play تشترط ألا تتجاوز النسبة 2:1) تُبنى بـ --dart-define=SHOT_W=1080 --dart-define=SHOT_H=2160.
const _shotWidth = int.fromEnvironment('SHOT_W', defaultValue: 1170);
const _shotHeight = int.fromEnvironment('SHOT_H', defaultValue: 2532);

Future<SharedPreferences> pumpApp(
  WidgetTester tester, {
  Map<String, Object> prefs = const {},
  String today = '2026-10-15',
  String location = '/today',
  RecitationAudio? audio,
  bool dark = false,
  bool reduceMotion = false,
  FakeDevice? device,
  bool realVault = false,
  FakeServer? server,
  FakeNativeSignIn? native,
  String? refreshToken,
  bool onboarded = true,
  ({double lat, double lng})? deviceLocation,
}) async {
  // سؤال البداية مُجاب افتراضياً؛ اختباره نفسه يمرّر onboarded: false
  SharedPreferences.setMockInitialValues({if (onboarded) 'sanad.onboarding.v1': 'skip', ...prefs});
  final p = await SharedPreferences.getInstance();
  tester.view.physicalSize = const Size(_shotWidth * 1.0, _shotHeight * 1.0);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  if (reduceMotion) {
    tester.platformDispatcher.accessibilityFeaturesTestValue = FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }
  router.go(location);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        prefsProvider.overrideWithValue(p),
        contentProvider.overrideWithValue(loadContent()),
        todayProvider.overrideWithValue(today),
        clockProvider.overrideWithValue(() => DateTime.parse('${today}T10:00:00')),
        recitationAudioProvider.overrideWithValue(audio ?? FakeAudio()),
        biometricKeyStoreProvider.overrideWithValue((device ??= FakeDevice()).bio),
        reminderSchedulerProvider.overrideWithValue(device.reminders),
        homeWidgetBridgeProvider.overrideWithValue(device.widget),
        outboundProvider.overrideWithValue(device.outbound),
        privacyPlatformProvider.overrideWithValue(device.privacy),
        // PBKDF2 مخفّض لتسريع اختبارات الواجهة فقط؛ الصيغة الحقيقية (310 ألفاً) تحرسها vault_test.dart
        vaultCryptoProvider.overrideWithValue(VaultCrypto(iterations: realVault ? pbkdf2Iterations : 1000)),
        // خادم وهمي: لا طلب يخرج من الاختبارات أبداً
        apiProvider.overrideWith(
          (ref) => ApiClient(
            baseUrl: 'https://api.test',
            session: ref.read(sessionProvider.notifier),
            dio: Dio()..httpClientAdapter = (server ?? FakeServer()),
          ),
        ),
        refreshTokenStoreProvider.overrideWithValue(device.refreshStore),
        initialRefreshTokenProvider.overrideWithValue(refreshToken),
        nativeSignInProvider.overrideWithValue(native ?? FakeNativeSignIn()),
        // موقع وهمي: لا يُطلب إذن الموقع من الاختبارات أبداً
        deviceLocationProvider.overrideWithValue(() async => deviceLocation),
      ],
      child: MaterialApp.router(
        debugShowCheckedModeBanner: false,
        locale: const Locale('ar'),
        theme: buildTheme(dark ? Brightness.dark : Brightness.light),
        routerConfig: router,
        builder: (context, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return p;
}

/// يمرّر القائمة الرئيسية حتى يظهر العنصر (القوائم تبني عناصرها عند الحاجة فقط).
/// ثم يرفعه لأعلى القائمة حتى لا يقع تحت شريط التبويب.
/// القائمة العمودية الرئيسية (لا شريط أدوات أفقي داخلها).
final _mainScroll = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first;

Future<void> reveal(WidgetTester tester, Finder f) async {
  await tester.scrollUntilVisible(f, 200, scrollable: _mainScroll);
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
}

/// يعود إلى أعلى القائمة الرئيسية.
Future<void> toTop(WidgetTester tester) async {
  // قفز مباشر: السحب قد يبدأ على نص قابل للتحديد فيصير تحديداً لا تمريراً
  tester.state<ScrollableState>(_mainScroll).position.jumpTo(0);
  await tester.pumpAndSettle();
}

/// صوت وهمي: يحفظ ويشغّل في الذاكرة، والتشغيل يبقى «جارياً» حتى finishCurrent أو stop.
class FakeAudio implements RecitationAudio {
  FakeAudio({Set<String>? cached, this.fail = false}) : cached = cached ?? {};
  final Set<String> cached;
  final played = <String>[];
  bool fail;
  Completer<void>? _playing;
  VoidCallback? _owner;

  @override
  Future<bool> isCached(String url) async => cached.contains(url);

  @override
  Future<void> cache(String url) async {
    if (fail) throw Exception('offline');
    cached.add(url);
  }

  final infos = <NowPlaying?>[];

  @override
  Future<void> playToEnd(String url, {NowPlaying? info, bool stream = false}) {
    played.add(url);
    infos.add(info);
    if (stream) streamed.add(url);
    return (_playing = Completer<void>()).future;
  }

  final streamed = <String>[];
  final seeks = <Duration>[];
  final progressController = StreamController<PlaybackProgress>.broadcast();

  @override
  Stream<PlaybackProgress> get progress => progressController.stream;

  @override
  Future<void> seek(Duration position) async => seeks.add(position);

  void finishCurrent() => _playing?.complete();

  int stops = 0;

  @override
  Future<void> stop() async {
    stops++;
    if (_playing != null && !_playing!.isCompleted) _playing!.complete();
  }

  @override
  Future<void> clearCache() async => cached.clear();

  @override
  Future<void> uncache(String url) async => cached.remove(url);

  bool paused = false;

  @override
  Future<void> pause() async => paused = true;

  @override
  Future<void> resume() async => paused = false;

  @override
  void claim(VoidCallback onPreempted) {
    final prev = _owner;
    _owner = onPreempted;
    if (prev != null && prev != onPreempted) prev();
  }
}

void main() {
  testWidgets('اليوم: التحية وبطاقة «الآن» بورد الوقت، و«ابدأ الورد» يفتح الورد بالعدّاد', (tester) async {
    await pumpApp(tester);
    expect(find.text('صباح الخير'), findsOneWidget);
    expect(find.textContaining('الخميس، ١٥ أكتوبر · '), findsOneWidget);
    expect(find.text('الآن · أذكار الصباح'), findsOneWidget);
    expect(find.text('ابدأ يومك محصّناً'), findsOneWidget);
    // ثلاثة أبواب فقط
    for (final door in ['اليوم', 'الرقية', 'استمع']) {
      expect(find.text(door), findsWidgets);
    }
    expect(find.text('حسابي'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('now-start')));
    await tester.pumpAndSettle();
    expect(find.text('أذكار الصباح والمساء'), findsOneWidget);
    expect(find.text('الآن'), findsOneWidget); // السطر الصغير فوق العنوان
    expect(find.byKey(const ValueKey('wird-counter')), findsOneWidget);
  });

  testWidgets('شريط الخطة بلا خطة يقود للخطط', (tester) async {
    await pumpApp(tester);
    expect(find.text('اختر خطة صغيرة تثبّت وِردك'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('plan-strip')));
    await tester.pumpAndSettle();
    expect(find.text('خطة واحدة، مهام صغيرة كل يوم'), findsOneWidget);
  });

  testWidgets('شريط الخطة مع خطة جارية: «وِرد اليوم» بلا عدّ أيام، ويفتح وِرده', (tester) async {
    await pumpApp(tester, prefs: {
      'sanad.companion.v1': jsonEncode({'activeProgramId': 'foundation-7', 'startedOn': '2026-10-14', 'done': {}, 'activeDays': {}, 'finished': []}),
    });
    expect(find.text('وِرد اليوم'), findsOneWidget);
    expect(find.textContaining('من ٧'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('plan-strip')));
    await tester.pumpAndSettle();
    expect(find.text('وِرد اليوم من «أساس التحصين»'), findsOneWidget);
    expect(find.textContaining('اليوم ٢'), findsNothing);
  });

  testWidgets('حين تحتاج: سكينة شاشة كاملة بزر خروج، وجلسة الرقية تفتح المرشد', (tester) async {
    await pumpApp(tester, reduceMotion: true);
    await reveal(tester, find.byKey(const ValueKey('door-sakina')));
    await tester.tap(find.byKey(const ValueKey('door-sakina')));
    await tester.pumpAndSettle();
    expect(find.text('→ خروج'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    await tester.tap(find.text('→ خروج'));
    await tester.pumpAndSettle();
    await reveal(tester, find.byKey(const ValueKey('door-session')));
    await tester.tap(find.byKey(const ValueKey('door-session')));
    await tester.pumpAndSettle();
    expect(find.text('جلسة رقية'), findsOneWidget);
  });

  testWidgets('أول فتح: «ماذا تريد الآن؟» يقود لبابه ويُحفظ، و«أتصفّح أولاً» يعرض البداية المعتادة', (tester) async {
    final p = await pumpApp(tester, location: '/plan', onboarded: false);
    expect(find.text('ماذا تريد الآن؟'), findsOneWidget);
    expect(find.text('ابدأ رحلتك بخطوة صغيرة'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('intent-protect')));
    await tester.pumpAndSettle();
    expect(p.getString('sanad.onboarding.v1'), 'protect');
    expect(find.text('أساس التحصين'), findsWidgets); // صفحة البرنامج في باب «ارقِ نفسك»

    final q = await pumpApp(tester, location: '/plan', onboarded: false);
    await reveal(tester, find.byKey(const ValueKey('intent-skip')));
    await tester.tap(find.byKey(const ValueKey('intent-skip')));
    await tester.pumpAndSettle();
    expect(q.getString('sanad.onboarding.v1'), 'skip');
    expect(find.text('ابدأ رحلتك بخطوة صغيرة'), findsOneWidget);
  });

  testWidgets('بلا برنامج: دعوة للبدء، والبدء يعرض مهام اليوم الأول', (tester) async {
    await pumpApp(tester, location: '/plan');
    expect(find.text('ابدأ رحلتك بخطوة صغيرة'), findsOneWidget);

    await tester.tap(find.text('ابدأ بـ«أساس التحصين»'));
    await tester.pumpAndSettle();
    expect(find.text('النية قبل العمل'), findsOneWidget);
    await reveal(tester, find.text('الصباح'));
    await reveal(tester, find.text('ذكر الحفظ'));
    // لا أبواب أخرى داخل الخطة
    for (final t in ['مذكّرتي', 'ارقِ نفسك', 'هل هذا صحيح؟', 'ذكّرني كل يوم']) {
      expect(find.text(t, skipOffstage: false), findsNothing);
    }
  });

  testWidgets('إنجاز مهمة يُحفظ بصيغة الويب نفسها (sanad.companion.v1)', (tester) async {
    final p = await pumpApp(tester, location: '/plan', prefs: {
      'sanad.companion.v1': jsonEncode({'activeProgramId': 'foundation-7', 'startedOn': '2026-10-14', 'done': {}, 'activeDays': {}, 'finished': []}),
    });
    final check = find.descendant(of: find.byKey(const ValueKey('task-morning-bismillah-3')), matching: find.byKey(const ValueKey('check')));
    await reveal(tester, check);
    await tester.tap(check);
    await tester.pumpAndSettle();

    final saved = jsonDecode(p.getString('sanad.companion.v1')!) as Map<String, dynamic>;
    expect((saved['done'] as Map).keys, contains('foundation-7:2:morning-bismillah-3'));
    expect((saved['activeDays'] as Map).keys, ['2026-10-15']);
  });

  testWidgets('بضغطة يُقرأ البند و«تم ← التالي» يعلّمه ويفتح ما بعده', (tester) async {
    final p = await pumpApp(tester, location: '/plan', prefs: {
      'sanad.companion.v1': jsonEncode({'activeProgramId': 'foundation-7', 'startedOn': '2026-10-15', 'done': {}, 'activeDays': {}, 'finished': []}),
    });
    // أول بند مفتوح للقراءة مباشرة
    expect(find.byKey(const ValueKey('task-done')), findsOneWidget);
    await reveal(tester, find.byKey(const ValueKey('task-done')));
    await tester.tap(find.byKey(const ValueKey('task-done')));
    await tester.pumpAndSettle();
    final saved = jsonDecode(p.getString('sanad.companion.v1')!) as Map<String, dynamic>;
    expect((saved['done'] as Map), hasLength(1));
    // التالي مفتوح الآن
    expect(find.byKey(const ValueKey('task-done'), skipOffstage: false), findsOneWidget);
  });

  testWidgets('فتح البند يعرض نص الذكر ومصدره من المحتوى المولَّد', (tester) async {
    await pumpApp(tester, location: '/plan', prefs: {
      'sanad.companion.v1': jsonEncode({'activeProgramId': 'foundation-7', 'startedOn': '2026-10-15', 'done': {}, 'activeDays': {}, 'finished': []}),
    });
    final text = find.text(loadContent().item('bismillah-3').text!);
    if (text.evaluate().isEmpty) {
      final row = find.descendant(of: find.byKey(const ValueKey('task-morning-bismillah-3')), matching: find.byKey(const ValueKey('open')));
      await reveal(tester, row);
      await tester.tap(row);
      await tester.pumpAndSettle();
    }
    await reveal(tester, text);
    expect(text, findsOneWidget);
    expect(find.textContaining('سنن أبي داود (5088)'), findsOneWidget);
  });
}

/// أجهزة وهمية: البصمة والتذكير والمشاركة وقناة الخصوصية — تسجّل ما طُلب منها.
class FakeDevice {
  final refreshStore = MemoryRefreshStore();
  final bio = FakeBio();
  final reminders = FakeReminders();
  final widget = FakeHomeWidget();
  final outbound = FakeOutbound();
  final privacy = FakePrivacy();
}

class FakeHomeWidget implements HomeWidgetBridge {
  final writes = <Map<String, String>>[];

  @override
  Future<void> write(Map<String, String> data) async => writes.add(data);
}

class FakeBio implements BiometricKeyStore {
  bool supported = true;
  bool cancel = false;
  List<int>? saved;

  @override
  Future<bool> available() async => supported;

  @override
  Future<void> save(List<int> raw) async => saved = [...raw];

  @override
  Future<Uint8List> read() async {
    if (cancel || saved == null) throw StateError('أُلغيت البصمة');
    return Uint8List.fromList(saved!);
  }

  @override
  Future<void> delete() async => saved = null;
}

class FakeReminders implements ReminderScheduler {
  bool grant = true;
  final scheduled = <int, (int, int)>{};

  /// التذكيرات المجدولة بصوت «الله أكبر».
  final takbirIds = <int>{};
  final neutral = <int, bool>{};

  @override
  Future<bool> requestPermission() async => grant;

  final titles = <int, String>{};
  final routes = <int, String>{};

  @override
  Future<void> scheduleDaily(int id, int hour, int minute, {bool neutral = false, String title = neutralReminderTitle, String route = '/today', bool takbir = false}) async {
    takbir ? takbirIds.add(id) : takbirIds.remove(id);
    scheduled[id] = (hour, minute);
    this.neutral[id] = neutral;
    titles[id] = title;
    routes[id] = route;
  }

  final alarms = <int, DateTime>{};

  final sounds = <int, PrayerSound>{};

  @override
  Future<void> scheduleAlarm(int id, DateTime at, {required String title, String? body, bool neutral = false, String route = '/prayer', PrayerSound sound = PrayerSound.takbir}) async {
    alarms[id] = at;
    sounds[id] = sound;
    titles[id] = title;
    routes[id] = route;
  }

  final once = <int, DateTime>{};
  final weekly = <int, (int, int, int)>{};

  @override
  Future<void> scheduleWeekly(int id, int weekday, int hour, int minute, {required String title, bool neutral = false, String route = '/today', bool takbir = false}) async {
    takbir ? takbirIds.add(id) : takbirIds.remove(id);
    weekly[id] = (weekday, hour, minute);
    titles[id] = title;
    routes[id] = route;
    this.neutral[id] = neutral;
  }

  @override
  Future<void> scheduleOnce(int id, DateTime at, {required String title, String? body, bool neutral = false, String route = '/today'}) async {
    once[id] = at;
    titles[id] = title;
    routes[id] = route;
    this.neutral[id] = neutral;
  }

  @override
  Future<void> cancel(int id) async {
    once.remove(id);
    weekly.remove(id);
    scheduled.remove(id);
    alarms.remove(id);
    neutral.remove(id);
  }
}

class FakeOutbound implements Outbound {
  final shared = <({String name, String mimeType, Uint8List bytes})>[];
  final opened = <Uri>[];
  final sharedTexts = <String>[];

  @override
  Future<void> shareFile(Uint8List bytes, {required String name, required String mimeType, String? text}) async =>
      shared.add((name: name, mimeType: mimeType, bytes: bytes));

  @override
  Future<void> shareText(String text) async => sharedTexts.add(text);

  @override
  Future<void> openUrl(Uri url) async => opened.add(url);
}

class FakePrivacy implements PrivacyPlatform {
  final calls = <(String, bool)>[];

  @override
  Future<void> setSecure(bool on) async => calls.add(('setSecure', on));

  @override
  Future<void> setNeutralIcon(bool on) async => calls.add(('setNeutralIcon', on));
}

/// خادم وهمي لـ Dio: يردّ حسب «الطريقة المسار»، ويسجّل الطلبات. مسار غير معرّف = بلا اتصال.
class FakeServer implements HttpClientAdapter {
  final routes = <String, ResponseBody Function(RequestOptions)>{};
  final requests = <RequestOptions>[];

  void on(String route, ResponseBody Function(RequestOptions r) respond) => routes[route] = respond;

  /// ردّ JSON ثابت.
  void json(String route, Object? body, [int status = 200]) => on(route, (_) => jsonBody(body, status));

  List<RequestOptions> calls(String route) => requests.where((r) => '${r.method} ${r.uri.path}' == route).toList();

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    final respond = routes['${options.method} ${options.uri.path}'];
    if (respond == null) throw DioException.connectionError(requestOptions: options, reason: 'offline');
    return respond(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody jsonBody(Object? body, [int status = 200]) => ResponseBody.fromString(
      body == null ? '' : jsonEncode(body),
      status,
      headers: {
        'content-type': ['application/json'],
      },
    );

class MemoryRefreshStore implements RefreshTokenStore {
  String? token;

  @override
  Future<String?> read() async => token;

  @override
  Future<void> write(String? t) async => token = t;
}

class FakeNativeSignIn implements NativeSignIn {
  @override
  bool googleConfigured = true;
  bool appleOnDevice = false;
  String? idToken = 'google-id-token';

  @override
  Future<bool> appleAvailable() async => appleOnDevice;

  @override
  Future<String?> googleIdToken() async => idToken;

  @override
  Future<({String identityToken, String rawNonce, String? name})?> apple() async =>
      (identityToken: 'apple-token', rawNonce: 'raw-nonce', name: 'سالم');
}

/// خادم بجلسة قائمة: الملف يطلب رمز وصول كالخادم الحقيقي، فيُجدَّد صامتاً أول مرة.
FakeServer signedInServer() => FakeServer()
  ..json('POST /api/v1/auth/refresh', {'accessToken': 'a1', 'refreshToken': 'r1'})
  ..on(
    'GET /api/v1/me',
    (r) => r.headers['Authorization'] == null
        ? jsonBody(null, 401)
        : jsonBody({
            'id': 'u1',
            'displayName': 'سالم',
            'roles': ['Beneficiary'],
            'activeConsents': ['TermsOfService', 'PrivacyPolicy'],
          }),
  );
