import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/geo.dart';
import '../../core/platform_services.dart';
import '../../core/session.dart';
import '../../theme/theme.dart';
import '../../ui/components.dart';
import '../../ui/door_tabs.dart';
import '../companion/companion_store.dart';
import 'care_models.dart';

/*
  الدليل وصفحة المختص وصفحة الجهة — نظير frontend/src/features/directory/DirectoryPages.tsx بالنصوص نفسها.
  الدليل عام بلا حساب (auth: false)؛ الحجز وحده يطلب الدخول.
*/

const directoryTracks = ['WaqfFree', 'DawahGuidance', 'IndependentConsultant'];
const directoryPageSize = 12;

typedef DirectoryQuery = ({String q, String track, String deliveryMode, String city, String gender, int page});

final directoryProvider = FutureProvider.autoDispose.family<DirectoryPage, DirectoryQuery>((ref, query) async {
  final qs = {
    if (query.q.isNotEmpty) 'q': query.q,
    if (query.track.isNotEmpty) 'track': query.track,
    if (query.deliveryMode.isNotEmpty) 'deliveryMode': query.deliveryMode,
    if (query.city.isNotEmpty) 'city': query.city,
    if (query.gender.isNotEmpty) 'gender': query.gender,
    if (query.page > 1) 'page': '${query.page}',
    'pageSize': '$directoryPageSize',
  };
  final path = Uri(path: '/api/v1/directory', queryParameters: qs).toString();
  return DirectoryPage.fromJson(await ref.read(apiProvider).get<Map<String, dynamic>>(path, auth: false));
});

/// مدن الملفات المنشورة فعلاً — لقائمة «المدينة»، فلا يختار المستخدم مدينة بلا نتائج.
final directoryCitiesProvider = FutureProvider.autoDispose<List<String>>(
  (ref) async => [for (final c in await ref.read(apiProvider).get<List<dynamic>>('/api/v1/directory/cities', auth: false)) c as String],
);

/// القائمة الثابتة كاملة بإحداثيات تقريبية — لـ«مدينتي» (ADR-0025).
final citiesProvider = FutureProvider.autoDispose<List<CityPoint>>(
  (ref) async => [
    for (final c in (await ref.read(apiProvider).get<List<dynamic>>('/api/v1/cities', auth: false)).cast<Map<String, dynamic>>())
      (name: c['name'] as String, latitude: (c['latitude'] as num?)?.toDouble(), longitude: (c['longitude'] as num?)?.toDouble()),
  ],
);

/// «مدينتي» محفوظة على الجهاز فقط، بالمفتاح نفسه في الويب.
const myCityKey = 'sanad.myCity';

final providerProfileProvider = FutureProvider.autoDispose.family<ProviderPublic, String>(
  (ref, id) async => ProviderPublic.fromJson(await ref.read(apiProvider).get<Map<String, dynamic>>('/api/v1/providers/$id', auth: false)),
);

final organizationProvider = FutureProvider.autoDispose.family<OrganizationPublic, String>(
  (ref, id) async => OrganizationPublic.fromJson(await ref.read(apiProvider).get<Map<String, dynamic>>('/api/v1/organizations/$id', auth: false)),
);

/// شارة التوثيق الإداري — VerificationBadge في components/safety بالويب.
class VerificationChip extends ConsumerWidget {
  const VerificationChip({super.key, required this.verification});
  final Verification verification;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t;
    final v = verification;
    final label = v.isValid ? (v.isConditional ? 'موثّق إدارياً (مشروط)' : 'موثّق إدارياً') : ref.read(contentProvider).label('verificationStatus.${v.status}');
    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(color: v.isValid ? t.successBg : t.surface2, borderRadius: BorderRadius.circular(Radii.full)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.check_rounded, size: 12, color: v.isValid ? t.success : t.muted),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: v.isValid ? t.success : t.muted),
          ),
        ],
      ),
    );
    return v.lastCheckedAtUtc == null ? chip : Tooltip(message: 'آخر تحقق: ${formatDate(v.lastCheckedAtUtc!)}', child: chip);
  }
}

class DirectoryScreen extends ConsumerStatefulWidget {
  const DirectoryScreen({super.key, this.initialTrack = ''});
  final String initialTrack;

  @override
  ConsumerState<DirectoryScreen> createState() => _DirectoryScreenState();
}

class _DirectoryScreenState extends ConsumerState<DirectoryScreen> {
  final _q = TextEditingController();
  // «مدينتي» هي المدينة الافتراضية للبحث
  late String? myCity = ref.read(prefsProvider).getString(myCityKey);
  late DirectoryQuery query = (q: '', track: widget.initialTrack, deliveryMode: '', city: myCity ?? '', gender: '', page: 1);

  void _chooseMyCity(String name) {
    ref.read(prefsProvider).setString(myCityKey, name);
    setState(() => myCity = name);
    _set(city: name);
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  void _set({String? q, String? track, String? deliveryMode, String? city, String? gender, int page = 1}) => setState(
    () => query = (
      q: q ?? query.q,
      track: track ?? query.track,
      deliveryMode: deliveryMode ?? query.deliveryMode,
      city: city ?? query.city,
      gender: gender ?? query.gender,
      page: page,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final content = ref.watch(contentProvider);
    final result = ref.watch(directoryProvider(query));
    final cities = {?myCity, ...?ref.watch(directoryCitiesProvider).value}.toList();

    return Scaffold(
      appBar: AppBar(),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(directoryProvider(query).future).catchError((_) => const DirectoryPage(items: [], page: 1, pageSize: 1, total: 0)),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
          children: [
            const DoorTabs(tabs: directoryDoorTabs, current: '/directory'),
            const PageHeader(title: 'الدليل', subtitle: 'جهات ومقدّمو خدمة موثّقون إدارياً. الترتيب من مطابقة بحثك وحالة التوثيق فقط — لا ترتيب مموَّل.'),
            _MyCityBar(myCity: myCity, onChoose: _chooseMyCity),
            SanadCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    label: 'بحث',
                    child: TextField(
                      key: const ValueKey('directory-q'),
                      controller: _q,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (v) => _set(q: v.trim()),
                      decoration: sanadInput(context, hint: 'ابحث باسم أو خدمة أو نطاق…'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _Choice(
                          semantic: 'المسار',
                          value: query.track,
                          options: [('', 'كل المسارات'), for (final k in directoryTracks) (k, content.label('track.$k'))],
                          onChanged: (v) => _set(track: v),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _Choice(
                          semantic: 'طريقة التقديم',
                          value: query.deliveryMode,
                          options: [('', 'أي طريقة'), ('Remote', content.label('deliveryMode.Remote')), ('InPerson', content.label('deliveryMode.InPerson'))],
                          onChanged: (v) => _set(deliveryMode: v),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _Choice(
                          key: ValueKey('directory-city-${cities.length}-${query.city}'),
                          semantic: 'المدينة',
                          value: cities.contains(query.city) ? query.city : '',
                          options: [('', 'كل المدن'), for (final c in cities) (c, c == myCity ? '$c (مدينتي)' : c)],
                          onChanged: (v) => _set(city: v),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _Choice(
                          key: const ValueKey('directory-gender'),
                          semantic: 'راقٍ أو راقية',
                          value: query.gender,
                          options: [
                            ('', 'راقٍ أو راقية'),
                            ('Female', '${content.label('gender.Female')} — للنساء'),
                            ('Male', content.label('gender.Male')),
                          ],
                          onChanged: (v) => _set(gender: v),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    key: const ValueKey('directory-search'),
                    onPressed: () => _set(q: _q.text.trim()),
                    child: const Text('بحث'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            result.when(
              skipLoadingOnReload: true,
              loading: () => const Loading(),
              error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(directoryProvider(query))),
              data: (page) => page.items.isEmpty
                  ? const EmptyState(title: 'لا نتائج مطابقة بعد', child: Text('جرّب كلمات أخرى أو أزل بعض عوامل التصفية.'))
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${page.total} نتيجة', style: TextStyle(fontSize: 14, color: t.muted)),
                        const SizedBox(height: 12),
                        for (final item in page.items)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: DirectoryCard(item: item),
                          ),
                        if (page.pages > 1)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              OutlinedButton(
                                onPressed: query.page <= 1 ? null : () => _set(page: query.page - 1),
                                child: const Text('السابق'),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 16),
                                child: Text('${query.page} / ${page.pages}', style: TextStyle(fontSize: 14, color: t.muted)),
                              ),
                              OutlinedButton(
                                onPressed: query.page >= page.pages ? null : () => _set(page: query.page + 1),
                                child: const Text('التالي'),
                              ),
                            ],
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

/// «مدينتي» (ADR-0025) — نظير MyCityBar في DirectoryPages.tsx: يختارها المستخدم أو يقترحها جهازه.
class _MyCityBar extends ConsumerStatefulWidget {
  const _MyCityBar({required this.myCity, required this.onChoose});
  final String? myCity;
  final ValueChanged<String> onChoose;

  @override
  ConsumerState<_MyCityBar> createState() => _MyCityBarState();
}

class _MyCityBarState extends ConsumerState<_MyCityBar> {
  bool editing = false;
  bool locating = false;
  String? note;

  void _choose(String name) {
    setState(() => editing = false);
    widget.onChoose(name);
  }

  Future<void> _suggest(List<CityPoint> cities) async {
    setState(() {
      locating = true;
      note = null;
    });
    final pos = await ref.read(deviceLocationProvider)();
    if (!mounted) return;
    final found = pos == null ? null : nearestCity(pos.lat, pos.lng, cities);
    setState(() {
      locating = false;
      if (found == null) {
        note = pos == null ? 'لم نتمكن من معرفة موقعك — اختر مدينتك من القائمة.' : 'لم نجد مدينة قريبة منك في القائمة — اخترها يدوياً.';
      }
    });
    if (found != null) _choose(found.name);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    if (widget.myCity != null && !editing) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          children: [
            Text('مدينتي: ', style: TextStyle(fontSize: 14, color: t.muted)),
            Text(widget.myCity!, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
            TextButton(
              key: const ValueKey('my-city-change'),
              onPressed: () => setState(() => editing = true),
              style: TextButton.styleFrom(foregroundColor: t.primary),
              child: const Text('تغيير'),
            ),
          ],
        ),
      );
    }
    final cities = ref.watch(citiesProvider).value ?? const <CityPoint>[];
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: SanadCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('في أي مدينة أنت؟', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text('نعرض لك شيوخ مدينتك أولاً. يُحفظ اختيارك على جهازك فقط.', style: TextStyle(fontSize: 14, color: t.muted, height: 1.6)),
            const SizedBox(height: 12),
            _Choice(
              key: ValueKey('my-city-${cities.length}'),
              semantic: 'مدينتي',
              value: '',
              options: [('', 'اختر مدينتك'), for (final c in cities) (c.name, c.name)],
              onChanged: (v) {
                if (v.isNotEmpty) _choose(v);
              },
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const ValueKey('my-city-locate'),
              onPressed: locating || cities.isEmpty ? null : () => _suggest(cities),
              icon: locating
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.my_location_rounded, size: 18),
              label: const Text('اقترح من موقعي'),
            ),
            const SizedBox(height: 6),
            Text('الاقتراح يُحسب على جهازك، ولا نرسل موقعك إلى أي مكان.', style: TextStyle(fontSize: 12, color: t.muted)),
            if (note != null) ...[
              const SizedBox(height: 6),
              Text(note!, style: TextStyle(fontSize: 14, color: t.muted)),
            ],
          ],
        ),
      ),
    );
  }
}

/// قائمة اختيار بنمط Select في الويب.
class _Choice extends StatelessWidget {
  const _Choice({super.key, required this.semantic, required this.value, required this.options, required this.onChanged});
  final String semantic;
  final String value;
  final List<(String, String)> options;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Semantics(
    label: semantic,
    child: DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      decoration: sanadInput(context),
      items: [
        for (final (v, l) in options)
          DropdownMenuItem(
            value: v,
            child: Text(l, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) => onChanged(v ?? ''),
    ),
  );
}

class DirectoryCard extends ConsumerWidget {
  const DirectoryCard({super.key, required this.item});
  final DirectoryItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t;
    final content = ref.read(contentProvider);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.x2l),
        onTap: () => context.push(item.path),
        child: SanadCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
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
                          child: Text(item.displayName, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                        ),
                        if (item.title != null) Text(item.title!, style: TextStyle(fontSize: 14, color: t.muted)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  VerificationChip(verification: item.verification),
                ],
              ),
              const SizedBox(height: 12),
              Text(item.summary, style: TextStyle(fontSize: 14, height: 1.75, color: t.muted)),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  SanadBadge(tone: 'primary', label: item.isOrganization ? 'جهة' : content.label('practitionerType.${item.practitionerType}')),
                  if (item.gender != null) SanadBadge(label: content.label('gender.${item.gender}')),
                  SanadBadge(label: content.label('track.${item.track}')),
                  if (item.deliveryMode != null) SanadBadge(label: content.label('deliveryMode.${item.deliveryMode}')),
                  if (item.city != null) SanadBadge(label: item.city!),
                  if (item.organizationName != null) SanadBadge(label: 'ضمن: ${item.organizationName}'),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ProviderScreen extends ConsumerWidget {
  const ProviderScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t;
    final content = ref.watch(contentProvider);
    final signedIn = ref.watch(signedInProvider);
    final provider = ref.watch(providerProfileProvider(id));

    return Scaffold(
      appBar: AppBar(),
      body: provider.when(
        loading: () => const Loading(),
        error: (e, _) => ListView(
          padding: const EdgeInsets.all(16),
          children: [ErrorState(error: e, onRetry: () => ref.invalidate(providerProfileProvider(id)))],
        ),
        data: (p) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
          children: [
            SanadCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(p.displayName, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                  ),
                  Text(p.declaredTitle, style: TextStyle(color: t.muted)),
                  const SizedBox(height: 8),
                  VerificationChip(verification: p.verification),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      SanadBadge(tone: 'primary', label: content.label('practitionerType.${p.practitionerType}')),
                      if (p.gender != null) SanadBadge(label: content.label('gender.${p.gender}')),
                      SanadBadge(label: content.label('track.${p.track}')),
                      SanadBadge(label: content.label('deliveryMode.${p.deliveryMode}')),
                      if (p.city != null) SanadBadge(label: p.city!),
                      for (final l in p.languages) SanadBadge(label: l),
                    ],
                  ),
                  if (p.organizationName != null) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text('ضمن جهة: ', style: TextStyle(fontSize: 14)),
                        InkWell(
                          onTap: p.organizationId == null ? null : () => context.push('/organizations/${p.organizationId}'),
                          child: Text(
                            p.organizationName!,
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: t.primary),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            SanadCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('نطاق الممارسة', style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Text(p.practiceScope, style: const TextStyle(height: 2)),
                  const SizedBox(height: 20),
                  const Text('حدود الممارسة المهنية', style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Text(p.professionalBoundariesNote, style: TextStyle(height: 2, color: t.muted)),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const _SessionExpectations(),
            const SizedBox(height: 24),
            Semantics(
              header: true,
              child: const Text('الخدمات', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            ),
            const SizedBox(height: 12),
            if (p.offerings.isEmpty)
              const EmptyState(title: 'لا خدمات منشورة بعد')
            else
              for (final o in p.offerings)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: SanadCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(o.category, style: const TextStyle(fontWeight: FontWeight.w700)),
                            ),
                            Text('${o.sessionDurationMinutes} دقيقة — مجانية', style: TextStyle(fontSize: 14, color: t.muted)),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(o.description, style: const TextStyle(height: 2)),
                        const SizedBox(height: 8),
                        Text('سياسة الإلغاء: ${o.cancellationPolicy}', style: TextStyle(fontSize: 14, color: t.muted)),
                        if (o.explicitExclusions.isNotEmpty)
                          Text('لا تشمل: ${o.explicitExclusions.join('، ')}', style: TextStyle(fontSize: 14, color: t.muted)),
                        const SizedBox(height: 12),
                        FilledButton(
                          key: ValueKey('book-${o.id}'),
                          onPressed: () => context.push(signedIn ? '/book/${p.id}?offering=${o.id}' : '/login'),
                          child: const Text('احجز موعداً'),
                        ),
                      ],
                    ),
                  ),
                ),
            const SizedBox(height: 12),
            _VerifiedMeaning(verification: p.verification),
            const SizedBox(height: 16),
            SanadCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('لاحظت مخالفة؟', style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Text(
                    'انتحال صفة، ادعاء علاجي، طلب مال، أو شيء من علامات المشعوذين — أبلغنا، ونراجعه.',
                    style: TextStyle(fontSize: 14, height: 1.75, color: t.muted),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    key: const ValueKey('report-provider'),
                    // البلاغ يطلب الدخول؛ الزائر يمر بشاشة الدخول أولاً
                    onPressed: () => context.push(signedIn ? '/report?targetType=ProviderProfile&targetId=${p.id}' : '/login'),
                    child: const Text('أبلغ عن مخالفة'),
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

/// ما الذي تحققنا منه فعلاً — نظير VerifiedMeaning في DirectoryPages.tsx.
class _VerifiedMeaning extends ConsumerWidget {
  const _VerifiedMeaning({required this.verification});
  final Verification verification;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t;
    final v = verification;
    final doc = v.documentType == null ? 'مستنداً شرعياً' : ref.read(contentProvider).label('documentType.${v.documentType}');
    final style = TextStyle(fontSize: 14, height: 1.75, color: t.muted);
    return SanadCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('ما معنى «موثّق»؟', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text('راجع منسق في سند $doc وجهة إصداره.', style: style),
          if (v.lastCheckedAtUtc != null) Text('آخر مراجعة: ${formatDate(v.lastCheckedAtUtc!)}', style: style),
          if (v.expiresAtUtc != null) Text('صالح حتى: ${formatDate(v.expiresAtUtc!)}، ثم يختفي الملف حتى يُجدَّد.', style: style),
          if (v.isConditional) Text('اعتماد مشروط: ما زال أمامه استكمال إداري.', style: style),
          Text('التوثيق إداري: لا يقيّم الكفاءة ولا يعد بنتيجة، والشفاء بيد الله وحده.', style: style),
        ],
      ),
    );
  }
}

/// ضوابط الجلسة الشرعية — نظير SessionExpectations في DirectoryPages.tsx.
class _SessionExpectations extends StatelessWidget {
  const _SessionExpectations();

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    const points = [
      'قراءة جهرية تسمعها: القرآن والأدعية الثابتة، بلا كلام غير مفهوم.',
      'لا خلوة: تحضر المرأة مع محرم، ولا لمس ولا كشف لما لا يحلّ.',
      'لا سؤال عن اسم الأم، ولا طلب أثر أو صورة، ولا تشخيص بالغيب.',
      'الخدمات في سند مجانية، ولا يُطلب منك مال عبر المنصة.',
    ];
    return SanadCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('ما تتوقعه في الجلسة', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          for (final p in points)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text('✓ $p', style: const TextStyle(fontSize: 14, height: 1.75)),
            ),
          const SizedBox(height: 4),
          Text('إن رأيت خلاف ذلك فأوقف الجلسة وأبلغنا.', style: TextStyle(fontSize: 14, height: 1.75, color: t.muted)),
          TextButton(
            key: const ValueKey('sorcerer-signs'),
            onPressed: () => context.go('/awareness/guide/kuhhan'),
            style: TextButton.styleFrom(padding: EdgeInsets.zero, foregroundColor: t.primary),
            child: const Text('علامات الساحر المتستّر بالرقية', style: TextStyle(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}

class OrganizationScreen extends ConsumerWidget {
  const OrganizationScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t;
    final content = ref.watch(contentProvider);
    final org = ref.watch(organizationProvider(id));

    return Scaffold(
      appBar: AppBar(),
      body: org.when(
        loading: () => const Loading(),
        error: (e, _) => ListView(
          padding: const EdgeInsets.all(16),
          children: [ErrorState(error: e, onRetry: () => ref.invalidate(organizationProvider(id)))],
        ),
        data: (o) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
          children: [
            SanadCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(o.displayName, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                  ),
                  if (o.displayName != o.legalName) Text(o.legalName, style: TextStyle(color: t.muted)),
                  const SizedBox(height: 8),
                  VerificationChip(verification: o.verification),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      SanadBadge(tone: 'primary', label: content.label('track.${o.track}')),
                      if (o.city != null) SanadBadge(label: o.city!),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(o.publicDescription, style: const TextStyle(height: 2)),
                  if (o.verificationSourceUrl != null)
                    TextButton(
                      onPressed: () => ref.read(outboundProvider).openUrl(Uri.parse(o.verificationSourceUrl!)),
                      style: TextButton.styleFrom(padding: EdgeInsets.zero, foregroundColor: t.primary),
                      child: const Text('مصدر التحقق الرسمي', style: TextStyle(fontSize: 14, decoration: TextDecoration.underline)),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Semantics(
              header: true,
              child: const Text('مقدّمو الخدمة في هذه الجهة', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            ),
            const SizedBox(height: 12),
            if (o.providers.isEmpty)
              const EmptyState(title: 'لا مقدّمي خدمة منشورين بعد')
            else
              for (final p in o.providers)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: DirectoryCard(item: p),
                ),
          ],
        ),
      ),
    );
  }
}
