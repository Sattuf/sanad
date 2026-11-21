import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sanad/core/features.dart';
import 'package:sanad/features/seasons/seasons.dart';

import 'today_screen_test.dart' show FakeDevice, pumpApp, reveal;

/*
  مواسم الطاعة (lib/features/seasons/seasons.dart): التاريخ الهجري بتقويم أم القرى، وبطاقة الموسم على «اليوم».
*/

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

  group('التاريخ الهجري', () {
    test('أم القرى: تواريخ معروفة', () {
      // ١ رمضان ١٤٤٧ = ١٨ فبراير ٢٠٢٦، ويوم عرفة ١٤٤٧ = ٢٦ مايو ٢٠٢٦
      expect(hijriOf(DateTime(2026, 2, 18)), (day: 1, month: 9, year: 1447));
      expect(hijriOf(DateTime(2026, 5, 26)), (day: 9, month: 12, year: 1447));
    });

    test('التنسيق بالأرقام العربية واسم الشهر', () {
      expect(formatHijri((day: 1, month: 9, year: 1447)), '١ رمضان ١٤٤٧هـ');
    });
  });

  group('موسم اليوم', () {
    test('يوم عادي: لا بطاقة', () {
      expect(seasonFor(DateTime(2026, 10, 15)), isNull); // خميس من جمادى الأولى
    });

    test('الجمعة', () {
      expect(seasonFor(DateTime(2026, 10, 16))?.kind, SeasonKind.friday);
    });

    test('رمضان يُقدَّم على الجمعة، وأواخر شعبان تمهيد له', () {
      expect(seasonFor(DateTime(2026, 2, 20))?.kind, SeasonKind.ramadan); // جمعة في رمضان
      expect(seasonFor(DateTime(2026, 2, 10))?.kind, SeasonKind.ramadanSoon);
    });

    test('عرفة ثم العشر', () {
      expect(seasonFor(DateTime(2026, 5, 26))?.kind, SeasonKind.arafah);
      expect(seasonFor(DateTime(2026, 5, 20))?.kind, SeasonKind.dhulHijjah);
    });

    test('كل بطاقة بنص مخرَّج ووجهة', () {
      for (final d in [DateTime(2026, 10, 16), DateTime(2026, 2, 20), DateTime(2026, 2, 10), DateTime(2026, 5, 26), DateTime(2026, 5, 20)]) {
        final s = seasonFor(d)!;
        expect(s.source, startsWith('رواه'));
        expect(s.route, startsWith('/'));
      }
    });
  });

  group('على «اليوم»', () {
    testWidgets('التاريخ الهجري تحت التحية', (tester) async {
      await pumpApp(tester);
      final date = tester.widget<Text>(find.byKey(const ValueKey('today-date'))).data!;
      expect(date, contains('هـ'));
      expect(date, contains(formatHijri(hijriOf(DateTime(2026, 10, 15)))));
    });

    testWidgets('يوم عادي: لا بطاقة موسم', (tester) async {
      await pumpApp(tester);
      expect(find.byKey(const ValueKey('season-friday')), findsNothing);
    });

    testWidgets('الجمعة: بطاقة الكهف، وزرها يفتح المكتبة على السورة، وتذكير أسبوعي', (tester) async {
      final device = FakeDevice();
      final prefs = await pumpApp(tester, today: '2026-10-16', device: device);
      await reveal(tester, find.byKey(const ValueKey('season-friday')));
      expect(find.textContaining('سورة الكهف'), findsWidgets);

      await reveal(tester, find.byKey(const ValueKey('friday-reminder')));
      await tester.tap(find.byKey(const ValueKey('friday-reminder')));
      await tester.pumpAndSettle();
      expect(device.reminders.weekly[fridayReminderId], (DateTime.friday, 10, 0));
      expect(device.reminders.titles[fridayReminderId], 'يوم الجمعة: سورة الكهف');
      expect(prefs.getBool(fridayReminderKey), isTrue);

      await tester.tap(find.byKey(const ValueKey('friday-reminder')));
      await tester.pumpAndSettle();
      expect(device.reminders.weekly, isEmpty);

      await reveal(tester, find.byKey(const ValueKey('season-action')));
      await tester.tap(find.byKey(const ValueKey('season-action')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('season-friday')), findsNothing);
    });

    testWidgets('رمضان: زر الختمة يفتح ختمة جديدة بعنوان «ختمة رمضان»', (tester) async {
      await pumpApp(tester, today: '2026-02-19');
      await reveal(tester, find.byKey(const ValueKey('season-ramadan')));
      await tester.tap(find.byKey(const ValueKey('season-action')));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, 'ختمة رمضان'), findsOneWidget);
    });

    testWidgets('رفض الإذن: لا تذكير ورسالة إرشاد', (tester) async {
      final device = FakeDevice()..reminders.grant = false;
      await pumpApp(tester, today: '2026-10-16', device: device);
      await reveal(tester, find.byKey(const ValueKey('friday-reminder')));
      await tester.tap(find.byKey(const ValueKey('friday-reminder')));
      await tester.pumpAndSettle();
      expect(device.reminders.weekly, isEmpty);
      expect(find.textContaining('لم يُسمح بالإشعارات'), findsOneWidget);
    });
  });
}
