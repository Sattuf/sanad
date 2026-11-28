import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../content/arabic.dart';
import '../../core/api.dart';
import '../../core/audio.dart';
import '../../core/platform_services.dart';
import '../../core/session.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../../ui/components.dart';
import '../../ui/v2.dart';
import '../account/settings_sheet.dart';
import '../../ui/share_card.dart' show siteHost;
import '../companion/companion_store.dart';
import '../privacy/discreet.dart';
import 'static_library.dart';

/*
  المكتبة الصوتية والمفضلة — نظير frontend/src/features/library/LibraryPages.tsx بالنصوص نفسها.
  المقاطع المخزّنة في سند تُشغَّل بالمشغّل المشترك (يستمر في الخلفية والشاشة مقفلة، ومحايد في الوضع المتحفّظ)،
  ومقاطع YouTube تُفتح خارج التطبيق عند الضغط فقط — لا يُحمَّل شيء من YouTube قبل ذلك، كالويب.
*/

const libraryCategories = ['', 'QuranRecitation', 'Dua', 'Adhkar'];

class AudioTrack {
  const AudioTrack({
    required this.id,
    required this.title,
    required this.sourceLabel,
    required this.category,
    required this.durationSeconds,
    required this.mediaKind,
    this.description,
    this.audioUrl,
    this.youTubeVideoId,
    this.ayahs,
    this.reciter,
  });

  factory AudioTrack.fromJson(Map<String, dynamic> j) => AudioTrack(
    id: j['id'] as String,
    title: j['title'] as String,
    sourceLabel: j['sourceLabel'] as String,
    description: j['description'] as String?,
    category: j['category'] as String,
    durationSeconds: (j['durationSeconds'] as num).toInt(),
    audioUrl: j['audioUrl'] as String?,
    mediaKind: j['mediaKind'] as String? ?? 'StoredAudio',
    youTubeVideoId: j['youTubeVideoId'] as String?,
  );

  final String id;
  final String title;
  final String sourceLabel;
  final String? description;
  final String category;
  final int durationSeconds;
  final String? audioUrl;
  final String mediaKind;
  final String? youTubeVideoId;

  /// مقطع مبني من آيات (الوضع بلا خادم): يُشغَّل آية فآية من everyayah.com ويُحفظ على الجهاز.
  final List<({int surah, int ayah})>? ayahs;
  final String? reciter;

  bool get isSequence => ayahs != null;
  List<String> get sequenceUrls => [for (final a in ayahs ?? const []) ayahAudioUrl(a.surah, a.ayah, reciter ?? defaultReciter)];
  bool get playable => isSequence || streamUrl != null;

  bool get isYouTube => mediaKind == 'YouTube' && youTubeVideoId != null;

  /// المسار من الخادم نسبي (/api/v1/library/…/audio) — mediaUrl في الويب.
  String? get streamUrl => audioUrl == null ? null : (audioUrl!.startsWith('http') ? audioUrl : '$apiBase$audioUrl');
}

/// formatDuration في packages/shared/src/lib/format.ts.
String formatDuration(num seconds) {
  final m = seconds ~/ 60;
  final s = (seconds % 60).floor();
  return '$m:${s.toString().padLeft(2, '0')}';
}

typedef LibraryQuery = ({String category, String q});

final libraryTracksProvider = FutureProvider.family<List<AudioTrack>, LibraryQuery>((ref, query) async {
  if (serverless) return staticLibraryTracks(category: query.category, q: query.q);
  final qs = {if (query.category.isNotEmpty) 'category': query.category, if (query.q.isNotEmpty) 'q': query.q};
  final path = Uri(path: '/api/v1/library', queryParameters: qs.isEmpty ? null : qs).toString();
  final list = await ref.read(apiProvider).get<List<dynamic>>(path);
  return [for (final t in list) AudioTrack.fromJson(t as Map<String, dynamic>)];
});

final favoritesProvider = FutureProvider<List<AudioTrack>>((ref) async {
  if (!ref.watch(signedInProvider)) return const [];
  final list = await ref.read(apiProvider).get<List<dynamic>>('/api/v1/me/favorites');
  return [for (final t in list) AudioTrack.fromJson(t as Map<String, dynamic>)];
});

enum TrackStatus { idle, loading, playing, paused, error }

typedef LibraryPlayback = ({String? trackId, TrackStatus status});

/// مشغّل المكتبة: مقطع واحد في كل مرة على المشغّل المشترك (يوقف التلاوة الجارية ويوقفه من يبدأ بعده).
class LibraryPlayer extends Notifier<LibraryPlayback> {
  int _run = 0;

  /// المقطع الجاري (للمشغّل المصغّر)
  AudioTrack? track;

  RecitationAudio get _audio => ref.read(recitationAudioProvider);

  @override
  LibraryPlayback build() {
    ref.onDispose(() => _run++);
    return (trackId: null, status: TrackStatus.idle);
  }

  Future<void> toggle(AudioTrack track) async {
    if (state.trackId == track.id) {
      switch (state.status) {
        case TrackStatus.playing || TrackStatus.loading:
          unawaited(_audio.pause());
          state = (trackId: track.id, status: TrackStatus.paused);
          return;
        case TrackStatus.paused:
          unawaited(_audio.resume());
          state = (trackId: track.id, status: TrackStatus.playing);
          return;
        case TrackStatus.idle || TrackStatus.error:
          break;
      }
    }
    final run = ++_run;
    this.track = track;
    _audio.claim(_preempted);
    state = (trackId: track.id, status: TrackStatus.loading);
    final info = ref.read(discreetProvider) ? neutralNowPlaying : (title: track.title, subtitle: track.sourceLabel);
    if (track.isSequence) {
      await _playSequence(track, run, info);
      return;
    }
    // المقطع المنزَّل يُشغَّل من الجهاز (بلا شبكة)، وغيره يُبث
    final offline = ref.read(downloadsProvider).contains(track.id) && await _audio.isCached(track.streamUrl!);
    if (run != _run) return;
    final done = _audio.playToEnd(track.streamUrl!, info: info, stream: !offline);
    if (run == _run) state = (trackId: track.id, status: TrackStatus.playing);
    try {
      await done;
    } catch (_) {
      if (run == _run) state = (trackId: track.id, status: TrackStatus.error);
      return;
    }
    if (run == _run) {
      state = (trackId: null, status: TrackStatus.idle);
      unawaited(_audio.stop());
    }
  }

  /// مقطع من آيات: كل آية تُجلب وتُحفظ ثم تُشغَّل، والتالية تُجلب أثناء الحالية فلا فجوة والشاشة مقفلة.
  Future<void> _playSequence(AudioTrack track, int run, NowPlaying info) async {
    final urls = track.sequenceUrls;
    try {
      for (var i = 0; i < urls.length; i++) {
        if (run != _run) return;
        await _audio.cache(urls[i]);
        if (run != _run) return;
        prefetch(_audio, urls.skip(i + 1));
        if (state.status == TrackStatus.loading) state = (trackId: track.id, status: TrackStatus.playing);
        await _audio.playToEnd(urls[i], info: info);
      }
    } catch (_) {
      if (run == _run) state = (trackId: track.id, status: TrackStatus.error);
      return;
    }
    if (run == _run) {
      state = (trackId: null, status: TrackStatus.idle);
      unawaited(_audio.stop());
    }
  }

  void _preempted() {
    _run++;
    state = (trackId: null, status: TrackStatus.idle);
  }

  /// إغلاق المشغّل المصغّر
  void stop() {
    _run++;
    state = (trackId: null, status: TrackStatus.idle);
    unawaited(_audio.stop());
    ref.read(sleepTimerProvider.notifier).cancel();
  }
}

final libraryPlayerProvider = NotifierProvider<LibraryPlayer, LibraryPlayback>(LibraryPlayer.new);

// ── مؤقّت النوم ──────────────────────────────────────────────────────────────

/// خيارات مؤقّت النوم بالدقائق.
const sleepTimerOptions = [15, 30, 45, 60];

/// مؤقّت النوم: يوقف مشغّل المكتبة بعد مدة — لمن يستمع إلى الرقية أو سورة البقرة عند النوم.
/// الحالة: وقت الإيقاف، أو null بلا مؤقّت.
class SleepTimer extends Notifier<DateTime?> {
  Timer? _timer;

  @override
  DateTime? build() {
    ref.onDispose(() => _timer?.cancel());
    return null;
  }

  void start(Duration after) {
    _timer?.cancel();
    _timer = Timer(after, () {
      _timer = null;
      state = null;
      ref.read(libraryPlayerProvider.notifier).stop();
    });
    state = ref.read(clockProvider)().add(after);
  }

  void cancel() {
    _timer?.cancel();
    _timer = null;
    if (state != null) state = null;
  }
}

final sleepTimerProvider = NotifierProvider<SleepTimer, DateTime?>(SleepTimer.new);

// ── التنزيل للاستماع بلا إنترنت ─────────────────────────────────────────────

const downloadsKey = 'sanad.library.downloads.v1';

/// معرّفات المقاطع المنزَّلة على الجهاز. الملف نفسه في مجلد التلاوات (يُمسح مع «مسح كل البيانات»).
/// المعرّف مقطع مكتبة، أو ورد رقية بقارئه (wird:{المجموعة}:{القارئ}) — كلاهما قائمة روابط تُحفظ كلها.
class Downloads extends Notifier<Set<String>> {
  /// ما يُنزَّل الآن، ونسبة ما اكتمل منه (٠–١).
  final progress = <String, double>{};

  Set<String> get pending => progress.keys.toSet();

  @override
  Set<String> build() => {...?ref.read(prefsProvider).getStringList(downloadsKey)};

  Future<void> _save(Set<String> ids) async {
    state = ids;
    await ref.read(prefsProvider).setStringList(downloadsKey, ids.toList()..sort());
  }

  /// روابط المقطع: ملف واحد، أو آياته كلها.
  static List<String> urlsOf(AudioTrack track) => track.isSequence ? track.sequenceUrls : [if (track.streamUrl != null) track.streamUrl!];

  /// ينزّل المقطع. يعيد false إن تعذّر (بلا شبكة مثلاً).
  Future<bool> download(AudioTrack track) => track.isYouTube ? Future.value(false) : downloadUrls(track.id, urlsOf(track));

  /// ينزّل كل الروابط تحت معرّف واحد. ما نُزّل قبل الانقطاع يبقى، والمحاولة التالية تكمل الباقي.
  Future<bool> downloadUrls(String id, List<String> urls) async {
    if (urls.isEmpty || progress.containsKey(id)) return false;
    progress[id] = 0;
    state = {...state}; // لإظهار «جارٍ التنزيل»
    try {
      await cacheAll(
        ref.read(recitationAudioProvider),
        urls,
        cancelled: () => !ref.mounted,
        onProgress: (done) {
          if (!ref.mounted) return;
          progress[id] = done / urls.length;
          state = {...state};
        },
      );
    } catch (_) {
      progress.remove(id);
      if (ref.mounted) state = {...state};
      return false;
    }
    progress.remove(id);
    if (!ref.mounted) return true;
    await _save({...state, id});
    return true;
  }

  Future<void> remove(AudioTrack track) => removeUrls(track.id, urlsOf(track));

  Future<void> removeUrls(String id, List<String> urls) async {
    final audio = ref.read(recitationAudioProvider);
    for (final u in urls) {
      await audio.uncache(u);
    }
    if (!ref.mounted) return;
    await _save({...state}..remove(id));
  }
}

final downloadsProvider = NotifierProvider<Downloads, Set<String>>(Downloads.new);

/// المكتبة لمن سجّل دخوله، كالويب. بلا جلسة: دعوة الصفحة العامة نفسها، والدخول يعود إلى هنا.
class _SignInPrompt extends ConsumerWidget {
  const _SignInPrompt();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t;
    return SanadCard(
      child: Column(
        children: [
          const Text(
            'المزيد من التلاوات والأدعية في مكتبة سند',
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            'مجانية بالكامل، بلا اشتراكات ولا إعلانات.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: t.muted),
          ),
          const SizedBox(height: 12),
          FilledButton(onPressed: () => context.push('/login'), child: Text(ref.read(contentProvider).label('nav.login'))),
        ],
      ),
    );
  }
}

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key, this.initialQuery = '', this.initialCategory = ''});

  /// بحث وقسم مبدئيان (/library?q=…&category=…) — يفتح بهما المساعد مقطعاً أو قسماً بعينه.
  final String initialQuery;
  final String initialCategory;

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

/// «المفضلة» شريحة بجانب الأقسام (تصميم v2)
const _favoritesChip = 'favorites';

/*
  باب «استمع» (تصميم v2): بحث وشرائح أقسام وقائمة مدمجة، والمشغّل المصغّر ثابت أسفل الأبواب.
  الاستماع بلا حساب؛ القلب وحده يطلب الدخول، بورقة جوجل لا بصفحة.
*/
class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  late String category = libraryCategories.contains(widget.initialCategory) ? widget.initialCategory : '';
  late String search = widget.initialQuery.trim();
  late final _q = TextEditingController(text: search);
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    super.dispose();
  }

  Future<void> _pickFavorites() async {
    if (!ref.read(signedInProvider) && !await showSignInSheet(context, reason: SignInReason.favorite)) return;
    if (mounted) setState(() => category = _favoritesChip);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final content = ref.watch(contentProvider);
    final query = (category: category == _favoritesChip ? '' : category, q: search);
    final favorites = ref.watch(favoritesProvider);
    final favIds = {...?favorites.value?.map((f) => f.id)};
    final AsyncValue<List<AudioTrack>> tracks = category == _favoritesChip
        ? favorites.whenData(
            (list) => [
              for (final t in list)
                if (search.isEmpty || '${t.title} ${t.sourceLabel}'.contains(search)) t,
            ],
          )
        : ref.watch(libraryTracksProvider(query));

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(favoritesProvider);
          await ref.refresh(libraryTracksProvider(query).future).catchError((_) => <AudioTrack>[]);
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 10, 22, 32),
          children: [
            const DisplayTitle('استمع'),
            const SizedBox(height: 18),
            Container(
              constraints: const BoxConstraints(minHeight: 50),
              padding: const EdgeInsets.symmetric(horizontal: 18),
              decoration: BoxDecoration(
                color: p.card,
                borderRadius: BorderRadius.circular(Radii.full),
                boxShadow: [BoxShadow(color: const Color(0xFF2E2B25).withValues(alpha: 0.12), blurRadius: 2, offset: const Offset(0, 1))],
              ),
              child: Row(
                children: [
                  Icon(Icons.search_rounded, size: 22, color: p.faint),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Semantics(
                      label: 'بحث في المكتبة',
                      child: TextField(
                        key: const ValueKey('library-search'),
                        controller: _q,
                        textInputAction: TextInputAction.search,
                        onChanged: (v) {
                          _debounce?.cancel();
                          _debounce = Timer(const Duration(milliseconds: 400), () => mounted ? setState(() => search = v.trim()) : null);
                        },
                        onSubmitted: (v) => setState(() => search = v.trim()),
                        style: TextStyle(fontSize: 15, color: p.ink),
                        decoration: InputDecoration(
                          hintText: 'سورة، دعاء، أو اسم قارئ',
                          hintStyle: TextStyle(color: p.faint),
                          border: InputBorder.none,
                          isDense: true,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            ChipRow(
              children: [
                for (final c in libraryCategories)
                  PillChip(
                    key: ValueKey('category-${c.isEmpty ? 'all' : c}'),
                    label: c.isEmpty ? 'الكل' : content.label('audioCategory.$c'),
                    selected: c == category,
                    onTap: () => setState(() => category = c),
                  ),
                if (!serverless) PillChip(key: const ValueKey('category-favorites'), label: 'المفضلة', selected: category == _favoritesChip, onTap: _pickFavorites),
              ],
            ),
            const SizedBox(height: 18),
            tracks.when(
              loading: () => const Center(
                child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()),
              ),
              error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(libraryTracksProvider(query))),
              data: (list) => PaperList(
                children: [
                  for (final track in list) _TrackRow(track: track, isFavorite: favIds.contains(track.id)),
                  if (list.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 28),
                      child: Text(
                        category == _favoritesChip && search.isEmpty
                            ? 'لم تضف مقاطع بعد. المس القلب بجانب أي مقطع.'
                            : search.isNotEmpty
                            ? 'لا نتائج. جرّب كلمة أخرى.'
                            : 'لا مقاطع هنا بعد — يضيف فريق المحتوى مقاطع جديدة بعد مراجعتها.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 14, color: p.muted),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text('تلاوات وأدعية بأصوات القرّاء.', style: TextStyle(fontSize: 12.5, height: 1.7, color: p.faint)),
          ],
        ),
      ),
    );
  }
}

/// القلب: بلا حساب تظهر ورقة الدخول أولاً، ثم يُحفظ المقطع.
Future<void> toggleFavorite(BuildContext context, WidgetRef ref, AudioTrack track, bool isFavorite) async {
  if (!ref.read(signedInProvider) && !await showSignInSheet(context, reason: SignInReason.favorite)) return;
  final api = ref.read(apiProvider);
  try {
    if (isFavorite) {
      await api.del<Object?>('/api/v1/me/favorites/${track.id}');
    } else {
      await api.post<Object?>('/api/v1/me/favorites', body: {'audioTrackId': track.id});
    }
    ref.invalidate(favoritesProvider);
  } catch (_) {
    // كالويب: لا رسالة؛ القلب يبقى على حاله
  }
}

class _TrackRow extends ConsumerWidget {
  const _TrackRow({required this.track, required this.isFavorite});
  final AudioTrack track;
  final bool isFavorite;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.p;
    final content = ref.watch(contentProvider);
    final playback = ref.watch(libraryPlayerProvider);
    final current = playback.trackId == track.id;
    final playing = current && (playback.status == TrackStatus.playing || playback.status == TrackStatus.loading);
    final failed = current && playback.status == TrackStatus.error;
    return Container(
      constraints: const BoxConstraints(minHeight: 68),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(color: current ? p.sand : null, borderRadius: BorderRadius.circular(22)),
      child: Row(
        children: [
          Tooltip(
            message: track.isYouTube ? 'تشغيل ${track.title} من YouTube' : (playing ? 'إيقاف ${track.title}' : 'تشغيل ${track.title}'),
            child: Material(
              color: current ? p.clay : p.sand,
              shape: const CircleBorder(),
              child: InkWell(
                key: ValueKey(track.isYouTube ? 'youtube-${track.id}' : 'play-${track.id}'),
                customBorder: const CircleBorder(),
                onTap: track.isYouTube
                    ? () => ref.read(outboundProvider).openUrl(Uri.https('www.youtube.com', '/watch', {'v': track.youTubeVideoId!}))
                    : !track.playable
                    ? null
                    : () => ref.read(libraryPlayerProvider.notifier).toggle(track),
                child: SizedBox.square(
                  dimension: 46,
                  child: track.isYouTube
                      ? Icon(Icons.smart_display_rounded, size: 24, color: p.ink)
                      : Center(
                          child: PlayIcon(playing: playing, size: 24, color: current ? p.onClay : p.ink),
                        ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: InkWell(
              onTap: () => _showDetails(context, track),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(track.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  Text(
                    failed ? 'تعذّر التشغيل' : '${track.sourceLabel} · ${content.label('audioCategory.${track.category}')}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: failed ? p.danger : p.muted),
                  ),
                ],
              ),
            ),
          ),
          if (track.durationSeconds > 0)
            Text(
              formatDuration(track.durationSeconds),
              textDirection: TextDirection.ltr,
              style: TextStyle(fontSize: 12, color: p.faint),
            ),
          if (!track.isYouTube && track.playable) _DownloadButton(track: track),
          if (!serverless)
          Semantics(
            toggled: isFavorite,
            child: IconButton(
              key: ValueKey('fav-${track.id}'),
              onPressed: () => toggleFavorite(context, ref, track, isFavorite),
              tooltip: isFavorite ? 'إزالة من المفضلة' : 'أضف للمفضلة',
              icon: Icon(isFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded, color: isFavorite ? p.clay : p.faint),
            ),
          ),
        ],
      ),
    );
  }
}

class _DownloadButton extends ConsumerStatefulWidget {
  const _DownloadButton({required this.track});
  final AudioTrack track;

  @override
  ConsumerState<_DownloadButton> createState() => _DownloadButtonState();
}

class _DownloadButtonState extends ConsumerState<_DownloadButton> {
  Future<void> _tap(bool downloaded) async {
    final downloads = ref.read(downloadsProvider.notifier);
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (downloaded) {
      await downloads.remove(widget.track);
      messenger?.showSnackBar(const SnackBar(content: Text('أُزيل التنزيل من جهازك')));
      return;
    }
    final ok = await downloads.download(widget.track);
    messenger?.showSnackBar(SnackBar(content: Text(ok ? 'نُزّل المقطع — يعمل الآن بلا إنترنت' : 'تعذّر التنزيل — تحقّق من اتصالك وحاول مجدداً')));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final ids = ref.watch(downloadsProvider);
    final downloaded = ids.contains(widget.track.id);
    final pct = ref.read(downloadsProvider.notifier).progress[widget.track.id];
    final busy = pct != null;
    return IconButton(
      key: ValueKey('download-${widget.track.id}'),
      onPressed: busy ? null : () => _tap(downloaded),
      tooltip: busy ? 'جارٍ التنزيل ${arNum((pct * 100).round())}٪' : (downloaded ? 'إزالة التنزيل' : 'تنزيل للاستماع بلا إنترنت'),
      icon: busy
          ? SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.4, value: pct == 0 ? null : pct, color: p.clay))
          : Icon(downloaded ? Icons.download_done_rounded : Icons.download_rounded, color: downloaded ? p.clay : p.faint),
    );
  }
}

class _SleepButton extends ConsumerWidget {
  const _SleepButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final endsAt = ref.watch(sleepTimerProvider);
    final left = endsAt?.difference(ref.read(clockProvider)());
    const soft = Color(0xFFC0B6A5);
    return IconButton(
      key: const ValueKey('sleep-timer'),
      tooltip: endsAt == null ? 'مؤقّت النوم' : 'مؤقّت النوم: يتوقف بعد ${arNum((left!.inSeconds / 60).ceil().clamp(1, 999))} دقيقة',
      visualDensity: VisualDensity.compact,
      onPressed: () => _showSleepSheet(context),
      icon: Icon(endsAt == null ? Icons.bedtime_outlined : Icons.bedtime_rounded, size: 20, color: endsAt == null ? soft : const Color(0xFFE9C46A)),
    );
  }
}

void _showSleepSheet(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  useRootNavigator: true,
  builder: (_) => Consumer(
    builder: (context, ref, _) {
      final timer = ref.read(sleepTimerProvider.notifier);
      final active = ref.watch(sleepTimerProvider) != null;
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
              child: Semantics(header: true, child: const Text('أوقف التشغيل بعد', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
            ),
            for (final m in sleepTimerOptions)
              ListTile(
                key: ValueKey('sleep-$m'),
                minTileHeight: 48,
                title: Text('${arNum(m)} دقيقة'),
                onTap: () {
                  timer.start(Duration(minutes: m));
                  Navigator.of(context).pop();
                },
              ),
            if (active)
              ListTile(
                key: const ValueKey('sleep-cancel'),
                minTileHeight: 48,
                title: const Text('إلغاء المؤقّت'),
                onTap: () {
                  timer.cancel();
                  Navigator.of(context).pop();
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      );
    },
  ),
);

/// تفاصيل المقطع ومشاركته (من لمس عنوانه).
void _showDetails(BuildContext context, AudioTrack track) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useRootNavigator: true,
  builder: (_) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Consumer(
        builder: (context, ref, _) => TrackCard(track: track, isFavorite: {...?ref.watch(favoritesProvider).value?.map((f) => f.id)}.contains(track.id)),
      ),
    ),
  ),
);

/// المشغّل المصغّر فوق شريط الأبواب ما دام في المكتبة مقطع جارٍ.
class MiniPlayer extends ConsumerWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.p;
    final playback = ref.watch(libraryPlayerProvider);
    final player = ref.read(libraryPlayerProvider.notifier);
    final track = player.track;
    if (playback.trackId == null || track == null) return const SizedBox.shrink();
    final playing = playback.status == TrackStatus.playing || playback.status == TrackStatus.loading;
    final audio = ref.watch(recitationAudioProvider);
    const ink = Color(0xFFF5EAD8);
    const soft = Color(0xFFC0B6A5);
    return Container(
      key: const ValueKey('mini-player'),
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      padding: const EdgeInsetsDirectional.fromSTEB(8, 8, 8, 8),
      decoration: BoxDecoration(color: const Color(0xFF201E1D), borderRadius: BorderRadius.circular(24)),
      child: StreamBuilder<PlaybackProgress>(
        stream: audio.progress,
        builder: (context, snap) {
          final pos = snap.data?.position ?? Duration.zero;
          final total = snap.data?.duration?.inSeconds ?? track.durationSeconds;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Tooltip(
                    message: playing ? 'إيقاف مؤقت' : 'تشغيل',
                    child: Material(
                      color: p.gold,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => player.toggle(track),
                        child: SizedBox.square(
                          dimension: 42,
                          child: Center(
                            child: PlayIcon(playing: playing, size: 24, color: p.onGold),
                          ),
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
                          track.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: ink),
                        ),
                        Text(
                          track.sourceLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11.5, color: soft),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '${formatDuration(pos.inSeconds)} / ${formatDuration(total)}',
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(fontSize: 12, color: soft),
                  ),
                  const _SleepButton(),
                  IconButton(
                    onPressed: player.stop,
                    tooltip: 'إغلاق المشغّل',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close_rounded, size: 20, color: soft),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(8, 4, 8, 2),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(Radii.full),
                  child: LinearProgressIndicator(
                    value: total < 1 ? 0 : (pos.inSeconds / total).clamp(0.0, 1.0),
                    minHeight: 3,
                    color: p.gold,
                    backgroundColor: ink.withValues(alpha: 0.15),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class FavoritesScreen extends ConsumerWidget {
  const FavoritesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t;
    final signedIn = ref.watch(signedInProvider);
    final favorites = ref.watch(favoritesProvider);
    return Scaffold(
      appBar: AppBar(),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
        children: [
          const PageHeader(title: 'المفضلة', subtitle: 'قائمتك الشخصية — لا يراها أحد غيرك.'),
          if (!signedIn)
            const _SignInPrompt()
          else
            favorites.when(
              loading: () => const Center(
                child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()),
              ),
              error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(favoritesProvider)),
              data: (list) => list.isEmpty
                  ? EmptyState(
                      title: 'لم تضف مقاطع بعد',
                      child: TextButton(
                        onPressed: () => context.canPop() ? context.pop() : context.go('/library'),
                        child: Text(
                          'تصفّح المكتبة',
                          style: TextStyle(color: t.primary, decoration: TextDecoration.underline),
                        ),
                      ),
                    )
                  : Column(
                      children: [
                        for (final track in list)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: TrackCard(track: track, isFavorite: true),
                          ),
                      ],
                    ),
            ),
        ],
      ),
    );
  }
}

class TrackCard extends ConsumerStatefulWidget {
  const TrackCard({super.key, required this.track, required this.isFavorite});
  final AudioTrack track;
  final bool isFavorite;

  @override
  ConsumerState<TrackCard> createState() => _TrackCardState();
}

class _TrackCardState extends ConsumerState<TrackCard> {
  bool favBusy = false;
  bool shareBusy = false;
  String? link;
  String? shareError;
  bool copied = false;

  Future<void> _toggleFavorite() async {
    if (favBusy) return;
    if (!ref.read(signedInProvider) && !await showSignInSheet(context, reason: SignInReason.favorite)) return;
    setState(() => favBusy = true);
    final api = ref.read(apiProvider);
    try {
      if (widget.isFavorite) {
        await api.del<Object?>('/api/v1/me/favorites/${widget.track.id}');
      } else {
        await api.post<Object?>('/api/v1/me/favorites', body: {'audioTrackId': widget.track.id});
      }
      ref.invalidate(favoritesProvider);
    } catch (_) {
      // كالويب: لا رسالة؛ النجمة تبقى على حالها
    } finally {
      if (mounted) setState(() => favBusy = false);
    }
  }

  Future<void> _share() async {
    setState(() {
      shareBusy = true;
      shareError = null;
    });
    try {
      final l = await ref.read(apiProvider).post<Map<String, dynamic>>('/api/v1/library/tracks/${widget.track.id}/share-link');
      if (mounted) setState(() => link = Uri.https(siteHost, l['publicPath'] as String).toString());
    } on ApiError catch (e) {
      if (mounted) setState(() => shareError = e.friendly);
    } catch (_) {
      if (mounted) setState(() => shareError = 'تعذّر إنشاء الرابط');
    } finally {
      if (mounted) setState(() => shareBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final track = widget.track;
    final content = ref.watch(contentProvider);
    final fav = widget.isFavorite;
    return Semantics(
      container: true,
      child: SanadCard(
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
                        child: Text(track.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                      ),
                      Text('${track.sourceLabel} · ${content.label('audioCategory.${track.category}')}', style: TextStyle(fontSize: 14, color: t.muted)),
                    ],
                  ),
                ),
                if (!serverless)
                Semantics(
                  toggled: fav,
                  child: IconButton(
                    key: ValueKey('fav-${track.id}'),
                    onPressed: _toggleFavorite,
                    tooltip: fav ? 'إزالة من المفضلة' : 'أضف للمفضلة',
                    icon: Icon(fav ? Icons.favorite_rounded : Icons.favorite_border_rounded, color: fav ? context.p.clay : t.muted),
                  ),
                ),
              ],
            ),
            if (track.description != null) ...[
              const SizedBox(height: 8),
              Text(track.description!, style: TextStyle(fontSize: 14, height: 1.9, color: t.muted)),
            ],
            const SizedBox(height: 12),
            if (track.isYouTube) _YouTubeLink(track: track) else if (track.streamUrl != null) _TrackPlayer(track: track),
            const SizedBox(height: 12),
            if (serverless)
              const SizedBox.shrink()
            else if (link != null)
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(color: t.surface2, borderRadius: BorderRadius.circular(Radii.lg)),
                      child: Text(link!, textDirection: TextDirection.ltr, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: link!));
                      if (mounted) setState(() => copied = true);
                    },
                    child: Text(copied ? 'نُسخ ✓' : 'نسخ الرابط'),
                  ),
                ],
              )
            else
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: shareBusy ? null : _share,
                  child: shareBusy ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('شارك هذا المقطع'),
                ),
              ),
            if (shareError != null) Text(shareError!, style: TextStyle(fontSize: 12, color: t.danger)),
          ],
        ),
      ),
    );
  }
}

/// تشغيل/إيقاف وشريط الموضع والمدة — AudioPlayer في الويب.
class _TrackPlayer extends ConsumerWidget {
  const _TrackPlayer({required this.track});
  final AudioTrack track;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t;
    final playback = ref.watch(libraryPlayerProvider);
    final mine = playback.trackId == track.id;
    final playing = mine && (playback.status == TrackStatus.playing || playback.status == TrackStatus.loading);
    final audio = ref.watch(recitationAudioProvider);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: t.surface2, borderRadius: BorderRadius.circular(Radii.xl)),
      child: Row(
        children: [
          Material(
            color: t.primary,
            shape: const CircleBorder(),
            child: IconButton(
              key: ValueKey('play-${track.id}'),
              onPressed: () => ref.read(libraryPlayerProvider.notifier).toggle(track),
              tooltip: playing ? 'إيقاف ${track.title}' : 'تشغيل ${track.title}',
              icon: PlayIcon(playing: playing, size: 20, color: t.primaryContrast),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: StreamBuilder<PlaybackProgress>(
              stream: mine ? audio.progress : null,
              builder: (context, snap) {
                final pos = mine ? (snap.data?.position ?? Duration.zero) : Duration.zero;
                final total = snap.data?.duration?.inSeconds ?? track.durationSeconds;
                final max = total < 1 ? 1.0 : total.toDouble();
                return Row(
                  children: [
                    Expanded(
                      child: Slider(
                        value: pos.inSeconds.clamp(0, max).toDouble(),
                        max: max,
                        // accent-[var(--primary)] كالويب؛ والتحريك يؤثر في المقطع الجاري وحده
                        activeColor: t.primary,
                        inactiveColor: t.border,
                        onChanged: (v) {
                          if (mine) audio.seek(Duration(seconds: v.round()));
                        },
                        semanticFormatterCallback: (_) => 'موضع التشغيل',
                      ),
                    ),
                    Text(
                      '${formatDuration(pos.inSeconds)} / ${formatDuration(total)}',
                      textDirection: TextDirection.ltr,
                      style: TextStyle(fontSize: 12, color: t.muted),
                    ),
                  ],
                );
              },
            ),
          ),
          if (mine && playback.status == TrackStatus.error) Text('تعذّر التشغيل', style: TextStyle(fontSize: 12, color: t.warning)),
        ],
      ),
    );
  }
}

/// YouTube: لا يُحمَّل شيء قبل الضغط، ثم يُفتح في تطبيقه/المتصفح (youtube-nocookie في الويب).
class _YouTubeLink extends ConsumerWidget {
  const _YouTubeLink({required this.track});
  final AudioTrack track;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: t.surface2, borderRadius: BorderRadius.circular(Radii.xl)),
      child: Row(
        children: [
          Material(
            color: t.primary,
            shape: const CircleBorder(),
            child: IconButton(
              key: ValueKey('youtube-${track.id}'),
              onPressed: () => ref.read(outboundProvider).openUrl(Uri.https('www.youtube.com', '/watch', {'v': track.youTubeVideoId!})),
              tooltip: 'تشغيل ${track.title} من YouTube',
              icon: PlayIcon(playing: false, size: 20, color: t.primaryContrast),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text('يُشغَّل من YouTube عند الضغط.', style: TextStyle(fontSize: 12, color: t.muted)),
          ),
        ],
      ),
    );
  }
}
