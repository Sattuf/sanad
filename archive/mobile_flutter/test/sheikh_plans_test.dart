import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sanad/core/features.dart';
import 'package:sanad/features/plans/plan_models.dart';

import 'today_screen_test.dart' show FakeServer, pumpApp, signedInServer;

/*
  خطط الشيوخ: منطق التسجيل، والتصفّح، والتفاصيل، وورد اليوم، والمزامنة مع الحساب — بخادم وهمي بعقد الخادم الحقيقي.
*/

Map<String, Object?> _author({String name = 'الشيخ عبدالله', String? consent = '2026-09-20'}) =>
    {'id': 'a1', 'displayName': name, 'bio': 'إمام ومرشد، يعدّ خطط التحصين.', 'consentDate': consent};

Map<String, Object?> _summary({String id = 'p1', String title = 'حصن المسلم', int days = 2}) =>
    {'id': id, 'key': 'hisn', 'version': 1, 'title': title, 'summary': 'ورد يومي من الأذكار والآيات.', 'durationDays': days, 'minutesPerDay': 10, 'author': _author()};

Map<String, Object?> _plan({String id = 'p1', int days = 2, String quranKey = 'kursi'}) => {
      ..._summary(id: id, days: days),
      'contents': 'خطة قصيرة تثبّت الورد.',
      'days': [
        for (var d = 1; d <= days; d++)
          {
            'day': d,
            'items': [
              {'kind': 'Quran', 'quranKey': quranKey, 'title': 'آية الكرسي', 'note': null, 'repeat': 1},
              {'kind': 'Dhikr', 'title': 'التسبيح', 'text': 'سبحان الله وبحمده', 'source': 'متفق عليه', 'note': null, 'repeat': 3},
              {'kind': 'Note', 'text': 'اقرأ بتدبّر وبلا استعجال.', 'repeat': 1},
            ],
          },
      ],
      'isCurrent': true,
      'publishedAtUtc': '2026-09-21T10:00:00Z',
      'safetyCheckedAtUtc': '2026-09-21T09:00:00Z',
    };

Map<String, dynamic> _body(RequestOptions r) => jsonDecode(r.data as String) as Map<String, dynamic>;

FakeServer _server({bool signedIn = false, Map<String, Object?>? plan}) {
  final s = signedIn ? signedInServer() : FakeServer();
  final p = plan ?? _plan();
  return s
    ..json('GET /api/v1/public/companion/plans', [_summary(id: p['id'] as String, days: p['durationDays'] as int)])
    ..json('GET /api/v1/public/companion/plans/${p['id']}', p);
}

PlanEnrollment _enrollment({List<int> days = const [], String? last, int total = 3}) => PlanEnrollment(
      planId: 'p1',
      planKey: 'hisn',
      planVersion: 1,
      durationDays: total,
      title: 'حصن المسلم',
      authorName: 'الشيخ عبدالله',
      startedAt: '2026-10-01T08:00:00Z',
      completedDays: days,
      lastCompletedOn: last,
    );

Future<void> _tall(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1170, 8000);
  await tester.pumpAndSettle();
}

String _prefsEnrollment(PlanEnrollment e) => jsonEncode(e.toJson());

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

  group('منطق التسجيل', () {
    test('اليوم التالي أول يوم لم يكتمل، والانتهاء بإتمام كل الأيام', () {
      expect(_enrollment().currentDay, 1);
      expect(_enrollment(days: [1, 2]).currentDay, 3);
      expect(_enrollment(days: [1, 3]).currentDay, 2);
      expect(_enrollment(days: [1, 2, 3]).isFinished, isTrue);
      expect(_enrollment(days: [1, 2]).isFinished, isFalse);
    });

    test('ورد واحد في اليوم التقويمي: الإتمام الثاني في اليوم نفسه لا يفعل شيئاً', () {
      final a = _enrollment().completeDay('2026-10-10');
      expect(a.completedDays, [1]);
      expect(a.lastCompletedOn, '2026-10-10');
      expect(identical(a.completeDay('2026-10-10'), a), isTrue);
      expect(a.completeDay('2026-10-11').completedDays, [1, 2]);
    });

    test('الانقطاع لا يغيّر شيئاً: بعد أسبوع يكمل من اليوم التالي بلا عقاب', () {
      final a = _enrollment(days: [1], last: '2026-10-01').completeDay('2026-10-20');
      expect(a.completedDays, [1, 2]);
    });

    test('دمج أيام جهاز آخر اتحاد لا يُضيع يوماً، وآخر ورد الأحدث', () {
      final m = _enrollment(days: [1, 3], last: '2026-10-05').mergeDays([2, 3], '2026-10-07');
      expect(m.completedDays, [1, 2, 3]);
      expect(m.lastCompletedOn, '2026-10-07');
      expect(_enrollment(days: [2]).mergeDays([], null).lastCompletedOn, isNull);
    });
  });

  group('التصفّح', () {
    testWidgets('عام بلا حساب: الخطة بعنوانها ومعدّها ومدتها', (tester) async {
      await pumpApp(tester, location: '/sheikh-plans', server: _server());
      expect(find.text('حصن المسلم'), findsOneWidget);
      expect(find.text('إعداد الشيخ عبدالله'), findsOneWidget);
      expect(find.text('٢ يوماً'), findsOneWidget);
      expect(find.textContaining('١٠ دقيقة'), findsOneWidget);
    });

    testWidgets('لا خطط منشورة: دعوة لا خطأ', (tester) async {
      await pumpApp(tester, location: '/sheikh-plans', server: FakeServer()..json('GET /api/v1/public/companion/plans', []));
      expect(find.text('لا خطط منشورة بعد'), findsOneWidget);
    });

    testWidgets('بلا اتصال: آخر قائمة محفوظة مع تنبيه', (tester) async {
      final prefs = await pumpApp(tester, location: '/sheikh-plans', server: _server());
      final saved = prefs.getString('sanad.plans.list.v1')!;
      await tester.pumpWidget(const SizedBox());
      await pumpApp(tester, location: '/sheikh-plans', server: FakeServer(), prefs: {'sanad.plans.list.v1': saved});
      expect(find.text('حصن المسلم'), findsOneWidget);
      expect(find.textContaining('آخر نسخة محفوظة'), findsOneWidget);
    });

    testWidgets('خطتي الحالية تظهر أعلى القائمة وتفتح وردي', (tester) async {
      await pumpApp(tester, location: '/sheikh-plans', server: _server(), prefs: {'sanad.plans.enrollment.v1': _prefsEnrollment(_enrollment())});
      expect(find.byKey(const ValueKey('current-plan')), findsOneWidget);
      expect(find.textContaining('اليوم ١ من ٣'), findsOneWidget);
    });
  });

  group('التفاصيل والبدء', () {
    testWidgets('المعدّ وإذنه المكتوب ظاهران، والأيام، وعبارة أن الشفاء بيد الله', (tester) async {
      await pumpApp(tester, location: '/sheikh-plans/p1', server: _server());
      await _tall(tester);
      expect(find.byKey(const ValueKey('author-name')), findsOneWidget);
      expect(find.byKey(const ValueKey('consent-date')), findsOneWidget);
      expect(find.textContaining('نُشرت بإذنه المكتوب'), findsOneWidget);
      expect(find.text('اليوم ١'), findsOneWidget);
      expect(find.textContaining('الشفاء بيد الله وحده'), findsOneWidget);
    });

    testWidgets('بلا إذن مسجّل لا يُدّعى إذن', (tester) async {
      final plan = _plan()..['author'] = _author(consent: null);
      await pumpApp(tester, location: '/sheikh-plans/p1', server: _server(plan: plan));
      await _tall(tester);
      expect(find.byKey(const ValueKey('consent-date')), findsNothing);
    });

    testWidgets('البدء بلا حساب: محلي بلا أي طلب كتابة، ثم ورد اليوم الأول', (tester) async {
      final server = _server();
      final prefs = await pumpApp(tester, location: '/sheikh-plans/p1', server: server);
      await _tall(tester);
      await tester.tap(find.byKey(const ValueKey('start-plan')));
      await tester.pumpAndSettle();
      expect(server.requests.where((r) => r.method != 'GET'), isEmpty);
      expect(jsonDecode(prefs.getString('sanad.plans.enrollment.v1')!)['planId'], 'p1');
      expect(find.textContaining('اليوم ١ من ٢'), findsOneWidget);
      expect(find.text('آية الكرسي'), findsOneWidget);
    });

    testWidgets('البدء بحساب: يُبلَّغ الخادم بالخطة، ويُحفظ معرّف التسجيل', (tester) async {
      final server = _server(signedIn: true)..json('POST /api/v1/me/companion/enrollment', {'id': 'e1'});
      final prefs = await pumpApp(tester, location: '/sheikh-plans/p1', server: server, refreshToken: 'r1');
      await _tall(tester);
      await tester.tap(find.byKey(const ValueKey('start-plan')));
      await tester.pumpAndSettle();
      expect(_body(server.calls('POST /api/v1/me/companion/enrollment').single), {'planId': 'p1', 'reminder': null, 'completedDays': <int>[], 'lastCompletedOn': null});
      expect(jsonDecode(prefs.getString('sanad.plans.enrollment.v1')!)['remoteId'], 'e1');
    });

    testWidgets('استبدال خطة جارية يطلب تأكيداً', (tester) async {
      final other = _plan(id: 'p2');
      final server = _server(plan: other);
      final prefs = await pumpApp(tester, location: '/sheikh-plans/p2', server: server, prefs: {'sanad.plans.enrollment.v1': _prefsEnrollment(_enrollment())});
      await _tall(tester);
      await tester.tap(find.byKey(const ValueKey('start-plan')));
      await tester.pumpAndSettle();
      expect(jsonDecode(prefs.getString('sanad.plans.enrollment.v1')!)['planId'], 'p1', reason: 'التأكيد أولاً');
      await tester.tap(find.byKey(const ValueKey('confirm-switch')));
      await tester.pumpAndSettle();
      expect(jsonDecode(prefs.getString('sanad.plans.enrollment.v1')!)['planId'], 'p2');
    });

    testWidgets('خطة سُحبت (404): رسالة هادئة', (tester) async {
      await pumpApp(tester, location: '/sheikh-plans/gone', server: FakeServer()..json('GET /api/v1/public/companion/plans/gone', {'title': 'x'}, 404));
      expect(find.text('هذه الخطة لم تعد منشورة'), findsOneWidget);
    });
  });

  group('ورد اليوم', () {
    Future<(FakeServer, dynamic)> open(WidgetTester tester, {PlanEnrollment? e, FakeServer? server, Map<String, Object> prefs = const {}, String? token}) async {
      final s = server ?? _server();
      final p = await pumpApp(tester, location: '/sheikh-plans/read', server: s, refreshToken: token, prefs: {'sanad.plans.enrollment.v1': _prefsEnrollment(e ?? _enrollment(total: 2)), ...prefs});
      await _tall(tester);
      return (s, p);
    }

    testWidgets('بنود اليوم: آية بنصها وتلاوتها، وذكر بعدّه ومصدره، وملاحظة بلا عدّاد', (tester) async {
      await open(tester);
      expect(find.byKey(const ValueKey('item-0')), findsOneWidget);
      expect(find.text('سبحان الله وبحمده'), findsOneWidget);
      expect(find.text('المصدر: متفق عليه'), findsOneWidget);
      expect(find.text('اقرأ بتدبّر وبلا استعجال.'), findsOneWidget);
      expect(find.byKey(const ValueKey('count-0')), findsOneWidget);
      expect(find.byKey(const ValueKey('count-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('count-2')), findsNothing, reason: 'الملاحظة لا تُعدّ');
    });

    testWidgets('زر الإتمام لا يعمل قبل اكتمال العدّ، ثم يُتمّ اليوم', (tester) async {
      final (_, prefs) = await open(tester);
      await tester.tap(find.byKey(const ValueKey('complete-day')));
      await tester.pumpAndSettle();
      expect(jsonDecode(prefs.getString('sanad.plans.enrollment.v1')!)['completedDays'], isEmpty);

      await tester.tap(find.byKey(const ValueKey('count-0')));
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.byKey(const ValueKey('count-1')));
        await tester.pump();
      }
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('complete-day')));
      await tester.pumpAndSettle();

      expect(jsonDecode(prefs.getString('sanad.plans.enrollment.v1')!)['completedDays'], [1]);
      expect(find.byKey(const ValueKey('done-today')), findsOneWidget);
    });

    testWidgets('العدّ لا يتجاوز المطلوب، ويبقى بعد إعادة الفتح', (tester) async {
      final (_, prefs) = await open(tester);
      for (var i = 0; i < 5; i++) {
        await tester.tap(find.byKey(const ValueKey('count-1')), warnIfMissed: false);
        await tester.pump();
      }
      expect(jsonDecode(prefs.getString('sanad.plans.counts.p1.1')!)['1'], 3);
      await tester.pumpWidget(const SizedBox());
      await pumpApp(tester, location: '/sheikh-plans/read', server: _server(), prefs: {'sanad.plans.enrollment.v1': _prefsEnrollment(_enrollment(total: 2)), 'sanad.plans.counts.p1.1': prefs.getString('sanad.plans.counts.p1.1')!});
      await _tall(tester);
      expect(find.text('تمّ'), findsOneWidget);
    });

    testWidgets('ورد اليوم أُتمّ: رسالة تقبّل، ولا يُفتح يوم ثانٍ في اليوم نفسه', (tester) async {
      await open(tester, e: _enrollment(days: [1], last: '2026-10-15', total: 2));
      expect(find.byKey(const ValueKey('done-today')), findsOneWidget);
      expect(find.byKey(const ValueKey('complete-day')), findsNothing);
    });

    testWidgets('بعد انقطاع: «أكمل من حيث توقفت» بلا عدّ للأيام الفائتة', (tester) async {
      await open(tester, e: _enrollment(days: [1], last: '2026-10-01', total: 2));
      expect(find.byKey(const ValueKey('resume-note')), findsOneWidget);
      expect(find.textContaining('فاتك'), findsNothing);
      expect(find.textContaining('تأخرت'), findsNothing);
    });

    testWidgets('إتمام اليوم بحساب: يُرسَل التقدّم لمعرّف التسجيل', (tester) async {
      final server = _server(signedIn: true)..json('PUT /api/v1/me/companion/enrollment/e1/progress', {'id': 'e1'});
      final e = PlanEnrollment.fromJson({..._enrollment(total: 2).toJson(), 'remoteId': 'e1'});
      await open(tester, e: e, server: server, token: 'r1');
      await tester.tap(find.byKey(const ValueKey('count-0')));
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.byKey(const ValueKey('count-1')));
        await tester.pump();
      }
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('complete-day')));
      await tester.pumpAndSettle();
      expect(_body(server.calls('PUT /api/v1/me/companion/enrollment/e1/progress').single), {'completedDays': [1], 'lastCompletedOn': '2026-10-15'});
    });

    testWidgets('إتمام آخر يوم: رسالة التمام وزر خطة أخرى يفرّغ التسجيل', (tester) async {
      final (_, prefs) = await open(tester, e: _enrollment(days: [1, 2], last: '2026-10-14', total: 2));
      expect(find.byKey(const ValueKey('plan-finished')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('choose-another')));
      await tester.pumpAndSettle();
      expect(prefs.getString('sanad.plans.enrollment.v1'), isNull);
      expect(find.text('خطط الشيوخ'), findsWidgets);
    });

    testWidgets('مقطع قرآني لا يعرفه هذا الإصدار: رسالة بدل انهيار', (tester) async {
      await open(tester, server: _server(plan: _plan(quranKey: 'مقطع-جديد')));
      expect(find.textContaining('غير متاح في هذا الإصدار'), findsOneWidget);
      expect(find.byKey(const ValueKey('count-1')), findsOneWidget);
    });

    testWidgets('بلا اتصال: الورد من نسخة الخطة المحفوظة', (tester) async {
      final prefs = await pumpApp(tester, location: '/sheikh-plans/p1', server: _server());
      final saved = prefs.getString('sanad.plans.plan.p1.v1')!;
      await tester.pumpWidget(const SizedBox());
      await pumpApp(tester, location: '/sheikh-plans/read', server: FakeServer(), prefs: {'sanad.plans.enrollment.v1': _prefsEnrollment(_enrollment(total: 2)), 'sanad.plans.plan.p1.v1': saved});
      await _tall(tester);
      expect(find.text('سبحان الله وبحمده'), findsOneWidget);
    });

    testWidgets('بلا خطة: دعوة لتصفّح الخطط', (tester) async {
      await pumpApp(tester, location: '/sheikh-plans/read', server: FakeServer());
      expect(find.text('لا خطة جارية'), findsOneWidget);
    });
  });

  group('المزامنة مع الحساب', () {
    Map<String, Object?> remote({List<int> days = const [], String? last, String planId = 'p1'}) => {
          'enrollment': {'id': 'e9', 'planId': planId, 'planKey': 'hisn', 'planVersion': 1, 'durationDays': 2, 'startedAtUtc': '2026-10-01T08:00:00Z', 'completedDays': days, 'lastCompletedOn': last, 'reminder': null, 'currentDay': 1, 'isFinished': false},
        };

    testWidgets('جهاز بلا خطة يتبنّى خطة الحساب وأيامها', (tester) async {
      final server = _server(signedIn: true)..json('GET /api/v1/me/companion/enrollment', remote(days: [1], last: '2026-10-14'));
      final prefs = await pumpApp(tester, location: '/sheikh-plans', server: server, refreshToken: 'r1');
      await tester.pumpAndSettle();
      final saved = jsonDecode(prefs.getString('sanad.plans.enrollment.v1')!) as Map<String, dynamic>;
      expect(saved['planId'], 'p1');
      expect(saved['completedDays'], [1]);
      expect(saved['remoteId'], 'e9');
      expect(find.byKey(const ValueKey('current-plan')), findsOneWidget);
    });

    testWidgets('الخطة نفسها: أيام الجهازين تُدمج، وما زاد محلياً يُرفع', (tester) async {
      final server = _server(signedIn: true)
        ..json('GET /api/v1/me/companion/enrollment', remote(days: [1]))
        ..json('PUT /api/v1/me/companion/enrollment/e9/progress', {'id': 'e9'});
      final prefs = await pumpApp(tester, location: '/sheikh-plans', server: server, refreshToken: 'r1', prefs: {'sanad.plans.enrollment.v1': _prefsEnrollment(_enrollment(days: [2], last: '2026-10-14', total: 2))});
      await tester.pumpAndSettle();
      expect((jsonDecode(prefs.getString('sanad.plans.enrollment.v1')!) as Map)['completedDays'], [1, 2]);
      expect(_body(server.calls('PUT /api/v1/me/companion/enrollment/e9/progress').single)['completedDays'], [1, 2]);
    });

    testWidgets('خطة مختلفة في الحساب: خطة هذا الجهاز تغلب وتُرفع', (tester) async {
      final server = _server(signedIn: true)
        ..json('GET /api/v1/me/companion/enrollment', remote(planId: 'other'))
        ..json('POST /api/v1/me/companion/enrollment', {'id': 'e10'});
      await pumpApp(tester, location: '/sheikh-plans', server: server, refreshToken: 'r1', prefs: {'sanad.plans.enrollment.v1': _prefsEnrollment(_enrollment(total: 2))});
      await tester.pumpAndSettle();
      expect(_body(server.calls('POST /api/v1/me/companion/enrollment').single)['planId'], 'p1');
    });

    testWidgets('بلا اتصال: لا ينكسر شيء، والخطة المحلية باقية', (tester) async {
      final prefs = await pumpApp(tester, location: '/sheikh-plans', server: _server(signedIn: true), refreshToken: 'r1', prefs: {'sanad.plans.enrollment.v1': _prefsEnrollment(_enrollment(total: 2))});
      await tester.pumpAndSettle();
      expect(jsonDecode(prefs.getString('sanad.plans.enrollment.v1')!)['planId'], 'p1');
    });
  });

  group('المداخل', () {
    testWidgets('بطاقة «اليوم»: خطتك مع الشيخ، وتفتح الورد', (tester) async {
      await pumpApp(tester, location: '/today', server: FakeServer(), prefs: {'sanad.plans.enrollment.v1': _prefsEnrollment(_enrollment())});
      expect(find.byKey(const ValueKey('sheikh-plan-card')), findsOneWidget);
      expect(find.text('خطتك مع الشيخ عبدالله'), findsOneWidget);
    });

    testWidgets('بلا خطة لا بطاقة، وباب «الرقية» فيه مدخل الخطط', (tester) async {
      await pumpApp(tester, location: '/today', server: FakeServer());
      expect(find.byKey(const ValueKey('sheikh-plan-card')), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await pumpApp(tester, location: '/ruqyah', server: _server());
      await tester.scrollUntilVisible(find.byKey(const ValueKey('sheikh-plans-door')), 200, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(find.byKey(const ValueKey('sheikh-plans-door')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('sheikh-plans-door')));
      await tester.pumpAndSettle();
      expect(find.text('إعداد الشيخ عبدالله'), findsOneWidget);
    });
  });
}
