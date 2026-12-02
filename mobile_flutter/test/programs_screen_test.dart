import 'package:flutter/material.dart';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sanad/content/arabic.dart';

import 'today_screen_test.dart' show pumpApp, reveal;
import 'vectors_test.dart' show loadContent;

String state({String? active, String? startedOn, Map<String, bool> done = const {}, List<String> finished = const [], Object? quiz}) => jsonEncode({
      'activeProgramId': active,
      'startedOn': startedOn,
      'done': done,
      'activeDays': {},
      'finished': finished,
      'quiz': quiz,
    });

void main() {
  final content = loadContent();

  testWidgets('القائمة: كل البرامج من المحتوى، ودعوة الاختبار قبل إجرائه', (tester) async {
    await pumpApp(tester, location: '/programs');
    expect(find.text('خطة واحدة، مهام صغيرة كل يوم'), findsOneWidget);
    for (final p in content.programs) {
      await reveal(tester, find.text(p.tagline));
      expect(find.text(p.title), findsWidgets);
    }
    await reveal(tester, find.text('لا تعرف أيّها يناسبك؟'));
    expect(find.textContaining('اختبار وعي من ${arNum(content.quizQuestions.length)} أسئلة'), findsOneWidget);
  });

  testWidgets('القائمة: شارة البرنامج الحالي وما أُتمّ، ولا دعوة للاختبار بعد إجرائه', (tester) async {
    await pumpApp(tester, location: '/programs', prefs: {
      'sanad.companion.v1': state(
        active: 'foundation-7',
        startedOn: '2026-10-15',
        finished: [content.programs.last.id],
        quiz: {'score': 12, 'programId': 'foundation-7', 'at': '2026-10-14'},
      ),
    });
    expect(find.text('لا تعرف أيّها يناسبك؟', skipOffstage: false), findsNothing);
    expect(find.text('برنامجك الحالي'), findsOneWidget);
    final semantics = tester.ensureSemantics();
    await tester.pump();
    expect(find.bySemanticsLabel(RegExp('تقدّم ${content.programById('foundation-7')!.title}')), findsOneWidget);
    semantics.dispose();
    await reveal(tester, find.text('أتممته ✓'));
  });

  testWidgets('التفاصيل ثم البدء: يُحفظ البرنامج بصيغة الويب وتُفتح مهام اليوم الأول', (tester) async {
    final p = content.programs[1];
    final prefs = await pumpApp(tester, location: '/programs');
    final open = find.descendant(of: find.byKey(ValueKey('program-${p.id}')), matching: find.text('تعرّف عليها وابدأ'));
    await reveal(tester, open);
    await tester.tap(open);
    await tester.pumpAndSettle();

    expect(find.text(p.description), findsOneWidget);
    // بلا عدّ أيام على الشاشة
    expect(find.text('${arNum(p.days)} يوماً', skipOffstage: false), findsNothing);
    expect(find.text('خريطة الأيام', skipOffstage: false), findsNothing);
    expect(find.text('يُحفظ تقدّمك على جهازك فقط — بلا حساب ولا تسجيل.'), findsOneWidget);
    await reveal(tester, find.text('نموذج من الوِرد: ${p.plan.first.title}'));
    await reveal(tester, find.text(content.item(p.plan.first.tasks.last.itemId).title));

    await tester.tap(find.text('اعتمد الخطة'));
    await tester.pumpAndSettle();
    final saved = jsonDecode(prefs.getString('sanad.companion.v1')!) as Map<String, dynamic>;
    expect(saved['activeProgramId'], p.id);
    expect(saved['startedOn'], '2026-10-15');
    expect(find.text(p.plan.first.title), findsOneWidget);
    expect(find.textContaining('اليوم 1', skipOffstage: false), findsNothing);
    // اعتماد الخطة يفعّل تذكيراً يومياً بوِردها
    expect(jsonDecode(prefs.getString('sanad.reminders')!), isNotEmpty);
  });

  testWidgets('برنامج قائم آخر: يُطلب التأكيد قبل التبديل', (tester) async {
    final other = content.programs[2];
    await pumpApp(tester, location: '/programs/${other.id}', prefs: {'sanad.companion.v1': state(active: 'foundation-7', startedOn: '2026-10-13')});
    expect(find.textContaining('لديك برنامج قائم: ${content.programById('foundation-7')!.title}'), findsOneWidget);
    expect(find.text('اعتمد الخطة'), findsNothing);
    await tester.tap(find.text('بدّل إلى هذا البرنامج'));
    await tester.pumpAndSettle();
    expect(find.text('اعتمد الخطة'), findsOneWidget);
  });

  testWidgets('البرنامج الحالي: بلا عدّ أيام، و«وِرد اليوم» يفتح وِرده', (tester) async {
    final f = content.programById('foundation-7')!;
    await pumpApp(tester, location: '/programs/foundation-7', prefs: {'sanad.companion.v1': state(active: 'foundation-7', startedOn: '2026-10-13')});
    expect(find.textContaining('من 7', skipOffstage: false), findsNothing);
    expect(find.text('خريطة الأيام', skipOffstage: false), findsNothing);
    await tester.tap(find.text('وِرد اليوم'));
    await tester.pumpAndSettle();
    expect(find.text(f.plan[2].title), findsWidgets);
  });

  testWidgets('معرّف غير موجود: صفحة «غير موجودة»', (tester) async {
    await pumpApp(tester, location: '/programs/nope');
    expect(find.text('الصفحة غير موجودة'), findsOneWidget);
  });
}
