import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/platform_services.dart';
import '../../core/prayer_times.dart';
import '../companion/companion_store.dart';
import '../privacy/discreet.dart';
import '../widget/home_widget_sync.dart';

/*
  مواقيت الصلاة ومنبّهها — على الجهاز فقط: الإحداثيات تُقرّب لمنزلتين (نحو كيلومتر) وتُحفظ هنا ولا تُرسل لأي خادم،
  والمواقيت تُحسب محلياً (core/prayer_times.dart). المنبّه إشعار محلي بصوت المنبّه يجدوله النظام،
  فيرنّ والتطبيق مغلق وبلا شبكة. ولأن المواقيت تتغير يومياً يُجدول [alarmDays] يوماً قادماً، ويُجدَّد مع كل فتح للتطبيق.
*/
const prayerSettingsKey = 'sanad.prayer.v1';

/// أيام المنبّهات المجدولة مسبقاً؛ تكفي من لا يفتح التطبيق أسبوعين.
const alarmDays = 14;
const _alarmIdBase = 7000;
const _adhkarIdBase = 7500;

/// بعد كم دقيقة من دخول الوقت يُذكَّر بأذكار ما بعد الصلاة (وقت تقريبي لانقضاء الصلاة).
const adhkarDelay = Duration(minutes: 20);

/// أيام تذكير الأذكار المجدولة مسبقاً — أقل من المنبّهات لأن iOS يُبقي أقرب 64 إشعاراً فقط.
const adhkarDays = 7;

class PrayerSettings {
  const PrayerSettings({this.lat, this.lng, this.methodId = 'umm-al-qura', this.alarms = const {}, this.afterAdhkar = false, this.sound = PrayerSound.voice});

  factory PrayerSettings.fromJson(Map<String, dynamic> j) => PrayerSettings(
        lat: (j['lat'] as num?)?.toDouble(),
        lng: (j['lng'] as num?)?.toDouble(),
        methodId: j['method'] as String? ?? 'umm-al-qura',
        alarms: {
          for (final n in (j['alarms'] as List? ?? const []).cast<String>())
            if (Prayer.values.any((p) => p.name == n)) Prayer.values.byName(n),
        },
        afterAdhkar: j['afterAdhkar'] == true,
        // «adhan» أو «takbir» من نسخ تجريبية سابقة، أو قيمة غير معروفة: التسجيل الصوتي
        sound: PrayerSound.values.where((v) => v.name == j['sound']).firstOrNull ?? PrayerSound.voice,
      );

  final double? lat;
  final double? lng;
  final String methodId;
  final Set<Prayer> alarms;

  /// تذكير هادئ بأذكار ما بعد الصلاة بعد كل صلاة من الخمس.
  final bool afterAdhkar;

  /// صوت التنبيه: التسجيل الصوتي (الافتراضي)، أو «حان الآن وقت الصلاة»، أو صوت منبّه الجهاز.
  final PrayerSound sound;

  bool get hasLocation => lat != null && lng != null;
  PrayerMethod get method => prayerMethodById(methodId);

  PrayerSettings copyWith({double? lat, double? lng, String? methodId, Set<Prayer>? alarms, bool? afterAdhkar, PrayerSound? sound}) => PrayerSettings(
        lat: lat ?? this.lat,
        lng: lng ?? this.lng,
        methodId: methodId ?? this.methodId,
        alarms: alarms ?? this.alarms,
        afterAdhkar: afterAdhkar ?? this.afterAdhkar,
        sound: sound ?? this.sound,
      );

  Map<String, dynamic> toJson() => {
        'lat': ?lat,
        'lng': ?lng,
        'method': methodId,
        'alarms': [for (final p in Prayer.values) if (alarms.contains(p)) p.name],
        if (afterAdhkar) 'afterAdhkar': true,
        if (sound != PrayerSound.voice) 'sound': sound.name,
      };
}

double _round(double v) => (v * 100).roundToDouble() / 100;

class PrayerSettingsNotifier extends Notifier<PrayerSettings> {
  @override
  PrayerSettings build() {
    try {
      final raw = ref.read(prefsProvider).getString(prayerSettingsKey);
      return raw == null ? const PrayerSettings() : PrayerSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const PrayerSettings();
    }
  }

  Future<void> setLocation(double lat, double lng) async {
    await _save(state.copyWith(lat: _round(lat), lng: _round(lng)));
    await refresh();
  }

  Future<void> setMethod(String id) async {
    await _save(state.copyWith(methodId: id));
    await refresh();
  }

  /// يفعّل منبّه صلاة أو يلغيه. يعيد false إن رفض المستخدم إذن الإشعارات.
  Future<bool> setAlarm(Prayer p, bool on) async {
    if (on && !await ref.read(reminderSchedulerProvider).requestPermission()) return false;
    await _save(state.copyWith(alarms: on ? {...state.alarms, p} : ({...state.alarms}..remove(p))));
    await refresh();
    return true;
  }

  Future<void> setSound(PrayerSound sound) async {
    await _save(state.copyWith(sound: sound));
    await refresh();
  }

  /// يفعّل تذكير أذكار ما بعد الصلاة أو يلغيه. يعيد false إن رفض المستخدم إذن الإشعارات.
  Future<bool> setAfterAdhkar(bool on) async {
    if (on && !await ref.read(reminderSchedulerProvider).requestPermission()) return false;
    await _save(state.copyWith(afterAdhkar: on));
    await refresh();
    return true;
  }

  /// يعيد جدولة منبّهات الأيام القادمة — عند بدء التطبيق، وعند أي تغيير في الإعدادات.
  Future<void> refresh() async {
    final scheduler = ref.read(reminderSchedulerProvider);
    final s = state;
    final now = ref.read(clockProvider)();
    final discreet = ref.read(discreetProvider);
    for (var day = 0; day < alarmDays; day++) {
      final date = DateTime(now.year, now.month, now.day).add(Duration(days: day));
      final times = s.hasLocation ? prayerTimes(date, s.lat!, s.lng!, s.method).times : const <Prayer, DateTime?>{};
      for (final p in Prayer.values) {
        final id = _alarmIdBase + day * Prayer.values.length + p.index;
        final at = times[p];
        if (s.alarms.contains(p) && at != null && at.isAfter(now.toUtc())) {
          await scheduler.scheduleAlarm(id, at, title: 'حان وقت صلاة ${prayerNames[p]}', neutral: discreet, sound: s.sound);
        } else {
          await scheduler.cancel(id);
        }
        // أذكار ما بعد الصلاة: تذكير هادئ، وعنوانه محايد في الوضع المتحفّظ
        final adhkarId = _adhkarIdBase + day * Prayer.values.length + p.index;
        final after = at?.add(adhkarDelay);
        if (s.afterAdhkar && day < adhkarDays && after != null && after.isAfter(now.toUtc())) {
          await scheduler.scheduleOnce(
            adhkarId,
            after,
            title: discreet ? neutralReminderTitle : 'أذكار بعد صلاة ${prayerNames[p]}',
            body: discreet ? null : 'أستغفر الله ثلاثاً، والتسبيح، وآية الكرسي.',
            neutral: discreet,
            route: '/ruqyah/after-prayer',
          );
        } else {
          await scheduler.cancel(adhkarId);
        }
      }
    }
    // أداة الشاشة الرئيسية تتبع الموقع وطريقة الحساب
    await syncHomeWidget(ref, s);
  }

  /// مسح البيانات المحلية: الموقع والمنبّهات.
  Future<void> wipe() async {
    await _save(const PrayerSettings());
    await refresh();
    await ref.read(prefsProvider).remove(prayerSettingsKey);
  }

  Future<void> _save(PrayerSettings s) async {
    state = s;
    await ref.read(prefsProvider).setString(prayerSettingsKey, jsonEncode(s.toJson()));
  }
}

final prayerSettingsProvider = NotifierProvider<PrayerSettingsNotifier, PrayerSettings>(PrayerSettingsNotifier.new);

/// الصلاة القادمة الآن، أو null بلا موقع. تُحسب من ساعة التطبيق (clockProvider) فتُختبر بزمن ثابت.
final nextPrayerProvider = Provider<({Prayer prayer, DateTime at})?>((ref) {
  final s = ref.watch(prayerSettingsProvider);
  if (!s.hasLocation) return null;
  return nextPrayer(ref.watch(clockProvider)(), s.lat!, s.lng!, s.method);
});
