import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_update/in_app_update.dart';

import '../../core/audio.dart';
import '../../core/platform_services.dart';
import '../../core/session.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../../ui/v2.dart';
import '../companion/companion_store.dart';
import '../journal/journal_store.dart';

/*
  التحديث الإجباري (docs/production-readiness.md «توافق الإصدارات»): الخادم يعلن أدنى إصدار مدعوم
  (/api/v1/public/app/min-version، MobileApp:MinVersion)، وإصدار أقدم منه يُحجب بشاشة «تحديث مطلوب»
  حتى يُحدَّث. هذه وسيلة إلزام المستخدمين بالتحديث إن ظهرت ثغرة في إصدار منشور.

  - الفحص لا يؤخّر الإقلاع ولا يحجب شيئاً إن تعذّر (التطبيق يعمل بلا شبكة): الحجب يحتاج رداً صريحاً من الخادم.
  - آخر ردّ محفوظ على الجهاز، فإصدار حُجب يبقى محجوباً بلا شبكة، ويُرفع الحجب حين يُحدَّث التطبيق أو يخفض الخادم الحد.
  - نص الشاشة محايد دائماً (لا «سند» ولا محتوى)، فلا يحتاج الوضع المتحفّظ معالجة خاصة.

  التحديث من Google Play (يعمل في الوضع بلا خادم أيضاً): عند الفتح وعند كل عودة (مرة كل ٦ ساعات على الأكثر)
  يسأل التطبيق Play مباشرة: هل في المتجر إصدار أحدث؟
  - إن وُجد: شريط لطيف «تحديث جديد متاح» بزر «حدّث الآن» يفتح شاشة التحديث من Play نفسه (تنزيل وتثبيت وإعادة تشغيل)،
    و«لاحقاً» يؤجّله ثلاثة أيام لهذا الإصدار.
  - إن رُفع الإصدار في Play Console بأولوية ٤ أو ٥ (in-app update priority): تُفتح شاشة Play مباشرة بلا سؤال، للتحديثات العاجلة.
  - يعمل فقط حين يكون التطبيق مثبّتاً من Google Play (الاختبار المغلق أيضاً)؛ غير ذلك لا يظهر شيء.
*/

/// إصدار التطبيق (versionName) — يطابق `version` في pubspec.yaml بلا رقم البناء، وتحرسه test/app_update_test.dart.
const appVersion = '1.2.0';

final appVersionProvider = Provider<String>((ref) => appVersion);

const _prefsKey = 'sanad.update.v1';
const _androidStoreFallback = 'https://play.google.com/store/apps/details?id=app.sanad';

/// يقارن إصدارين بصيغة 1.2.3: سالب إن كان [a] أقدم، وصفر إن تساويا. ما بعد «+» أو «-» (رقم البناء واللاحقة) يُهمل،
/// وجزء ناقص أو غير رقمي يُعدّ صفراً — فقيمة تالفة من الخادم لا تحجب أحداً.
int compareVersions(String a, String b) {
  List<int> parts(String v) =>
      v.split(RegExp(r'[+\-]')).first.split('.').map((s) => int.tryParse(s.trim()) ?? 0).toList();
  final (x, y) = (parts(a), parts(b));
  for (var i = 0; i < 3; i++) {
    final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
    if (d != 0) return d.sign;
  }
  return 0;
}

/// أدنى إصدار مدعوم كما أعلنه الخادم لهذه المنصة، ورابط المتجر إن وُجد.
typedef UpdateRequirement = ({String minVersion, Uri? storeUrl});

/// رابط المتجر من الخادم يُقبل بـ https فقط؛ غير ذلك يُهمل (ولأندرويد رابط Play الثابت).
Uri? _storeUrl(Object? raw, {required bool ios}) {
  final uri = raw is String ? Uri.tryParse(raw.trim()) : null;
  if (uri != null && uri.scheme == 'https' && uri.host.isNotEmpty) return uri;
  return ios ? null : Uri.parse(_androidStoreFallback);
}

class AppUpdateNotifier extends Notifier<UpdateRequirement?> {
  DateTime? _checkedAt;

  bool get _ios => defaultTargetPlatform == TargetPlatform.iOS;

  /// الحالة: المطلوب إن كان هذا الإصدار أقدم من الحد، وإلا null.
  @override
  UpdateRequirement? build() => _required(_cached());

  UpdateRequirement? _cached() {
    try {
      final m = jsonDecode(ref.read(prefsProvider).getString(_prefsKey) ?? '') as Map<String, dynamic>;
      return (minVersion: m['min'] as String, storeUrl: _storeUrl(m['url'], ios: _ios));
    } catch (_) {
      return null;
    }
  }

  UpdateRequirement? _required(UpdateRequirement? r) =>
      r != null && compareVersions(ref.read(appVersionProvider), r.minVersion) < 0 ? r : null;

  /// يسأل الخادم عن الحد. [force] يتجاوز مهلة الساعة بين فحصين (عند الحجب نفحص مع كل عودة للتطبيق).
  Future<void> check({bool force = false}) async {
    final now = ref.read(clockProvider)();
    if (!force && state == null && _checkedAt != null && now.difference(_checkedAt!) < const Duration(hours: 1)) return;
    final Map<String, dynamic> res;
    try {
      res = await ref.read(apiProvider).get<Map<String, dynamic>>('/api/v1/public/app/min-version', auth: false);
    } catch (_) {
      return; // بلا شبكة أو ردّ غير متوقع: يبقى آخر ما عُرف
    }
    if (!ref.mounted) return;
    final min = res[_ios ? 'ios' : 'android'];
    if (min is! String) return;
    _checkedAt = now;
    final url = res[_ios ? 'iosStoreUrl' : 'androidStoreUrl'];
    await ref.read(prefsProvider).setString(_prefsKey, jsonEncode({'min': min, 'url': url is String ? url : null}));
    if (!ref.mounted) return;
    state = _required((minVersion: min, storeUrl: _storeUrl(url, ios: _ios)));
  }
}

final appUpdateProvider = NotifierProvider<AppUpdateNotifier, UpdateRequirement?>(AppUpdateNotifier.new);

// ── التحديث من Google Play ──────────────────────────────────────────────────

/// إصدار أحدث في Google Play: أولويته (٠–٥ من Play Console) ورقم بنائه.
typedef StoreUpdate = ({int priority, bool immediateAllowed, int? versionCode});

abstract class StoreUpdates {
  /// يسأل Play عن إصدار أحدث؛ null إن لم يوجد أو تعذّر السؤال.
  Future<StoreUpdate?> check();

  /// يفتح شاشة التحديث من Google Play. يعيد true إن اكتمل.
  Future<bool> install();
}

class PlayStoreUpdates implements StoreUpdates {
  @override
  Future<StoreUpdate?> check() async {
    try {
      final info = await InAppUpdate.checkForUpdate();
      if (info.updateAvailability != UpdateAvailability.updateAvailable) return null;
      return (priority: info.updatePriority, immediateAllowed: info.immediateUpdateAllowed, versionCode: info.availableVersionCode);
    } catch (_) {
      return null; // غير مثبّت من Play، أو بلا شبكة
    }
  }

  @override
  Future<bool> install() async {
    try {
      return await InAppUpdate.performImmediateUpdate() == AppUpdateResult.success;
    } catch (_) {
      return false;
    }
  }
}

class NoStoreUpdates implements StoreUpdates {
  @override
  Future<StoreUpdate?> check() async => null;
  @override
  Future<bool> install() async => false;
}

final storeUpdatesProvider = Provider<StoreUpdates>((ref) => !kIsWeb && Platform.isAndroid ? PlayStoreUpdates() : NoStoreUpdates());

const _storeDismissKey = 'sanad.update.store.later';
const storeUpdateSnooze = Duration(days: 3);
const _storeCheckEvery = Duration(hours: 6);

/// الحالة: تحديث متاح لم يؤجّله المستخدم، أو null.
class StoreUpdateNotifier extends Notifier<StoreUpdate?> {
  DateTime? _checkedAt;

  @override
  StoreUpdate? build() => null;

  Future<void> check() async {
    final now = ref.read(clockProvider)();
    if (_checkedAt != null && now.difference(_checkedAt!) < _storeCheckEvery) return;
    _checkedAt = now;
    final u = await ref.read(storeUpdatesProvider).check();
    if (!ref.mounted || u == null) return;
    if (u.priority >= 4 && u.immediateAllowed) {
      await install(); // عاجل: شاشة Play مباشرة
      return;
    }
    if (_snoozed(u, now)) return;
    state = u;
  }

  bool _snoozed(StoreUpdate u, DateTime now) {
    try {
      final m = jsonDecode(ref.read(prefsProvider).getString(_storeDismissKey) ?? '') as Map<String, dynamic>;
      return m['code'] == u.versionCode && now.difference(DateTime.parse(m['at'] as String)) < storeUpdateSnooze;
    } catch (_) {
      return false;
    }
  }

  Future<void> install() async {
    state = null;
    await ref.read(storeUpdatesProvider).install();
  }

  Future<void> later() async {
    final u = state;
    state = null;
    if (u == null) return;
    await ref.read(prefsProvider).setString(_storeDismissKey, jsonEncode({'code': u.versionCode, 'at': ref.read(clockProvider)().toIso8601String()}));
  }
}

final storeUpdateProvider = NotifierProvider<StoreUpdateNotifier, StoreUpdate?>(StoreUpdateNotifier.new);

/// يحيط بالتطبيق كله (MaterialApp.builder): يفحص عند الفتح وعند كل عودة من الخلفية،
/// وحين يُطلب التحديث يستبدل بالتطبيق شاشة «تحديث مطلوب» — فلا يبقى شيء من الشاشات في الشجرة.
class UpdateGate extends ConsumerStatefulWidget {
  const UpdateGate({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<UpdateGate> createState() => _UpdateGateState();
}

class _UpdateGateState extends ConsumerState<UpdateGate> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(appUpdateProvider.notifier).check();
      ref.read(storeUpdateProvider.notifier).check();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    ref.read(appUpdateProvider.notifier).check();
    ref.read(storeUpdateProvider.notifier).check();
  }

  @override
  Widget build(BuildContext context) {
    // عند الحجب: يتوقف الصوت (لا أزرار تحكّم له بعد الآن) وتُقفل المذكّرة
    ref.listen(appUpdateProvider, (_, required) {
      if (required == null) return;
      ref.read(recitationAudioProvider).stop();
      ref.read(journalProvider.notifier).lock();
    });
    final required = ref.watch(appUpdateProvider);
    if (required != null) return UpdateRequiredScreen(requirement: required);
    final store = ref.watch(storeUpdateProvider);
    if (store == null) return widget.child;
    return Stack(
      children: [
        widget.child,
        Positioned(left: 12, right: 12, top: MediaQuery.paddingOf(context).top + 8, child: const _StoreUpdateBanner()),
      ],
    );
  }
}

/// «تحديث جديد متاح» — نص محايد (بلا اسم التطبيق) فيناسب الوضع المتحفّظ.
class _StoreUpdateBanner extends ConsumerWidget {
  const _StoreUpdateBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.p;
    final n = ref.read(storeUpdateProvider.notifier);
    return Semantics(
      liveRegion: true,
      child: Material(
        key: const ValueKey('store-update-banner'),
        color: p.card,
        elevation: 6,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.system_update_rounded, color: p.clay),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('تحديث جديد متاح', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.ink)),
                        Text('يأخذ لحظات، وكل ما حفظته يبقى كما هو.', style: TextStyle(fontSize: 13, height: 1.6, color: p.muted)),
                      ],
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(key: const ValueKey('store-update-later'), onPressed: n.later, child: const Text('لاحقاً')),
                  const SizedBox(width: 4),
                  FilledButton(key: const ValueKey('store-update-now'), onPressed: n.install, child: const Text('حدّث الآن')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class UpdateRequiredScreen extends ConsumerWidget {
  const UpdateRequiredScreen({super.key, required this.requirement});
  final UpdateRequirement requirement;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.p;
    final store = requirement.storeUrl;
    return Scaffold(
      backgroundColor: p.paper,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: Semantics(
              liveRegion: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.system_update_rounded, size: 56, color: p.clay),
                  const SizedBox(height: 20),
                  Semantics(
                    header: true,
                    child: Text(
                      'تحديث مطلوب',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontFamily: kNaskh, fontSize: 30, height: 1.3, fontWeight: FontWeight.w700, color: p.ink),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'هذا الإصدار من التطبيق لم يعد مدعوماً. حدّثه لتواصل استخدامه بأمان.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 16, height: 1.8, color: p.ink2),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'كل ما حفظته على جهازك يبقى كما هو بعد التحديث.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, height: 1.8, color: p.muted),
                  ),
                  const SizedBox(height: 28),
                  if (store != null)
                    GoldButton(
                      key: const ValueKey('update-app'),
                      label: 'تحديث التطبيق',
                      icon: Icons.open_in_new_rounded,
                      expand: true,
                      onPressed: () => ref.read(outboundProvider).openUrl(store),
                    )
                  else
                    Text(
                      'افتح متجر التطبيقات وحدّث التطبيق من هناك.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 15, height: 1.8, fontWeight: FontWeight.w600, color: p.ink),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
