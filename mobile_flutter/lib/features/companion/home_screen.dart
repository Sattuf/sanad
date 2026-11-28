import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../content/arabic.dart';
import '../../core/format.dart';
import '../../core/prayer_times.dart';
import '../../content/content_repository.dart' show currentProgramDay;
import '../../content/ruqyah.dart';
import '../../core/session.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../../ui/v2.dart';
import '../account/settings_sheet.dart';
import '../plans/plan_screens.dart' show SheikhPlanCard;
import '../prayer/prayer_store.dart';
import '../ruqyah/progress.dart';
import '../seasons/seasons.dart';
import 'companion_store.dart';
import 'daily_guide.dart';

/*
  باب «اليوم» (تصميم v2): بطاقة واحدة للبداية — ورد الوقت وتقدّم خطتك معاً — ثم «حين تحتاج».
  الإعدادات والحساب في الزر الدائري أعلى الشاشة.
*/

const _weekdays = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
const _months = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];

String _greeting(int hour) => switch (hour) {
  < 5 => 'ليلة هادئة',
  < 12 => 'صباح الخير',
  < 17 => 'طاب يومك',
  < 21 => 'مساء الخير',
  _ => 'مساء السكينة',
};

class TodayScreen extends ConsumerWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.p;
    final now = ref.watch(clockProvider)();
    final signedIn = ref.watch(signedInProvider);

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(22, 10, 22, 32),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      key: const ValueKey('today-date'),
                      '${_weekdays[now.weekday - 1]}، ${arNum(now.day)} ${_months[now.month - 1]} · ${formatHijri(hijriOf(now))}',
                      style: TextStyle(fontSize: 14, color: p.muted),
                    ),
                    Semantics(
                      header: true,
                      child: Text(
                        _greeting(now.hour),
                        style: const TextStyle(fontFamily: kNaskh, fontSize: 38, height: 1.25, fontWeight: FontWeight.w700),
                      ),
                    ),
                    const _NextPrayerLine(),
                  ],
                ),
              ),
              RoundButton(
                key: const ValueKey('open-settings'),
                icon: signedIn ? Icons.person_rounded : Icons.settings_rounded,
                tooltip: 'الإعدادات',
                size: 48,
                bg: signedIn ? p.clayDeep : p.sand,
                fg: signedIn ? p.onClay : p.ink,
                onPressed: () => showSettingsSheet(context),
              ),
            ],
          ),
          const SizedBox(height: 22),
          const _NowCard(),
          const SheikhPlanCard(),
          const SeasonCard(),
          const SizedBox(height: 22),
          const SectionLabel('حين تحتاج'),
          Row(
            children: [
              Expanded(
                child: DoorTile(
                  key: const ValueKey('door-sakina'),
                  icon: Icons.waves_rounded,
                  title: 'سكينة',
                  sub: 'ضيق، فزع، أرق',
                  onTap: () => context.push('/sakina'),
                  bg: const Color(0xFF2B2318),
                  gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF2B2318), Color(0xFF1B1713)]),
                  fg: const Color(0xFFF8EFDD),
                  accent: const Color(0xFFF2C675),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DoorTile(
                  key: const ValueKey('door-session'),
                  icon: Icons.auto_stories_rounded, // كتاب مفتوح — لا رسم لإنسان في وضعية تأمّل
                  title: 'جلسة رقية',
                  sub: 'لك أو لأهلك',
                  onTap: () => context.push('/self-ruqyah'),
                  bg: p.sage,
                  fg: p.ink,
                  accent: p.sageInk,
                ),
              ),
            ],
          ),
          // في الأسفل: دليل يتبدّل كل يوم، يجده المستخدم كلما فتح التطبيق
          const DailyGuideCard(),
        ],
      ),
    );
  }
}

/// بطاقة «الآن»: ورد الوقت بصورة مشهده، وتحته شريط الخطة الجارية.
class _NowCard extends ConsumerWidget {
  const _NowCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.p;
    final r = ref.watch(contentProvider).ruqyah;
    final hour = ref.watch(clockProvider)().hour;
    final slot = r.slotForHour(hour);
    final suggested = r.suggestedWird(hour);
    final collection = r.collection(slot?.collection ?? suggested.id) ?? r.collections.first;
    final label = slot?.label ?? suggested.label;
    final entries = ref.watch(entriesProvider(collection.id));
    final counts = ref.watch(dailyProgressProvider(collection.id));
    final done = entries.isNotEmpty && countCompleted(entries, counts) == entries.length;
    final next = slot == null ? null : r.slots.skipWhile((s) => s.id != slot.id).skip(1).firstOrNull;
    final image = sceneAsset(switch (slot?.id) {
      'morning' => SceneTheme.dawn,
      'evening' => SceneTheme.dusk,
      'sleep' => SceneTheme.night,
      _ => collection.theme,
    });
    final title = done
        ? 'تقبّل الله منك'
        : switch (slot?.id) {
            'morning' => 'ابدأ يومك محصّناً',
            'evening' => 'اختم يومك بالتحصين',
            'sleep' => 'نَم على ذكر الله',
            _ => collection.title,
          };
    final meta = done
        ? (next == null ? 'نلقاك غداً بإذن الله.' : 'التالي: ${next.label}.')
        : '${arNum(entries.length)} ${entries.length > 10 ? 'ذكراً' : 'أذكار'} · قراءة واستماع وعدّ';

    return PhotoCard(
      image: image,
      minHeight: 290,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 90),
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(shape: BoxShape.circle, color: p.gold),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  done ? 'أتممت $label' : 'الآن · $label',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.gold),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            title,
            style: const TextStyle(fontFamily: kNaskh, fontSize: 32, height: 1.3, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(meta, style: const TextStyle(fontSize: 14, color: Color(0xFFE6DFD0))),
          const SizedBox(height: 16),
          GoldButton(
            key: const ValueKey('now-start'),
            label: done ? 'اقرأه مرة أخرى' : 'ابدأ الورد',
            icon: done ? Icons.replay_rounded : Icons.play_arrow_rounded,
            onPressed: () => context.push('/wird/${collection.id}?from=${Uri.encodeQueryComponent('الآن')}'),
          ),
          const SizedBox(height: 12),
          const _PlanStrip(),
        ],
      ),
    );
  }
}

class _PlanStrip extends ConsumerWidget {
  const _PlanStrip();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.p;
    final content = ref.watch(contentProvider);
    final s = ref.watch(companionProvider);
    final program = content.programById(s.activeProgramId);
    const ink = Color(0xFFF4EFE4);

    final Widget body;
    if (program == null) {
      body = Row(
        children: [
          const Expanded(
            child: Text('اختر خطة صغيرة تثبّت وِردك', style: TextStyle(fontSize: 13, color: ink)),
          ),
          Text(
            'الخطط',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.gold),
          ),
          Icon(Icons.chevron_left_rounded, size: 18, color: p.gold),
        ],
      );
    } else {
      final day = currentProgramDay(s.startedOn, program.days, ref.watch(todayProvider));
      // نافذة أسبوع: سبع نقاط حول اليوم الحالي
      final start = ((day - 1) ~/ 7) * 7;
      final end = (start + 7).clamp(0, program.days);
      body = Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(program.title, style: const TextStyle(fontSize: 13, color: ink)),
              ),
              Text(
                'اليوم ${arNum(day)} من ${arNum(program.days)}',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.gold),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (var d = start + 1; d <= end; d++)
                Expanded(
                  child: Container(
                    height: 6,
                    margin: EdgeInsetsDirectional.only(end: d == end ? 0 : 5),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(Radii.full),
                      color: d < day
                          ? const Color(0xFFAEBF92)
                          : d == day
                          ? p.gold
                          : ink.withValues(alpha: 0.22),
                    ),
                  ),
                ),
            ],
          ),
        ],
      );
    }

    return Semantics(
      button: true,
      label: program == null ? 'الخطط' : 'خطتك: ${program.title}',
      child: Material(
        color: ink.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          key: const ValueKey('plan-strip'),
          borderRadius: BorderRadius.circular(20),
          onTap: () => program == null ? context.go('/programs') : context.push('/plan'),
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12), child: body),
        ),
      ),
    );
  }
}

/// تحت التحية: الصلاة القادمة ووقتها وما بقي عليها، أو دعوة لمعرفة المواقيت. يفتح «مواقيت الصلاة».
class _NextPrayerLine extends ConsumerWidget {
  const _NextPrayerLine();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.p;
    final next = ref.watch(nextPrayerProvider);
    final now = ref.watch(clockProvider)();
    final String text;
    if (next == null) {
      text = 'اعرف مواقيت الصلاة';
    } else {
      final left = next.at.difference(now.toUtc());
      final h = left.inHours;
      final m = left.inMinutes % 60;
      final remain = h > 0 ? 'بعد ${arNum(h)} س و${arNum(m)} د' : 'بعد ${arNum(left.inMinutes < 1 ? 1 : m)} د';
      text = 'صلاة ${prayerNames[next.prayer]} ${arNum(formatTime(next.at))} · $remain';
    }
    return Semantics(
      button: true,
      child: InkWell(
        key: const ValueKey('next-prayer'),
        borderRadius: BorderRadius.circular(8),
        onTap: () => context.push('/prayer'),
        child: ConstrainedBox(
          // هدف لمس لا يقل عن ٤٨ نقطة
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.access_time_rounded, size: 16, color: p.clayDeep),
              const SizedBox(width: 6),
              Flexible(child: Text(text, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.ink))),
            ],
          ),
        ),
      ),
    );
  }
}
