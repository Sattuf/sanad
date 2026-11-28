import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/platform_services.dart';
import '../companion/companion_store.dart';
import '../privacy/discreet.dart';
import 'support_billing.dart';

/*
  تذكير بالدعم كل ثلاثة أيام (الثامنة والنصف مساءً)، يفتح لمسه صفحة «ادعم سند».
  - مفعّل افتراضياً حيث يُتاح الدعم (أندرويد مع Google Play)، ويُطفأ من صفحة الدعم نفسها.
  - الإيقاع ثابت من أول تشغيل (لا يتأجّل كلما فُتح التطبيق)، وتُجدول المرات الأربع القادمة عند كل فتح.
  - بعد دعم ناجح يسكت ثلاثين يوماً، ثم يعود بالإيقاع نفسه.
  - في الوضع المتحفّظ: عنوان وأيقونة محايدان.
*/

const supportReminderKey = 'sanad.support.reminder';
const supportAnchorKey = 'sanad.support.reminder.anchor';
const supportReminderBaseId = 7700;
const supportReminderEvery = 3;
const supportReminderCount = 4;
const supportPauseAfterGift = Duration(days: 30);
const supportReminderHour = 20;
const supportReminderMinute = 30;

/// أوقات التذكيرات القادمة: كل ٣ أيام من يوم الأساس، بعد [now]، وليس في مهلة ما بعد الدعم.
List<DateTime> supportReminderTimes({required DateTime anchor, required DateTime now, DateTime? lastGift}) {
  final base = DateTime(anchor.year, anchor.month, anchor.day, supportReminderHour, supportReminderMinute);
  final quietUntil = lastGift?.add(supportPauseAfterGift);
  final out = <DateTime>[];
  for (var k = 1; out.length < supportReminderCount && k < 400; k++) {
    final at = DateTime(base.year, base.month, base.day + k * supportReminderEvery, base.hour, base.minute);
    if (!at.isAfter(now)) continue;
    if (quietUntil != null && at.isBefore(quietUntil)) continue;
    out.add(at);
  }
  return out;
}

class SupportReminderNotifier extends Notifier<bool> {
  @override
  bool build() => ref.read(prefsProvider).getBool(supportReminderKey) ?? true;

  Future<void> set(bool on) async {
    await ref.read(prefsProvider).setBool(supportReminderKey, on);
    state = on;
    if (on) await ref.read(reminderSchedulerProvider).requestPermission();
    await refresh();
  }

  /// يعيد الجدولة (عند بدء التطبيق، وبعد دعم، وعند تغيّر الوضع المتحفّظ).
  Future<void> refresh() async {
    final scheduler = ref.read(reminderSchedulerProvider);
    for (var i = 0; i < supportReminderCount; i++) {
      await scheduler.cancel(supportReminderBaseId + i);
    }
    if (!state) return;
    final bool available;
    try {
      available = await ref.read(supportAvailableProvider.future);
    } catch (_) {
      return;
    }
    if (!available) return;
    final prefs = ref.read(prefsProvider);
    final now = ref.read(supportClockProvider)();
    var anchorMs = prefs.getInt(supportAnchorKey);
    if (anchorMs == null) {
      anchorMs = now.millisecondsSinceEpoch;
      await prefs.setInt(supportAnchorKey, anchorMs);
    }
    final discreet = ref.read(discreetProvider);
    final times = supportReminderTimes(
      anchor: DateTime.fromMillisecondsSinceEpoch(anchorMs),
      now: now,
      lastGift: ref.read(supportLimitProvider).lastAt,
    );
    for (final (i, at) in times.indexed) {
      await scheduler.scheduleOnce(
        supportReminderBaseId + i,
        at,
        title: discreet ? neutralReminderTitle : 'سند مجاني بفضل الله ثم بدعمكم',
        body: discreet ? null : 'إن نفعك سند فادعم استمراره — المس للدعم.',
        neutral: discreet,
        route: '/support',
      );
    }
  }
}

final supportReminderProvider = NotifierProvider<SupportReminderNotifier, bool>(SupportReminderNotifier.new);
