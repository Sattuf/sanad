import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sanad/content/models.dart';
import 'package:sanad/core/audio.dart';
import 'package:sanad/features/companion/self_ruqyah_screen.dart';

import 'today_screen_test.dart' show FakeAudio, pumpApp, reveal;
import 'vectors_test.dart' show loadContent;

void main() {
  final content = loadContent();

  Future<void> next(WidgetTester tester) async {
    await tester.tap(find.text('الخطوة التالية'));
    await tester.pumpAndSettle();
  }

  Future<void> chooseMode(WidgetTester tester, GuideMode mode) async {
    final card = find.byKey(ValueKey('mode-${mode.name}'));
    await reveal(tester, card);
    await tester.tap(card);
    await tester.pumpAndSettle();
  }

  Future<void> start(WidgetTester tester) async {
    await reveal(tester, find.byKey(const ValueKey('start-guide')));
    await tester.tap(find.byKey(const ValueKey('start-guide')));
    await tester.pumpAndSettle();
  }

  testWidgets('سؤالان فقط (لمن؟ وكم وقتك؟) ثم الخطوات كلها من المحتوى المشترك حتى الختام', (tester) async {
    await pumpApp(tester, location: '/self-ruqyah');
    expect(find.text('جلسة رقية'), findsOneWidget);
    for (final m in content.guideModes) {
      await reveal(tester, find.text(m.title));
    }
    expect(find.text('قبل أن تبدأ — ما مستوى هدوئك الآن؟ (اختياري)'), findsNothing); // لا مقياس أرقام

    await chooseMode(tester, GuideMode.self);
    await start(tester);
    final steps = sessionSteps(content.guideSteps[GuideMode.self]!, SessionLength.full);
    expect(steps.any((s) => s.custom == 'intention'), isFalse);
    expect(find.textContaining('الخطوة 1 من'), findsNothing);
    expect(find.text(steps[0].title), findsOneWidget);
    for (final p in content.handPhrases) {
      await reveal(tester, find.text(p.text));
    }
    await reveal(tester, find.text('المصدر: ${content.item(content.handItemId).source}'));

    for (var i = 1; i < steps.length; i++) {
      await next(tester);
      expect(find.text(steps[i].title), findsOneWidget, reason: steps[i].id);
      for (final id in steps[i].items) {
        final it = content.item(id);
        if (it.kind == ItemKind.dhikr) await reveal(tester, find.text(it.text!));
      }
    }
    await reveal(tester, find.text(content.item(content.guideNafthItemId).text!));
    await tester.tap(find.text('أتممت الجلسة'));
    await tester.pumpAndSettle();
    expect(find.text('تقبّل الله منك'), findsOneWidget);
  });

  testWidgets('الجلسة القصيرة: الفاتحة وآية الكرسي والمعوّذات ثم النفث', (tester) async {
    await pumpApp(tester, location: '/self-ruqyah');
    await reveal(tester, find.byKey(const ValueKey('length-short')));
    await tester.tap(find.byKey(const ValueKey('length-short')));
    await tester.pumpAndSettle();
    await start(tester);
    final steps = sessionSteps(content.guideSteps[GuideMode.self]!, SessionLength.short);
    expect(steps.map((s) => s.id), ['fatiha', 'kursi', 'muawwidhat', 'nafth']);
    expect(find.text(steps.first.title), findsOneWidget);
    for (var i = 1; i < steps.length; i++) {
      await next(tester);
    }
    await tester.tap(find.text('أتممت الجلسة'));
    await tester.pumpAndSettle();
    expect(find.text('تقبّل الله منك'), findsOneWidget);
  });

  testWidgets('رقية أحد الأهل: عناوين الخطوات بحسب الوضع', (tester) async {
    await pumpApp(tester, location: '/self-ruqyah');
    await chooseMode(tester, GuideMode.family);
    await start(tester);
    final steps = sessionSteps(content.guideSteps[GuideMode.family]!, SessionLength.full);
    expect(find.text(steps[0].title), findsOneWidget);
    expect(steps[0].title, isNot(sessionSteps(content.guideSteps[GuideMode.self]!, SessionLength.full)[0].title));
    final dua = steps.indexWhere((s) => s.id == 'dua');
    for (var i = 1; i <= dua; i++) {
      await next(tester);
    }
    expect(find.text(steps[dua].title), findsOneWidget);
    await reveal(tester, find.text(content.item('ruqyah-jibril').text!));
  });

  testWidgets('رجوع من الخطوة الأولى يعيد لشاشة البدء', (tester) async {
    await pumpApp(tester, location: '/self-ruqyah');
    await chooseMode(tester, GuideMode.child);
    await start(tester);
    await tester.tap(find.text('→ رجوع'));
    await tester.pumpAndSettle();
    expect(find.text('جلسة رقية'), findsOneWidget);
  });

  testWidgets('الفاتحة: «استمع للتلاوة» يشغّل الآيات من خادم سند ويتابعها، و«إيقاف» يوقفها', (tester) async {
    final audio = FakeAudio();
    await pumpApp(tester, location: '/self-ruqyah', audio: audio);
    await chooseMode(tester, GuideMode.self);
    await start(tester);
    await next(tester); // الفاتحة

    await reveal(tester, find.text('استمع للتلاوة'));
    await tester.tap(find.text('استمع للتلاوة'));
    await tester.pumpAndSettle();
    expect(audio.played, [ayahAudioUrl(1, 1)]);
    expect(ayahAudioUrl(1, 1), endsWith('/api/v1/public/recitation/Alafasy_128kbps/1/1'));
    expect(audio.cached, contains(ayahAudioUrl(1, 1)));
    expect(find.text('إيقاف'), findsOneWidget);

    audio.finishCurrent();
    await tester.pumpAndSettle();
    expect(audio.played.last, ayahAudioUrl(1, 2));

    await tester.tap(find.text('إيقاف'));
    await tester.pumpAndSettle();
    expect(find.text('استمع للتلاوة'), findsOneWidget);
  });

  testWidgets('تعذّر الجلب: رسالة ودّية ولا تعلق', (tester) async {
    await pumpApp(tester, location: '/self-ruqyah', audio: FakeAudio(fail: true));
    await chooseMode(tester, GuideMode.self);
    await start(tester);
    await next(tester);
    await reveal(tester, find.text('استمع للتلاوة'));
    await tester.tap(find.text('استمع للتلاوة'));
    await tester.pumpAndSettle();
    await reveal(tester, find.text('تعذّر التشغيل — تحقق من الاتصال'));
    expect(find.text('استمع للتلاوة'), findsOneWidget);
  });
}
