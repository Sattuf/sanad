import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sanad/content/journal.dart';
import 'package:sanad/core/vault.dart';
import 'package:sanad/features/journal/journal_screen.dart';
import 'package:sanad/features/journal/journal_store.dart';

import 'today_screen_test.dart' show FakeDevice, pumpApp, reveal, toTop;

void main() {
  final vectors = jsonDecode(File('../packages/shared/test-vectors/vault.json').readAsStringSync()) as Map<String, dynamic>;

  ProviderContainer container(WidgetTester tester) => ProviderScope.containerOf(tester.element(find.byType(JournalScreen)));

  Future<void> create(WidgetTester tester, [String pin = '2468']) async {
    await tester.enterText(find.descendant(of: find.byKey(const ValueKey('pin')), matching: find.byType(TextField)), pin);
    await tester.enterText(find.descendant(of: find.byKey(const ValueKey('pin2')), matching: find.byType(TextField)), pin);
    await reveal(tester, find.text('إنشاء المذكّرة'));
    await tester.tap(find.text('إنشاء المذكّرة'));
    await tester.pumpAndSettle();
  }

  Future<void> unlock(WidgetTester tester, String pin) async {
    await tester.enterText(find.descendant(of: find.byKey(const ValueKey('pin')), matching: find.byType(TextField)), pin);
    await reveal(tester, find.text('فتح'));
    await tester.tap(find.text('فتح'));
    await tester.pumpAndSettle();
  }

  testWidgets('الإنشاء: الرمز ٤ خانات ومتطابق، والخزنة تُحفظ بصيغة الويب مشفّرة، والشاشة محمية من اللقطات', (tester) async {
    final device = FakeDevice();
    final prefs = await pumpApp(tester, location: '/journal', device: device);
    expect(find.text('أنشئ مذكّرتك الخاصة'), findsOneWidget);
    expect(device.privacy.calls, contains(('setSecure', true)));

    await create(tester, '12');
    expect(find.text('الرمز ٤ خانات على الأقل.'), findsOneWidget);
    await tester.enterText(find.descendant(of: find.byKey(const ValueKey('pin')), matching: find.byType(TextField)), '1234');
    await tester.enterText(find.descendant(of: find.byKey(const ValueKey('pin2')), matching: find.byType(TextField)), '9999');
    await reveal(tester, find.text('إنشاء المذكّرة'));
    await tester.tap(find.text('إنشاء المذكّرة'));
    await tester.pumpAndSettle();
    expect(find.text('الرمزان غير متطابقين.'), findsOneWidget);

    await create(tester);
    expect(find.text('اكتب خاطرة جديدة'), findsOneWidget);
    final file = jsonDecode(prefs.getString(vaultKey)!) as Map<String, dynamic>;
    expect(file.keys, containsAll(['v', 'salt', 'pin', 'data']));
    expect(file['v'], 1);
  });

  Future<void> write(WidgetTester tester, String text, {String? title}) async {
    await tester.tap(find.byKey(const ValueKey('new-entry')));
    await tester.pumpAndSettle();
    if (title != null) await tester.enterText(find.byKey(const ValueKey('entry-title')), title);
    await tester.enterText(find.byKey(const ValueKey('entry-text')), text);
    await tester.pumpAndSettle();
    await reveal(tester, find.byKey(const ValueKey('save-entry')));
    await tester.tap(find.byKey(const ValueKey('save-entry')));
    await tester.pumpAndSettle();
  }

  testWidgets('للكتابة فقط: لا مقاييس ولا رسوم، والخاطرة تُحفظ مشفّرة وتظهر بعد القفل والفتح', (tester) async {
    final prefs = await pumpApp(tester, location: '/journal');
    await create(tester);
    expect(find.text('صفحتك الأولى تنتظرك'), findsOneWidget);
    expect(find.textContaining('من ٥'), findsNothing);
    expect(find.text('آخر ١٤ يوماً'), findsNothing);

    await write(tester, 'يوم هادئ والحمد لله', title: 'شكر');
    expect(find.text('حُفظت مشفّرة على جهازك ✓'), findsOneWidget);
    expect(find.text('شكر'), findsOneWidget);
    expect(find.text('يوم هادئ والحمد لله'), findsOneWidget);
    expect(find.text(entryDateLabel(container(tester).read(journalProvider).data!.entries.single.createdAt)), findsOneWidget);
    expect(prefs.getString(vaultKey), isNot(contains('هادئ')));

    await tester.tap(find.text('🔒 قفل'));
    await tester.pumpAndSettle();
    expect(find.text('افتح مذكّرتك'), findsOneWidget);
    await unlock(tester, '0000');
    expect(find.text('الرمز غير صحيح.'), findsOneWidget);
    await unlock(tester, '2468');
    expect(find.text('يوم هادئ والحمد لله'), findsOneWidget);
  });

  testWidgets('تعديل خاطرة وحذفها بتأكيد، والنص الفارغ لا يُحفظ', (tester) async {
    await pumpApp(tester, location: '/journal');
    await create(tester);
    await tester.tap(find.byKey(const ValueKey('new-entry')));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const ValueKey('save-entry'))).onPressed, isNull);
    await tester.tap(find.text('→ كتاباتي'));
    await tester.pumpAndSettle();

    await write(tester, 'خاطرة أولى');
    final entry = container(tester).read(journalProvider).data!.entries.single;
    await tester.tap(find.byKey(ValueKey('entry-${entry.id}')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('entry-text')), 'خاطرة معدّلة');
    await reveal(tester, find.byKey(const ValueKey('save-entry')));
    await tester.tap(find.byKey(const ValueKey('save-entry')));
    await tester.pumpAndSettle();
    expect(find.text('خاطرة معدّلة'), findsOneWidget);
    expect(container(tester).read(journalProvider).data!.entries.single.createdAt, entry.createdAt);

    await tester.tap(find.byKey(ValueKey('entry-${entry.id}')));
    await tester.pumpAndSettle();
    await reveal(tester, find.text('حذف هذه الخاطرة'));
    await tester.tap(find.text('حذف هذه الخاطرة'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm-delete-entry')));
    await tester.pumpAndSettle();
    expect(container(tester).read(journalProvider).data!.entries, isEmpty);
    expect(find.text('صفحتك الأولى تنتظرك'), findsOneWidget);
  });

  testWidgets('خزنة أنشأها الويب تُفتح، وملاحظات تسجيلات الحالة القديمة تصير خواطر بتاريخ يومها', (tester) async {
    await pumpApp(tester, location: '/journal', prefs: {vaultKey: jsonEncode(vectors['web'])}, realVault: true);
    await tester.enterText(find.descendant(of: find.byKey(const ValueKey('pin')), matching: find.byType(TextField)), vectors['pin'] as String);
    await tester.tap(find.text('فتح'));
    // PBKDF2 الحقيقي عمل فعلي خارج الوقت الوهمي
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 8)));
    await tester.pumpAndSettle();
    expect(find.text('اكتب خاطرة جديدة'), findsOneWidget);
    await reveal(tester, find.text('نمت جيداً والحمد لله'));
    expect(find.text(entryDateLabel('2026-10-14T12:00:00.000Z')), findsOneWidget);
    expect(find.text('جلساتك'), findsNothing);
    final data = container(tester).read(journalProvider).data!;
    expect(data.checkIns, isNotEmpty); // البيانات القديمة باقية كما هي
    expect(data.sessions, isNotEmpty);
  });

  testWidgets('البحث في الكتابات يظهر بعد أربع خواطر', (tester) async {
    await pumpApp(tester, location: '/journal');
    await create(tester);
    final notifier = container(tester).read(journalProvider.notifier);
    for (final text in ['اللهم لك الحمد', 'دعاء لأمي', 'خاطرة الليل', 'شكر على العافية']) {
      await tester.runAsync(() => notifier.saveEntry(text: text));
    }
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('entry-search')), 'أمي');
    await tester.pumpAndSettle();
    expect(find.text('دعاء لأمي'), findsOneWidget);
    expect(find.text('خاطرة الليل'), findsNothing);
  });

  testWidgets('البصمة تُطلب فور القفل وتفتح دون رمز، وإلغاؤها يُبقي الرمز والزر', (tester) async {
    final device = FakeDevice();
    await pumpApp(tester, location: '/journal', device: device);
    await create(tester);
    final notifier = container(tester).read(journalProvider.notifier);
    await tester.runAsync(notifier.enableBio);
    expect(device.bio.saved, hasLength(32));

    notifier.lock();
    await tester.pumpAndSettle();
    expect(find.text('اكتب خاطرة جديدة'), findsOneWidget); // فُتحت بالبصمة تلقائياً

    device.bio.cancel = true;
    notifier.lock();
    await tester.pumpAndSettle();
    expect(find.text('افتح مذكّرتك'), findsOneWidget);
    expect(find.text('أُلغيت البصمة'), findsOneWidget);
    device.bio.cancel = false;
    await reveal(tester, find.text('فتح بالبصمة / الوجه'));
    await tester.tap(find.text('فتح بالبصمة / الوجه'));
    await tester.pumpAndSettle();
    expect(find.text('اكتب خاطرة جديدة'), findsOneWidget);
  });

  testWidgets('القفل التلقائي: ٥ دقائق خمول، أو دقيقة في الخلفية', (tester) async {
    await pumpApp(tester, location: '/journal');
    await create(tester);
    await tester.pump(const Duration(minutes: 4));
    expect(find.text('اكتب خاطرة جديدة'), findsOneWidget);
    await tester.tap(find.text('مذكّرتي').first); // اللمس يؤجّل القفل
    await tester.pump(const Duration(minutes: 4));
    expect(find.text('اكتب خاطرة جديدة'), findsOneWidget);
    await tester.pump(const Duration(minutes: 2));
    await tester.pumpAndSettle();
    expect(find.text('افتح مذكّرتك'), findsOneWidget);

    await unlock(tester, '2468');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump(const Duration(seconds: 61));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('افتح مذكّرتك'), findsOneWidget);
  });

  testWidgets('جلسة سُجّلت والمذكّرة مقفلة تُضاف عند فتحها', (tester) async {
    await pumpApp(tester, location: '/journal');
    await create(tester);
    final notifier = container(tester).read(journalProvider.notifier)..lock();
    await notifier.addSession(const SessionRating(at: '2026-10-15T08:00:00.000Z', kind: 'ruqyah', before: 2, after: 6));
    await tester.pumpAndSettle();
    await unlock(tester, '2468');
    expect(container(tester).read(journalProvider).data!.sessions.single.after, 6);
  });

  testWidgets('تصدير نسخة غير مشفّرة، وتغيير الرمز، والحذف النهائي بتأكيد', (tester) async {
    final device = FakeDevice();
    final prefs = await pumpApp(tester, location: '/journal', device: device);
    await create(tester);
    await reveal(tester, find.text('الخصوصية والقفل'));
    await tester.tap(find.text('الخصوصية والقفل'));
    await tester.pumpAndSettle();

    await reveal(tester, find.text('تنزيل نسخة (غير مشفّرة)'));
    await tester.tap(find.text('تنزيل نسخة (غير مشفّرة)'));
    await tester.pumpAndSettle();
    expect(device.outbound.shared.single.name, 'sanad-journal-2026-10-15.json');
    expect(jsonDecode(utf8.decode(device.outbound.shared.single.bytes)), {'checkIns': {}, 'sessions': []});

    await tester.enterText(find.byKey(const ValueKey('new-pin')), '5555');
    await tester.pumpAndSettle();
    await tester.tap(find.text('تغيير'));
    await tester.pumpAndSettle();
    expect(find.text('تغيّر الرمز ✓'), findsOneWidget);
    container(tester).read(journalProvider.notifier).lock();
    await tester.pumpAndSettle();
    await toTop(tester);
    await unlock(tester, '2468');
    expect(find.text('الرمز غير صحيح.'), findsOneWidget);
    await unlock(tester, '5555');
    await reveal(tester, find.text('الخصوصية والقفل'));
    await tester.tap(find.text('الخصوصية والقفل'));
    await tester.pumpAndSettle();

    await reveal(tester, find.text('حذف المذكّرة نهائياً'));
    await tester.tap(find.text('حذف المذكّرة نهائياً'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تأكيد الحذف — لا يمكن التراجع'));
    await tester.pumpAndSettle();
    expect(prefs.getString(vaultKey), isNull);
    await toTop(tester);
    expect(find.text('أنشئ مذكّرتك الخاصة'), findsOneWidget);
  });
}
