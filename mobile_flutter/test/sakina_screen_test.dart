import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sanad/core/audio.dart';

import 'today_screen_test.dart' show FakeAudio, FakeServer, jsonBody, pumpApp, reveal, toTop;
import 'vectors_test.dart' show loadContent;

void main() {
  final content = loadContent();
  final allAudio = {
    for (final n in content.sakinaNeeds)
      for (final r in n.verses)
        for (final a in content.expandRef(r)) ayahAudioUrl(a.surah, a.ayah),
  };

  testWidgets('ذكر بتمهّل لا تمرين تنفّس: العدّ بلمسة، وتبديل الذكر يصفّر العدّ', (tester) async {
    await pumpApp(tester, location: '/sakina', reduceMotion: true);
    final first = content.pacedDhikr.first;
    expect(find.text(first.text), findsWidgets);
    expect(find.text(first.source), findsOneWidget);
    expect(find.textContaining('تنفّس', skipOffstage: false), findsNothing);
    expect(find.textContaining('شهيق', skipOffstage: false), findsNothing);

    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byKey(const ValueKey('paced-dhikr')));
    }
    await tester.pumpAndSettle();
    final semantics = tester.ensureSemantics();
    await tester.pump();
    expect(find.bySemanticsLabel('${first.text} — اضغط مع كل مرة، العدد 3'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);

    final second = content.pacedDhikr[1];
    await tester.tap(find.text(second.text));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('${second.text} — اضغط مع كل مرة، العدد 0'), findsOneWidget);
    expect(find.text(second.source), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('سكينة فوق «اليوم»: الدائرة تنبض بلا توقف حين لا يُطلب تقليل الحركة، والخروج يعود', (tester) async {
    await pumpApp(tester, location: '/today');
    await reveal(tester, find.byKey(const ValueKey('door-sakina')));
    // pumpAndSettle لا يستقر مع نبض دائم، فننتقل بإطارات محددة
    await tester.tap(find.byKey(const ValueKey('door-sakina')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.hasRunningAnimations, isTrue);
    // شاشة كاملة هادئة: لا شريط أبواب
    expect(find.byType(NavigationBar), findsNothing);
    await tester.tap(find.text('→ خروج'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('door-sakina')), findsOneWidget);
  });

  testWidgets('الحالات: الأذكار من المحتوى المشترك، والمس للذكر التالي', (tester) async {
    await pumpApp(tester, location: '/sakina?for=night', reduceMotion: true);
    final night = content.sakinaNeeds.firstWhere((n) => n.id == 'night');
    await reveal(tester, find.text(content.item(night.items[0]).text!));
    await reveal(tester, find.text('استمع لآيات التحصين'));

    await tester.tap(find.byKey(const ValueKey('next-dhikr')));
    await tester.pumpAndSettle();
    await reveal(tester, find.text(content.item(night.items[1]).text!));

    final distress = content.sakinaNeeds.firstWhere((n) => n.id == 'distress');
    await toTop(tester);
    await tester.tap(find.text(distress.label));
    await tester.pumpAndSettle();
    await reveal(tester, find.text(content.item(distress.items[0]).text!));
    await reveal(tester, find.text('استمع لآيات السكينة'));
  });

  testWidgets('الاستماع: آيات الحالة بالترتيب، بعدد الجولات، والإيقاف', (tester) async {
    final audio = FakeAudio();
    await pumpApp(tester, location: '/sakina?for=sleep', audio: audio, reduceMotion: true);
    final sleep = content.sakinaNeeds.firstWhere((n) => n.id == 'sleep');
    final urls = [
      for (final r in sleep.verses)
        for (final a in content.expandRef(r)) ayahAudioUrl(a.surah, a.ayah),
    ];

    await reveal(tester, find.text('استمع لآيات التحصين'));
    await tester.tap(find.text('استمع لآيات التحصين'));
    await tester.pumpAndSettle();
    expect(find.text('إيقاف التلاوة'), findsOneWidget);
    for (var i = 1; i < urls.length * content.sakinaRepeat; i++) {
      audio.finishCurrent();
      await tester.pumpAndSettle();
    }
    expect(audio.played, [for (var r = 0; r < content.sakinaRepeat; r++) ...urls]);

    await tester.tap(find.text('إيقاف التلاوة'));
    await tester.pumpAndSettle();
    expect(find.text('استمع لآيات التحصين'), findsOneWidget);
  });

  testWidgets('للعمل دون إنترنت: حفظ كل التلاوات مرة واحدة', (tester) async {
    final audio = FakeAudio();
    await pumpApp(tester, location: '/sakina', audio: audio, reduceMotion: true);
    await reveal(tester, find.text('احفظ التلاوات للاستخدام دون إنترنت'));
    await tester.tap(find.text('احفظ التلاوات للاستخدام دون إنترنت'));
    await tester.pumpAndSettle();
    expect(audio.cached, allAudio);
    expect(find.text('التلاوات محفوظة على جهازك ✓ تعمل دون إنترنت'), findsOneWidget);
  });

  testWidgets('تلاوات محفوظة سابقاً: لا زر حفظ', (tester) async {
    await pumpApp(tester, location: '/sakina', audio: FakeAudio(cached: {...allAudio}), reduceMotion: true);
    await reveal(tester, find.text('التلاوات محفوظة على جهازك ✓ تعمل دون إنترنت'));
    expect(find.text('احفظ التلاوات للاستخدام دون إنترنت'), findsNothing);
  });

  testWidgets('تعذّر التشغيل بلا اتصال ولا حفظ: رسالة ودّية', (tester) async {
    await pumpApp(tester, location: '/sakina', audio: FakeAudio(fail: true), reduceMotion: true);
    await reveal(tester, find.text('استمع لآيات السكينة'));
    await tester.tap(find.text('استمع لآيات السكينة'));
    await tester.pumpAndSettle();
    await reveal(tester, find.text('تعذّر تشغيل التلاوة — احفظها للاستخدام دون إنترنت حين يتوفر الاتصال.'));
  });

  testWidgets('عدّاد الذكر عبر حياة التطبيق: لكل ذكر مجموعه، ويُصفَّر بعد تأكيد، والمجموع القديم لا يضيع', (tester) async {
    await pumpApp(tester, location: '/sakina', reduceMotion: true, prefs: {'sanad.dhikr.total': 7});
    final first = content.pacedDhikr.first;
    expect(first.id, 'istighfar');
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byKey(const ValueKey('paced-dhikr')));
    }
    await tester.pumpAndSettle();
    await reveal(tester, find.byKey(const ValueKey('dhikr-lifetime')));
    expect(find.text('قلتَ «${first.text}» في سند 3 مرة'), findsOneWidget);
    expect(find.text('على هذا الجهاز'), findsOneWidget);
    // المجموع القديم (قبل العدّ لكل ذكر) انتقل إلى دلو الورد فبقي في المجموع الكلي
    await reveal(tester, find.byKey(const ValueKey('dhikr-total')));
    expect(find.text('مجموع أذكارك في سند: 10'), findsOneWidget);

    // ذكر آخر بمجموعه المستقل
    await toTop(tester);
    await tester.tap(find.text(content.pacedDhikr[1].text));
    await tester.pumpAndSettle();
    await reveal(tester, find.byKey(const ValueKey('dhikr-lifetime')));
    expect(find.text('قلتَ «${content.pacedDhikr[1].text}» في سند 0 مرة'), findsOneWidget);
    expect(find.byKey(const ValueKey('dhikr-reset')), findsNothing);

    await toTop(tester);
    await tester.tap(find.text(first.text).last);
    await tester.pumpAndSettle();
    await reveal(tester, find.byKey(const ValueKey('dhikr-reset')));
    await tester.tap(find.byKey(const ValueKey('dhikr-reset')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(find.text('قلتَ «${first.text}» في سند 3 مرة'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('dhikr-reset')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm-dhikr-reset')));
    await tester.pumpAndSettle();
    expect(find.text('قلتَ «${first.text}» في سند 0 مرة'), findsOneWidget);
    expect(find.text('مجموع أذكارك في سند: 7'), findsOneWidget);
  });

  testWidgets('مع الحساب: ضغطات الجهاز تُرسل زيادات، ويُعرض مجموع الحساب، والتصفير يصل الحساب', (tester) async {
    final server = FakeServer()
      ..json('POST /api/v1/auth/refresh', {'accessToken': 'a1', 'refreshToken': 'r1'})
      ..json('GET /api/v1/me/dhikr', {'totals': {'istighfar': 1000}, 'resetAt': {}})
      ..on('POST /api/v1/me/dhikr', (r) {
        final inc = (jsonDecode(r.data as String) as Map<String, dynamic>)['increments'] as Map<String, dynamic>;
        return jsonBody({'totals': {'istighfar': 1000 + (inc['istighfar'] as int)}, 'resetAt': {}});
      })
      ..json('DELETE /api/v1/me/dhikr/istighfar', {'totals': {'istighfar': 0}, 'resetAt': {'istighfar': '2026-10-15T10:00:00Z'}});
    await pumpApp(tester, location: '/sakina', reduceMotion: true, server: server, refreshToken: 'r1');
    await reveal(tester, find.byKey(const ValueKey('dhikr-lifetime')));
    expect(find.text('قلتَ «أستغفر الله» في سند 1000 مرة'), findsOneWidget);
    expect(find.text('محفوظ في حسابك'), findsOneWidget);

    await toTop(tester);
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byKey(const ValueKey('paced-dhikr')));
    }
    await tester.pump();
    expect(server.calls('POST /api/v1/me/dhikr'), isEmpty, reason: 'تُجمع الضغطات المتتالية في طلب واحد');
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    final sent = jsonDecode(server.calls('POST /api/v1/me/dhikr').single.data as String) as Map<String, dynamic>;
    expect(sent['increments'], {'istighfar': 2});
    await reveal(tester, find.byKey(const ValueKey('dhikr-lifetime')));
    expect(find.text('قلتَ «أستغفر الله» في سند 1002 مرة'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('dhikr-reset')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm-dhikr-reset')));
    await tester.pumpAndSettle();
    expect(server.calls('DELETE /api/v1/me/dhikr/istighfar'), hasLength(1));
    expect(find.text('قلتَ «أستغفر الله» في سند 0 مرة'), findsOneWidget);
  });
}
