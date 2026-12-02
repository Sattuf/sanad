import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sanad/core/audio.dart';

import 'today_screen_test.dart' show FakeAudio, FakeDevice, FakeServer, jsonBody, pumpApp, reveal;

Map<String, dynamic> track(String id, String title, {String category = 'QuranRecitation', String kind = 'StoredAudio', String? description}) => {
      'id': id,
      'title': title,
      'sourceLabel': 'مشاري العفاسي',
      'description': description,
      'category': category,
      'durationSeconds': 125,
      'audioUrl': kind == 'StoredAudio' ? '/api/v1/library/tracks/$id/audio' : null,
      'mediaKind': kind,
      'youTubeVideoId': kind == 'YouTube' ? 'abc123' : null,
      'sourceUrl': null,
    };

/// مكتبة وهمية تصفّي بالتصنيف والبحث كالخادم، ومفضلة تتغيّر بالإضافة والحذف.
FakeServer libraryServer({List<Map<String, dynamic>>? tracks, Set<String>? favorites}) {
  final all = tracks ??
      [
        track('t1', 'سورة الفاتحة', description: 'تلاوة مرتّلة'),
        track('t2', 'دعاء الكرب', category: 'Dua'),
        track('t3', 'أذكار الصباح', category: 'Adhkar', kind: 'YouTube'),
      ];
  final fav = favorites ?? <String>{};
  return FakeServer()
    ..json('POST /api/v1/auth/refresh', {'accessToken': 'a1', 'refreshToken': 'r1'})
    ..on('GET /api/v1/library', (r) {
      final c = r.uri.queryParameters['category'];
      final q = r.uri.queryParameters['q'];
      return jsonBody(all.where((t) => (c == null || t['category'] == c) && (q == null || (t['title'] as String).contains(q))).toList());
    })
    ..on('GET /api/v1/me/favorites', (_) => jsonBody(all.where((t) => fav.contains(t['id'])).toList()))
    ..on('POST /api/v1/me/favorites', (r) {
      fav.add((jsonDecode(r.data as String) as Map)['audioTrackId'] as String);
      return jsonBody(null, 204);
    })
    ..on('DELETE /api/v1/me/favorites/t1', (_) {
      fav.remove('t1');
      return jsonBody(null, 204);
    })
    ..json('POST /api/v1/library/tracks/t1/share-link', {'shortCode': 'xyz', 'publicPath': '/s/xyz'});
}

void main() {
  testWidgets('بلا جلسة: الاستماع متاح، والقلب يفتح ورقة جوجل ثم يحفظ المقطع', (tester) async {
    final server = libraryServer()
      ..json('POST /api/v1/auth/google/native', {'userId': 'u1', 'stage': 'Succeeded', 'isNewUser': false, 'accessToken': 'a1', 'refreshToken': 'r1', 'ticket': null})
      ..json('GET /api/v1/me', {
        'id': 'u1',
        'displayName': 'سالم',
        'email': 's@example.com',
        'roles': ['Beneficiary'],
        'activeConsents': ['TermsOfService', 'PrivacyPolicy'],
      });
    await pumpApp(tester, location: '/library', server: server);
    expect(find.text('سورة الفاتحة'), findsOneWidget);
    // القائمة تُطلب بلا رمز دخول
    expect(server.calls('GET /api/v1/library').single.headers['Authorization'], isNull);
    expect(server.calls('GET /api/v1/me/favorites'), isEmpty);

    await tester.tap(find.byKey(const ValueKey('fav-t1')));
    await tester.pumpAndSettle();
    expect(find.text('احفظها في مفضلتك'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('sheet-google')));
    await tester.pumpAndSettle();
    expect(server.calls('POST /api/v1/auth/google/native'), hasLength(1));
    expect(find.text('احفظها في مفضلتك'), findsNothing);
    expect(jsonDecode(server.calls('POST /api/v1/me/favorites').single.data as String), {'audioTrackId': 't1'});
    expect(find.byTooltip('إزالة من المفضلة'), findsOneWidget);
  });

  testWidgets('بلا جلسة: «ليس الآن» يغلق الورقة ولا يحفظ شيئاً', (tester) async {
    final server = libraryServer();
    await pumpApp(tester, location: '/library', server: server);
    await tester.tap(find.byKey(const ValueKey('fav-t1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sheet-not-now')));
    await tester.pumpAndSettle();
    expect(server.calls('POST /api/v1/me/favorites'), isEmpty);
    expect(find.byTooltip('أضف للمفضلة'), findsWidgets);
  });

  testWidgets('المقاطع بمصدرها وتصنيفها ومدّتها، والتصنيف والبحث يُرسلان للخادم', (tester) async {
    final server = libraryServer();
    await pumpApp(tester, location: '/library', server: server, refreshToken: 'r1');
    expect(find.text('سورة الفاتحة'), findsOneWidget);
    expect(find.text('مشاري العفاسي · تلاوات'), findsOneWidget);
    expect(find.text('2:05'), findsNWidgets(3));

    await tester.tap(find.byKey(const ValueKey('category-Dua')));
    await tester.pumpAndSettle();
    expect(server.calls('GET /api/v1/library').last.uri.queryParameters, {'category': 'Dua'});
    expect(find.text('سورة الفاتحة'), findsNothing);
    expect(find.text('دعاء الكرب'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('category-all')));
    await tester.enterText(find.byKey(const ValueKey('library-search')), ' الفاتحة ');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(server.calls('GET /api/v1/library').last.uri.queryParameters, {'q': 'الفاتحة'});
    expect(find.text('دعاء الكرب'), findsNothing);
  });

  testWidgets('لا نتائج: حالة فارغة؛ وخطأ الخادم يُعرض مع إعادة المحاولة', (tester) async {
    var fail = true;
    final server = libraryServer(tracks: [])..on('GET /api/v1/library', (_) => fail ? jsonBody({'title': 'خطأ'}, 500) : jsonBody([]));
    await pumpApp(tester, location: '/library', server: server, refreshToken: 'r1');
    expect(find.text('تعذّر عرض هذه الصفحة'), findsOneWidget);
    fail = false;
    await tester.tap(find.text('إعادة المحاولة'));
    await tester.pumpAndSettle();
    expect(find.textContaining('لا مقاطع هنا بعد'), findsOneWidget);
  });

  testWidgets('المفضلة: القلب يضيف ويحذف، وشريحة «المفضلة» تعرض القائمة', (tester) async {
    final server = libraryServer();
    await pumpApp(tester, location: '/library', server: server, refreshToken: 'r1');
    await tester.tap(find.byKey(const ValueKey('fav-t1')));
    await tester.pumpAndSettle();
    expect(jsonDecode(server.calls('POST /api/v1/me/favorites').single.data as String), {'audioTrackId': 't1'});
    expect(find.byTooltip('إزالة من المفضلة'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('category-favorites')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('category-favorites')));
    await tester.pumpAndSettle();
    expect(find.text('سورة الفاتحة'), findsOneWidget);
    expect(find.text('دعاء الكرب'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('fav-t1')));
    await tester.pumpAndSettle();
    expect(server.calls('DELETE /api/v1/me/favorites/t1'), hasLength(1));
    expect(find.textContaining('لم تضف مقاطع بعد'), findsOneWidget);
  });

  testWidgets('التشغيل: يُبثّ من خادم سند باسم المقطع، والمشغّل المصغّر يتابعه ويُغلق', (tester) async {
    final audio = FakeAudio();
    await pumpApp(tester, location: '/library', server: libraryServer(), refreshToken: 'r1', audio: audio);
    expect(find.byKey(const ValueKey('mini-player')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('play-t1')));
    await tester.pump();
    expect(audio.played, ['$apiBase/api/v1/library/tracks/t1/audio']);
    expect(audio.streamed, audio.played);
    expect(audio.infos.single, (title: 'سورة الفاتحة', subtitle: 'مشاري العفاسي'));
    expect(find.byTooltip('إيقاف سورة الفاتحة'), findsOneWidget);
    expect(find.byKey(const ValueKey('mini-player')), findsOneWidget);

    audio.progressController.add((position: const Duration(seconds: 65), duration: const Duration(seconds: 125)));
    await tester.pump();
    expect(find.text('1:05 / 2:05'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('play-t1')));
    await tester.pump();
    expect(audio.paused, isTrue);
    expect(find.byTooltip('تشغيل سورة الفاتحة'), findsOneWidget);

    // المشغّل يبقى في الأبواب الأخرى، ويُغلق بلمسة
    await tester.tap(find.text('اليوم'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('mini-player')), findsOneWidget);
    await tester.tap(find.byTooltip('إغلاق المشغّل'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('mini-player')), findsNothing);
  });

  testWidgets('مؤقّت النوم: يوقف التشغيل بعد المدة، ويُلغى', (tester) async {
    final audio = FakeAudio();
    await pumpApp(tester, location: '/library', server: libraryServer(), audio: audio);
    await tester.tap(find.byKey(const ValueKey('play-t1')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('sleep-timer')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sleep-15')));
    await tester.pumpAndSettle();
    expect(find.byTooltip('مؤقّت النوم: يتوقف بعد 15 دقيقة'), findsOneWidget);

    await tester.pump(const Duration(minutes: 14));
    expect(find.byKey(const ValueKey('mini-player')), findsOneWidget);
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('mini-player')), findsNothing);
    expect(audio.stops, greaterThan(0));

    // مؤقّت ثم إلغاء: يستمر التشغيل
    await tester.tap(find.byKey(const ValueKey('play-t1')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('sleep-timer')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sleep-30')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sleep-timer')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sleep-cancel')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(minutes: 31));
    expect(find.byKey(const ValueKey('mini-player')), findsOneWidget);
    expect(find.byTooltip('مؤقّت النوم'), findsOneWidget);
  });

  testWidgets('التنزيل: يُحفظ على الجهاز ويُشغَّل منه بلا بث، ويُزال', (tester) async {
    final audio = FakeAudio();
    final prefs = await pumpApp(tester, location: '/library', server: libraryServer(), audio: audio);
    const url = '$apiBase/api/v1/library/tracks/t1/audio';
    // لا زر تنزيل لمقاطع YouTube
    expect(find.byKey(const ValueKey('download-t3')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('download-t1')));
    await tester.pumpAndSettle();
    expect(audio.cached, {url});
    expect(prefs.getStringList('sanad.library.downloads.v1'), ['t1']);
    expect(find.text('نُزّل المقطع — يعمل الآن بلا إنترنت'), findsOneWidget);
    expect(find.byTooltip('إزالة التنزيل'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('play-t1')));
    await tester.pump();
    expect(audio.played, [url]);
    expect(audio.streamed, isEmpty, reason: 'المنزَّل يُشغَّل من الجهاز');
    await tester.tap(find.byTooltip('إغلاق المشغّل'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('download-t1')));
    await tester.pumpAndSettle();
    expect(audio.cached, isEmpty);
    expect(prefs.getStringList('sanad.library.downloads.v1'), isEmpty);
  });

  testWidgets('التنزيل بلا شبكة: رسالة واضحة ولا يُعدّ منزَّلاً', (tester) async {
    final audio = FakeAudio(fail: true);
    final prefs = await pumpApp(tester, location: '/library', server: libraryServer(), audio: audio);
    await tester.tap(find.byKey(const ValueKey('download-t1')));
    await tester.pumpAndSettle();
    expect(find.text('تعذّر التنزيل — تحقّق من اتصالك وحاول مجدداً'), findsOneWidget);
    expect(prefs.getStringList('sanad.library.downloads.v1'), isNull);
    expect(find.byTooltip('تنزيل للاستماع بلا إنترنت'), findsWidgets);
  });

  testWidgets('في الوضع المتحفّظ: إشعار التشغيل وشاشة القفل بعنوان محايد', (tester) async {
    final audio = FakeAudio();
    await pumpApp(tester, location: '/library', server: libraryServer(), refreshToken: 'r1', audio: audio, prefs: {'sanad.discreet': 'true'});
    await tester.tap(find.byKey(const ValueKey('play-t1')));
    await tester.pump();
    expect(audio.infos.single, neutralNowPlaying);
    audio.finishCurrent();
    await tester.pumpAndSettle();
  });

  testWidgets('YouTube: لا شيء يُحمَّل قبل الضغط، ثم يُفتح خارج التطبيق', (tester) async {
    final device = FakeDevice();
    final audio = FakeAudio();
    await pumpApp(tester, location: '/library', server: libraryServer(), refreshToken: 'r1', device: device, audio: audio);
    await reveal(tester, find.byKey(const ValueKey('youtube-t3')));
    expect(device.outbound.opened, isEmpty);
    await tester.tap(find.byKey(const ValueKey('youtube-t3')));
    await tester.pumpAndSettle();
    expect(device.outbound.opened.single, Uri.https('www.youtube.com', '/watch', {'v': 'abc123'}));
    expect(audio.played, isEmpty);
  });

  testWidgets('المشاركة: من تفاصيل المقطع، رابط عام على موقع سند يُنسخ', (tester) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await pumpApp(tester, location: '/library', server: libraryServer(), refreshToken: 'r1');
    await tester.tap(find.text('سورة الفاتحة'));
    await tester.pumpAndSettle();
    expect(find.text('تلاوة مرتّلة'), findsOneWidget);
    await tester.tap(find.text('شارك هذا المقطع'));
    await tester.pumpAndSettle();
    expect(find.text('https://sanad.app/s/xyz'), findsOneWidget);
    await tester.tap(find.text('نسخ الرابط'));
    await tester.pumpAndSettle();
    expect(copied, ['https://sanad.app/s/xyz']);
    expect(find.text('نُسخ ✓'), findsOneWidget);
  });
}
