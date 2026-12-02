import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../content/arabic.dart';
import '../../content/content_repository.dart';
import '../../content/models.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../../ui/components.dart';
import '../../ui/share_card.dart';
import '../../ui/v2.dart';
import '../privacy/discreet.dart';
import 'companion_store.dart';
import 'reminders.dart';

/*
  «خطتك» (/plan): وِرد اليوم من الخطة الجارية، قائمةً واحدة مرتّبة بالوقت كقسم «كل الأوراد» —
  بلا عدّاد أيام ولا أبواب أخرى (المذكّرة وارقِ نفسك والوعي والتذكير لها أبوابها).
  لمسة على البند تفتحه للقراءة، وإتمامه (بالعدّاد أو «تم») يعلّمه وينتقل إلى التالي.
  التذكير: تنبيه واحد كل يوم يُفعَّل عند اعتماد الخطة (reminders.dart).
*/

const _slotOrder = [Slot.anytime, Slot.morning, Slot.evening, Slot.night];

/// خطة اليوم: بنود الخطة الجارية حسب الوقت (تُفتح من شريط الخطة في «اليوم» ومن «الخطط»).
class PlanDayScreen extends ConsumerStatefulWidget {
  const PlanDayScreen({super.key});

  @override
  ConsumerState<PlanDayScreen> createState() => _PlanDayScreenState();
}

class _PlanDayScreenState extends ConsumerState<PlanDayScreen> {
  /// البند المفتوح للقراءة (معرّفه في اليوم)، واحد في كل مرة.
  String? openTask;
  bool started = false;

  @override
  Widget build(BuildContext context) {
    final content = ref.watch(contentProvider);
    final s = ref.watch(companionProvider);
    final program = content.programById(s.activeProgramId);

    return Scaffold(
      appBar: AppBar(title: Text(program?.title ?? 'خطتك', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          if (program == null) const _Start() else ..._programDay(context, content, s, program),
        ],
      ),
    );
  }

  List<Widget> _programDay(BuildContext context, ContentRepository content, CompanionState s, Program program) {
    final p = context.p;
    final today = currentProgramDay(s.startedOn, program.days, ref.watch(todayProvider));
    final day = program.plan[today - 1];
    final notifier = ref.read(companionProvider.notifier);
    final dp = dayProgress(program.id, day, s.done);
    final pp = programProgress(program, s.done);
    bool isDone(ProgramTask x) => s.done.contains('${program.id}:$today:${x.id}');

    // البنود بترتيب العرض، ليُفتح التالي بعد إتمام بند
    final ordered = [for (final slot in _slotOrder) ...day.tasks.where((x) => x.slot == slot)];
    // أول زيارة: يُفتح أول بند لم يتم، فيبدأ القارئ مباشرة
    if (!started) {
      started = true;
      openTask = ordered.where((x) => !isDone(x)).firstOrNull?.id;
    }

    void finish(ProgramTask task) {
      if (!isDone(task)) {
        notifier.toggle(today, task.id);
        HapticFeedback.selectionClick();
      }
      final i = ordered.indexOf(task);
      final next = [...ordered.skip(i + 1), ...ordered.take(i)].where((x) => x.id != task.id && !isDone(x)).firstOrNull;
      setState(() => openTask = next?.id);
    }

    return [
      DisplayTitle(day.title, size: 30, sub: 'وِرد اليوم من «${program.title}»'),
      const SizedBox(height: 20),
      for (final slot in _slotOrder)
        if (day.tasks.any((x) => x.slot == slot)) ...[
          SectionLabel(content.slotLabel[slot]!),
          PaperList(
            radius: 24,
            children: [
              for (final task in day.tasks.where((x) => x.slot == slot))
                _PlanRow(
                  key: ValueKey('task-${task.id}'),
                  item: content.item(task.itemId),
                  content: content,
                  checked: isDone(task),
                  open: openTask == task.id,
                  onTap: () => setState(() => openTask = openTask == task.id ? null : task.id),
                  onToggle: () => notifier.toggle(today, task.id),
                  onDone: () => finish(task),
                ),
            ],
          ),
          const SizedBox(height: 22),
        ],
      if (dp.ratio == 1 && pp.ratio < 1)
        Container(
          key: const ValueKey('plan-day-done'),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          decoration: BoxDecoration(color: p.sage, borderRadius: BorderRadius.circular(24)),
          child: Text('أتممت وِرد اليوم. نلقاك غداً بإذن الله.', style: TextStyle(fontWeight: FontWeight.w700, color: p.sageInk)),
        ),
      if (pp.ratio == 1)
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(28)),
          child: Column(
            children: [
              Text('أتممت «${program.title}» 🌿', textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Text('صار الوِرد عادة. يمكنك الإبقاء عليه أو بدء خطة أخرى.', textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  ShareButton(
                    bordered: true,
                    content: (kicker: 'أتممت خطة في سند', body: '${program.title}\n${program.tagline}', source: 'رفيق السكينة اليومي', quran: false),
                  ),
                  FilledButton(onPressed: notifier.finish, child: const Text('اختر خطة جديدة')),
                ],
              ),
            ],
          ),
        ),
    ];
  }
}

/// سطر في وِرد الخطة كسطر «كل الأوراد»: دائرة الإتمام، والعنوان وعدد المرات. لمسه يفتح البند للقراءة،
/// وفي آخره «تم» تعلّمه وتنتقل إلى التالي (والذكر ذو العدّاد ينتقل وحده حين يكتمل العدّ).
class _PlanRow extends StatelessWidget {
  const _PlanRow({
    super.key,
    required this.item,
    required this.content,
    required this.checked,
    required this.open,
    required this.onTap,
    required this.onToggle,
    required this.onDone,
  });

  final LibraryItem item;
  final ContentRepository content;
  final bool checked;
  final bool open;
  final VoidCallback onTap;
  final VoidCallback onToggle;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          child: InkWell(
            key: const ValueKey('open'),
            borderRadius: BorderRadius.circular(20),
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 64),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Row(
                children: [
                  Semantics(
                    checked: checked,
                    label: '${item.title}${checked ? ' — تم' : ''}',
                    child: InkResponse(
                      key: const ValueKey('check'),
                      onTap: onToggle,
                      radius: 24,
                      child: Container(
                        width: 48,
                        height: 48,
                        alignment: Alignment.center,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: checked ? p.done : Colors.transparent,
                            border: Border.all(color: checked ? p.done : p.line, width: 2),
                          ),
                          child: checked ? const Icon(Icons.check_rounded, size: 18, color: Colors.white) : null,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item.title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: checked ? p.muted : p.ink)),
                        if ((item.repeat ?? 0) > 1) Text('${arNum(item.repeat!)} مرات', style: TextStyle(fontSize: 12.5, color: p.muted)),
                      ],
                    ),
                  ),
                  Icon(open ? Icons.expand_less_rounded : Icons.chevron_left_rounded, size: 22, color: p.faint),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 250),
          curve: Curves.easeOut,
          child: open
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ItemView(item: item, content: content, onCounted: onDone),
                      const SizedBox(height: 12),
                      FilledButton(
                        key: const ValueKey('task-done'),
                        onPressed: onDone,
                        child: const Text('تم ← التالي'),
                      ),
                    ],
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}

/// بلا برنامج: سؤال البداية مرة واحدة، ثم البداية المعتادة — نظير IntentPicker في ProgramPages.tsx.
class _Start extends ConsumerStatefulWidget {
  const _Start();

  @override
  ConsumerState<_Start> createState() => _StartState();
}

class _StartState extends ConsumerState<_Start> {
  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final o = ref.watch(contentProvider).onboarding;
    final prefs = ref.read(prefsProvider);
    if (prefs.getString(o.storageKey) != null) return const _EmptyToday();

    // يُحفظ الاختيار محلياً فلا يتكرر السؤال
    void pick(String v) {
      prefs.setString(o.storageKey, v);
      setState(() {});
    }

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(gradient: t.dawn, borderRadius: BorderRadius.circular(Radii.x3l), border: Border.all(color: t.border)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(header: true, child: Text(o.title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700))),
          const SizedBox(height: 4),
          Text(o.sub, style: TextStyle(color: t.muted, height: 1.8)),
          const SizedBox(height: 16),
          for (final c in o.choices.where((c) => !c.to.startsWith('/directory')))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Material(
                color: t.surface,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.x2l), side: BorderSide(color: t.border)),
                child: InkWell(
                  key: ValueKey('intent-${c.id}'),
                  borderRadius: BorderRadius.circular(Radii.x2l),
                  onTap: () {
                    pick(c.id);
                    // المرشد شاشة كاملة فوق «يومي»، والبابان الآخران في الشريط السفلي
                    c.to == '/self-ruqyah' ? context.push(c.to) : context.go(c.to);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                c.discreetTitle == null ? c.title : discreetLabel(ref, c.title, c.discreetTitle!),
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 2),
                              Text(c.sub, style: TextStyle(fontSize: 14, color: t.muted, height: 1.6)),
                            ],
                          ),
                        ),
                        Icon(Icons.arrow_back_rounded, color: t.primary, size: 20),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          TextButton(
            key: const ValueKey('intent-skip'),
            onPressed: () => pick('skip'),
            style: TextButton.styleFrom(foregroundColor: t.muted),
            child: Text(o.skip, style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}

class _EmptyToday extends ConsumerWidget {
  const _EmptyToday();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t;
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(gradient: t.dawn, borderRadius: BorderRadius.circular(Radii.x3l), border: Border.all(color: t.border)),
      child: Column(
        children: [
          const Text('ابدأ رحلتك بخطوة صغيرة', textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text(
            'اختر برنامج التزام، وسيرتّب لك سند مهام يومية واضحة: ماذا تقرأ، ومتى، وكم مرة — مع مصدر كل ذكر.',
            textAlign: TextAlign.center,
            style: TextStyle(color: t.muted, height: 1.9),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () {
              ref.read(companionProvider.notifier).start('foundation-7');
              // اعتماد خطة: تذكير واحد كل يوم بوِردها
              ref.read(remindersProvider.notifier).ensureDaily();
            },
            style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14)),
            child: const Text('ابدأ بـ«أساس التحصين»'),
          ),
          const SizedBox(height: 10),
          OutlinedButton(onPressed: () => context.go('/programs'), child: const Text('كل البرامج')),
        ],
      ),
    );
  }
}
