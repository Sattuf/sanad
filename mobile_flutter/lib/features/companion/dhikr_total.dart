import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/session.dart';
import 'companion_store.dart';

/*
  عدّاد الذكر عبر حياة التطبيق — مجموع لكل ذكر (أستغفر الله، لا إله إلا الله… بمفاتيح sakina.ts)،
  ودلو «wird» لضغطات قارئ الورد وعدّادات جلسة الرقية. يُحفظ على الجهاز، ومع تسجيل الدخول يُزامَن مع الحساب
  (`/api/v1/me/dhikr`) فيتابعه المستخدم من أي جهاز ويصفّر أي ذكر متى شاء.
  الجهاز يرسل الزيادات التي تراكمت عنده لا المجموع، فلا يطغى جهاز على آخر ولا يضيع عدّ بلا اتصال.
*/
const dhikrTalliesKey = 'sanad.dhikr.tallies.v1';

/// المفتاح القديم (مجموع واحد على الجهاز) — يُنقل مرة واحدة إلى دلو [wirdDhikrKey].
const dhikrTotalKey = 'sanad.dhikr.total';

/// ضغطات العدّاد التي لا تخص ذكراً بعينه (قارئ الورد وجلسة الرقية).
const wirdDhikrKey = 'wird';

class DhikrTalliesState {
  const DhikrTalliesState({
    this.totals = const {},
    this.pending = const {},
    this.resets = const {},
  });

  /// المجموع المعروض لكل ذكر (من الحساب + ما لم يُرسل بعد).
  final Map<String, int> totals;

  /// زيادات لم تصل الحساب بعد.
  final Map<String, int> pending;

  /// أذكار صُفّرت على الجهاز ولم يصل تصفيرها الحساب بعد.
  final Set<String> resets;

  int of(String key) => totals[key] ?? 0;
  int get all => totals.values.fold(0, (a, b) => a + b);

  Map<String, Object> toJson() => {
    'totals': totals,
    'pending': pending,
    'resets': resets.toList(),
  };

  static DhikrTalliesState fromJson(Map<String, dynamic> j) =>
      DhikrTalliesState(
        totals: _ints(j['totals']),
        pending: _ints(j['pending']),
        resets: {...((j['resets'] as List?) ?? const []).cast<String>()},
      );

  static Map<String, int> _ints(Object? m) =>
      ((m as Map<String, dynamic>?) ?? const {}).map(
        (k, v) => MapEntry(k, (v as num).toInt()),
      );
}

class DhikrTallies extends Notifier<DhikrTalliesState> {
  Timer? _timer;
  bool _syncing = false;

  @override
  DhikrTalliesState build() {
    ref.onDispose(() => _timer?.cancel());
    // عند تسجيل الدخول: تُرسل ضغطات الجهاز إلى الحساب ثم يُعرض مجموع الحساب
    ref.listen(signedInProvider, (prev, next) {
      if (next && prev != true) _schedule(Duration.zero);
    });
    final prefs = ref.read(prefsProvider);
    var s = const DhikrTalliesState();
    try {
      final raw = prefs.getString(dhikrTalliesKey);
      if (raw != null) {
        s = DhikrTalliesState.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      }
    } catch (_) {
      // تخزين تالف: نبدأ من الصفر بدل أن تتعطل الشاشة
    }
    final legacy = prefs.getInt(dhikrTotalKey);
    if (legacy != null && legacy > 0) {
      s = DhikrTalliesState(
        totals: {...s.totals, wirdDhikrKey: s.of(wirdDhikrKey) + legacy},
        pending: {
          ...s.pending,
          wirdDhikrKey: (s.pending[wirdDhikrKey] ?? 0) + legacy,
        },
        resets: s.resets,
      );
      prefs.setString(dhikrTalliesKey, jsonEncode(s.toJson()));
      prefs.remove(dhikrTotalKey);
    }
    if (ref.read(signedInProvider)) _schedule(Duration.zero);
    return s;
  }

  void _save(DhikrTalliesState s) {
    state = s;
    ref.read(prefsProvider).setString(dhikrTalliesKey, jsonEncode(s.toJson()));
  }

  void _schedule(Duration after) {
    _timer?.cancel();
    _timer = Timer(after, sync);
  }

  void add(String key, [int n = 1]) {
    _save(
      DhikrTalliesState(
        totals: {...state.totals, key: state.of(key) + n},
        pending: {...state.pending, key: (state.pending[key] ?? 0) + n},
        resets: state.resets,
      ),
    );
    if (ref.read(signedInProvider)) _schedule(const Duration(seconds: 2));
  }

  /// تصفير ذكر واحد — على الجهاز فوراً، وفي الحساب حين يتوفر الاتصال.
  Future<void> reset(String key) async {
    _save(
      DhikrTalliesState(
        totals: {...state.totals, key: 0},
        pending: {...state.pending}..remove(key),
        resets: {...state.resets, key},
      ),
    );
    if (ref.read(signedInProvider)) await sync();
  }

  /// يرسل التصفير ثم الزيادات المعلّقة ويأخذ مجموع الحساب. بلا اتصال: يبقى المعلّق لمحاولة لاحقة.
  Future<void> sync() async {
    if (_syncing || !ref.read(signedInProvider)) return;
    _syncing = true;
    var ok = false;
    final api = ref.read(apiProvider);
    try {
      Map<String, dynamic>? server;
      for (final key in state.resets.toList()) {
        server = await api.del<Map<String, dynamic>>(
          '/api/v1/me/dhikr/${Uri.encodeComponent(key)}',
        );
        _save(
          DhikrTalliesState(
            totals: state.totals,
            pending: state.pending,
            resets: {...state.resets}..remove(key),
          ),
        );
      }
      final sent = {...state.pending}..removeWhere((_, v) => v <= 0);
      if (sent.isNotEmpty) {
        server = await api.post<Map<String, dynamic>>(
          '/api/v1/me/dhikr',
          body: {'increments': sent},
        );
        final left = {...state.pending};
        sent.forEach((k, v) {
          final rest = (left[k] ?? 0) - v;
          rest > 0 ? left[k] = rest : left.remove(k);
        });
        _save(
          DhikrTalliesState(
            totals: state.totals,
            pending: left,
            resets: state.resets,
          ),
        );
      }
      server ??= await api.get<Map<String, dynamic>>('/api/v1/me/dhikr');
      final remote = DhikrTalliesState._ints(server['totals']);
      // مجموع الحساب + ما تراكم على الجهاز أثناء الطلب
      final totals = {...remote};
      state.pending.forEach((k, v) => totals[k] = (totals[k] ?? 0) + v);
      for (final k in state.resets) {
        totals[k] = state.pending[k] ?? 0;
      }
      _save(
        DhikrTalliesState(
          totals: totals,
          pending: state.pending,
          resets: state.resets,
        ),
      );
      ok = true;
    } catch (_) {
      // بلا اتصال أو انتهت الجلسة: يبقى المعلّق على الجهاز ويُرسل في المرة القادمة
    } finally {
      _syncing = false;
    }
    // ضغطات وصلت أثناء الطلب
    if (ok && state.pending.isNotEmpty) _schedule(const Duration(seconds: 2));
  }
}

final dhikrTalliesProvider = NotifierProvider<DhikrTallies, DhikrTalliesState>(
  DhikrTallies.new,
);
