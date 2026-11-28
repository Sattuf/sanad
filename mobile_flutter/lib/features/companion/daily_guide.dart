import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../content/ruqyah.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../privacy/discreet.dart';
import 'companion_store.dart';

/*
  «وعي اليوم»: بطاقة في أسفل «اليوم» تعرض دليلاً واحداً من أدلة الرقية والتوعية، يتبدّل كل يوم بالترتيب
  فيمرّ المستخدم عليها كلها. لمسة واحدة تفتح الدليل. تختفي في الوضع المتحفّظ (عناوينها تذكر الرقية والسحر).
*/

/// دليل اليوم: يتبدّل مع كل يوم تقويمي، بالترتيب نفسه للجميع.
Guide? guideOfTheDay(List<Guide> guides, String today) {
  if (guides.isEmpty) return null;
  final p = today.split('-').map(int.parse).toList();
  final days = DateTime.utc(p[0], p[1], p[2]).millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
  return guides[days % guides.length];
}

class DailyGuideCard extends ConsumerWidget {
  const DailyGuideCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(discreetProvider)) return const SizedBox.shrink();
    final r = ref.watch(contentProvider).ruqyah;
    final g = guideOfTheDay([...r.guidesOf('method'), ...r.guidesOf('awareness')], ref.watch(todayProvider));
    if (g == null) return const SizedBox.shrink();
    final p = context.p;
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Material(
        color: p.card,
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          key: const ValueKey('daily-guide'),
          borderRadius: BorderRadius.circular(24),
          onTap: () => context.push(g.path),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        g.kind == 'awareness' ? 'وعي اليوم' : 'من منهج الرقية',
                        style: TextStyle(fontSize: 12.5, color: p.gold, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      Text(g.title, style: TextStyle(fontFamily: kNaskh, fontSize: 20, height: 1.35, fontWeight: FontWeight.w700, color: p.ink)),
                      const SizedBox(height: 4),
                      Text(g.subtitle, style: TextStyle(fontSize: 13.5, height: 1.6, color: p.muted)),
                      const SizedBox(height: 8),
                      Text('اقرأ الآن', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: p.clayDeep)),
                    ],
                  ),
                ),
                Icon(Icons.chevron_left_rounded, color: p.faint),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
