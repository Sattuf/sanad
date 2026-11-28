import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sanad/core/api.dart';
import 'package:sanad/core/audio.dart';
import 'package:sanad/core/platform_services.dart';
import 'package:sanad/core/session.dart';
import 'package:sanad/features/companion/companion_store.dart';
import 'package:sanad/features/update/app_update.dart';
import 'package:sanad/theme/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'today_screen_test.dart' show FakeAudio, FakeDevice, FakeServer;

/*
  التحديث الإجباري (lib/features/update/app_update.dart): إصدار أقدم من الحد الذي يعلنه الخادم يُحجب بشاشة
  «تحديث مطلوب»، والحجب لا يقع إلا بردّ صريح من الخادم — بلا شبكة أو بردّ تالف يعمل التطبيق كما هو.
*/

const _route = 'GET /api/v1/public/app/min-version';
const _prefsKey = 'sanad.update.v1';

Map<String, Object?> _min({String android = '0.0.0', String ios = '0.0.0', String? androidStoreUrl, String? iosStoreUrl}) =>
    {'ios': ios, 'android': android, 'iosStoreUrl': iosStoreUrl, 'androidStoreUrl': androidStoreUrl};

Future<FakeDevice> _pump(
  WidgetTester tester, {
  FakeServer? server,
  Map<String, Object> prefs = const {},
  String version = '1.4.0',
  bool dark = false,
  FakeAudio? audio,
  DateTime Function()? clock,
  StoreUpdates? store,
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final p = await SharedPreferences.getInstance();
  final device = FakeDevice();
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        prefsProvider.overrideWithValue(p),
        appVersionProvider.overrideWithValue(version),
        storeUpdatesProvider.overrideWithValue(store ?? FakeStore()),
        clockProvider.overrideWithValue(clock ?? () => DateTime.parse('2026-10-15T10:00:00')),
        outboundProvider.overrideWithValue(device.outbound),
        recitationAudioProvider.overrideWithValue(audio ?? FakeAudio()),
        biometricKeyStoreProvider.overrideWithValue(device.bio),
        refreshTokenStoreProvider.overrideWithValue(device.refreshStore),
        apiProvider.overrideWith(
          (ref) => ApiClient(
            baseUrl: 'https://api.test',
            session: ref.read(sessionProvider.notifier),
            dio: Dio()..httpClientAdapter = (server ?? FakeServer()),
          ),
        ),
      ],
      child: MaterialApp(
        locale: const Locale('ar'),
        theme: buildTheme(dark ? Brightness.dark : Brightness.light),
        builder: (context, child) => Directionality(textDirection: TextDirection.rtl, child: UpdateGate(child: child!)),
        home: const Scaffold(body: Center(child: Text('التطبيق'))),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return device;
}

class FakeStore implements StoreUpdates {
  FakeStore([this.update]);
  StoreUpdate? update;
  int installs = 0;

  @override
  Future<StoreUpdate?> check() async => update;

  @override
  Future<bool> install() async {
    installs++;
    return true;
  }
}

void main() {
  group('التحديث من Google Play', () {
    testWidgets('إصدار أحدث في Play: شريط «تحديث جديد متاح»، و«حدّث الآن» يفتح شاشة Play', (tester) async {
      final store = FakeStore((priority: 0, immediateAllowed: true, versionCode: 2));
      await _pump(tester, store: store);
      expect(find.text('التطبيق'), findsOneWidget); // التطبيق يعمل تحته
      expect(find.text('تحديث جديد متاح'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('store-update-now')));
      await tester.pumpAndSettle();
      expect(store.installs, 1);
      expect(find.text('تحديث جديد متاح'), findsNothing);
    });

    testWidgets('«لاحقاً» يؤجّله ثلاثة أيام لهذا الإصدار', (tester) async {
      final store = FakeStore((priority: 0, immediateAllowed: true, versionCode: 2));
      var now = DateTime.parse('2026-10-15T10:00:00');
      await _pump(tester, store: store, clock: () => now);
      await tester.tap(find.byKey(const ValueKey('store-update-later')));
      await tester.pumpAndSettle();
      expect(find.text('تحديث جديد متاح'), findsNothing);

      now = now.add(const Duration(days: 1));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('تحديث جديد متاح'), findsNothing);

      now = now.add(const Duration(days: 3));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('تحديث جديد متاح'), findsOneWidget);
    });

    testWidgets('أولوية عالية من Play Console: شاشة Play مباشرة بلا سؤال', (tester) async {
      final store = FakeStore((priority: 5, immediateAllowed: true, versionCode: 3));
      await _pump(tester, store: store);
      expect(store.installs, 1);
      expect(find.text('تحديث جديد متاح'), findsNothing);
    });

    testWidgets('لا إصدار أحدث (أو غير مثبّت من Play): لا شيء يظهر', (tester) async {
      await _pump(tester, store: FakeStore());
      expect(find.text('تحديث جديد متاح'), findsNothing);
    });
  });


  test('الإصدار في الكود يطابق pubspec.yaml', () {
    final version = RegExp(r'^version:\s*([0-9.]+)', multiLine: true).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1);
    expect(appVersion, version);
  });

  group('مقارنة الإصدارات', () {
    test('بالأرقام لا بالحروف', () {
      expect(compareVersions('1.9.0', '1.10.0'), -1);
      expect(compareVersions('2.0.0', '1.99.99'), 1);
      expect(compareVersions('1.2.3', '1.2.3'), 0);
      expect(compareVersions('1.2.3', '1.2.4'), -1);
    });

    test('رقم البناء واللاحقة يُهملان، والجزء الناقص صفر', () {
      expect(compareVersions('1.2.3+45', '1.2.3'), 0);
      expect(compareVersions('1.2.3-beta', '1.2.3'), 0);
      expect(compareVersions('1.2', '1.2.0'), 0);
      expect(compareVersions('1', '1.0.1'), -1);
    });

    test('قيمة تالفة تُعدّ 0.0.0 فلا تحجب أحداً', () {
      expect(compareVersions('1.0.0', ''), 1);
      expect(compareVersions('1.0.0', 'أحدث'), 1);
      expect(compareVersions('1.0.0', 'x.y.z'), 1);
    });
  });

  group('بوابة التحديث', () {
    testWidgets('إصدار مدعوم: التطبيق يعمل كما هو', (tester) async {
      final server = FakeServer()..json(_route, _min(android: '1.4.0'));
      await _pump(tester, server: server);
      expect(find.text('التطبيق'), findsOneWidget);
      expect(find.text('تحديث مطلوب'), findsNothing);
      expect(server.calls(_route), hasLength(1));
      // الطلب عام: لا رمز وصول فيه
      expect(server.calls(_route).single.headers.containsKey('Authorization'), isFalse);
    });

    testWidgets('إصدار أقدم من الحد: شاشة التحديث وحدها، وزرها يفتح المتجر', (tester) async {
      final server = FakeServer()..json(_route, _min(android: '1.5.0', androidStoreUrl: 'https://play.google.com/store/apps/details?id=app.sanad'));
      final device = await _pump(tester, server: server);
      expect(find.text('تحديث مطلوب'), findsOneWidget);
      expect(find.text('التطبيق'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('update-app')));
      expect(device.outbound.opened, [Uri.parse('https://play.google.com/store/apps/details?id=app.sanad')]);
    });

    testWidgets('الحد لكل منصة على حدة', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final server = FakeServer()..json(_route, _min(android: '9.0.0', ios: '1.0.0'));
      await _pump(tester, server: server);
      expect(find.text('التطبيق'), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('iOS بلا رابط متجر: إرشاد نصي بلا زر', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await _pump(tester, server: FakeServer()..json(_route, _min(ios: '2.0.0')));
      expect(find.text('تحديث مطلوب'), findsOneWidget);
      expect(find.byKey(const ValueKey('update-app')), findsNothing);
      expect(find.textContaining('متجر التطبيقات'), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('رابط متجر غير https يُهمل ويُفتح رابط Play الثابت', (tester) async {
      for (final bad in ['http://evil.example/app.apk', 'intent://evil#Intent;end', 'javascript:alert(1)', '']) {
        final device = await _pump(tester, server: FakeServer()..json(_route, _min(android: '2.0.0', androidStoreUrl: bad)));
        await tester.tap(find.byKey(const ValueKey('update-app')));
        expect(device.outbound.opened, [Uri.parse('https://play.google.com/store/apps/details?id=app.sanad')], reason: bad);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('بلا شبكة: لا حجب', (tester) async {
      await _pump(tester, server: FakeServer());
      expect(find.text('التطبيق'), findsOneWidget);
    });

    testWidgets('ردّ تالف أو خطأ خادم: لا حجب', (tester) async {
      for (final server in [
        FakeServer()..json(_route, {'android': 5, 'ios': null}),
        FakeServer()..json(_route, ['2.0.0']),
        FakeServer()..json(_route, {'title': 'خطأ'}, 500),
        FakeServer()..json(_route, _min(android: 'أحدث')),
      ]) {
        await _pump(tester, server: server);
        expect(find.text('التطبيق'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('حجب محفوظ يبقى بلا شبكة، ومن أول إطار', (tester) async {
      await _pump(tester, server: FakeServer(), prefs: {_prefsKey: '{"min":"2.0.0","url":null}'});
      expect(find.text('تحديث مطلوب'), findsOneWidget);
      expect(find.text('التطبيق'), findsNothing);
    });

    testWidgets('بعد تحديث التطبيق يزول الحجب المحفوظ', (tester) async {
      await _pump(tester, server: FakeServer(), prefs: {_prefsKey: '{"min":"2.0.0","url":null}'}, version: '2.0.0');
      expect(find.text('التطبيق'), findsOneWidget);
    });

    testWidgets('الخادم يخفض الحد: يزول الحجب عند العودة للتطبيق', (tester) async {
      final server = FakeServer()..json(_route, _min(android: '2.0.0'));
      await _pump(tester, server: server);
      expect(find.text('تحديث مطلوب'), findsOneWidget);

      server.json(_route, _min(android: '1.0.0'));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('التطبيق'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(_prefsKey), contains('1.0.0'));
    });

    testWidgets('الخادم يرفع الحد والتطبيق مفتوح: يُحجب عند العودة، ويتوقف الصوت', (tester) async {
      final server = FakeServer()..json(_route, _min(android: '1.0.0'));
      final audio = FakeAudio();
      var now = DateTime.parse('2026-10-15T10:00:00');
      await _pump(tester, server: server, audio: audio, clock: () => now);
      expect(find.text('التطبيق'), findsOneWidget);

      server.json(_route, _min(android: '2.0.0'));
      // عودة بعد دقائق: لا طلب جديد (مهلة ساعة بين فحصين)
      now = now.add(const Duration(minutes: 10));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(server.calls(_route), hasLength(1));
      expect(find.text('التطبيق'), findsOneWidget);

      now = now.add(const Duration(hours: 1));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(server.calls(_route), hasLength(2));
      expect(find.text('تحديث مطلوب'), findsOneWidget);
      expect(audio.stops, greaterThan(0));
    });
  });

  group('شاشة التحديث: إمكانية الوصول', () {
    for (final dark in [false, true]) {
      testWidgets('الإرشادات${dark ? ' — ليلي' : ''}', (tester) async {
        final semantics = tester.ensureSemantics();
        await _pump(tester, server: FakeServer()..json(_route, _min(android: '2.0.0')), dark: dark);
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        semantics.dispose();
      });
    }

    testWidgets('خط 200% على شاشة صغيرة دون انكسار', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _pump(tester, server: FakeServer()..json(_route, _min(android: '2.0.0')));
      tester.view.physicalSize = const Size(640, 960);
      tester.view.devicePixelRatio = 2;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('تحديث مطلوب'), findsOneWidget);
    });
  });
}
