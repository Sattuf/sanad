import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../content/arabic.dart' show arNum;
import '../../content/content_repository.dart' show ContentRepository;
import '../../core/api.dart';
import '../../core/format.dart' show formatDate;
import '../../theme/palette.dart';
import '../../ui/components.dart' show EmptyState, ErrorState, Loading, VerseBlock;
import '../../ui/v2.dart';
import '../companion/companion_store.dart' show contentProvider, todayProvider;
import 'plan_models.dart';
import 'plan_store.dart';

/*
  خطط الشيوخ: التصفّح (عام)، وتفاصيل الخطة بمعدّها وإذنه، وورد اليوم. لا تشخيص ولا وعد بنتيجة: اختيار الخطة بالمدة والمعدّ والأسلوب،
  والانقطاع يقابَل بـ«أكمل من حيث توقفت».
*/

void _back(BuildContext context) => context.canPop() ? context.pop() : context.go('/ruqyah');

class _Frame extends StatelessWidget {
  const _Frame({required this.title, required this.children, this.onRefresh});
  final String title;
  final List<Widget> children;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final list = ListView(
      physics: onRefresh == null ? null : const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(22, 10, 22, 40),
      children: [BackHeader(title: title, onBack: () => _back(context)), const SizedBox(height: 22), ...children],
    );
    return Scaffold(backgroundColor: context.p.paper, body: SafeArea(child: onRefresh == null ? list : RefreshIndicator(onRefresh: onRefresh!, child: list)));
  }
}

class _StaleNote extends StatelessWidget {
  const _StaleNote();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Semantics(liveRegion: true, child: Text('لا اتصال الآن — هذه آخر نسخة محفوظة على جهازك.', style: TextStyle(fontSize: 13, height: 1.6, color: context.p.muted))),
      );
}

// ═══ تصفّح الخطط ═════════════════════════════════════════════════════════════
class SheikhPlansScreen extends ConsumerStatefulWidget {
  const SheikhPlansScreen({super.key});

  @override
  ConsumerState<SheikhPlansScreen> createState() => _SheikhPlansScreenState();
}

class _SheikhPlansScreenState extends ConsumerState<SheikhPlansScreen> {
  @override
  void initState() {
    super.initState();
    // مزامنة صامتة مع الحساب عند فتح الخطط
    unawaited(Future.microtask(() => ref.read(planEnrollmentProvider.notifier).sync()));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final plans = ref.watch(publicPlansProvider);
    final enrolled = ref.watch(planEnrollmentProvider);
    return _Frame(
      title: 'خطط الشيوخ',
      onRefresh: () async => ref.refresh(publicPlansProvider.future),
      children: [
        const DisplayTitle('خطط الشيوخ', sub: 'خطط رقية وتحصين يعدّها شيوخ معروفون، بإذنهم المكتوب، ومراجَعة قبل النشر.'),
        const SizedBox(height: 18),
        if (enrolled != null && !enrolled.isFinished) ...[
          PaperList(children: [
            ListTile(
              key: const ValueKey('current-plan'),
              minTileHeight: 72,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              title: Text(enrolled.title, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('خطتك الحالية · اليوم ${arNum(enrolled.currentDay)} من ${arNum(enrolled.durationDays)}', style: TextStyle(color: p.muted)),
              trailing: Icon(Icons.chevron_left_rounded, color: p.muted),
              onTap: () => context.push('/sheikh-plans/read'),
            ),
          ]),
          const SizedBox(height: 18),
        ],
        plans.when(
          loading: () => const Loading(),
          error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(publicPlansProvider)),
          data: (r) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (r.stale) const _StaleNote(),
            if (r.value.isEmpty)
              const EmptyState(title: 'لا خطط منشورة بعد', child: Text('تُنشر الخطط بعد مراجعتها وإذن معدّيها. تفقّد هذه الصفحة لاحقاً.'))
            else
              for (final plan in r.value) _PlanCard(plan: plan, current: enrolled?.planId == plan.id),
          ]),
        ),
      ],
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.plan, required this.current});
  final PlanSummary plan;
  final bool current;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: p.card,
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          key: ValueKey('plan-${plan.id}'),
          borderRadius: BorderRadius.circular(24),
          onTap: () => context.push('/sheikh-plans/${plan.id}'),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(plan.title, style: TextStyle(fontFamily: 'Amiri', fontSize: 24, height: 1.3, fontWeight: FontWeight.w700, color: p.ink)),
                const SizedBox(height: 4),
                Text('إعداد ${plan.author.displayName}', style: TextStyle(fontSize: 13, color: p.gold, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Text(plan.summary, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(height: 1.7, color: p.ink2)),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 6, children: [
                  _Tag('${arNum(plan.durationDays)} يوماً'),
                  _Tag('نحو ${arNum(plan.minutesPerDay)} دقيقة يومياً'),
                  if (current) const _Tag('خطتك الحالية', strong: true),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, {this.strong = false});
  final String text;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return DecoratedBox(
      decoration: BoxDecoration(color: strong ? p.gold : p.sand, borderRadius: BorderRadius.circular(999)),
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), child: Text(text, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: strong ? p.onGold : p.ink2))),
    );
  }
}

// ═══ تفاصيل الخطة ════════════════════════════════════════════════════════════
class SheikhPlanDetailScreen extends ConsumerWidget {
  const SheikhPlanDetailScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.p;
    final detail = ref.watch(planDetailProvider(id));
    final enrolled = ref.watch(planEnrollmentProvider);
    return _Frame(
      title: 'الخطة',
      children: [
        detail.when(
          loading: () => const Loading(),
          error: (e, _) => e is ApiError && e.status == 404
              ? const EmptyState(title: 'هذه الخطة لم تعد منشورة', child: Text('سُحبت أو صدر منها إصدار جديد. تصفّح الخطط الحالية.'))
              : ErrorState(error: e, onRetry: () => ref.invalidate(planDetailProvider(id))),
          data: (r) {
            final plan = r.value;
            final mine = enrolled?.planId == plan.id;
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (r.stale) const _StaleNote(),
              Semantics(header: true, child: Text(plan.title, style: TextStyle(fontFamily: 'Amiri', fontSize: 32, height: 1.3, fontWeight: FontWeight.w700, color: p.ink))),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 6, children: [_Tag('${arNum(plan.durationDays)} يوماً'), _Tag('نحو ${arNum(plan.minutesPerDay)} دقيقة يومياً')]),
              const SizedBox(height: 16),
              Text(plan.summary, style: TextStyle(height: 1.8, color: p.ink2)),
              if (plan.contents.trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(plan.contents, style: TextStyle(height: 1.8, color: p.muted)),
              ],
              const SizedBox(height: 22),
              const SectionLabel('المعدّ'),
              PaperList(radius: 24, children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(plan.author.displayName, key: const ValueKey('author-name'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    Text(plan.author.bio, style: TextStyle(height: 1.7, color: p.muted)),
                    if (plan.author.consentDate != null) ...[
                      const SizedBox(height: 8),
                      Text('نُشرت بإذنه المكتوب بتاريخ ${formatDate(plan.author.consentDate!)}', key: const ValueKey('consent-date'), style: TextStyle(fontSize: 12.5, color: p.muted)),
                    ],
                  ]),
                ),
              ]),
              const SizedBox(height: 22),
              const SectionLabel('أيام الخطة'),
              PaperList(radius: 24, children: [
                for (final d in plan.days)
                  ListTile(
                    minTileHeight: 48,
                    dense: true,
                    title: Text('اليوم ${arNum(d.day)}', style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(_dayOutline(d), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.muted, fontSize: 13)),
                    trailing: mine && enrolled!.completedDays.contains(d.day) ? Icon(Icons.check_circle_rounded, color: p.gold) : null,
                  ),
              ]),
              const SizedBox(height: 22),
              if (mine && !enrolled!.isFinished)
                GoldButton(key: const ValueKey('continue-plan'), label: 'أكمل وِردك', icon: Icons.play_arrow_rounded, expand: true, onPressed: () => context.push('/sheikh-plans/read'))
              else if (mine)
                Text('أتممتَ هذه الخطة بحمد الله.', style: TextStyle(color: p.ink, fontWeight: FontWeight.w600))
              else
                GoldButton(key: const ValueKey('start-plan'), label: 'ابدأ هذه الخطة', icon: Icons.flag_rounded, expand: true, onPressed: () => _start(context, ref, plan, enrolled)),
              const SizedBox(height: 14),
              Text('الرقية دعاء وسبب، والشفاء بيد الله وحده. هذه الخطة ليست تشخيصاً ولا علاجاً ولا وعداً بنتيجة.', style: TextStyle(fontSize: 12.5, height: 1.7, color: p.muted)),
            ]);
          },
        ),
      ],
    );
  }

  String _dayOutline(PlanDay d) => d.items.map((i) => i.title).where((t) => t.isNotEmpty).join(' · ');

  Future<void> _start(BuildContext context, WidgetRef ref, Plan plan, PlanEnrollment? current) async {
    if (current != null && !current.isFinished) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          content: Text('خطتك الحالية «${current.title}» ستُستبدل بهذه الخطة، وتتوقف عن التقدّم. متابعة؟', style: const TextStyle(height: 1.7)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            TextButton(key: const ValueKey('confirm-switch'), onPressed: () => Navigator.pop(ctx, true), child: const Text('استبدل')),
          ],
        ),
      );
      if (ok != true) return;
    }
    await ref.read(planEnrollmentProvider.notifier).start(plan);
    if (context.mounted) context.pushReplacement('/sheikh-plans/read');
  }
}

// ═══ ورد اليوم ═══════════════════════════════════════════════════════════════
class SheikhPlanReaderScreen extends ConsumerWidget {
  const SheikhPlanReaderScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.p;
    final e = ref.watch(planEnrollmentProvider);
    if (e == null) {
      return _Frame(title: 'الورد', children: [
        const EmptyState(title: 'لا خطة جارية', child: Text('اختر خطة ليظهر وردك هنا.')),
        const SizedBox(height: 16),
        GoldButton(label: 'تصفّح الخطط', icon: Icons.menu_book_rounded, expand: true, onPressed: () => context.pushReplacement('/sheikh-plans')),
      ]);
    }
    if (e.isFinished) return _Done(enrollment: e);

    final today = ref.watch(todayProvider);
    if (e.doneToday(today)) {
      return _Frame(title: e.title, children: [
        PaperList(radius: 24, children: [
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('أتممتَ وِرد اليوم — تقبّل الله منك.', key: const ValueKey('done-today'), style: TextStyle(fontFamily: 'Amiri', fontSize: 22, height: 1.7, color: p.ink)),
              const SizedBox(height: 8),
              Text('نلقاك غداً بإذن الله، وتبدأ من اليوم ${arNum(e.currentDay)}.', style: TextStyle(height: 1.7, color: p.muted)),
            ]),
          ),
        ]),
      ]);
    }

    final detail = ref.watch(planDetailProvider(e.planId));
    return _Frame(
      title: e.title,
      children: [
        detail.when(
          loading: () => const Loading(),
          error: (err, _) => ErrorState(error: err, onRetry: () => ref.invalidate(planDetailProvider(e.planId))),
          data: (r) => _Day(plan: r.value, enrollment: e),
        ),
      ],
    );
  }
}

class _Day extends ConsumerWidget {
  const _Day({required this.plan, required this.enrollment});
  final Plan plan;
  final PlanEnrollment enrollment;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.p;
    final content = ref.watch(contentProvider);
    final day = enrollment.currentDay;
    final d = plan.dayAt(day);
    if (d == null) return const EmptyState(title: 'هذا اليوم غير متاح', child: Text('تعذّر العثور على ورد هذا اليوم في الخطة.'));
    final counts = ref.watch(planDayCountsProvider(planDayKey(plan.id, day)));
    final allDone = [for (final (i, it) in d.items.indexed) if (it.countable) (counts[i] ?? 0) >= it.target].every((x) => x);
    final resuming = enrollment.completedDays.isNotEmpty && enrollment.lastCompletedOn != null && enrollment.lastCompletedOn != ref.read(todayProvider);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('اليوم ${arNum(day)} من ${arNum(plan.durationDays)}', style: TextStyle(fontSize: 13, color: p.gold, fontWeight: FontWeight.w600)),
      const SizedBox(height: 4),
      Text('إعداد ${plan.author.displayName}', style: TextStyle(fontSize: 13, color: p.muted)),
      if (resuming) ...[
        const SizedBox(height: 10),
        Text('أكمل من حيث توقفت.', key: const ValueKey('resume-note'), style: TextStyle(color: p.ink2)),
      ],
      const SizedBox(height: 16),
      for (final (i, it) in d.items.indexed) _ItemCard(key: ValueKey('item-$i'), item: it, index: i, count: counts[i] ?? 0, content: content, onBump: () => ref.read(planDayCountsProvider(planDayKey(plan.id, day)).notifier).bump(i, it.target)),
      const SizedBox(height: 10),
      GoldButton(
        key: const ValueKey('complete-day'),
        label: 'أتممتُ وِرد اليوم',
        icon: Icons.check_rounded,
        expand: true,
        onPressed: allDone ? () => ref.read(planEnrollmentProvider.notifier).completeDay() : () {},
      ),
      if (!allDone)
        Padding(padding: const EdgeInsets.only(top: 8), child: Text('يُفعَّل الزر حين تُتمّ عدّ بنود اليوم.', style: TextStyle(fontSize: 12.5, color: p.muted))),
    ]);
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({super.key, required this.item, required this.index, required this.count, required this.content, required this.onBump});
  final PlanItem item;
  final int index;
  final int count;
  final ContentRepository content;
  final VoidCallback onBump;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final done = item.countable && count >= item.target;
    final quranOk = item.kind == PlanItemKind.quran && item.quranKey != null && content.quran.containsKey(item.quranKey);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: p.card,
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (item.title.isNotEmpty) Text(item.title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.ink)),
            const SizedBox(height: 10),
            if (item.kind == PlanItemKind.quran)
              quranOk
                  ? VerseBlock(refs: [item.quranKey!], content: content, repeat: 1)
                  : Text('نص هذا المقطع غير متاح في هذا الإصدار من التطبيق. حدّث التطبيق.', style: TextStyle(color: p.muted, height: 1.7)),
            if (item.kind == PlanItemKind.dhikr && item.text != null)
              Text(item.text!, textAlign: TextAlign.center, style: TextStyle(fontFamily: 'Amiri', fontSize: 24, height: 2.1, color: p.ink)),
            if (item.kind == PlanItemKind.note && item.text != null) Text(item.text!, style: TextStyle(height: 1.9, color: p.ink2)),
            if (item.note != null && item.note!.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text(item.note!, style: TextStyle(fontSize: 13.5, height: 1.8, color: p.muted))),
            if (item.source != null && item.source!.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text('المصدر: ${item.source}', style: TextStyle(fontSize: 12, color: p.muted))),
            if (item.countable) ...[
              const SizedBox(height: 12),
              Semantics(
                button: true,
                enabled: !done,
                label: done ? 'أتممتَ هذا البند' : 'عدّ قراءة، ${arNum(count)} من ${arNum(item.target)}',
                excludeSemantics: true,
                child: FilledButton.tonalIcon(
                  key: ValueKey('count-$index'),
                  onPressed: done ? null : onBump,
                  icon: Icon(done ? Icons.check_circle_rounded : Icons.touch_app_rounded),
                  label: Text(done ? 'تمّ' : (item.target > 1 ? 'قرأتُه — ${arNum(count)} من ${arNum(item.target)}' : 'قرأتُه')),
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                ),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}

class _Done extends ConsumerWidget {
  const _Done({required this.enrollment});
  final PlanEnrollment enrollment;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.p;
    return _Frame(title: enrollment.title, children: [
      PaperList(radius: 24, children: [
        Padding(
          padding: const EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('تمّت الخطة بحمد الله وتوفيقه.', key: const ValueKey('plan-finished'), style: TextStyle(fontFamily: 'Amiri', fontSize: 24, height: 1.6, color: p.ink)),
            const SizedBox(height: 8),
            Text('نسأل الله أن يتقبّل منك، وأن يثبّتك على ورد يسير تداوم عليه.', style: TextStyle(height: 1.8, color: p.muted)),
          ]),
        ),
      ]),
      const SizedBox(height: 16),
      GoldButton(
        key: const ValueKey('choose-another'),
        label: 'اختر خطة أخرى',
        icon: Icons.menu_book_rounded,
        expand: true,
        onPressed: () async {
          await ref.read(planEnrollmentProvider.notifier).stop();
          if (context.mounted) context.pushReplacement('/sheikh-plans');
        },
      ),
    ]);
  }
}

// ═══ بطاقة «اليوم» ═══════════════════════════════════════════════════════════
/// خطة الشيخ الجارية في «اليوم»: العنوان واليوم وزر الورد. لا تظهر بلا خطة، ولا بعد إتمامها.
class SheikhPlanCard extends ConsumerWidget {
  const SheikhPlanCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = ref.watch(planEnrollmentProvider);
    if (e == null || e.isFinished) return const SizedBox.shrink();
    final p = context.p;
    final done = e.doneToday(ref.watch(todayProvider));
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Material(
        color: p.card,
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          key: const ValueKey('sheikh-plan-card'),
          borderRadius: BorderRadius.circular(24),
          onTap: () => context.push('/sheikh-plans/read'),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('خطتك مع ${e.authorName}', style: TextStyle(fontSize: 12.5, color: p.gold, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Text(e.title, style: TextStyle(fontFamily: 'Amiri', fontSize: 22, height: 1.3, fontWeight: FontWeight.w700, color: p.ink)),
                  const SizedBox(height: 4),
                  Text(done ? 'أتممتَ وِرد اليوم' : 'اليوم ${arNum(e.currentDay)} من ${arNum(e.durationDays)}', style: TextStyle(color: p.muted)),
                ]),
              ),
              Icon(done ? Icons.check_circle_rounded : Icons.chevron_left_rounded, color: p.gold),
            ]),
          ),
        ),
      ),
    );
  }
}
