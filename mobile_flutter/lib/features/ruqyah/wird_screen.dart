import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../companion/dhikr_total.dart';
import '../../content/arabic.dart';
import '../../content/ruqyah.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../companion/companion_store.dart';
import '../companion/programs_screen.dart' show NotFound;
import '../library/library_screens.dart' show downloadsProvider;
import 'progress.dart';
import 'recitation.dart';

/*
  الورد بالعدّاد (تصميم v2): ذكر واحد في الشاشة، قراءة واستماع وعدّ معاً.
  اللمس على الحلقة يعدّ، وحين يكتمل العدد ينتقل إلى التالي وحده. التقدّم نفسه المحفوظ يومياً (dailyProgressProvider)،
  فيُزامَن مع الحساب كما كان، ويُحسب الورد تامّاً في «اليوم».
*/

const _sizeKey = 'sanad.wird.textSize';
const _sizes = [22.0, 26.0, 31.0];

class WirdScreen extends ConsumerStatefulWidget {
  const WirdScreen({super.key, required this.collectionId, this.kicker});
  final String collectionId;

  /// السطر الصغير فوق العنوان: «الآن»، «الأوراد»، اسم الخطة…
  final String? kicker;

  @override
  ConsumerState<WirdScreen> createState() => _WirdScreenState();
}

class _WirdScreenState extends ConsumerState<WirdScreen> {
  late final RecitationController _recitation;
  late int size = (ref.read(prefsProvider).getInt(_sizeKey) ?? 0).clamp(0, _sizes.length - 1);
  int idx = 0;
  bool finished = false;

  @override
  void initState() {
    super.initState();
    _recitation = ref.read(recitationProvider.notifier);
    final entries = ref.read(entriesProvider(widget.collectionId));
    final counts = ref.read(dailyProgressProvider(widget.collectionId));
    final first = entries.indexWhere((e) => (counts[e.key] ?? 0) < e.item.target);
    // ورد أُتمّ اليوم: يُفتح على شاشة الإتمام، ومنها يُعاد من أوله
    if (entries.isNotEmpty && first < 0) {
      finished = true;
    } else {
      idx = math.max(0, first);
    }
  }

  @override
  void dispose() {
    _recitation.leave();
    super.dispose();
  }

  void _go(int to, int length) {
    _recitation.stop();
    setState(() {
      if (to >= length) {
        finished = true;
      } else {
        idx = to.clamp(0, length - 1);
      }
    });
  }

  void _close() => context.canPop() ? context.pop() : context.go('/ruqyah');

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final c = ref.watch(contentProvider).ruqyah.collection(widget.collectionId);
    if (c == null) return const Scaffold(body: NotFound());
    final entries = ref.watch(entriesProvider(c.id));
    final counts = ref.watch(dailyProgressProvider(c.id));
    final progress = ref.read(dailyProgressProvider(c.id).notifier);
    if (entries.isEmpty) return const Scaffold(body: NotFound());
    final i = idx.clamp(0, entries.length - 1);
    final entry = entries[i];
    final allDone = countCompleted(entries, counts) == entries.length;

    return Scaffold(
      backgroundColor: p.paper,
      body: SafeArea(
        child: Column(
          children: [
            // الرأس الثابت: رجوع، الورد، الموضع، وشريط المقاطع
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
              child: Column(
                children: [
                  Row(
                    children: [
                      _Round(icon: Icons.arrow_forward_rounded, tooltip: 'رجوع', onTap: _close),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(widget.kicker ?? 'ورد', style: TextStyle(fontSize: 12, color: p.muted)),
                            Text(c.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ),
                      if (entries.any((e) => e.item.isQuran)) _WirdDownload(collectionId: c.id, entries: entries),
                      if (!finished)
                        Text(
                          '${arNum(i + 1)} / ${arNum(entries.length)}',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.muted),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Semantics(
                    label: 'التقدّم',
                    value: '${arNum(countCompleted(entries, counts))} من ${arNum(entries.length)}',
                    child: Row(
                      children: [
                        for (final (k, e) in entries.indexed)
                          Expanded(
                            child: Container(
                              height: 6,
                              margin: EdgeInsetsDirectional.only(end: k == entries.length - 1 ? 0 : 5),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(Radii.full),
                                color: (counts[e.key] ?? 0) >= e.item.target
                                    ? p.done
                                    : !finished && k == i
                                    ? p.clayDeep
                                    : p.track,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: finished
                  ? _Finished(
                      title: c.title,
                      complete: allDone,
                      onBack: _close,
                      onRestart: () {
                        progress.reset();
                        setState(() {
                          finished = false;
                          idx = 0;
                        });
                      },
                    )
                  : Column(
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                            child: _ItemCard(key: ValueKey(entry.key), index: i, item: entry.item, textSize: _sizes[size]),
                          ),
                        ),
                        _Dock(
                          index: i,
                          item: entry.item,
                          count: counts[entry.key] ?? 0,
                          onSize: () {
                            setState(() => size = (size + 1) % _sizes.length);
                            ref.read(prefsProvider).setInt(_sizeKey, size);
                          },
                          onCount: () {
                            final next = (counts[entry.key] ?? 0) + 1;
                            progress.bump(entry);
                            ref.read(dhikrTalliesProvider.notifier).add(wirdDhikrKey);
                            if (next >= entry.item.target) {
                              HapticFeedback.mediumImpact();
                              // التالي غير المكتمل؛ وإن اكتمل كل شيء فالإتمام
                              final after = [
                                for (var k = i + 1; k < entries.length; k++) k,
                              ].where((k) => (counts[entries[k].key] ?? 0) < entries[k].item.target);
                              _go(after.isEmpty ? entries.length : after.first, entries.length);
                            } else {
                              HapticFeedback.selectionClick();
                            }
                          },
                          onPrev: i == 0 ? null : () => _go(i - 1, entries.length),
                          onNext: () => _go(i + 1, entries.length),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// تنزيل آيات الورد كلها بالقارئ المختار، فتعمل الرقية بلا إنترنت (ويحميها من انقطاع الشبكة أثناء الاستماع).
class _WirdDownload extends ConsumerWidget {
  const _WirdDownload({required this.collectionId, required this.entries});
  final String collectionId;
  final List<Entry> entries;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.p;
    final reciter = ref.watch(recitationProvider.select((s) => s.reciter));
    final id = 'wird:$collectionId:$reciter';
    final downloaded = ref.watch(downloadsProvider).contains(id);
    final downloads = ref.read(downloadsProvider.notifier);
    final pct = downloads.progress[id];
    List<String> urls() => ref.read(recitationProvider.notifier).urlsFor([
      for (final (k, e) in entries.indexed)
        if (e.item.isQuran && e.item.ref != null) (itemIndex: k, ref: e.item.ref!),
    ]);

    Future<void> tap() async {
      final messenger = ScaffoldMessenger.maybeOf(context);
      if (downloaded) {
        await downloads.removeUrls(id, urls());
        messenger?.showSnackBar(const SnackBar(content: Text('أُزيل التنزيل من جهازك')));
        return;
      }
      final ok = await downloads.downloadUrls(id, urls());
      messenger?.showSnackBar(
        SnackBar(content: Text(ok ? 'نُزّلت آيات الورد — تعمل الآن بلا إنترنت' : 'تعذّر إكمال التنزيل — تحقّق من اتصالك، وما نُزّل يبقى')),
      );
    }

    return IconButton(
      key: const ValueKey('wird-download'),
      onPressed: pct != null ? null : tap,
      tooltip: pct != null ? 'جارٍ التنزيل ${arNum((pct * 100).round())}٪' : (downloaded ? 'إزالة التنزيل' : 'تنزيل للاستماع بلا إنترنت'),
      icon: pct != null
          ? SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(strokeWidth: 2.4, value: pct == 0 ? null : pct, color: p.clay),
            )
          : Icon(downloaded ? Icons.download_done_rounded : Icons.download_rounded, color: downloaded ? p.clay : p.muted),
    );
  }
}

class _Round extends StatelessWidget {
  const _Round({required this.icon, required this.tooltip, required this.onTap, this.bordered = false});
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool bordered;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final size = bordered ? 52.0 : 48.0;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: bordered ? Colors.transparent : p.sand,
        shape: CircleBorder(side: bordered ? BorderSide(color: p.line) : BorderSide.none),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Semantics(
            container: true,
            button: true,
            enabled: onTap != null,
            label: tooltip,
            excludeSemantics: true,
            child: SizedBox.square(
              dimension: size,
              child: Icon(icon, size: 24, color: onTap == null ? p.track : p.ink2),
            ),
          ),
        ),
      ),
    );
  }
}

class _ItemCard extends ConsumerWidget {
  const _ItemCard({super.key, required this.index, required this.item, required this.textSize});
  final int index;
  final RuqyahItem item;
  final double textSize;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.p;
    final passage = item.isQuran ? ref.watch(contentProvider).quran[item.ref] : null;
    final activeAyah = ref.watch(recitationProvider).activeAyah(index);
    final source = passage != null
        ? 'سورة ${passage.surahName} · ${passage.from == passage.to ? 'الآية ${arNum(passage.from)}' : 'الآيات ${arNum(passage.from)}⁠–⁠${arNum(passage.to)}'}'
        : item.source;
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 24, 22, 24),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(32),
        boxShadow: [BoxShadow(color: const Color(0xFF2E2B25).withValues(alpha: 0.12), blurRadius: 2, offset: const Offset(0, 1))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(item.title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
                    ),
                    if (source != null) Text(source, style: TextStyle(fontSize: 12.5, color: p.muted)),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(color: p.sage, borderRadius: BorderRadius.circular(Radii.full)),
                child: Text(
                  item.target == 1 ? 'مرة واحدة' : '${arNum(item.target)} ${item.target > 10 ? 'مرة' : 'مرات'}',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: p.sageInk),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (passage != null)
            Text.rich(
              TextSpan(
                children: [
                  for (final (k, a) in passage.ayat.indexed)
                    TextSpan(
                      style: activeAyah == k ? TextStyle(backgroundColor: p.gold.withValues(alpha: 0.3)) : null,
                      children: [
                        TextSpan(text: '$a '),
                        TextSpan(
                          text: '﴿${arNum(passage.from + k)}﴾ ',
                          style: TextStyle(color: p.clay),
                        ),
                      ],
                    ),
                ],
              ),
              textAlign: TextAlign.justify,
              style: TextStyle(fontFamily: kQuran, fontFamilyFallback: kQuranFallback, fontSize: textSize, height: 2.15, color: p.ink),
            )
          else
            Text(
              item.text ?? '',
              textAlign: TextAlign.justify,
              style: TextStyle(fontFamily: kNaskh, fontSize: textSize * 0.95, height: 2.1, color: p.ink),
            ),
          if (item.note != null) ...[const SizedBox(height: 14), Text(item.note!, style: TextStyle(fontSize: 13.5, height: 1.8, color: p.muted))],
        ],
      ),
    );
  }
}

/// الشريط السفلي: الاستماع وحجم الخط، ثم السابق والعدّاد والتالي.
class _Dock extends ConsumerWidget {
  const _Dock({
    required this.index,
    required this.item,
    required this.count,
    required this.onSize,
    required this.onCount,
    required this.onPrev,
    required this.onNext,
  });
  final int index;
  final RuqyahItem item;
  final int count;
  final VoidCallback onSize;
  final VoidCallback onCount;
  final VoidCallback? onPrev;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.p;
    final s = ref.watch(recitationProvider);
    final rc = ref.read(recitationProvider.notifier);
    final reciters = ref.watch(contentProvider).ruqyah.reciters;
    final reciter = reciters.firstWhere((r) => r.id == s.reciter, orElse: () => reciters.first);
    final mine = s.activeAyah(index) != null;
    final playing = mine && (s.status == RecitationStatus.playing || s.status == RecitationStatus.loading);
    final label = !item.isQuran
        ? 'الاستماع للآيات فقط'
        : mine && s.status == RecitationStatus.error
        ? 'تعذّر التشغيل — المس للمحاولة'
        : playing
        ? 'يُتلى الآن: ${item.title}'
        : 'استمع وردّد معه';
    final pct = (count / item.target).clamp(0.0, 1.0);
    const ink = Color(0xFFF5EAD8);

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [p.paper.withValues(alpha: 0), p.paper],
          stops: const [0, 0.22],
        ),
      ),
      padding: const EdgeInsets.fromLTRB(16, 22, 16, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsetsDirectional.fromSTEB(6, 6, 14, 6),
            decoration: BoxDecoration(color: const Color(0xFF201E1D), borderRadius: BorderRadius.circular(Radii.full)),
            child: Row(
              children: [
                Tooltip(
                  message: playing ? 'إيقاف مؤقت' : 'استماع',
                  child: Material(
                    color: item.isQuran ? p.gold : p.gold.withValues(alpha: 0.35),
                    shape: const CircleBorder(),
                    child: InkWell(
                      key: const ValueKey('wird-listen'),
                      customBorder: const CircleBorder(),
                      onTap: !item.isQuran ? null : () => mine ? rc.toggle() : rc.play([(itemIndex: index, ref: item.ref!)]),
                      child: SizedBox.square(
                        dimension: 48,
                        child: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 26, color: const Color(0xFF1D1A12)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ink),
                      ),
                      if (item.isQuran)
                        PopupMenuButton<String>(
                          tooltip: 'القارئ',
                          initialValue: s.reciter,
                          onSelected: rc.setReciter,
                          itemBuilder: (_) => [for (final r in reciters) PopupMenuItem(value: r.id, child: Text(r.name))],
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const SizedBox(height: 48),
                              Flexible(
                                child: Text(
                                  reciter.name,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11.5, color: Color(0xFFC0B6A5)),
                                ),
                              ),
                              const Icon(Icons.expand_more_rounded, size: 16, color: Color(0xFFC0B6A5)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                Semantics(
                  button: true,
                  label: 'حجم الخط',
                  excludeSemantics: true,
                  child: OutlinedButton(
                    onPressed: onSize,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(44, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      foregroundColor: ink,
                      side: BorderSide(color: ink.withValues(alpha: 0.25)),
                    ),
                    child: const Text('أ±'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _Round(icon: Icons.chevron_right_rounded, tooltip: 'السابق', onTap: onPrev, bordered: true),
              Semantics(
                button: true,
                label: 'عدّ: ${arNum(count)} من ${arNum(item.target)}',
                excludeSemantics: true,
                child: GestureDetector(
                  key: const ValueKey('wird-counter'),
                  onTap: onCount,
                  child: Container(
                    width: 124,
                    height: 124,
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: SweepGradient(
                        startAngle: -math.pi / 2,
                        endAngle: 3 * math.pi / 2,
                        colors: [p.clay, p.clay, p.sand, p.sand],
                        stops: [0, pct, pct, 1],
                      ),
                    ),
                    child: Container(
                      decoration: BoxDecoration(shape: BoxShape.circle, color: p.card),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.all(12),
                      // الخط المكبَّر (٢٠٠٪) يصغُر داخل الحلقة بدل أن يفيض منها
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${arNum(count)}/${arNum(item.target)}',
                              style: TextStyle(fontSize: 30, height: 1, fontWeight: FontWeight.w700, color: p.ink),
                            ),
                            const SizedBox(height: 4),
                            Text(count == 0 ? 'المس بعد كل قراءة' : 'المس للتالية', style: TextStyle(fontSize: 12, color: p.muted)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              _Round(icon: Icons.chevron_left_rounded, tooltip: 'التالي', onTap: onNext, bordered: true),
            ],
          ),
        ],
      ),
    );
  }
}

class _Finished extends StatelessWidget {
  const _Finished({required this.title, required this.complete, required this.onBack, required this.onRestart});
  final String title;
  final bool complete;
  final VoidCallback onBack;
  final VoidCallback onRestart;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 40),
        child: Column(
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(shape: BoxShape.circle, color: p.sage),
              child: Icon(complete ? Icons.check_rounded : Icons.flag_rounded, size: 48, color: p.sageInk),
            ),
            const SizedBox(height: 14),
            Text(
              complete ? 'تقبّل الله' : 'وصلت إلى آخر الورد',
              textAlign: TextAlign.center,
              style: const TextStyle(fontFamily: kNaskh, fontSize: 32, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 14),
            Text(
              complete
                  ? 'أتممت «$title». الرقية عبادة ودعاء، والشفاء بيد الله وحده.'
                  : 'بقيت أذكار لم تُعدّ بعد في «$title». عُد إليها متى شئت، فالمهم أن تستمر.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, height: 1.7, color: p.muted),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: onBack,
              style: FilledButton.styleFrom(minimumSize: const Size(160, 52)),
              child: const Text('العودة'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: onRestart,
              style: TextButton.styleFrom(foregroundColor: p.peachInk),
              child: const Text('أعد الورد من أوله'),
            ),
          ],
        ),
      ),
    );
  }
}
