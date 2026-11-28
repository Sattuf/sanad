import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../content/content_repository.dart';
import '../../content/models.dart';
import '../../theme/theme.dart';
import '../../ui/components.dart';
import 'companion_store.dart';

/*
  «ارقِ نفسك» — نظير SelfRuqyahPage في frontend/src/features/companion/SelfRuqyahPage.tsx.
  الخطوات والأذكار من المحتوى المشترك (guide.ts) فقط: نية، وضع اليد، آيات بتلاوة مسموعة، أدعية مأثورة، ثم النفث.
  ليس «خطوات علاج» ولا وعداً بنتيجة (البند 4).
*/
class SelfRuqyahScreen extends ConsumerStatefulWidget {
  const SelfRuqyahScreen({super.key, this.initialMode});

  /// self | family | child — من «من سترقي اليوم؟» في باب الرقية: تبدأ الجلسة مباشرة
  final String? initialMode;

  @override
  ConsumerState<SelfRuqyahScreen> createState() => _SelfRuqyahScreenState();
}

/// مدة الجلسة: القصيرة الفاتحة وآية الكرسي والمعوّذات ثم النفث؛ الكاملة كل خطوات المحتوى المشترك.
enum SessionLength { short, full }

const _shortSteps = {'fatiha', 'kursi', 'muawwidhat', 'nafth'};

/// خطوات الجلسة بحسب المدة. النية سطر واحد في شاشة البدء لا خطوة مستقلة.
List<GuideStep> sessionSteps(List<GuideStep> all, SessionLength length) => [
  for (final s in all)
    if (s.custom != 'intention' && (length == SessionLength.full || _shortSteps.contains(s.id))) s,
];

class _SelfRuqyahScreenState extends ConsumerState<SelfRuqyahScreen> {
  late final GuideMode? _initial = GuideMode.values.where((m) => m.name == widget.initialMode).firstOrNull;
  late GuideMode who = _initial ?? GuideMode.self;
  SessionLength length = SessionLength.full;
  // من باب الرقية (اختير «لمن» هناك) تبدأ الجلسة مباشرة
  late bool started = _initial != null;
  int i = 0;
  bool finished = false;

  void _restart() => setState(() {
    started = false;
    i = 0;
    finished = false;
  });

  @override
  Widget build(BuildContext context) {
    final content = ref.watch(contentProvider);
    final Widget body;
    if (!started) {
      body = _choose(context, content);
    } else if (finished) {
      body = _Finish(onRestart: _restart);
    } else {
      body = _step(context, content, sessionSteps(content.guideSteps[who]!, length));
    }
    // مفتاح لكل شاشة: لا ترث الخطوات موضع التمرير من شاشة البدء
    return Scaffold(
      appBar: AppBar(),
      body: KeyedSubtree(
        key: ValueKey(
          !started
              ? 'choose'
              : finished
              ? 'finish'
              : 'steps',
        ),
        child: body,
      ),
    );
  }

  /// سؤالان فقط: لمن؟ وكم وقتك؟ ثم «ابدأ».
  Widget _choose(BuildContext context, ContentRepository content) {
    final t = context.t;
    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(top: 28, bottom: 10),
      child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
    );
    Widget option({required Key key, required String title, required bool selected, required VoidCallback onTap}) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        selected: selected,
        button: true,
        child: Material(
          color: selected ? t.primary : t.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.x2l),
            side: BorderSide(color: selected ? t.primary : t.border),
          ),
          child: InkWell(
            key: key,
            borderRadius: BorderRadius.circular(Radii.x2l),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Text(
                title,
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: selected ? t.primaryContrast : t.text),
              ),
            ),
          ),
        ),
      ),
    );
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: [
              Semantics(
                header: true,
                child: const Text('جلسة رقية', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700, height: 1.3)),
              ),
              const SizedBox(height: 8),
              Text('آيات وأدعية مأثورة، خطوة بخطوة، بتلاوة تسمعها.', style: TextStyle(height: 1.8, color: t.muted)),
              label('لمن الرقية؟'),
              for (final m in content.guideModes)
                option(key: ValueKey('mode-${m.id.name}'), title: m.title, selected: m.id == who, onTap: () => setState(() => who = m.id)),
              label('كم وقتك؟'),
              option(
                key: const ValueKey('length-short'),
                title: 'قصيرة: الفاتحة وآية الكرسي والمعوّذات',
                selected: length == SessionLength.short,
                onTap: () => setState(() => length = SessionLength.short),
              ),
              option(
                key: const ValueKey('length-full'),
                title: 'كاملة: مع خواتيم البقرة والأدعية',
                selected: length == SessionLength.full,
                onTap: () => setState(() => length = SessionLength.full),
              ),
              const SizedBox(height: 20),
              Text('استحضر أن الشافي هو الله وحده، واقرأ بصوت مسموع بتمهّل.', style: TextStyle(fontSize: 13, height: 1.9, color: t.muted)),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const ValueKey('start-guide'),
                onPressed: () => setState(() {
                  started = true;
                  i = 0;
                }),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  textStyle: const TextStyle(fontFamily: kSans, fontWeight: FontWeight.w600, fontSize: 16),
                ),
                child: const Text('ابدأ'),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _step(BuildContext context, ContentRepository content, List<GuideStep> steps) {
    final t = context.t;
    final step = steps[i];
    final last = i + 1 >= steps.length;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton(
                    onPressed: () => setState(() {
                      if (i == 0) {
                        started = false;
                      } else {
                        i--;
                      }
                    }),
                    style: TextButton.styleFrom(
                      foregroundColor: t.primary,
                      padding: EdgeInsets.zero,
                      textStyle: const TextStyle(fontFamily: kSans, fontWeight: FontWeight.w600, fontSize: 14),
                    ),
                    child: const Text('→ رجوع'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ProgressBar(value: (i + 1) / steps.length, label: 'تقدّم الجلسة'),
              const SizedBox(height: 24),
              AnimatedSwitcher(
                duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 300),
                child: Container(
                  key: ValueKey(step.id),
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: t.surface,
                    borderRadius: BorderRadius.circular(Radii.x3l),
                    border: Border.all(color: t.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(step.hint, style: TextStyle(fontSize: 14, color: t.muted)),
                      const SizedBox(height: 4),
                      Semantics(
                        header: true,
                        child: Text(step.title, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, height: 1.4)),
                      ),
                      const SizedBox(height: 24),
                      if (step.custom == 'hand') _HandStep(content: content),
                      if (step.custom == 'nafth') ItemView(item: content.item(content.guideNafthItemId), content: content, large: true),
                      for (final (n, id) in step.items.indexed) ...[
                        if (n > 0) const SizedBox(height: 32),
                        ItemView(key: ValueKey('${step.id}-$id'), item: content.item(id), content: content, large: true),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => setState(() {
                  if (last) {
                    finished = true;
                  } else {
                    i++;
                  }
                }),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  elevation: 6,
                  textStyle: const TextStyle(fontFamily: kSans, fontWeight: FontWeight.w600, fontSize: 16),
                ),
                child: Text(last ? 'أتممت الجلسة' : 'الخطوة التالية'),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _HandStep extends StatelessWidget {
  const _HandStep({required this.content});
  final ContentRepository content;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final it = content.item(content.handItemId);
    return Column(
      children: [
        Text(
          it.text ?? '',
          textAlign: TextAlign.center,
          style: TextStyle(height: 2, color: t.muted),
        ),
        const SizedBox(height: 20),
        for (final (n, p) in content.handPhrases.indexed)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: t.surface2, borderRadius: BorderRadius.circular(Radii.x2l)),
            child: Column(
              children: [
                Text(
                  p.text,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontFamily: kNaskh, fontSize: n == 0 ? 24 : 20, height: 1.8),
                ),
                const SizedBox(height: 12),
                TapCounter(target: p.repeat),
              ],
            ),
          ),
        Text('المصدر: ${it.source}', style: TextStyle(fontSize: 12, color: t.muted)),
      ],
    );
  }
}

class _Finish extends StatelessWidget {
  const _Finish({required this.onRestart});
  final VoidCallback onRestart;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        Center(
          child: ExcludeSemantics(
            child: Container(
              width: 80,
              height: 80,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: t.sage, shape: BoxShape.circle),
              child: const Text('🌿', style: TextStyle(fontSize: 30)),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Semantics(
          header: true,
          child: const Text(
            'تقبّل الله منك',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'الثبات على القليل خير من الكثير المنقطع.',
          textAlign: TextAlign.center,
          style: TextStyle(height: 2, color: t.muted),
        ),
        const SizedBox(height: 32),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 12,
          runSpacing: 12,
          children: [
            FilledButton(onPressed: () => context.go('/today'), child: const Text('العودة ليومي')),
            OutlinedButton(onPressed: onRestart, child: const Text('جلسة جديدة')),
          ],
        ),
      ],
    );
  }
}
