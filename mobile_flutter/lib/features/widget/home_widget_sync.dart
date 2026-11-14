import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';

import '../../content/arabic.dart';
import '../../core/format.dart';
import '../../core/prayer_times.dart';
import '../companion/companion_store.dart';
import '../prayer/prayer_store.dart';
import '../seasons/seasons.dart';

/*
  أداة الشاشة الرئيسية (أندرويد): التاريخ الهجري والصلاة القادمة.
  نصّها محايد دائماً (لا اسم «سند» ولا محتوى رقية)، فلا يكشف شيئاً في الوضع المتحفّظ.
  التطبيق يكتب بيانات ثلاثة أيام (اليوم وغداً وبعده)، والأداة تختار منها بحسب الساعة —
  فتبقى صحيحة وإن لم يُفتح التطبيق يومين. يكتبها عند الفتح وعند تغيّر الموقع أو طريقة الحساب.
*/

const widgetDays = 3;
const androidWidgetName = 'app.sanad.SanadWidgetProvider';

/// بيانات الأداة: لكل يوم `dN_date` (yyyy-MM-dd) و`dN_hijri`، و`dN_prayers` بصيغة «اسم|وقت|epochMs» مفصولة بـ «;».
Map<String, String> homeWidgetData(DateTime now, PrayerSettings s) {
  final data = <String, String>{};
  for (var i = 0; i < widgetDays; i++) {
    final date = DateTime(now.year, now.month, now.day).add(Duration(days: i));
    data['d${i}_date'] = '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    data['d${i}_hijri'] = formatHijri(hijriOf(date));
    if (!s.hasLocation) {
      data['d${i}_prayers'] = '';
      continue;
    }
    final times = prayerTimes(date, s.lat!, s.lng!, s.method).times;
    data['d${i}_prayers'] = [
      for (final p in Prayer.values)
        if (times[p] case final at?) '${prayerNames[p]}|${arNum(formatTime(at))}|${at.millisecondsSinceEpoch}',
    ].join(';');
  }
  data['empty'] = s.hasLocation ? '' : 'حدّد موقعك لمعرفة المواقيت';
  return data;
}

/// الجسر إلى الأداة — يُستبدل في الاختبارات.
abstract class HomeWidgetBridge {
  Future<void> write(Map<String, String> data);
}

class DeviceHomeWidgetBridge implements HomeWidgetBridge {
  @override
  Future<void> write(Map<String, String> data) async {
    try {
      for (final e in data.entries) {
        await HomeWidget.saveWidgetData<String>(e.key, e.value);
      }
      await HomeWidget.updateWidget(qualifiedAndroidName: androidWidgetName);
    } catch (_) {
      // منصة بلا أداة (iOS حالياً، والاختبارات): لا شيء
    }
  }
}

final homeWidgetBridgeProvider = Provider<HomeWidgetBridge>((ref) => DeviceHomeWidgetBridge());

/// يكتب بيانات الأداة الآن بإعدادات الصلاة [settings].
Future<void> syncHomeWidget(Ref ref, PrayerSettings settings) =>
    ref.read(homeWidgetBridgeProvider).write(homeWidgetData(ref.read(clockProvider)(), settings));
