import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'dart:io';

import 'package:sanad/core/platform_services.dart';
import 'package:sanad/core/prayer_times.dart';
import 'package:sanad/features/prayer/prayer_store.dart';

import 'today_screen_test.dart' show FakeDevice, pumpApp, reveal, toTop;

String hm(DateTime? utc, int tzHours) {
  final d = utc!.add(Duration(hours: tzHours));
  return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

void main() {
  group('حساب المواقيت', () {
    test('مكة بطريقة أم القرى: متجه ثابت يحرس الحساب', () {
      final day = prayerTimes(DateTime(2026, 11, 3), 21.4225, 39.8262, prayerMethodById('umm-al-qura'));
      expect(hm(day.times[Prayer.fajr], 3), '05:07');
      expect(hm(day.sunrise, 3), '06:25');
      expect(hm(day.times[Prayer.dhuhr], 3), '12:06');
      expect(hm(day.times[Prayer.asr], 3), '15:19');
      expect(hm(day.times[Prayer.maghrib], 3), '17:44');
      expect(hm(day.times[Prayer.isha], 3), '19:14'); // المغرب + ٩٠ دقيقة
    });

    test('الرياض', () {
      final day = prayerTimes(DateTime(2026, 11, 3), 24.7136, 46.6753, prayerMethodById('umm-al-qura'));
      expect([for (final p in Prayer.values) hm(day.times[p], 3)], ['04:42', '11:38', '14:49', '17:12', '18:42']);
    });

    test('خطوط العرض العالية صيفاً: لا عشاء بالزاوية بدل قيمة خاطئة أو استثناء', () {
      final day = prayerTimes(DateTime(2026, 6, 21), 64.1, -21.9, prayerMethodById('mwl'));
      expect(day.times[Prayer.isha], isNull);
      expect(day.times[Prayer.dhuhr], isNotNull);
    });

    test('الصلاة القادمة: بعد العشاء هي فجر الغد', () {
      final m = prayerMethodById('umm-al-qura');
      final late = DateTime.utc(2026, 11, 3, 21); // منتصف الليل بمكة
      final next = nextPrayer(late, 21.4225, 39.8262, m)!;
      expect(next.prayer, Prayer.fajr);
      expect(next.at.isAfter(late), isTrue);
    });
  });

  group('الواجهة', () {
    // غرينتش: المواقيت بتوقيت UTC قريبة من الشمسي، والساعة في الاختبار ١٠:٠٠ ⇐ القادمة الظهر
    const greenwich = {'sanad.prayer.v1': '{"lat":51.48,"lng":0.0,"method":"mwl","alarms":[]}'};

    testWidgets('تحت التحية: الصلاة القادمة ووقتها، ولمسها يفتح المواقيت', (tester) async {
      await pumpApp(tester, prefs: greenwich);
      expect(find.textContaining('صلاة الظهر'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('next-prayer')));
      await tester.pumpAndSettle();
      expect(find.text('مواقيت الصلاة'), findsOneWidget);
      expect(find.text('الظهر · القادمة'), findsOneWidget);
    });

    testWidgets('بلا موقع: دعوة، ثم «حدّد موقعي» يحسب على الجهاز، والمنبّه يُجدول لأسبوعين', (tester) async {
      final device = FakeDevice();
      final prefs = await pumpApp(tester, device: device, deviceLocation: (lat: 51.4769, lng: -0.0005));
      expect(find.text('اعرف مواقيت الصلاة'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('next-prayer')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('prayer-locate')));
      await tester.pumpAndSettle();
      expect(find.text('الفجر'), findsOneWidget);
      // يُحفظ مقرّباً على الجهاز
      expect(prefs.getString('sanad.prayer.v1'), contains('"lat":51.48'));

      await tester.tap(find.byKey(const ValueKey('alarm-maghrib')));
      await tester.pumpAndSettle();
      // ١٤ يوماً، ومغرب اليوم لم يدخل بعد
      expect(device.reminders.alarms, hasLength(14));
      expect(device.reminders.titles.values, everyElement('حان وقت صلاة المغرب'));

      await tester.tap(find.byKey(const ValueKey('alarm-maghrib')));
      await tester.pumpAndSettle();
      expect(device.reminders.alarms, isEmpty);
    });
  });

  group('صوت التنبيه', () {
    const greenwich = {'sanad.prayer.v1': '{"lat":51.48,"lng":0.0,"method":"mwl","alarms":["maghrib"]}'};

    testWidgets('التكبير افتراضياً، و«حان وقت الصلاة» أو منبّه الجهاز يُحفظ ويُعاد به جدول التنبيهات', (tester) async {
      final device = FakeDevice();
      final prefs = await pumpApp(tester, device: device, prefs: greenwich, location: '/prayer');
      await tester.tap(find.byKey(const ValueKey('alarm-maghrib')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('alarm-maghrib')));
      await tester.pumpAndSettle();
      expect(device.reminders.sounds.values.toSet(), {PrayerSound.takbir});
      expect(find.byKey(const ValueKey('prayer-sound-preview')), findsOneWidget);
      expect(find.text('الله أكبر'), findsOneWidget);
      expect(find.byKey(const ValueKey('prayer-sound-credit')), findsOneWidget); // نسبة التسجيل (CC BY 3.0)
      expect(find.byKey(const ValueKey('prayer-sound-voice')), findsNothing); // التسجيل الصوتي السابق حلّ محلّه التكبير

      await tester.tap(find.byKey(const ValueKey('prayer-sound-announce')));
      await tester.pumpAndSettle();
      expect(device.reminders.sounds.values.toSet(), {PrayerSound.announce});
      expect(prefs.getString('sanad.prayer.v1'), contains('"sound":"announce"'));
      expect(find.byKey(const ValueKey('prayer-sound-preview')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('prayer-sound-alarm')));
      await tester.pumpAndSettle();
      expect(device.reminders.sounds.values.toSet(), {PrayerSound.alarm});
      expect(prefs.getString('sanad.prayer.v1'), contains('"sound":"alarm"'));
      expect(find.byKey(const ValueKey('prayer-sound-preview')), findsNothing); // لا ملف لمنبّه الجهاز

      await tester.tap(find.byKey(const ValueKey('prayer-sound-takbir')));
      await tester.pumpAndSettle();
      expect(device.reminders.sounds.values.toSet(), {PrayerSound.takbir});
      expect(prefs.getString('sanad.prayer.v1'), isNot(contains('"sound"')));
    });

    test('«الأذان» أو «التنبيه الصوتي» المحفوظ من نسخ سابقة يصير التكبير', () {
      expect(PrayerSettings.fromJson({'sound': 'adhan'}).sound, PrayerSound.takbir);
      expect(PrayerSettings.fromJson({'sound': 'voice'}).sound, PrayerSound.takbir);
      expect(PrayerSettings.fromJson({'sound': 'takbir'}).sound, PrayerSound.takbir);
      expect(PrayerSettings.fromJson({'sound': 'alarm'}).sound, PrayerSound.alarm);
      expect(PrayerSettings.fromJson({'sound': 'announce'}).sound, PrayerSound.announce);
    });

    test('ملفات الأصوات في التطبيق (التكبير لا الأذان كاملاً)، ومحمية من حذف الموارد في نسخة الإصدار', () {
      const raw = 'android/app/src/main/res/raw';
      final keep = File('$raw/keep.xml').readAsStringSync();
      for (final gone in ['adhan', 'takbir', 'chime', 'prayer_voice']) {
        expect(File('$raw/$gone.ogg').existsSync(), isFalse, reason: gone); // لا أذان كامل، ولا التسجيل السابق
      }
      for (final name in ['prayer_takbir', 'prayer_announce', 'ting']) {
        expect(File('$raw/$name.ogg').existsSync(), isTrue, reason: name);
        expect(keep, contains('@raw/$name'));
      }
      // كلاهما قصير
      expect(File('$raw/ting.ogg').lengthSync(), lessThan(30 * 1024));
      expect(File('$raw/prayer_takbir.ogg').lengthSync(), lessThan(200 * 1024));
      expect(File('$raw/prayer_announce.ogg').lengthSync(), lessThan(100 * 1024));
    });
  });

  group('أذكار بعد الصلاة', () {
    const greenwich = {'sanad.prayer.v1': '{"lat":51.48,"lng":0.0,"method":"mwl","alarms":[]}'};

    testWidgets('التفعيل يجدول تذكيراً هادئاً بعد كل صلاة لأسبوع، والإلغاء يمسحها', (tester) async {
      final device = FakeDevice();
      final prefs = await pumpApp(tester, device: device, prefs: greenwich, location: '/prayer');
      await reveal(tester, find.byKey(const ValueKey('after-adhkar')));
      await tester.tap(find.byKey(const ValueKey('after-adhkar')));
      await tester.pumpAndSettle();
      // الساعة ١٠:٠٠: فجر اليوم مضى، فالباقي ٤ اليوم + ٥ × ٦ أيام
      expect(device.reminders.once, hasLength(34));
      expect(device.reminders.alarms, isEmpty, reason: 'لا صوت منبّه للأذكار');
      expect(device.reminders.routes.values.toSet(), {'/ruqyah/after-prayer'});
      expect(device.reminders.titles.values, contains('أذكار بعد صلاة الظهر'));
      expect(prefs.getString('sanad.prayer.v1'), contains('"afterAdhkar":true'));

      await tester.tap(find.byKey(const ValueKey('after-adhkar')));
      await tester.pumpAndSettle();
      expect(device.reminders.once, isEmpty);
    });

    testWidgets('رفض الإذن: لا تفعيل ورسالة إرشاد', (tester) async {
      final device = FakeDevice()..reminders.grant = false;
      await pumpApp(tester, device: device, prefs: greenwich, location: '/prayer');
      await reveal(tester, find.byKey(const ValueKey('after-adhkar')));
      await tester.tap(find.byKey(const ValueKey('after-adhkar')));
      await tester.pumpAndSettle();
      expect(device.reminders.once, isEmpty);
      expect(find.textContaining('لم يُسمح بالإشعارات'), findsOneWidget);
    });

    testWidgets('«اقرأ أذكار بعد الصلاة» يفتح الورد بالعدّاد', (tester) async {
      await pumpApp(tester, prefs: greenwich, location: '/prayer');
      await reveal(tester, find.byKey(const ValueKey('open-after-adhkar')));
      await tester.tap(find.byKey(const ValueKey('open-after-adhkar')));
      await tester.pumpAndSettle();
      expect(find.text('أذكار بعد الصلاة'), findsWidgets);
    });
  });

  testWidgets('مجموع الأذكار: كل ضغطة عدّاد تُضاف، ويُعرض في السكينة ويبقى بعد الإغلاق', (tester) async {
    final prefs = await pumpApp(tester, location: '/sakina', reduceMotion: true, prefs: {'sanad.dhikr.total': 40});
    await reveal(tester, find.byKey(const ValueKey('dhikr-total')));
    expect(find.text('مجموع أذكارك في سند: ٤٠'), findsOneWidget);
    await toTop(tester);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byKey(const ValueKey('paced-dhikr')));
    }
    await tester.pumpAndSettle();
    await reveal(tester, find.byKey(const ValueKey('dhikr-total')));
    expect(find.text('مجموع أذكارك في سند: ٤٣'), findsOneWidget);
    // المجموع القديم انتقل إلى العدّاد لكل ذكر (دلو الورد) ولم يضع
    expect(prefs.getInt('sanad.dhikr.total'), isNull);
    final saved = jsonDecode(prefs.getString('sanad.dhikr.tallies.v1')!) as Map<String, dynamic>;
    expect(saved['totals'], {'wird': 40, 'istighfar': 3});
  });
}
