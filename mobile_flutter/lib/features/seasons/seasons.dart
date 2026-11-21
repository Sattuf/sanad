import '../../core/features.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hijri/hijri_calendar.dart';

import '../../content/arabic.dart';
import '../../core/platform_services.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../companion/companion_store.dart';
import '../privacy/discreet.dart';

/*
  مواسم الطاعة على «اليوم»: التاريخ الهجري (تقويم أم القرى، حزمة hijri)، وبطاقة لكل موسم —
  الجمعة (الكهف والصلاة على النبي ﷺ)، ورمضان (ختمة رمضان)، وعشر ذي الحجة ويوم عرفة.
  كل نص فيها حديث مخرَّج، ولا وعد فيها بشفاء ولا تشخيص.
*/

const hijriMonths = [
  'محرم', 'صفر', 'ربيع الأول', 'ربيع الآخر', 'جمادى الأولى', 'جمادى الآخرة',
  'رجب', 'شعبان', 'رمضان', 'شوال', 'ذو القعدة', 'ذو الحجة',
];

typedef HijriDate = ({int day, int month, int year});

/// التاريخ الهجري بتقويم أم القرى. قد يخالف رؤية الهلال في بلدك بيوم.
HijriDate hijriOf(DateTime date) {
  final h = HijriCalendar.fromDate(DateTime(date.year, date.month, date.day));
  return (day: h.hDay, month: h.hMonth, year: h.hYear);
}

String formatHijri(HijriDate h) => '${arNum(h.day)} ${hijriMonths[h.month - 1]} ${arNum(h.year)}هـ';

enum SeasonKind { friday, ramadanSoon, ramadan, dhulHijjah, arafah }

class Season {
  const Season({required this.kind, required this.label, required this.title, required this.text, required this.source, required this.action, required this.route});
  final SeasonKind kind;
  final String label;
  final String title;
  final String text;
  final String source;
  final String action;
  final String route;
}

/// موسم اليوم إن وُجد — الأخصّ أولاً: عرفة، ثم العشر، ثم رمضان، ثم الجمعة.
/// والختمة مخفية في هذا الإصدار (lib/core/features.dart): فإجراء الموسم الذي ينتهي إليها يصير استماعاً إلى القرآن.
Season? seasonFor(DateTime now) {
  final s = _seasonFor(now);
  if (s == null || showKhatma || !s.route.startsWith('/khatma')) return s;
  return Season(kind: s.kind, label: s.label, title: s.title, text: s.text, source: s.source, action: 'استمع إلى القرآن', route: '/library');
}

Season? _seasonFor(DateTime now) {
  final h = hijriOf(now);
  if (h.month == 12 && h.day == 9) {
    return const Season(
      kind: SeasonKind.arafah,
      label: 'يوم عرفة',
      title: 'خير الدعاء دعاء يوم عرفة',
      text: '«صيام يوم عرفة أحتسب على الله أن يكفّر السنة التي قبله والسنة التي بعده».',
      source: 'رواه مسلم (1162)',
      action: 'أدعية المكروب',
      route: '/ruqyah/hamm',
    );
  }
  if (h.month == 12 && h.day <= 10) {
    return const Season(
      kind: SeasonKind.dhulHijjah,
      label: 'عشر ذي الحجة',
      title: 'أحب الأيام إلى الله العمل فيها',
      text: '«ما من أيامٍ العملُ الصالح فيها أحبّ إلى الله من هذه الأيام» يعني أيام العشر.',
      source: 'رواه أبو داود (2438) والترمذي (757)، وصححه الألباني، وأصله في البخاري (969)',
      action: 'ابدأ ختمة في العشر',
      route: '/khatma/new?title=ختمة العشر',
    );
  }
  if (h.month == 9) {
    return const Season(
      kind: SeasonKind.ramadan,
      label: 'رمضان',
      title: 'شهر القرآن',
      text: '«كان جبريل يلقاه في كل ليلة من رمضان فيدارسه القرآن».',
      source: 'رواه البخاري (6)',
      action: 'ختمة رمضان مع أهلك',
      route: '/khatma/new?title=ختمة رمضان',
    );
  }
  if (h.month == 8 && h.day >= 20) {
    return const Season(
      kind: SeasonKind.ramadanSoon,
      label: 'رمضان قريب',
      title: 'استعدّ لختمة رمضان',
      text: '«من صام رمضان إيماناً واحتساباً غُفر له ما تقدّم من ذنبه».',
      source: 'رواه البخاري (38) ومسلم (760)',
      action: 'جهّز ختمة رمضان',
      route: '/khatma/new?title=ختمة رمضان',
    );
  }
  if (now.weekday == DateTime.friday) {
    return const Season(
      kind: SeasonKind.friday,
      label: 'يوم الجمعة',
      title: 'سورة الكهف والصلاة على النبي ﷺ',
      text: '«من قرأ سورة الكهف يوم الجمعة أضاء له من النور ما بين الجمعتين».',
      source: 'رواه الحاكم (3392) والبيهقي، وصححه الألباني في صحيح الجامع (6470)',
      action: 'استمع إلى سورة الكهف',
      route: '/library?q=الكهف',
    );
  }
  return null;
}

// ── تذكير الجمعة ─────────────────────────────────────────────────────────────

const fridayReminderKey = 'sanad.season.friday.v1';
const fridayReminderId = 7600;

class FridayReminderNotifier extends Notifier<bool> {
  @override
  bool build() => ref.read(prefsProvider).getBool(fridayReminderKey) ?? false;

  /// يفعّل تذكير الكهف كل جمعة (العاشرة صباحاً) أو يلغيه. يعيد false إن رُفض إذن الإشعارات.
  Future<bool> set(bool on) async {
    final scheduler = ref.read(reminderSchedulerProvider);
    if (on && !await scheduler.requestPermission()) return false;
    await ref.read(prefsProvider).setBool(fridayReminderKey, on);
    state = on;
    await refresh();
    return true;
  }

  /// يعيد الجدولة (عند بدء التطبيق، وعند تغيّر الوضع المتحفّظ).
  Future<void> refresh() async {
    final scheduler = ref.read(reminderSchedulerProvider);
    if (!state) return scheduler.cancel(fridayReminderId);
    final discreet = ref.read(discreetProvider);
    await scheduler.scheduleWeekly(
      fridayReminderId,
      DateTime.friday,
      10,
      0,
      title: discreet ? neutralReminderTitle : 'يوم الجمعة: سورة الكهف',
      neutral: discreet,
      route: '/today',
    );
  }
}

final fridayReminderProvider = NotifierProvider<FridayReminderNotifier, bool>(FridayReminderNotifier.new);

// ── بطاقة الموسم ─────────────────────────────────────────────────────────────

class SeasonCard extends ConsumerStatefulWidget {
  const SeasonCard({super.key});

  @override
  ConsumerState<SeasonCard> createState() => _SeasonCardState();
}

class _SeasonCardState extends ConsumerState<SeasonCard> {
  String? message;

  Future<void> _toggleFriday(bool on) async {
    final ok = await ref.read(fridayReminderProvider.notifier).set(on);
    if (!mounted) return;
    setState(() => message = ok ? null : 'لم يُسمح بالإشعارات — فعّلها لسند من إعدادات الجهاز.');
  }

  @override
  Widget build(BuildContext context) {
    final season = seasonFor(ref.watch(clockProvider)());
    if (season == null) return const SizedBox.shrink();
    final p = context.p;
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Material(
        key: ValueKey('season-${season.kind.name}'),
        color: p.card,
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(season.label, style: TextStyle(fontSize: 12.5, color: p.gold, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Semantics(
                header: true,
                child: Text(season.title, style: TextStyle(fontFamily: kNaskh, fontSize: 22, height: 1.3, fontWeight: FontWeight.w700, color: p.ink)),
              ),
              const SizedBox(height: 8),
              Text(season.text, style: TextStyle(fontSize: 15, height: 1.8, color: p.ink)),
              Text(season.source, style: TextStyle(fontSize: 12.5, height: 1.6, color: p.muted)),
              if (season.kind == SeasonKind.friday)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    '«أكثروا عليّ من الصلاة يوم الجمعة» — رواه أبو داود (1047)، وصححه الألباني.',
                    style: TextStyle(fontSize: 13.5, height: 1.7, color: p.ink2),
                  ),
                ),
              const SizedBox(height: 4),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                children: [
                  TextButton.icon(
                    key: const ValueKey('season-action'),
                    style: TextButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: p.clayDeep),
                    onPressed: () => context.push(season.route),
                    icon: const Icon(Icons.chevron_left_rounded),
                    label: Text(season.action, style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
              if (season.kind == SeasonKind.friday)
                MergeSemantics(
                  child: SwitchListTile(
                    key: const ValueKey('friday-reminder'),
                    contentPadding: EdgeInsets.zero,
                    value: ref.watch(fridayReminderProvider),
                    onChanged: _toggleFriday,
                    title: Text('ذكّرني بالكهف كل جمعة', style: TextStyle(fontSize: 14.5, color: p.ink)),
                  ),
                ),
              if (message != null)
                Semantics(liveRegion: true, child: Text(message!, style: TextStyle(fontSize: 13.5, color: p.clayDeep))),
            ],
          ),
        ),
      ),
    );
  }
}
