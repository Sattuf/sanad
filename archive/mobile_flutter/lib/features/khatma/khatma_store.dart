import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/session.dart';
import '../companion/companion_store.dart' show prefsProvider;
import 'khatma_models.dart';

/*
  الختمة من الخادم (/api/v1/me/companion/khatmas). آخر نسخة تُحفظ على الجهاز للقراءة دون اتصال؛ لا كتابة دون اتصال
  (الأجزاء المشتركة تحتاج الخادم حتى لا يختار عضوان الجزء نفسه).
*/

const _listKey = 'sanad.khatma.list.v1';
String _itemKey(String id) => 'sanad.khatma.$id.v1';

/// نتيجة قراءة: الختمة، وهل هي نسخة محفوظة لتعذّر الاتصال.
typedef Read<T> = ({T value, bool stale});

class KhatmaRepository {
  KhatmaRepository(this._ref);
  final Ref _ref;

  ApiClient get _api => _ref.read(apiProvider);
  static const _base = '/api/v1/me/companion';

  String? _cached(String key) => _ref.read(prefsProvider).getString(key);
  Future<void> _store(String key, Object? json) => _ref.read(prefsProvider).setString(key, jsonEncode(json));

  Future<Read<List<Khatma>>> list() async {
    try {
      final raw = await _api.get<List<dynamic>>('$_base/khatmas');
      await _store(_listKey, raw);
      return (value: _parseList(raw), stale: false);
    } on ApiError catch (e) {
      final c = _cached(_listKey);
      if (e.status != 0 || c == null) rethrow;
      return (value: _parseList(jsonDecode(c) as List), stale: true);
    }
  }

  Future<Read<Khatma>> get(String id) async {
    try {
      final raw = await _api.get<Map<String, dynamic>>('$_base/khatmas/$id');
      await _store(_itemKey(id), raw);
      return (value: Khatma.fromJson(raw), stale: false);
    } on ApiError catch (e) {
      final c = _cached(_itemKey(id));
      if (e.status != 0 || c == null) rethrow;
      return (value: Khatma.fromJson(jsonDecode(c) as Map<String, dynamic>), stale: true);
    }
  }

  Future<Khatma> create({required bool group, required String title, String? intention, String? targetDate, required String displayName}) async {
    final raw = await _api.post<Map<String, dynamic>>('$_base/khatmas', body: {
      'mode': group ? 'Group' : 'Solo',
      'title': title,
      'intention': intention,
      'targetDate': targetDate,
      'displayName': displayName,
    });
    await _store(_itemKey(raw['id'] as String), raw);
    return Khatma.fromJson(raw);
  }

  Future<Khatma> act(String id, KhatmaAction action, {List<int>? juz, String? memberKey}) async {
    final raw = await _api.post<Map<String, dynamic>>('$_base/khatmas/$id/actions', body: {
      'action': _name(action),
      'juz': juz,
      'memberKey': memberKey,
    });
    await _store(_itemKey(id), raw);
    return Khatma.fromJson(raw);
  }

  Future<void> delete(String id) async {
    await _api.del<Object?>('$_base/khatmas/$id');
    await forget(id);
  }

  /// بعد مغادرة أو حذف: لا نسخة محفوظة لختمة لم تعد لي.
  Future<void> forget(String id) => _ref.read(prefsProvider).remove(_itemKey(id));

  Future<InvitePreview> preview(String code) async =>
      InvitePreview.fromJson(await _api.get<Map<String, dynamic>>('$_base/invites/${Uri.encodeComponent(code)}'));

  Future<Khatma> join(String code, String displayName) async {
    final raw = await _api.post<Map<String, dynamic>>('$_base/invites/${Uri.encodeComponent(code)}/join', body: {'displayName': displayName});
    await _store(_itemKey(raw['id'] as String), raw);
    return Khatma.fromJson(raw);
  }

  List<Khatma> _parseList(List<dynamic> raw) => [for (final k in raw.cast<Map<String, dynamic>>()) Khatma.fromJson(k)];

  static String _name(KhatmaAction a) => switch (a) {
        KhatmaAction.markDone => 'MarkDone',
        KhatmaAction.markUndone => 'MarkUndone',
        KhatmaAction.claim => 'Claim',
        KhatmaAction.release => 'Release',
        KhatmaAction.distribute => 'Distribute',
        KhatmaAction.newRound => 'NewRound',
        KhatmaAction.rotateInvite => 'RotateInvite',
        KhatmaAction.leave => 'Leave',
        KhatmaAction.removeMember => 'RemoveMember',
      };
}

final khatmaRepositoryProvider = Provider<KhatmaRepository>(KhatmaRepository.new);

/// قائمة ختماتي. تُعاد قراءتها عند الدخول أو الخروج من الحساب.
final khatmaListProvider = FutureProvider.autoDispose<Read<List<Khatma>>>((ref) async {
  ref.watch(signedInProvider);
  return ref.read(khatmaRepositoryProvider).list();
});
