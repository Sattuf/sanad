import '../companion/dhikr_total.dart';
import '../prayer/prayer_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/audio.dart';
import '../companion/companion_store.dart';
import '../companion/reminders.dart';
import '../journal/journal_store.dart';
import '../ruqyah/progress.dart';
import '../ruqyah/ruqyah_reminders.dart';
import 'discreet.dart';
import '../library/library_screens.dart' show downloadsKey, downloadsProvider;
import '../seasons/seasons.dart' show fridayReminderKey, fridayReminderProvider;

/// مسح كل بيانات سند من هذا الجهاز: المذكّرة، والتقدّم (البرامج والورد)، والتذكيرات المجدولة، والوضع المتحفّظ،
/// واختيار القارئ وحجم الخط، والتلاوات المحفوظة.
/// من «الخصوصية والتمويه»، وبعد حذف الحساب.
Future<void> wipeLocalData(WidgetRef ref) async {
  await ref.read(journalProvider.notifier).wipe();
  await ref.read(remindersProvider.notifier).cancelAll();
  await ref.read(ruqyahRemindersProvider.notifier).cancelAll();
  await ref.read(discreetProvider.notifier).set(false);
  final prefs = ref.read(prefsProvider);
  await prefs.remove('sanad.companion.v1');
  await prefs.remove('sanad.onboarding.v1'); // سؤال البداية يعود كأول فتح
  await prefs.remove('sanad.myCity');
  await prefs.remove(dhikrTotalKey);
  await prefs.remove(dhikrTalliesKey); // عدّاد الذكر على الجهاز (ما في الحساب يبقى حتى يُصفَّر أو يُحذف الحساب)
  ref.invalidate(dhikrTalliesProvider);
  await ref.read(prayerSettingsProvider.notifier).wipe(); // الموقع ومنبّهات الصلاة
  ref.invalidate(companionProvider);
  // عدّاد الورد اليومي واختيار القارئ وحجم الخط — تقدّم وتفضيلات تكشف الاستخدام أيضاً
  for (final key in prefs.getKeys().where((k) => k.startsWith('sanad.ruqyah.progress.') || k == 'sanad.ruqyah.reciter' || k == 'sanad.ruqyah.fontScale' || k == 'sanad.wird.textSize').toList()) {
    await prefs.remove(key);
  }
  ref.invalidate(dailyProgressProvider);
  await ref.read(recitationAudioProvider).clearCache();
  // تنزيلات المكتبة (ملفاتها مُسحت مع التلاوات) وتذكير الجمعة
  await prefs.remove(downloadsKey);
  ref.invalidate(downloadsProvider);
  await ref.read(fridayReminderProvider.notifier).set(false);
  await prefs.remove(fridayReminderKey);
}
