import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'companion_store.dart';

/*
  مجموع الأذكار عبر حياة التطبيق: كل ضغطة عدّاد في سند — قارئ الورد، وعدّادات جلسة الرقية، وبطاقة الذكر في السكينة —
  تُضاف هنا، ويُعرض المجموع في «سكينة». على الجهاز فقط، ويُمسح مع بيانات الجهاز.
*/
const dhikrTotalKey = 'sanad.dhikr.total';

class DhikrTotal extends Notifier<int> {
  @override
  int build() => ref.read(prefsProvider).getInt(dhikrTotalKey) ?? 0;

  void add([int n = 1]) {
    state += n;
    ref.read(prefsProvider).setInt(dhikrTotalKey, state);
  }
}

final dhikrTotalProvider = NotifierProvider<DhikrTotal, int>(DhikrTotal.new);
