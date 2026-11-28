import '../../core/features.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../content/arabic.dart';
import '../../content/models.dart' show GuideMode;
import '../../content/ruqyah.dart';
import '../../theme/palette.dart';
import '../../ui/v2.dart';
import '../companion/companion_store.dart';
import 'progress.dart';

/*
  باب «الرقية» (تصميم v2): سؤال واحد «من سترقي اليوم؟» ثم ابدأ، وتحته كل الأوراد في قائمة واحدة،
  ثم «تعلّم الرقية» قائمة واحدة بالأهم أولاً (المنهج، الضوابط، الوقاية، ميزان الوعي)، ثم «خطة يومية».
*/

class RuqyahHomeScreen extends ConsumerStatefulWidget {
  const RuqyahHomeScreen({super.key});

  @override
  ConsumerState<RuqyahHomeScreen> createState() => _RuqyahHomeScreenState();
}

class _RuqyahHomeScreenState extends ConsumerState<RuqyahHomeScreen> {
  GuideMode who = GuideMode.self;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final content = ref.watch(contentProvider);
    final r = content.ruqyah;
    final mode = content.guideModes.firstWhere((m) => m.id == who);
    // الأهم أولاً: منهج الرقية، ثم ضوابطها، ثم الوقاية، ثم الباقي بترتيب المحتوى
    const order = ['treatment', 'conditions', 'prevention'];
    int rank(String id) => order.contains(id) ? order.indexOf(id) : order.length;
    final guides = [...r.guidesOf('method'), ...r.guidesOf('health')]..sort((a, b) => rank(a.id).compareTo(rank(b.id)));

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(22, 10, 22, 32),
        children: [
          const DisplayTitle('الرقية', sub: 'آيات وأدعية يُرقى بها المسلم نفسه وأهله، كما رقى النبي ﷺ ورُقي.'),
          const SizedBox(height: 26),
          PhotoCard(
            image: sceneAsset(SceneTheme.mihrab),
            opacity: 0.55,
            padding: const EdgeInsets.fromLTRB(22, 24, 22, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'ابدأ من هنا',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.gold),
                ),
                const SizedBox(height: 10),
                const Text(
                  'من سترقي اليوم؟',
                  style: TextStyle(fontFamily: 'Amiri', fontSize: 28, height: 1.3, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final m in content.guideModes)
                      PillChip(
                        key: ValueKey('who-${m.id.name}'),
                        label: m.title.replaceFirst('أرقي ', ''),
                        selected: m.id == who,
                        onDark: true,
                        onTap: () => setState(() => who = m.id),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(mode.sub, style: const TextStyle(fontSize: 14, height: 1.7, color: Color(0xFFE6DFD0))),
                const SizedBox(height: 14),
                GoldButton(
                  key: const ValueKey('start-session'),
                  label: 'ابدأ الجلسة',
                  icon: Icons.play_arrow_rounded,
                  expand: true,
                  onPressed: () => context.push('/self-ruqyah?mode=${who.name}'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 26),
          const SectionLabel('كل الأوراد'),
          PaperList(children: [for (final c in r.collections) _CollectionRow(collection: c)]),
          const SizedBox(height: 26),
          if (showSheikhPlans) ...[
          const SectionLabel('خطط الشيوخ'),
          DoorTile(
            key: const ValueKey('sheikh-plans-door'),
            icon: Icons.menu_book_rounded,
            title: 'خطط يعدّها شيوخ',
            sub: 'بإذنهم المكتوب: من سبعة أيام إلى أربعين يوماً',
            onTap: () => context.push('/sheikh-plans'),
            bg: p.peach,
            fg: p.ink,
            accent: p.peachInk,
            minHeight: 0,
            radius: 24,
          ),
          const SizedBox(height: 26),
          ],
          if (showKhatma) ...[
          const SectionLabel('الختمة'),
          DoorTile(
            key: const ValueKey('khatma-door'),
            icon: Icons.groups_rounded,
            title: 'ختمة مع أسرتك',
            sub: 'ثلاثون جزءاً، لكلٍّ أجزاؤه، وتكتمل الوردة بالجميع',
            onTap: () => context.push('/khatma'),
            bg: p.sage,
            fg: p.ink,
            accent: p.sageInk,
            minHeight: 0,
            radius: 24,
          ),
          const SizedBox(height: 26),
          ],
          // تعلّم: قائمة واحدة مرتّبة بالأهم — كيف ترقي، ثم ضوابطها، ثم الوقاية، ثم الميزان
          const SectionLabel('تعلّم الرقية'),
          PaperList(
            radius: 24,
            children: [
              for (final g in guides) _LearnRow(key: ValueKey('guide-${g.id}'), title: g.title, sub: g.subtitle, onTap: () => context.push(g.path)),
              _LearnRow(
                key: const ValueKey('awareness-door'),
                title: 'ميزان الوعي',
                sub: 'هل هذا صحيح شرعاً؟ السحر، الطاقة، الأبراج',
                onTap: () => context.go('/awareness'),
              ),
            ],
          ),
          const SizedBox(height: 26),
          const SectionLabel('خطة يومية'),
          DoorTile(
            key: const ValueKey('programs-door'),
            icon: Icons.calendar_month_rounded,
            title: 'التزم بورد كل يوم',
            sub: 'خطة قصيرة بمهام يسيرة، تختار مدتها بنفسك',
            onTap: () => context.go('/programs'),
            bg: p.sand,
            fg: p.ink,
            accent: p.muted,
            minHeight: 0,
            radius: 24,
          ),
          const SizedBox(height: 22),
          Text(
            'الرقية عبادة ودعاء، والشفاء بيد الله وحده.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: p.faint),
          ),
        ],
      ),
    );
  }
}

class _CollectionRow extends ConsumerWidget {
  const _CollectionRow({required this.collection});
  final Collection collection;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.p;
    final entries = ref.watch(entriesProvider(collection.id));
    final counts = ref.watch(dailyProgressProvider(collection.id));
    final done = entries.isNotEmpty && countCompleted(entries, counts) == entries.length;
    return Semantics(
      button: true,
      child: InkWell(
        key: ValueKey('collection-${collection.id}'),
        borderRadius: BorderRadius.circular(22),
        onTap: () => context.push('/wird/${collection.id}?from=${Uri.encodeQueryComponent('الأوراد')}'),
        child: Container(
          constraints: const BoxConstraints(minHeight: 72),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              ClipOval(child: Image.asset(sceneAsset(collection.theme), width: 52, height: 52, fit: BoxFit.cover, excludeFromSemantics: true)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(collection.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    Text(
                      collection.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: p.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              done
                  ? Icon(Icons.check_circle_rounded, size: 20, color: p.done, semanticLabel: 'أُتمّ اليوم')
                  : Text('${arNum(entries.length)} ${entries.length > 10 ? 'مقطعاً' : 'مقاطع'}', style: TextStyle(fontSize: 12, color: p.faint)),
            ],
          ),
        ),
      ),
    );
  }
}

/// سطر في «تعلّم الرقية»: عنوان واضح وسطر يشرح فائدته.
class _LearnRow extends StatelessWidget {
  const _LearnRow({super.key, required this.title, required this.sub, required this.onTap});
  final String title;
  final String sub;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return ListTile(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      minTileHeight: 60,
      title: Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
      subtitle: Text(
        sub,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 12.5, color: p.muted),
      ),
      trailing: Icon(Icons.chevron_left_rounded, color: p.faint),
      onTap: onTap,
    );
  }
}
