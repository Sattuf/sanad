import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/session.dart';
import '../companion/companion_store.dart' show prefsProvider, todayProvider;
import 'plan_models.dart';

/*
  خطط الشيوخ: القراءة عامة بلا حساب، والتسجيل والتقدّم محليان أولاً (يعملان بلا حساب وبلا اتصال بعد أول تحميل للخطة)،
  ويُزامَنان مع الحساب لمن دخل: الأيام المكتملة تُدمج بالاتحاد فلا يضيع يوم.
*/

const _base = '/api/v1';
const _enrollmentKey = 'sanad.plans.enrollment.v1';
const _listKey = 'sanad.plans.list.v1';
String _planKey(String id) => 'sanad.plans.plan.$id.v1';
String _countsKey(String planId, int day) => 'sanad.plans.counts.$planId.$day';

/// نتيجة قراءة: القيمة، وهل هي نسخة محفوظة لتعذّر الاتصال.
typedef PlanRead<T> = ({T value, bool stale});

final publicPlansProvider = FutureProvider.autoDispose<PlanRead<List<PlanSummary>>>((ref) async {
  final prefs = ref.read(prefsProvider);
  try {
    final raw = await ref.read(apiProvider).get<List<dynamic>>('$_base/public/companion/plans', auth: false);
    await prefs.setString(_listKey, jsonEncode(raw));
    return (value: _summaries(raw), stale: false);
  } on ApiError catch (e) {
    final c = prefs.getString(_listKey);
    if (e.status != 0 || c == null) rethrow;
    return (value: _summaries(jsonDecode(c) as List), stale: true);
  }
});

List<PlanSummary> _summaries(List<dynamic> raw) => [for (final p in raw.cast<Map<String, dynamic>>()) PlanSummary.fromJson(p)];

/// خطة كاملة بأيامها. تُحفظ نسختها لتُقرأ بلا اتصال (وردك لا يتوقف لانقطاع الشبكة).
final planDetailProvider = FutureProvider.autoDispose.family<PlanRead<Plan>, String>((ref, id) async {
  final prefs = ref.read(prefsProvider);
  try {
    final raw = await ref.read(apiProvider).get<Map<String, dynamic>>('$_base/public/companion/plans/$id', auth: false);
    await prefs.setString(_planKey(id), jsonEncode(raw));
    return (value: Plan.fromJson(raw), stale: false);
  } on ApiError catch (e) {
    final c = prefs.getString(_planKey(id));
    if (e.status != 0 || c == null) rethrow;
    return (value: Plan.fromJson(jsonDecode(c) as Map<String, dynamic>), stale: true);
  }
});

class PlanEnrollmentNotifier extends Notifier<PlanEnrollment?> {
  ApiClient get _api => ref.read(apiProvider);

  @override
  PlanEnrollment? build() {
    final raw = ref.read(prefsProvider).getString(_enrollmentKey);
    if (raw == null) return null;
    try {
      return PlanEnrollment.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null; // تخزين تالف: لا خطة، ولا يُمنع التطبيق
    }
  }

  void _set(PlanEnrollment? e) {
    state = e;
    final prefs = ref.read(prefsProvider);
    e == null ? prefs.remove(_enrollmentKey) : prefs.setString(_enrollmentKey, jsonEncode(e.toJson()));
  }

  /// يبدأ [plan] على هذا الجهاز، ويحلّ محل الخطة الجارية. لمن دخل: يُبلَّغ الحساب أيضاً.
  Future<void> start(Plan plan) async {
    _set(PlanEnrollment(
      planId: plan.id,
      planKey: plan.key,
      planVersion: plan.version,
      durationDays: plan.durationDays,
      title: plan.title,
      authorName: plan.author.displayName,
      startedAt: DateTime.now().toUtc().toIso8601String(),
    ));
    await _push();
  }

  Future<void> stop() async {
    final had = state?.remoteId != null;
    _set(null);
    if (had && ref.read(signedInProvider)) {
      try {
        await _api.del<Object?>('$_base/me/companion/enrollment');
      } catch (_) {/* تبقى في الحساب حتى تُزامَن لاحقاً */}
    }
  }

  /// يُتمّ ورد اليوم (إن اكتملت بنوده واليوم لم يُتمّ) ويحفظ التقدّم في الحساب.
  Future<void> completeDay() async {
    final e = state;
    if (e == null) return;
    final next = e.completeDay(ref.read(todayProvider));
    if (identical(next, e)) return;
    _set(next);
    await _progress();
  }

  Future<void> _push() async {
    final e = state;
    if (e == null || !ref.read(signedInProvider)) return;
    try {
      final r = await _api.post<Map<String, dynamic>>('$_base/me/companion/enrollment', body: {
        'planId': e.planId,
        'reminder': null,
        'completedDays': e.completedDays,
        'lastCompletedOn': e.lastCompletedOn,
      });
      if (state?.planId == e.planId) _set(state!.copyWith(remoteId: r['id'] as String));
    } on ApiError {/* تُعاد المزامنة عند فتح الخطط */}
  }

  Future<void> _progress() async {
    final e = state;
    if (e == null || !ref.read(signedInProvider)) return;
    if (e.remoteId == null) return _push();
    try {
      await _api.put<Object?>('$_base/me/companion/enrollment/${e.remoteId}/progress', body: {'completedDays': e.completedDays, 'lastCompletedOn': e.lastCompletedOn});
    } on ApiError {/* تُدمج الأيام عند المزامنة التالية */}
  }

  /// مزامنة صامتة مع الحساب: خطة الحساب تُتبنّى على جهاز بلا خطة، وأيام الخطة نفسها تُدمج، وخطة هذا الجهاز تغلب خطة الحساب المختلفة.
  Future<void> sync() async {
    if (!ref.read(signedInProvider)) return;
    try {
      final res = await _api.get<Map<String, dynamic>>('$_base/me/companion/enrollment');
      final remote = res['enrollment'] as Map<String, dynamic>?;
      final local = state;
      if (remote == null) {
        if (local != null) await _push();
        return;
      }
      final remoteDays = (remote['completedDays'] as List).cast<int>();
      final remoteLast = remote['lastCompletedOn'] as String?;
      final rid = remote['id'] as String;
      if (local == null) {
        final raw = await _api.get<Map<String, dynamic>>('$_base/public/companion/plans/${remote['planId']}', auth: false);
        final plan = Plan.fromJson(raw);
        await ref.read(prefsProvider).setString(_planKey(plan.id), jsonEncode(raw)); // لتُقرأ بلا اتصال
        _set(PlanEnrollment(
          planId: plan.id,
          planKey: plan.key,
          planVersion: plan.version,
          durationDays: plan.durationDays,
          title: plan.title,
          authorName: plan.author.displayName,
          startedAt: remote['startedAtUtc'] as String,
          completedDays: remoteDays,
          lastCompletedOn: remoteLast,
          remoteId: rid,
        ));
      } else if (local.planId == remote['planId']) {
        final merged = local.mergeDays(remoteDays, remoteLast).copyWith(remoteId: rid);
        _set(merged);
        if (merged.completedDays.length > remoteDays.length || merged.lastCompletedOn != remoteLast) await _progress();
      } else {
        await _push();
      }
    } on ApiError {/* بلا اتصال: يعمل الجهاز بما عنده */}
  }
}

final planEnrollmentProvider = NotifierProvider<PlanEnrollmentNotifier, PlanEnrollment?>(PlanEnrollmentNotifier.new);

/// عدّاد قراءة بنود يوم من خطة (مفتاح: بند ← عدد المرات)، محفوظ على الجهاز.
class PlanDayCounts extends Notifier<Map<int, int>> {
  PlanDayCounts(this.arg);
  final String arg; // 'planId:day'

  String get _key {
    final i = arg.lastIndexOf(':');
    return _countsKey(arg.substring(0, i), int.parse(arg.substring(i + 1)));
  }

  @override
  Map<int, int> build() {
    final raw = ref.read(prefsProvider).getString(_key);
    if (raw == null) return const {};
    try {
      return (jsonDecode(raw) as Map<String, dynamic>).map((k, v) => MapEntry(int.parse(k), (v as num).toInt()));
    } catch (_) {
      return const {};
    }
  }

  void bump(int index, int target) {
    final n = (state[index] ?? 0) + 1;
    if (n > target) return;
    state = {...state, index: n};
    ref.read(prefsProvider).setString(_key, jsonEncode(state.map((k, v) => MapEntry('$k', v))));
  }
}

final planDayCountsProvider = NotifierProvider.family<PlanDayCounts, Map<int, int>, String>(PlanDayCounts.new);
String planDayKey(String planId, int day) => '$planId:$day';
