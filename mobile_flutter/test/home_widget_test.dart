import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sanad/features/prayer/prayer_store.dart';
import 'package:sanad/features/widget/home_widget_sync.dart';

import 'today_screen_test.dart' show FakeDevice, pumpApp;

/*
  أداة الشاشة الرئيسية (lib/features/widget/home_widget_sync.dart): بيانات ثلاثة أيام بنص محايد.
*/

void main() {
  test('بلا موقع: التاريخ الهجري لثلاثة أيام ودعوة لتحديد الموقع', () {
    final d = homeWidgetData(DateTime(2026, 2, 17, 10), const PrayerSettings());
    expect(d['d0_date'], '2026-02-17');
    expect(d['d1_date'], '2026-02-18');
    expect(d['d1_hijri'], '١ رمضان ١٤٤٧هـ');
    expect(d['d0_prayers'], '');
    expect(d['empty'], isNotEmpty);
  });

  test('بموقع: خمس صلوات لكل يوم بالاسم والوقت واللحظة', () {
    final d = homeWidgetData(DateTime(2026, 11, 3, 10), const PrayerSettings(lat: 21.42, lng: 39.83));
    final items = d['d0_prayers']!.split(';');
    expect(items, hasLength(5));
    expect(items.first.split('|').first, 'الفجر');
    expect(int.tryParse(items.first.split('|').last), isNotNull);
    expect(d['empty'], '');
  });

  test('النص محايد: لا اسم التطبيق ولا محتوى', () {
    final d = homeWidgetData(DateTime(2026, 11, 3), const PrayerSettings(lat: 21.42, lng: 39.83));
    for (final v in d.values) {
      expect(v, isNot(contains('سند')));
      expect(v, isNot(contains('رقية')));
    }
  });

  testWidgets('تحديد الموقع يحدّث الأداة', (tester) async {
    final device = FakeDevice();
    await pumpApp(tester, device: device, location: '/prayer', deviceLocation: (lat: 21.42, lng: 39.83));
    await tester.tap(find.byKey(const ValueKey('prayer-locate')));
    await tester.pumpAndSettle();
    expect(device.widget.writes, isNotEmpty);
    expect(device.widget.writes.last['d0_prayers'], isNotEmpty);
  });
}
