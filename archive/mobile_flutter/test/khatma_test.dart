import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sanad/core/features.dart';
import 'package:sanad/features/khatma/khatma_models.dart';

import 'today_screen_test.dart' show FakeDevice, FakeServer, jsonBody, pumpApp, signedInServer;

/*
  الختمة: القائمة، الإنشاء، الانضمام برمز، وشاشة الختمة (فردية وجماعية) — بخادم وهمي بعقد الخادم الحقيقي.
*/

Map<String, Object?> _khatma({
  String id = 'k1',
  String mode = 'Group',
  String title = 'ختمة الأسرة',
  String? intention,
  bool isOwner = true,
  Map<int, ({String? key, bool mine, bool done})> juz = const {},
  List<Map<String, Object?>>? members,
  String? inviteCode = 'ABCDE23456',
}) {
  var done = 0;
  final list = <Map<String, Object?>>[];
  for (var i = 1; i <= 30; i++) {
    final j = juz[i];
    if (j?.done ?? false) done++;
    list.add({'index': i, 'memberKey': j?.key, 'isMine': j?.mine ?? false, 'done': j?.done ?? false});
  }
  return {
    'id': id,
    'mode': mode,
    'title': title,
    'intention': intention,
    'isOwner': isOwner,
    'round': 1,
    'targetDate': null,
    'completedAtUtc': done == 30 ? '2026-10-20T10:00:00Z' : null,
    'doneCount': done,
    'members': members ??
        [
          {'memberKey': 'me', 'displayName': 'سالم', 'isMe': true, 'isOwner': isOwner, 'assignedJuz': juz.values.where((j) => j.mine).length, 'doneJuz': juz.values.where((j) => j.mine && j.done).length},
          {'memberKey': 'm2', 'displayName': 'خالد', 'isMe': false, 'isOwner': !isOwner, 'assignedJuz': 0, 'doneJuz': 0},
        ],
    'juz': list,
    'inviteCode': isOwner ? inviteCode : null,
    'updatedAtUtc': null,
  };
}

FakeServer _server([Map<String, Object?>? khatma]) {
  final k = khatma ?? _khatma(juz: {1: (key: 'me', mine: true, done: false), 2: (key: 'me', mine: true, done: true), 3: (key: 'm2', mine: false, done: false)}, intention: 'على نية والدي');
  return signedInServer()
    ..json('GET /api/v1/me/companion/khatmas', [k])
    ..json('GET /api/v1/me/companion/khatmas/${k['id']}', k);
}

Map<String, dynamic> _body(RequestOptions r) => jsonDecode(r.data as String) as Map<String, dynamic>;

/// القوائم الطويلة تبني عناصرها عند الحاجة فقط: شاشة طويلة تُظهر كل شيء فتُختبر الأزرار السفلية مباشرة.
Future<void> _tall(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1170, 8000);
  await tester.pumpAndSettle();
}

void main() {
  // الختمة وخطط الشيوخ مخفيتان في الإصدار الأول؛ هذه الاختبارات تشغّل شاشاتهما فتُظهرهما
  setUp(() {
    showKhatma = true;
    showSheikhPlans = true;
  });
  tearDown(() {
    showKhatma = false;
    showSheikhPlans = false;
  });

  group('رمز الدعوة', () {
    test('يُستخرج من الرمز وحده أو من رسالة دعوة كاملة، بأي حالة أحرف', () {
      expect(extractInviteCode('abcde23456'), 'ABCDE23456');
      expect(extractInviteCode('انضم إلى «ختمة الأسرة» في سند.\nرمز الدعوة: ABCDE23456\nافتح سند'), 'ABCDE23456');
    });

    test('لا يقبل ما ليس من أبجدية الخادم ولا طولاً غير عشرة', () {
      expect(extractInviteCode('ABCDE2345'), isNull); // 9
      expect(extractInviteCode('ABCDE234567'), isNull); // 11 متصلة
      expect(extractInviteCode('ABCDEO1I00'), isNull); // O وI و0 و1 ليست في الأبجدية
      expect(extractInviteCode('بلا رمز هنا'), isNull);
    });
  });

  group('القائمة', () {
    testWidgets('بلا حساب: دعوة للدخول بدل القائمة، وبقية التطبيق لا تتأثر', (tester) async {
      await pumpApp(tester, location: '/khatma', server: FakeServer());
      expect(find.text('الختمة تحتاج حساباً'), findsOneWidget);
      expect(find.byKey(const ValueKey('khatma-sign-in')), findsOneWidget);
      expect(find.byKey(const ValueKey('new-khatma')), findsNothing);
    });

    testWidgets('بحساب: ختماتي بتقدّمها وأعضائها، وأزرار الجديدة والانضمام', (tester) async {
      await pumpApp(tester, location: '/khatma', server: _server(), refreshToken: 'r1');
      expect(find.text('ختمة الأسرة'), findsOneWidget);
      expect(find.textContaining('١ من ٣٠'), findsOneWidget);
      expect(find.textContaining('عضوان'), findsOneWidget);
      expect(find.byKey(const ValueKey('new-khatma')), findsOneWidget);
      expect(find.byKey(const ValueKey('join-khatma')), findsOneWidget);
    });

    testWidgets('قائمة فارغة: دعوة لا رسالة خطأ', (tester) async {
      final server = signedInServer()..json('GET /api/v1/me/companion/khatmas', []);
      await pumpApp(tester, location: '/khatma', server: server, refreshToken: 'r1');
      expect(find.text('لا ختمات بعد'), findsOneWidget);
    });

    testWidgets('بلا اتصال: آخر نسخة محفوظة للقراءة، مع تنبيه', (tester) async {
      final k = _khatma();
      final online = signedInServer()..json('GET /api/v1/me/companion/khatmas', [k]);
      final prefs = await pumpApp(tester, location: '/khatma', server: online, refreshToken: 'r1');
      expect(prefs.getString('sanad.khatma.list.v1'), isNotNull);

      // جلسة جديدة بالمحفوظ نفسه والخادم لا يردّ
      final saved = prefs.getString('sanad.khatma.list.v1')!;
      await tester.pumpWidget(const SizedBox());
      await pumpApp(tester, location: '/khatma', server: signedInServer(), refreshToken: 'r1', prefs: {'sanad.khatma.list.v1': saved});
      expect(find.text('ختمة الأسرة'), findsOneWidget);
      expect(find.textContaining('آخر نسخة محفوظة'), findsOneWidget);
    });
  });

  group('الإنشاء', () {
    testWidgets('جماعية بنيّة واسم وتاريخ اختياري ← جسم الطلب كما يتوقعه الخادم ← شاشة الختمة', (tester) async {
      final created = _khatma(id: 'new1', title: 'ختمة رمضان', intention: 'عن والدتي');
      final server = signedInServer()
        ..json('GET /api/v1/me/companion/khatmas', [])
        ..on('POST /api/v1/me/companion/khatmas', (_) => jsonBody(created))
        ..json('GET /api/v1/me/companion/khatmas/new1', created);
      await pumpApp(tester, location: '/khatma/new', server: server, refreshToken: 'r1');
      await _tall(tester);

      await tester.enterText(find.byKey(const ValueKey('khatma-title')), 'ختمة رمضان');
      await tester.enterText(find.byKey(const ValueKey('khatma-intention')), 'عن والدتي');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('create-khatma')));
      await tester.tap(find.byKey(const ValueKey('create-khatma')));
      await tester.pumpAndSettle();

      expect(_body(server.calls('POST /api/v1/me/companion/khatmas').single), {
        'mode': 'Group',
        'title': 'ختمة رمضان',
        'intention': 'عن والدتي',
        'targetDate': null,
        'displayName': 'سالم', // من حسابه
      });
      expect(find.byKey(const ValueKey('juz-1')), findsOneWidget);
    });

    testWidgets('فردية: لا نيّة، والنمط في الجسم Solo', (tester) async {
      final created = _khatma(id: 's1', mode: 'Solo', title: 'ختمتي', inviteCode: null);
      final server = signedInServer()
        ..json('GET /api/v1/me/companion/khatmas', [])
        ..on('POST /api/v1/me/companion/khatmas', (_) => jsonBody(created))
        ..json('GET /api/v1/me/companion/khatmas/s1', created);
      await pumpApp(tester, location: '/khatma/new', server: server, refreshToken: 'r1');
      await _tall(tester);
      await tester.tap(find.byKey(const ValueKey('mode-solo')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('khatma-intention')), findsNothing);
      await tester.ensureVisible(find.byKey(const ValueKey('create-khatma')));
      await tester.tap(find.byKey(const ValueKey('create-khatma')));
      await tester.pumpAndSettle();
      expect(_body(server.calls('POST /api/v1/me/companion/khatmas').single)['mode'], 'Solo');
    });

    testWidgets('رفض الخادم يُعرض بعبارته ولا ينتقل', (tester) async {
      final server = signedInServer()
        ..json('GET /api/v1/me/companion/khatmas', [])
        ..json('POST /api/v1/me/companion/khatmas', {'title': 'لديك 20 ختمة؛ احذف إحداها أولاً.'}, 409);
      await pumpApp(tester, location: '/khatma/new', server: server, refreshToken: 'r1');
      await _tall(tester);
      await tester.ensureVisible(find.byKey(const ValueKey('create-khatma')));
      await tester.tap(find.byKey(const ValueKey('create-khatma')));
      await tester.pumpAndSettle();
      expect(find.text('لديك 20 ختمة؛ احذف إحداها أولاً.'), findsOneWidget);
      expect(find.byKey(const ValueKey('juz-1')), findsNothing);
    });
  });

  group('شاشة الختمة', () {
    Future<FakeServer> open(WidgetTester tester, {Map<String, Object?>? khatma, FakeDevice? device}) async {
      final server = _server(khatma);
      await pumpApp(tester, location: '/khatma/${(khatma ?? _khatma())['id']}', server: server, refreshToken: 'r1', device: device);
      await _tall(tester);
      return server;
    }

    testWidgets('الأجزاء الثلاثون بحالاتها، والنيّة ظاهرة لعضو، والعدّاد من الخادم', (tester) async {
      await open(tester);
      expect(find.text('على نية والدي'), findsOneWidget);
      for (var i = 1; i <= 30; i++) {
        expect(find.byKey(ValueKey('juz-$i'), skipOffstage: false), findsOneWidget);
      }
      final semantics = tester.ensureSemantics();
      expect(find.bySemanticsLabel(RegExp('^الجزء ١، لك، لم تقرأه')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^الجزء ٢، قرأتَه')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^الجزء ٣، لـخالد')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^الجزء ٤، متاح')), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('جزئي ← MarkDone، وجزء متاح ← MarkDone فيصير لي، وجزء مقروء لي ← MarkUndone', (tester) async {
      final server = await open(tester);
      final act = 'POST /api/v1/me/companion/khatmas/k1/actions';
      server.json(act, _khatma(juz: {1: (key: 'me', mine: true, done: true), 2: (key: 'me', mine: true, done: true), 3: (key: 'm2', mine: false, done: false)}));

      await tester.tap(find.byKey(const ValueKey('juz-1')));
      await tester.pumpAndSettle();
      expect(_body(server.calls(act).last), {'action': 'MarkDone', 'juz': [1], 'memberKey': null});

      await tester.ensureVisible(find.byKey(const ValueKey('juz-4')));
      await tester.tap(find.byKey(const ValueKey('juz-4')));
      await tester.pumpAndSettle();
      expect(_body(server.calls(act).last)['action'], 'MarkDone');
      expect(_body(server.calls(act).last)['juz'], [4]);

      await tester.tap(find.byKey(const ValueKey('juz-2')));
      await tester.pumpAndSettle();
      expect(_body(server.calls(act).last), {'action': 'MarkUndone', 'juz': [2], 'memberKey': null});
    });

    testWidgets('جزء عضو آخر: لا طلب، وتنبيه باسم صاحبه', (tester) async {
      final server = await open(tester);
      await tester.tap(find.byKey(const ValueKey('juz-3')));
      await tester.pumpAndSettle();
      expect(server.calls('POST /api/v1/me/companion/khatmas/k1/actions'), isEmpty);
      expect(find.text('هذا الجزء لـخالد.'), findsOneWidget);
    });

    testWidgets('تعارض الخادم (اختاره عضو آخر قبلك) يُعرض ثم تُعاد قراءة الختمة', (tester) async {
      final server = await open(tester);
      server.json('POST /api/v1/me/companion/khatmas/k1/actions', {'title': 'الجزء 4 اختاره عضو آخر.'}, 409);
      await tester.ensureVisible(find.byKey(const ValueKey('juz-4')));
      await tester.tap(find.byKey(const ValueKey('juz-4')));
      await tester.pumpAndSettle();
      expect(find.text('الجزء 4 اختاره عضو آخر.'), findsOneWidget);
      expect(server.calls('GET /api/v1/me/companion/khatmas/k1').length, greaterThanOrEqualTo(2));
    });

    testWidgets('المنشئ: رمز الدعوة ومشاركتها بلا نيّة ولا أسماء', (tester) async {
      final device = FakeDevice();
      await open(tester, device: device);
      await tester.ensureVisible(find.byKey(const ValueKey('share-invite')));
      expect(find.text('ABCDE23456'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('share-invite')));
      await tester.pumpAndSettle();
      final text = device.outbound.sharedTexts.single;
      expect(text, contains('ABCDE23456'));
      expect(text, contains('https://sattuf.github.io/sanad/join/?code=ABCDE23456'));
      expect(text, contains('ختمة الأسرة'));
      expect(text, isNot(contains('على نية والدي')));
      expect(text, isNot(contains('خالد')));
    });

    testWidgets('المنشئ: توزيع المتاح، وتجديد الرمز بتأكيد، وإزالة عضو بتأكيد', (tester) async {
      final server = await open(tester);
      final act = 'POST /api/v1/me/companion/khatmas/k1/actions';
      server.json(act, _khatma());

      await tester.ensureVisible(find.byKey(const ValueKey('distribute')));
      await tester.tap(find.byKey(const ValueKey('distribute')));
      await tester.pumpAndSettle();
      expect(_body(server.calls(act).last)['action'], 'Distribute');

      await tester.ensureVisible(find.byKey(const ValueKey('rotate-invite')));
      await tester.tap(find.byKey(const ValueKey('rotate-invite')));
      await tester.pumpAndSettle();
      expect(server.calls(act).length, 1, reason: 'التأكيد أولاً');
      await tester.tap(find.byKey(const ValueKey('confirm-yes')));
      await tester.pumpAndSettle();
      expect(_body(server.calls(act).last)['action'], 'RotateInvite');

      await tester.ensureVisible(find.byKey(const ValueKey('remove-m2')));
      await tester.tap(find.byKey(const ValueKey('remove-m2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirm-yes')));
      await tester.pumpAndSettle();
      expect(_body(server.calls(act).last), {'action': 'RemoveMember', 'juz': null, 'memberKey': 'm2'});
    });

    testWidgets('العضو: لا رمز دعوة ولا إزالة ولا حذف، وله المغادرة بتأكيد فتعود للقائمة', (tester) async {
      final k = _khatma(isOwner: false);
      final server = await open(tester, khatma: k);
      expect(find.byKey(const ValueKey('share-invite')), findsNothing);
      expect(find.byKey(const ValueKey('delete-khatma')), findsNothing);
      expect(find.byKey(const ValueKey('distribute')), findsNothing);
      expect(find.byKey(const ValueKey('remove-m2')), findsNothing);

      server.json('POST /api/v1/me/companion/khatmas/k1/actions', k);
      await tester.ensureVisible(find.byKey(const ValueKey('leave-khatma')));
      await tester.tap(find.byKey(const ValueKey('leave-khatma')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirm-yes')));
      await tester.pumpAndSettle();
      expect(_body(server.calls('POST /api/v1/me/companion/khatmas/k1/actions').single)['action'], 'Leave');
      expect(find.byKey(const ValueKey('juz-1')), findsNothing);
    });

    testWidgets('المنشئ يحذف الختمة بتأكيد', (tester) async {
      final server = await open(tester);
      server.json('DELETE /api/v1/me/companion/khatmas/k1', null, 204);
      await tester.ensureVisible(find.byKey(const ValueKey('delete-khatma')));
      await tester.tap(find.byKey(const ValueKey('delete-khatma')));
      await tester.pumpAndSettle();
      expect(server.calls('DELETE /api/v1/me/companion/khatmas/k1'), isEmpty);
      await tester.tap(find.byKey(const ValueKey('confirm-yes')));
      await tester.pumpAndSettle();
      expect(server.calls('DELETE /api/v1/me/companion/khatmas/k1'), hasLength(1));
    });

    testWidgets('اكتمال الثلاثين: رسالة التمام، وللمنشئ بدء ختمة جديدة', (tester) async {
      final all = {for (var i = 1; i <= 30; i++) i: (key: 'me', mine: true, done: true)};
      final server = await open(tester, khatma: _khatma(juz: all));
      expect(find.byKey(const ValueKey('khatma-complete')), findsOneWidget);
      server.json('POST /api/v1/me/companion/khatmas/k1/actions', _khatma());
      await tester.ensureVisible(find.byKey(const ValueKey('new-round')));
      await tester.tap(find.byKey(const ValueKey('new-round')));
      await tester.pumpAndSettle();
      expect(_body(server.calls('POST /api/v1/me/companion/khatmas/k1/actions').single)['action'], 'NewRound');
    });

    testWidgets('ختمة فردية: كل الأجزاء لي، بلا أعضاء ولا دعوة', (tester) async {
      final solo = _khatma(id: 's1', mode: 'Solo', juz: {for (var i = 1; i <= 30; i++) i: (key: 'me', mine: true, done: i <= 5)}, inviteCode: null);
      await open(tester, khatma: solo);
      expect(find.text('الأعضاء'), findsNothing);
      expect(find.byKey(const ValueKey('share-invite')), findsNothing);
      expect(find.byKey(const ValueKey('delete-khatma')), findsOneWidget);
    });

    testWidgets('ختمة لم تعد لي (404): رسالة هادئة بدل شاشة خطأ', (tester) async {
      final server = signedInServer()..json('GET /api/v1/me/companion/khatmas/gone', {'title': 'غير موجود'}, 404);
      await pumpApp(tester, location: '/khatma/gone', server: server, refreshToken: 'r1');
      expect(find.text('هذه الختمة لم تعد متاحة لك.'), findsOneWidget);
    });
  });

  group('الانضمام', () {
    const preview = 'GET /api/v1/me/companion/invites/ABCDE23456';

    testWidgets('رمز في الرابط: معاينة بالعنوان والعدد فقط، ثم الانضمام باسم', (tester) async {
      final joined = _khatma(id: 'j1', isOwner: false);
      final server = signedInServer()
        ..json('GET /api/v1/me/companion/khatmas', [])
        ..json(preview, {'title': 'ختمة الأسرة', 'memberCount': 3, 'doneCount': 7, 'alreadyMember': false, 'khatmaId': null})
        ..json('POST /api/v1/me/companion/invites/ABCDE23456/join', joined)
        ..json('GET /api/v1/me/companion/khatmas/j1', joined);
      await pumpApp(tester, location: '/khatma/join?code=abcde23456', server: server, refreshToken: 'r1');
      await _tall(tester);

      expect(find.byKey(const ValueKey('preview-title')), findsOneWidget);
      expect(find.textContaining('٣ أعضاء'), findsOneWidget);
      expect(find.textContaining('٧ أجزاء'), findsOneWidget);
      expect(find.textContaining('نية'), findsNothing);

      await tester.enterText(find.byKey(const ValueKey('join-name')), 'عبدالله');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('join-submit')));
      await tester.tap(find.byKey(const ValueKey('join-submit')));
      await tester.pumpAndSettle();
      expect(_body(server.calls('POST /api/v1/me/companion/invites/ABCDE23456/join').single), {'displayName': 'عبدالله'});
      expect(find.byKey(const ValueKey('juz-1')), findsOneWidget);
    });

    testWidgets('لصق رسالة دعوة كاملة في الحقل يكفي', (tester) async {
      final server = signedInServer()
        ..json('GET /api/v1/me/companion/khatmas', [])
        ..json(preview, {'title': 'ختمة الأسرة', 'memberCount': 1, 'doneCount': 0, 'alreadyMember': false, 'khatmaId': null});
      await pumpApp(tester, location: '/khatma/join', server: server, refreshToken: 'r1');
      await tester.enterText(find.byKey(const ValueKey('invite-code')), 'انضم إلى «ختمة الأسرة» في سند.\nرمز الدعوة: ABCDE23456');
      await tester.tap(find.byKey(const ValueKey('check-invite')));
      await tester.pumpAndSettle();
      expect(find.textContaining('عضو واحد'), findsOneWidget);
      expect(find.textContaining('لم يُقرأ منها شيء'), findsOneWidget);
    });

    testWidgets('رمز غير صالح أو مجدَّد: رسالة واضحة', (tester) async {
      final server = signedInServer()..json(preview, {'title': 'x'}, 404);
      await pumpApp(tester, location: '/khatma/join?code=ABCDE23456', server: server, refreshToken: 'r1');
      expect(find.textContaining('غير صالح أو جُدّد'), findsOneWidget);
    });

    testWidgets('رمز بصيغة خاطئة لا يصل الخادم أصلاً', (tester) async {
      final server = signedInServer();
      await pumpApp(tester, location: '/khatma/join', server: server, refreshToken: 'r1');
      await tester.enterText(find.byKey(const ValueKey('invite-code')), 'قصير');
      await tester.tap(find.byKey(const ValueKey('check-invite')));
      await tester.pumpAndSettle();
      expect(find.textContaining('عشرة أحرف'), findsOneWidget);
      expect(server.calls(preview), isEmpty);
    });

    testWidgets('عضو بالفعل: يُفتح مباشرة على ختمته', (tester) async {
      final k = _khatma(isOwner: false);
      final server = signedInServer()
        ..json('GET /api/v1/me/companion/khatmas', [])
        ..json(preview, {'title': 'ختمة الأسرة', 'memberCount': 2, 'doneCount': 0, 'alreadyMember': true, 'khatmaId': 'k1'})
        ..json('GET /api/v1/me/companion/khatmas/k1', k);
      await pumpApp(tester, location: '/khatma/join?code=ABCDE23456', server: server, refreshToken: 'r1');
      expect(find.byKey(const ValueKey('juz-1')), findsOneWidget);
    });
  });

  testWidgets('رابط لا يطابق أي مسار (مثل عنوان رجوع من مزود دخول) يفتح «اليوم» بدل صفحة خطأ', (tester) async {
    await pumpApp(tester, location: '/oauth2redirect?x=1', server: FakeServer());
    expect(find.text('صباح الخير'), findsOneWidget);
  });

  testWidgets('مدخل الختمة في باب «الرقية»', (tester) async {
    await pumpApp(tester, location: '/ruqyah', server: FakeServer());
    await tester.scrollUntilVisible(find.byKey(const ValueKey('khatma-door')), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.byKey(const ValueKey('khatma-door')));
    await tester.pumpAndSettle();
    expect(find.text('الختمة تحتاج حساباً'), findsOneWidget);
  });
}
