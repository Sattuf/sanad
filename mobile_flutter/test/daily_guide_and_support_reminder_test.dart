import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sanad/core/platform_services.dart';
import 'package:sanad/features/companion/companion_store.dart';
import 'package:sanad/features/support/support_billing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sanad/features/companion/daily_guide.dart';
import 'package:sanad/features/support/support_reminder.dart';

import 'today_screen_test.dart' show FakeReminders, pumpApp, reveal;
import 'vectors_test.dart' show loadContent;

void main() {
  final r = loadContent().ruqyah;
  final guides = [...r.guidesOf('method'), ...r.guidesOf('awareness')];

  group('وعي اليوم', () {
    test('يتبدّل كل يوم ويمرّ على الأدلة كلها بالترتيب', () {
      final seen = {for (var d = 1; d <= guides.length; d++) guideOfTheDay(guides, '2026-11-${d.toString().padLeft(2, '0')}')!.id};
      expect(seen.length, guides.length);
      expect(guideOfTheDay(guides, '2026-11-01')!.id, isNot(guideOfTheDay(guides, '2026-11-02')!.id));
      expect(guideOfTheDay(guides, '2026-11-01'), same(guideOfTheDay(guides, '2026-11-01')));
    });

    testWidgets('بطاقة في أسفل «اليوم»، ولمسها يفتح الدليل', (tester) async {
      await pumpApp(tester);
      final g = guideOfTheDay(guides, '2026-10-15')!;
      await reveal(tester, find.byKey(const ValueKey('daily-guide')));
      expect(find.text(g.title), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('daily-guide')));
      await tester.pumpAndSettle();
      expect(find.text(g.intro), findsOneWidget);
    });

    testWidgets('تختفي في الوضع المتحفّظ', (tester) async {
      await pumpApp(tester, prefs: {'sanad.discreet': 'true'});
      expect(find.byKey(const ValueKey('daily-guide'), skipOffstage: false), findsNothing);
    });
  });

  group('تذكير الدعم', () {
    final anchor = DateTime(2026, 10, 1, 9);

    test('خارج التطبيق كل 10 أيام في الثامنة والنصف مساءً، أربع مرات قادمة بإيقاع ثابت من أول تشغيل', () {
      final times = supportReminderTimes(anchor: anchor, now: DateTime(2026, 10, 5, 12));
      expect(times, [DateTime(2026, 10, 11, 20, 30), DateTime(2026, 10, 21, 20, 30), DateTime(2026, 10, 31, 20, 30), DateTime(2026, 11, 10, 20, 30)]);
    });

    test('شارة الدعم داخل التطبيق: كل 5 أيام مرة، تبقى يومها حتى تُغلق، وتسكت شهراً بعد الدعم', () {
      bool due(DateTime now, {String? shown, String? closed, DateTime? gift}) =>
          supportBannerDue(anchor: anchor, now: now, shownOn: shown, closedOn: closed, lastGift: gift);
      expect(due(DateTime(2026, 10, 3)), isFalse); // قبل خمسة أيام من أول تشغيل
      expect(due(DateTime(2026, 10, 6)), isTrue);
      expect(due(DateTime(2026, 10, 6, 18), shown: '2026-10-06'), isTrue); // يومها
      expect(due(DateTime(2026, 10, 6, 18), shown: '2026-10-06', closed: '2026-10-06'), isFalse); // أُغلقت
      expect(due(DateTime(2026, 10, 9), shown: '2026-10-06', closed: '2026-10-06'), isFalse);
      expect(due(DateTime(2026, 10, 11), shown: '2026-10-06', closed: '2026-10-06'), isTrue);
      expect(due(DateTime(2026, 10, 20), gift: DateTime(2026, 10, 1)), isFalse);
      expect(due(DateTime(2026, 11, 5), gift: DateTime(2026, 10, 1)), isTrue);
    });

    test('بعد دعم ناجح يسكت ثلاثين يوماً', () {
      final times = supportReminderTimes(anchor: anchor, now: DateTime(2026, 10, 5, 12), lastGift: DateTime(2026, 10, 5, 11));
      expect(times.first.isAfter(DateTime(2026, 11, 4, 11)), isTrue);
      expect(times.first.difference(DateTime(anchor.year, anchor.month, anchor.day)).inDays % supportReminderEvery, 0);
    });

    Future<(ProviderContainer, FakeReminders)> make({required bool available, Map<String, Object> prefs = const {}}) async {
      SharedPreferences.setMockInitialValues(prefs);
      final p = await SharedPreferences.getInstance();
      final reminders = FakeReminders();
      final c = ProviderContainer(
        overrides: [
          prefsProvider.overrideWithValue(p),
          reminderSchedulerProvider.overrideWithValue(reminders),
          supportAvailableProvider.overrideWith((ref) async => available),
          supportClockProvider.overrideWithValue(() => DateTime(2026, 10, 5, 12)),
        ],
      );
      addTearDown(c.dispose);
      return (c, reminders);
    }

    test('حيث يُتاح الدعم: أربعة إشعارات تفتح صفحة الدعم، وإطفاؤه يلغيها', () async {
      final (c, reminders) = await make(available: true);
      await c.read(supportReminderProvider.notifier).refresh();
      final ids = [for (var i = 0; i < supportReminderCount; i++) supportReminderBaseId + i];
      expect(ids.every(reminders.once.containsKey), isTrue);
      expect({for (final id in ids) reminders.routes[id]}, {'/support'});
      expect(reminders.titles[ids.first], contains('سند'));

      await c.read(supportReminderProvider.notifier).set(false);
      expect(ids.any(reminders.once.containsKey), isFalse);
    });

    test('في الوضع المتحفّظ: عنوان محايد', () async {
      final (c, reminders) = await make(available: true, prefs: {'sanad.discreet': 'true'});
      await c.read(supportReminderProvider.notifier).refresh();
      expect(reminders.titles[supportReminderBaseId], neutralReminderTitle);
      expect(reminders.neutral[supportReminderBaseId], isTrue);
    });

    test('حيث لا يُتاح الدعم (غير Play) لا يُجدول شيء', () async {
      final (c, reminders) = await make(available: false);
      await c.read(supportReminderProvider.notifier).refresh();
      expect(reminders.once, isEmpty);
    });
  });
}
