import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sanad/core/features.dart';

import 'today_screen_test.dart' show FakeServer, pumpApp, signedInServer;

/*
  إمكانية الوصول لكل شاشة (خطة Flutter §7، الأسبوعان 10–11) بإرشادات Flutter نفسها:
  - تباين النص مع خلفيته (WCAG AA) في الوضعين الفاتح والليلي؛
  - أهداف اللمس ≥ 48×48 (أندرويد) و44×44 (iOS)؛
  - كل ما يُنقر له تسمية يقرؤها TalkBack/VoiceOver؛
  - الخط بحجم 200% (أقصى ما يسمح به أندرويد) دون أن ينكسر التخطيط.
  تُفحص الشاشة في أعلاها ثم بعد التمرير إلى آخرها، وتُجمع كل الإخفاقات في رسالة واحدة.
*/

typedef Open = Future<void> Function(WidgetTester tester, {bool dark});

Open _at(String location, {FakeServer Function()? server, bool signedIn = false, Map<String, Object> prefs = const {}}) =>
    (tester, {dark = false}) async {
      await pumpApp(tester, location: location, server: server?.call(), refreshToken: signedIn ? 'r1' : null, dark: dark, reduceMotion: true, prefs: prefs);
    };

Map<String, Object?> _khatmaJson() => {
  'id': 'k1',
  'mode': 'Group',
  'title': 'ختمة الأسرة',
  'intention': 'على نية والدي',
  'isOwner': true,
  'round': 1,
  'targetDate': null,
  'completedAtUtc': null,
  'doneCount': 2,
  'members': [
    {'memberKey': 'me', 'displayName': 'سالم', 'isMe': true, 'isOwner': true, 'assignedJuz': 2, 'doneJuz': 2},
    {'memberKey': 'm2', 'displayName': 'خالد', 'isMe': false, 'isOwner': false, 'assignedJuz': 1, 'doneJuz': 0},
  ],
  'juz': [
    for (var i = 1; i <= 30; i++) {'index': i, 'memberKey': i <= 2 ? 'me' : (i == 3 ? 'm2' : null), 'isMine': i <= 2, 'done': i <= 2},
  ],
  'inviteCode': 'ABCDE23456',
  'updatedAtUtc': null,
};

final _plan = {
  'id': 'p1',
  'key': 'hisn',
  'version': 1,
  'title': 'حصن المسلم',
  'summary': 'ورد يومي من الأذكار والآيات.',
  'durationDays': 2,
  'minutesPerDay': 10,
  'author': {'id': 'a1', 'displayName': 'الشيخ عبدالله', 'bio': 'إمام ومرشد.', 'consentDate': '2026-09-20'},
  'contents': 'خطة قصيرة.',
  'days': [
    for (var d = 1; d <= 2; d++)
      {
        'day': d,
        'items': [
          {'kind': 'Quran', 'quranKey': 'kursi', 'title': 'آية الكرسي', 'repeat': 1},
          {'kind': 'Dhikr', 'title': 'التسبيح', 'text': 'سبحان الله وبحمده', 'source': 'متفق عليه', 'repeat': 3},
          {'kind': 'Note', 'text': 'اقرأ بتدبّر.', 'repeat': 1},
        ],
      },
  ],
};

FakeServer _plansServer() => FakeServer()
  ..json('GET /api/v1/public/companion/plans', [_plan])
  ..json('GET /api/v1/public/companion/plans/p1', _plan);

final Map<String, Object> _enrolled = {
  'sanad.plans.enrollment.v1':
      '{"planId":"p1","planKey":"hisn","planVersion":1,"durationDays":2,"title":"حصن المسلم","authorName":"الشيخ عبدالله","startedAt":"2026-10-01T08:00:00Z","completedDays":[],"lastCompletedOn":null,"remoteId":null}',
};

final screens = <String, Open>{
  'يومي': _at('/today'),
  'خطة اليوم': _at('/plan'),
  'الورد بالعدّاد': _at('/wird/ruqyah-quran'),
  'التذكيرات': _at('/reminders'),
  'مواقيت الصلاة — بلا موقع': _at('/prayer'),
  'مواقيت الصلاة': _at('/prayer', prefs: {'sanad.prayer.v1': '{"lat":21.42,"lng":39.83,"method":"umm-al-qura","alarms":["fajr"]}'}),
  'البرامج': _at('/programs'),
  'برنامج': _at('/programs/foundation-7'),
  'الرقية': _at('/ruqyah'),
  'دليل الرقية': _at('/ruqyah/guide/treatment'),
  'الوعي': _at('/awareness'),
  'الاختبار': _at('/awareness/quiz'),
  'السكينة': _at('/sakina'),
  'رقية النفس': _at('/self-ruqyah'),
  'المذكّرة': _at('/journal'),
  'الخصوصية': _at('/privacy-mode'),
  'الدخول': _at('/login'),
  'الحساب — زائر': _at('/account'),
  'الحساب — مسجَّل': _at('/account', server: signedInServer, signedIn: true),
  'المكتبة': _at('/library'),
  'المكتبة — مسجَّل': _at('/library', server: () => signedInServer()..json('GET /api/v1/library', [])..json('GET /api/v1/me/favorites', []), signedIn: true),
  'الختمة — زائر': _at('/khatma'),
  'الختمة — قائمتي': _at('/khatma', server: () => signedInServer()..json('GET /api/v1/me/companion/khatmas', [_khatmaJson()]), signedIn: true),
  'ختمة جديدة': _at('/khatma/new', server: () => signedInServer()..json('GET /api/v1/me/companion/khatmas', []), signedIn: true),
  'الانضمام إلى ختمة': _at('/khatma/join', server: () => signedInServer()..json('GET /api/v1/me/companion/khatmas', []), signedIn: true),
  'ختمة جماعية': _at('/khatma/k1', server: () => signedInServer()..json('GET /api/v1/me/companion/khatmas/k1', _khatmaJson()), signedIn: true),
  'خطط الشيوخ': _at('/sheikh-plans', server: _plansServer),
  'تفاصيل خطة شيخ': _at('/sheikh-plans/p1', server: _plansServer),
  'ورد خطة شيخ': _at('/sheikh-plans/read', server: _plansServer, prefs: _enrolled),
  'المفضلة': _at('/favorites', server: () => signedInServer()..json('GET /api/v1/me/favorites', []), signedIn: true),
};

final _guidelines = <String, AccessibilityGuideline>{
  'contrast': textContrastGuideline,
  'android tap target': androidTapTargetGuideline,
  'iOS tap target': iOSTapTargetGuideline,
  'label': labeledTapTargetGuideline,
};

/// يمرّر القائمة الرئيسية إلى آخرها (إن وُجدت) لتُفحص العناصر أسفل الشاشة أيضاً.
Future<bool> _scrollToEnd(WidgetTester tester) async {
  final main = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
  if (main.evaluate().isEmpty) return false;
  final position = tester.state<ScrollableState>(main.first).position;
  if (position.maxScrollExtent <= 0) return false;
  position.jumpTo(position.maxScrollExtent);
  await tester.pumpAndSettle();
  return true;
}

Future<List<String>> _evaluate(WidgetTester tester, String where) async {
  final failures = <String>[];
  for (final MapEntry(key: name, value: guideline) in _guidelines.entries) {
    final result = await guideline.evaluate(tester);
    if (!result.passed) failures.add('[$where · $name] ${result.reason}');
  }
  return failures;
}

void main() {
  // الختمة وخطط الشيوخ مخفيتان في الإصدار الأول؛ هذه الاختبارات تشغّل شاشاتهما فتُظهرهما
  setUp(() {
    showKhatma = true;
    showSheikhPlans = true;
  });
  tearDown(() {
    showKhatma = false;
    showSheikhPlans = false;
  });

  for (final MapEntry(key: name, value: open) in screens.entries) {
    for (final dark in [false, true]) {
      testWidgets('إرشادات الوصول: $name${dark ? ' — ليلي' : ''}', (tester) async {
        final semantics = tester.ensureSemantics();
        await open(tester, dark: dark);
        final failures = await _evaluate(tester, 'أعلى');
        if (await _scrollToEnd(tester)) failures.addAll(await _evaluate(tester, 'أسفل'));
        semantics.dispose();
        expect(failures, isEmpty, reason: failures.join('\n'));
      });
    }

    testWidgets('خط 200%: $name', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final overflows = <String>[];
      final previous = FlutterError.onError;
      FlutterError.onError = (details) {
        final text = details.exceptionAsString();
        if (text.contains('overflowed')) {
          // مع موضع العنصر في lib/ ليُعرف ما ينكسر دون تشغيل يدوي
          final where = RegExp(r'lib/[\w/]+\.dart:\d+').firstMatch(details.toString())?.group(0) ?? '?';
          overflows.add('${text.split('\n').first} ($where)');
        } else {
          previous?.call(details);
        }
      };
      try {
        await open(tester);
        await _scrollToEnd(tester);
      } finally {
        FlutterError.onError = previous;
      }
      expect(overflows.toSet(), isEmpty, reason: overflows.toSet().join('\n'));
    });
  }
}
