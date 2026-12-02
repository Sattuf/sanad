import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/platform_services.dart';
import '../companion/companion_store.dart';
import '../privacy/discreet.dart';
import 'support_billing.dart';

/*
  تذكير بالدعم خارج التطبيق كل عشرة أيام (الثامنة والنصف مساءً)، يفتح لمسه صفحة «ادعم سند».
  وداخل التطبيق شارة في «اليوم» كل خمسة أيام، تظهر مرة ثم تختفي (supportBannerProvider).
  - مفعّل حيث يُتاح الدعم (أندرويد مع Google Play). لا مفتاح له في الواجهة؛ من أطفأه في إصدار سابق يبقى مطفأً.
  - الإيقاع ثابت من أول تشغيل (لا يتأجّل كلما فُتح التطبيق)، وتُجدول المرات الأربع القادمة عند كل فتح.
  - بعد دعم ناجح يسكت ثلاثين يوماً، ثم يعود بالإيقاع نفسه.
  - في الوضع المتحفّظ: عنوان وأيقونة محايدان.
*/

const supportReminderKey = 'sanad.support.reminder';
const supportAnchorKey = 'sanad.support.reminder.anchor';
const supportReminderBaseId = 7700;
const supportReminderEvery = 10;
const supportBannerEvery = 5;
const supportBannerShownKey = 'sanad.support.banner.shown';
const supportBannerClosedKey = 'sanad.support.banner.closed';
const supportReminderCount = 4;
const supportPauseAfterGift = Duration(days: 30);
const supportReminderHour = 20;
const supportReminderMinute = 30;

/// أوقات التذكيرات القادمة: كل 10 أيام من يوم الأساس، بعد [now]، وليس في مهلة ما بعد الدعم.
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

String _day(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// هل تظهر شارة الدعم اليوم؟ كل [supportBannerEvery] أيام من أول تشغيل، مرة واحدة: تبقى يومها حتى تُغلق أو تُلمس،
/// ولا تظهر في الثلاثين يوماً التالية لدعم ناجح.
bool supportBannerDue({required DateTime anchor, required DateTime now, DateTime? lastGift, String? shownOn, String? closedOn}) {
  if (lastGift != null && now.isBefore(lastGift.add(supportPauseAfterGift))) return false;
  final today = _day(now);
  if (shownOn == today) return closedOn != today;
  final start = DateTime(anchor.year, anchor.month, anchor.day);
  final days = DateTime(now.year, now.month, now.day).difference(start).inDays;
  if (days < supportBannerEvery) return false;
  if (shownOn == null) return true;
  final p = shownOn.split('-').map(int.parse).toList();
  return DateTime(now.year, now.month, now.day).difference(DateTime(p[0], p[1], p[2])).inDays >= supportBannerEvery;
}

/// شارة الدعم داخل التطبيق: تُحسب عند فتح «اليوم»، وتُسجَّل أول ظهور لها في يومها.
class SupportBannerNotifier extends Notifier<bool> {
  @override
  bool build() {
    final prefs = ref.read(prefsProvider);
    if (!(prefs.getBool(supportReminderKey) ?? true)) return false;
    if (ref.watch(discreetProvider)) return false;
    final anchorMs = prefs.getInt(supportAnchorKey);
    if (anchorMs == null) return false;
    final now = ref.read(supportClockProvider)();
    final due = supportBannerDue(
      anchor: DateTime.fromMillisecondsSinceEpoch(anchorMs),
      now: now,
      lastGift: ref.read(supportLimitProvider).lastAt,
      shownOn: prefs.getString(supportBannerShownKey),
      closedOn: prefs.getString(supportBannerClosedKey),
    );
    if (due) prefs.setString(supportBannerShownKey, _day(now));
    return due;
  }

  /// أُغلقت أو لُمست: تختفي حتى موعدها التالي.
  Future<void> dismiss() async {
    state = false;
    await ref.read(prefsProvider).setString(supportBannerClosedKey, _day(ref.read(supportClockProvider)()));
  }
}

final supportBannerProvider = NotifierProvider<SupportBannerNotifier, bool>(SupportBannerNotifier.new);
