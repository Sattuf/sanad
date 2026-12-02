import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../content/arabic.dart';
import '../../core/format.dart';
import '../../core/geo.dart';
import '../../core/audio.dart';
import '../../core/platform_services.dart';
import '../../core/prayer_times.dart';
import '../../theme/theme.dart';
import '../../ui/v2.dart';
import '../companion/companion_store.dart';
import 'prayer_store.dart';

/// «مواقيت الصلاة»: مواقيت اليوم من موقع الجهاز، ومنبّه لكل صلاة، وطريقة الحساب.
class PrayerScreen extends ConsumerStatefulWidget {
  const PrayerScreen({super.key});

  @override
  ConsumerState<PrayerScreen> createState() => _PrayerScreenState();
}

class _PrayerScreenState extends ConsumerState<PrayerScreen> {
  bool locating = false;
  ({String text, bool ok})? message;

  Future<void> _locate() async {
    setState(() {
      locating = true;
      message = null;
    });
    final pos = await ref.read(deviceLocationProvider)();
    if (!mounted) return;
    if (pos != null) await ref.read(prayerSettingsProvider.notifier).setLocation(pos.lat, pos.lng);
    if (!mounted) return;
    setState(() {
      locating = false;
      message = pos == null
          ? (text: 'لم نتمكن من معرفة موقعك — فعّل خدمة الموقع واسمح لسند بها، ثم حاول مجدداً.', ok: false)
          : (text: 'حُدّد موقعك ✓', ok: true);
    });
  }

  Future<void> _toggle(Prayer p, bool on) async {
    final ok = await ref.read(prayerSettingsProvider.notifier).setAlarm(p, on);
    if (!mounted || ok) return;
    setState(() => message = (text: 'لم يُسمح بالإشعارات — فعّلها لسند من إعدادات الجهاز.', ok: false));
  }

  Future<void> _toggleAdhkar(bool on) async {
    final ok = await ref.read(prayerSettingsProvider.notifier).setAfterAdhkar(on);
    if (!mounted || ok) return;
    setState(() => message = (text: 'لم يُسمح بالإشعارات — فعّلها لسند من إعدادات الجهاز.', ok: false));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final s = ref.watch(prayerSettingsProvider);
    final now = ref.watch(clockProvider)();
    final day = s.hasLocation ? prayerTimes(DateTime(now.year, now.month, now.day), s.lat!, s.lng!, s.method) : null;
    final next = ref.watch(nextPrayerProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('مواقيت الصلاة', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          if (day == null) ...[
            Text(
              'نحسب المواقيت على جهازك من موقعك التقريبي. لا يُرسل موقعك إلى أي مكان، ويُحفظ على جهازك فقط.',
              style: TextStyle(color: t.muted, height: 1.9),
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: const ValueKey('prayer-locate'),
              onPressed: locating ? null : _locate,
              child: Text(locating ? 'جارٍ تحديد موقعك…' : 'حدّد موقعي'),
            ),
          ] else ...[
            Container(
              decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(Radii.x3l), border: Border.all(color: t.border)),
              child: Column(
                children: [
                  for (final p in Prayer.values)
                    _PrayerRow(
                      prayer: p,
                      at: day.times[p],
                      isNext: next?.prayer == p && _sameDay(next!.at.toLocal(), now),
                      alarm: s.alarms.contains(p),
                      onAlarm: (on) => _toggle(p, on),
                    ),
                ],
              ),
            ),
            if (day.sunrise != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('الشروق ${arNum(formatTime(day.sunrise!))}', style: TextStyle(fontSize: 13, color: t.muted)),
              ),
            const SizedBox(height: 12),
            Text(
              'فعّل التنبيه لأي صلاة: يصلك عند دخول وقتها بالصوت الذي تختاره، حتى والتطبيق مغلق وبلا إنترنت.',
              style: TextStyle(fontSize: 13, color: t.muted, height: 1.8),
            ),
            const SizedBox(height: 12),
            const _SoundPicker(),
            const SizedBox(height: 16),
            Material(
              color: t.surface,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.x3l), side: BorderSide(color: t.border)),
              child: Column(
                children: [
                  MergeSemantics(
                    child: SwitchListTile(
                      key: const ValueKey('after-adhkar'),
                      value: s.afterAdhkar,
                      onChanged: _toggleAdhkar,
                      title: const Text('ذكّرني بأذكار بعد الصلاة', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                      subtitle: Text('تذكير هادئ بعد كل صلاة بنحو 20 دقيقة، بلا صوت منبّه.', style: TextStyle(fontSize: 13, color: t.muted, height: 1.6)),
                    ),
                  ),
                  ListTile(
                    key: const ValueKey('open-after-adhkar'),
                    minTileHeight: 48,
                    leading: Icon(Icons.auto_stories_rounded, color: t.primary),
                    title: const Text('اقرأ أذكار بعد الصلاة', style: TextStyle(fontSize: 15)),
                    trailing: const Icon(Icons.chevron_left_rounded),
                    onTap: () => context.push('/ruqyah/after-prayer'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Text('طريقة الحساب', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: t.text)),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              key: const ValueKey('prayer-method'),
              initialValue: s.methodId,
              isExpanded: true,
              items: [for (final m in prayerMethods) DropdownMenuItem(value: m.id, child: Text(m.label))],
              onChanged: (id) => id == null ? null : ref.read(prayerSettingsProvider.notifier).setMethod(id),
            ),
            const SizedBox(height: 16),
            OutlinedButton(onPressed: locating ? null : _locate, child: Text(locating ? 'جارٍ تحديد موقعك…' : 'حدّث موقعي')),
            const SizedBox(height: 8),
            Text('موقعك محفوظ على جهازك فقط، ولا يُرسل إلى أي مكان.', style: TextStyle(fontSize: 12, color: t.muted)),
          ],
          if (message != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Semantics(
                liveRegion: true,
                child: Text(message!.text, style: TextStyle(fontSize: 14, color: message!.ok ? t.success : t.lamp)),
              ),
            ),
        ],
      ),
    );
  }
}

bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

class _PrayerRow extends StatelessWidget {
  const _PrayerRow({required this.prayer, required this.at, required this.isNext, required this.alarm, required this.onAlarm});
  final Prayer prayer;
  final DateTime? at;
  final bool isNext;
  final bool alarm;
  final ValueChanged<bool> onAlarm;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final name = prayerNames[prayer]!;
    final weight = isNext ? FontWeight.w700 : FontWeight.w500;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 8, 4),
      child: Row(
        children: [
          Expanded(
            child: Text(isNext ? '$name · القادمة' : name, style: TextStyle(fontSize: 16, fontWeight: weight, color: isNext ? t.primary : t.text)),
          ),
          Text(at == null ? '—' : arNum(formatTime(at!)), style: TextStyle(fontSize: 16, fontWeight: weight)),
          const SizedBox(width: 8),
          Semantics(
            label: 'منبّه $name',
            child: Switch(key: ValueKey('alarm-${prayer.name}'), value: alarm, onChanged: at == null ? null : onAlarm),
          ),
        ],
      ),
    );
  }
}

/// صوت التنبيه: التسجيل الصوتي، أو «حان الآن وقت الصلاة»، أو منبّه الجهاز — مع «استمع» لتجربة الصوت قبل اختياره.
class _SoundPicker extends ConsumerStatefulWidget {
  const _SoundPicker();

  @override
  ConsumerState<_SoundPicker> createState() => _SoundPickerState();
}

class _SoundPickerState extends ConsumerState<_SoundPicker> {
  late final RecitationAudio _audio = ref.read(recitationAudioProvider);
  bool previewing = false;

  static const _labels = {PrayerSound.takbir: 'الله أكبر', PrayerSound.announce: 'حان وقت الصلاة', PrayerSound.alarm: 'منبّه الجهاز'};

  /// اسم الملف في res/raw
  static const _files = {PrayerSound.takbir: 'prayer_takbir', PrayerSound.announce: 'prayer_announce'};

  @override
  void dispose() {
    if (previewing) _audio.stop();
    super.dispose();
  }

  Future<void> _preview(PrayerSound sound) async {
    if (previewing) {
      setState(() => previewing = false);
      await _audio.stop();
      return;
    }
    setState(() => previewing = true);
    _audio.claim(() {
      if (mounted) setState(() => previewing = false);
    });
    try {
      // الملف نفسه الذي يرنّ به الإشعار (res/raw في التطبيق)، فلا نسخة ثانية منه
      await _audio.playToEnd('android.resource://app.sanad/raw/${_files[sound]}', stream: true, info: (title: _labels[sound]!, subtitle: 'سند'));
    } catch (_) {
      // تعذّر التشغيل (غير أندرويد مثلاً): لا شيء
    }
    if (mounted) setState(() => previewing = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final sound = ref.watch(prayerSettingsProvider.select((s) => s.sound));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('صوت التنبيه', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: t.text)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final v in PrayerSound.values)
              PillChip(
                key: ValueKey('prayer-sound-${v.name}'),
                label: _labels[v]!,
                selected: v == sound,
                onTap: () async {
                  if (previewing) await _preview(sound); // يوقف التجربة الجارية
                  await ref.read(prayerSettingsProvider.notifier).setSound(v);
                },
              ),
          ],
        ),
        if (sound != PrayerSound.alarm)
          TextButton.icon(
            key: const ValueKey('prayer-sound-preview'),
            onPressed: () => _preview(sound),
            icon: Icon(previewing ? Icons.stop_rounded : Icons.play_arrow_rounded),
            label: Text(previewing ? 'إيقاف' : 'استمع'),
          ),
        // نسبة التسجيل كما تشترط رخصته (CC BY 3.0) — tool/sounds/README.md
        if (sound == PrayerSound.takbir)
          Text(
            key: const ValueKey('prayer-sound-credit'),
            'من أذان المسجد النبوي · تسجيل ejaz215 على freesound.org (CC BY 3.0)',
            style: TextStyle(fontSize: 12, color: t.muted),
          ),
      ],
    );
  }
}
