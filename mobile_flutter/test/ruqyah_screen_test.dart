import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sanad/app/router.dart';
import 'package:sanad/content/arabic.dart';
import 'package:sanad/content/models.dart' show GuideMode;
import 'package:sanad/core/audio.dart';
import 'package:sanad/features/companion/self_ruqyah_screen.dart' show sessionSteps, SessionLength;

import 'today_screen_test.dart' show FakeDevice, FakeAudio, FakeServer, pumpApp, reveal;
import 'vectors_test.dart' show loadContent;

void main() {
  final content = loadContent();
  final r = content.ruqyah;
  final sleep = r.collection('sleep')!;
  final quranCollection = r.collection('ruqyah-quran')!;

  testWidgets('باب الرقية: «من سترقي اليوم؟» وكل الأوراد والأدلة من المحتوى المشترك', (tester) async {
    await pumpApp(tester, location: '/ruqyah');
    expect(find.text('الرقية'), findsWidgets);
    expect(find.text('من سترقي اليوم؟'), findsOneWidget);
    for (final m in content.guideModes) {
      expect(find.byKey(ValueKey('who-${m.id.name}')), findsOneWidget);
    }
    for (final c in r.collections) {
      await reveal(tester, find.text(c.title));
    }
    for (final g in [...r.guidesOf('method'), ...r.guidesOf('health')]) {
      await reveal(tester, find.text(g.title));
    }
    await reveal(tester, find.text('الرقية عبادة ودعاء، والشفاء بيد الله وحده.'));
  });

  testWidgets('اختيار من سترقي يبدّل الشرح، و«ابدأ الجلسة» تفتح المرشد بالوضع نفسه', (tester) async {
    await pumpApp(tester, location: '/ruqyah');
    final family = content.guideModes.firstWhere((m) => m.id == GuideMode.family);
    await tester.tap(find.byKey(const ValueKey('who-family')));
    await tester.pumpAndSettle();
    expect(find.text(family.sub), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('start-session')));
    await tester.pumpAndSettle();
    // المرشد يبدأ بالخطوة الأولى مباشرة، بلا سؤال الوضع مرة أخرى
    expect(find.text(sessionSteps(content.guideSteps[GuideMode.family]!, SessionLength.full).first.title), findsOneWidget);
  });

  testWidgets('تعلّم الرقية: المنهج أولاً ثم الضوابط، والخطط والميزان داخل الباب', (tester) async {
    await pumpApp(tester, location: '/ruqyah');
    await reveal(tester, find.byKey(const ValueKey('guide-conditions')));
    await reveal(tester, find.byKey(const ValueKey('guide-treatment')));
    expect(tester.getTopLeft(find.byKey(const ValueKey('guide-treatment'))).dy, lessThan(tester.getTopLeft(find.byKey(const ValueKey('guide-conditions'))).dy));
    await reveal(tester, find.byKey(const ValueKey('awareness-door')));
    await reveal(tester, find.byKey(const ValueKey('programs-door')));
    await tester.tap(find.byKey(const ValueKey('programs-door')));
    await tester.pumpAndSettle();
    expect(find.text('خطة واحدة، مهام صغيرة كل يوم'), findsOneWidget);

    await pumpApp(tester, location: '/awareness');
    await reveal(tester, find.text('توعية وتحذير'));
    final first = r.guidesOf('awareness').first;
    expect(first.path, '/awareness/guide/${first.id}');
    await reveal(tester, find.text(first.title));
    await tester.tap(find.text(first.title));
    await tester.pumpAndSettle();
    expect(find.text(first.intro), findsOneWidget);
  });

  testWidgets('الورد بالعدّاد: اللمس يعدّ ويُحفظ بمفتاح الويب، ويتقدّم وحده إلى التالي', (tester) async {
    final prefs = await pumpApp(tester, location: '/ruqyah');
    await reveal(tester, find.byKey(ValueKey('collection-${sleep.id}')));
    await tester.tap(find.byKey(ValueKey('collection-${sleep.id}')));
    await tester.pumpAndSettle();
    expect(find.text(sleep.title), findsOneWidget);
    expect(find.text('الأوراد'), findsOneWidget);
    expect(find.text('1 / ${arNum(sleep.items.length)}'), findsOneWidget);
    final first = sleep.items.first;
    expect(find.text(first.title), findsOneWidget);
    for (var i = 0; i < first.target; i++) {
      await tester.tap(find.byKey(const ValueKey('wird-counter')));
      await tester.pumpAndSettle();
    }
    expect(jsonDecode(prefs.getString('sanad.ruqyah.progress.${sleep.id}.2026-10-15')!), {'0': first.target});
    expect(find.text('2 / ${arNum(sleep.items.length)}'), findsOneWidget);
    expect(find.text(sleep.items[1].title), findsOneWidget);

    // السابق يعود إلى الذكر المكتمل
    await tester.tap(find.byTooltip('السابق'));
    await tester.pumpAndSettle();
    expect(find.text('1 / ${arNum(sleep.items.length)}'), findsOneWidget);
  });

  testWidgets('ورد أُتمّ اليوم يُفتح على «العودة» و«مرة أخرى» فقط، و«مرة أخرى» تصفّره', (tester) async {
    final all = {for (final (i, it) in sleep.items.indexed) '$i': it.target};
    final prefs = await pumpApp(tester, location: '/wird/${sleep.id}', prefs: {'sanad.ruqyah.progress.${sleep.id}.2026-10-15': jsonEncode(all)});
    expect(find.text('العودة'), findsOneWidget);
    expect(find.textContaining('تقبّل الله'), findsNothing);
    expect(find.textContaining('أتممت «${sleep.title}»'), findsNothing);
    await tester.tap(find.text('مرة أخرى'));
    await tester.pumpAndSettle();
    expect(jsonDecode(prefs.getString('sanad.ruqyah.progress.${sleep.id}.2026-10-15')!), <String, dynamic>{});
    expect(find.text('1 / ${arNum(sleep.items.length)}'), findsOneWidget);
  });

  testWidgets('الورد في «اليوم» يُعلَّم تامّاً بعد إتمامه', (tester) async {
    final morning = r.collection(r.slots.first.collection)!;
    final all = {for (final (i, it) in morning.items.indexed) '$i': it.target};
    await pumpApp(tester, prefs: {'sanad.ruqyah.progress.${morning.id}.2026-10-15': jsonEncode(all)});
    expect(find.text('تقبّل الله منك'), findsOneWidget);
    expect(find.text('اقرأه مرة أخرى'), findsOneWidget);
  });

  testWidgets('بحساب: يُدمج تقدّم الحساب (الأكبر يغلب) ويُحفظ فيه بعد ثانية من آخر نقرة', (tester) async {
    final server = FakeServer()
      ..json('GET /api/v1/me/wird', {
        'day': '2026-10-15',
        'collections': [
          {'collectionId': sleep.id, 'counts': {'1': sleep.items[1].target}, 'completedItems': 1, 'totalItems': sleep.items.length},
        ],
        'streak': 3,
        'completedDays': ['2026-10-14'],
      })
      ..json('PUT /api/v1/me/wird', null, 204)
      ..json('POST /api/v1/auth/refresh', {'accessToken': 'a1', 'refreshToken': 'r1'});
    await pumpApp(tester, location: '/wird/${sleep.id}', server: server, refreshToken: 'r1');
    await tester.tap(find.byKey(const ValueKey('wird-counter')));
    await tester.pump(const Duration(milliseconds: 500));
    expect(server.calls('PUT /api/v1/me/wird'), isEmpty);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    final body = jsonDecode(server.calls('PUT /api/v1/me/wird').single.data as String) as Map<String, dynamic>;
    expect(body['collectionId'], sleep.id);
    expect(body['day'], '2026-10-15');
    expect((body['counts'] as Map)['1'], sleep.items[1].target);
    expect((body['counts'] as Map)['0'], 1);
    expect(body['totalItems'], sleep.items.length);
  });

  testWidgets('الأدعية المنشورة بعد المراجعة تُضاف بعد النصوص الثابتة بمصدرها', (tester) async {
    final server = FakeServer()
      ..json('GET /api/v1/public/ruqyah/duas', [
        {'id': 'z', 'collectionId': sleep.id, 'title': 'دعاء مضاف', 'text': 'نص الدعاء المضاف', 'source': 'مصدر الدعاء', 'note': null, 'repeat': 1, 'sortOrder': 1},
      ]);
    await pumpApp(tester, location: '/wird/${sleep.id}', server: server);
    expect(find.text('1 / ${arNum(sleep.items.length + 1)}'), findsOneWidget);
    for (var i = 0; i < sleep.items.length; i++) {
      await tester.tap(find.byTooltip('التالي'));
      await tester.pumpAndSettle();
    }
    expect(find.text('نص الدعاء المضاف'), findsOneWidget);
    expect(find.text('مصدر الدعاء'), findsOneWidget);
  });

  testWidgets('التلاوة: آيات الذكر بالقارئ المختار، إيقاف مؤقت ومتابعة، والقارئ يُحفظ', (tester) async {
    final audio = FakeAudio();
    final prefs = await pumpApp(tester, location: '/wird/${quranCollection.id}', audio: audio);
    final p = content.quran[quranCollection.items.first.ref]!;
    expect(find.text('استمع وردّد معه'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('wird-listen')));
    await tester.pumpAndSettle();
    expect(audio.played, [ayahAudioUrl(p.surah, p.from, r.reciters.first.id)]);
    expect(find.text('يُتلى الآن: ${quranCollection.items.first.title}'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('wird-listen')));
    await tester.pumpAndSettle();
    expect(audio.paused, isTrue);
    await tester.tap(find.byKey(const ValueKey('wird-listen')));
    await tester.pumpAndSettle();
    expect(audio.paused, isFalse);

    audio.finishCurrent();
    await tester.pumpAndSettle();
    expect(audio.played.last, p.ayat.length > 1 ? ayahAudioUrl(p.surah, p.from + 1, r.reciters.first.id) : isNotNull);

    // تغيير القارئ أثناء التلاوة يكمل من الآية نفسها بصوته
    await tester.tap(find.text(r.reciters.first.name));
    await tester.pumpAndSettle();
    await tester.tap(find.text(r.reciters[1].name).last);
    await tester.pumpAndSettle();
    expect(prefs.getString('sanad.ruqyah.reciter'), r.reciters[1].id);
    expect(audio.played.last, contains('/${r.reciters[1].id}/'));
  });

  testWidgets('حجم الخط يتدرّج ويُحفظ بين الجلسات', (tester) async {
    final prefs = await pumpApp(tester, location: '/wird/${sleep.id}');
    await tester.tap(find.bySemanticsLabel('حجم الخط'));
    await tester.pumpAndSettle();
    expect(prefs.getInt('sanad.wird.textSize'), 1);
  }, semanticsEnabled: true);

  testWidgets('الدليل: أقسامه بدليلها، وزر الدليل مخفي حتى توجد صفحته في التطبيق', (tester) async {
    final g = r.guide('treatment')!;
    await pumpApp(tester, location: '/ruqyah/guide/${g.id}');
    expect(find.text(g.title), findsOneWidget);
    for (final s in g.sections) {
      await reveal(tester, find.text(s.heading));
    }
    final hidden = r.guides.expand((x) => x.sections).where((s) => s.cta != null && s.cta!.to.startsWith('/directory'));
    for (final s in hidden) {
      expect(find.text(s.cta!.label, skipOffstage: false), findsNothing);
    }
  });

  testWidgets('تذكير الأذكار: إشعار محلي باسم الورد يفتحه، ومحايد في الوضع المتحفّظ', (tester) async {
    final device = FakeDevice();
    final prefs = await pumpApp(tester, location: '/reminders', device: device);
    final morning = r.slots.first;
    await reveal(tester, find.byKey(ValueKey('ruqyah-reminder-${morning.id}')));
    await tester.tap(find.byKey(ValueKey('ruqyah-reminder-${morning.id}')));
    await tester.pumpAndSettle();
    final t = parseHhmm(morning.defaultTime);
    expect(device.reminders.scheduled[11], t);
    expect(device.reminders.titles[11], morning.label);
    // رابط الإشعار القديم نفسه، والموجّه يفتحه على الورد بالعدّاد
    expect(device.reminders.routes[11], '/ruqyah/${morning.collection}');
    expect(jsonDecode(prefs.getString('sanad.ruqyah.reminders')!), {morning.id: morning.defaultTime});

    // الوضع المتحفّظ يعيد الجدولة بعنوان محايد
    router.go('/privacy-mode');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('discreet')));
    await tester.pumpAndSettle();
    expect(device.reminders.titles[11], 'وِرد اليوم');
    expect(device.reminders.neutral[11], isTrue);

    router.go('/reminders');
    await tester.pumpAndSettle();
    await reveal(tester, find.byKey(ValueKey('ruqyah-reminder-${morning.id}')));
    await tester.tap(find.byKey(ValueKey('ruqyah-reminder-${morning.id}')));
    await tester.pumpAndSettle();
    expect(device.reminders.scheduled.containsKey(11), isFalse);
  });

  testWidgets('رابط مجموعة قديم يفتح الورد بالعدّاد', (tester) async {
    await pumpApp(tester, location: '/ruqyah/${sleep.id}');
    expect(find.byKey(const ValueKey('wird-counter')), findsOneWidget);
    expect(find.text(sleep.title), findsOneWidget);
  });
}

(int, int) parseHhmm(String s) => (int.parse(s.split(':')[0]), int.parse(s.split(':')[1]));
