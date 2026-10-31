
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../app/navigation.dart';

import '../../content/arabic.dart';
import '../../content/ruqyah.dart';
import '../../theme/theme.dart';
import '../../ui/components.dart';
import '../companion/companion_store.dart';
import '../companion/programs_screen.dart' show NotFound;
import 'scene.dart';

/*
  «الرقية والتحصين» — نظير RuqyahPages.tsx قسماً بقسم وبالنصوص نفسها.
  المحتوى كله من ruqyah.json المولَّد (المجموعات والأدلة والآيات من المصحف المشترك).
*/

/// روابط الأدلة الموجودة في التطبيق، ومنها الدليل (/directory?track=…) ما دام ظاهراً.
bool _routeInApp(String to) =>
    to.startsWith('/ruqyah') || (directoryVisible && to.startsWith('/directory')) || to.startsWith('/awareness') || to == '/self-ruqyah' || to == '/sakina' || to == '/journal';

class GuideGrid extends StatelessWidget {
  const GuideGrid({super.key, required this.guides, required this.action});
  final List<Guide> guides;
  final String action;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Column(
      children: [
        for (final g in guides)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Semantics(
              button: true,
              child: GestureDetector(
                onTap: () => context.push(g.path),
                child: Scene(
                  theme: g.theme,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 136),
                    child: Align(
                      alignment: AlignmentDirectional.bottomStart,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(g.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 4),
                          Text(g.subtitle, style: TextStyle(fontSize: 14, color: t.sceneMuted)),
                          const SizedBox(height: 12),
                          Text(
                            action,
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: t.lampGlow),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

// ── صفحة الدليل ─────────────────────────────────────────────────────────────

class GuideScreen extends ConsumerWidget {
  const GuideScreen({super.key, required this.guideId});
  final String guideId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t;
    final r = ref.watch(contentProvider).ruqyah;
    final g = r.guide(guideId);
    if (g == null) return const Scaffold(body: NotFound());
    final meta = switch (g.kind) {
      'awareness' => (root: '/awareness', label: 'الوعي', crumb: 'توعية وتحذير', tag: 'توعية'),
      _ => (root: '/ruqyah', label: 'الرقية والتحصين', crumb: 'المنهج', tag: 'منهج'),
    };
    final related = r.guidesOf(g.kind).where((x) => x.id != g.id).toList();

    return Scaffold(
      appBar: AppBar(),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
        children: [
          Scene(
            theme: g.theme,
            radius: Radii.x3l,
            padding: const EdgeInsets.fromLTRB(24, 40, 24, 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  label: 'مسار التنقل',
                  child: Wrap(
                    children: [
                      GestureDetector(
                        onTap: () => context.go(meta.root),
                        child: Text(
                          meta.label,
                          style: TextStyle(fontSize: 14, color: t.sceneMuted, decoration: TextDecoration.underline),
                        ),
                      ),
                      Text(' / ${meta.crumb}', style: TextStyle(fontSize: 14, color: t.sceneMuted)),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Semantics(
                  header: true,
                  child: Text(g.title, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700, height: 1.3)),
                ),
                const SizedBox(height: 12),
                Text(g.intro, style: TextStyle(height: 2, color: t.sceneSoft)),
              ],
            ),
          ),
          const SizedBox(height: 32),
          for (final (si, s) in g.sections.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 24),
              child: SanadCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 32,
                          height: 32,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: t.primary, borderRadius: BorderRadius.circular(8)),
                          child: Text(arNum(si + 1), style: TextStyle(fontSize: 14, color: t.primaryContrast)),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(s.heading, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    for (final p in s.points)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: Transform.rotate(angle: 0.785398, child: Container(width: 8, height: 8, color: t.lamp)),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(p.text, style: const TextStyle(height: 2)),
                                  if (p.evidence != null)
                                    Container(
                                      margin: const EdgeInsets.only(top: 4),
                                      padding: const EdgeInsetsDirectional.only(start: 12),
                                      decoration: BoxDecoration(
                                        border: BorderDirectional(start: BorderSide(color: t.lamp.withValues(alpha: 0.5), width: 2)),
                                      ),
                                      child: Text(
                                        p.evidence!,
                                        style: TextStyle(fontFamily: kNaskh, fontSize: 16.8, height: 2, color: t.muted),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (s.cta != null && _routeInApp(s.cta!.to))
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        // أبواب الشريط السفلي يُنتقل إليها، وما سواها يُفتح فوق الدليل الحالي
                        child: FilledButton(
                          onPressed: () => openRoute(context, s.cta!.to),
                          child: Text(s.cta!.label),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          for (final x in related)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Semantics(
                button: true,
                child: GestureDetector(
                  onTap: () => context.pushReplacement(x.path),
                  child: Scene(
                    theme: x.theme,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(meta.tag, style: TextStyle(fontSize: 12, color: t.sceneMuted)),
                        Text(x.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
