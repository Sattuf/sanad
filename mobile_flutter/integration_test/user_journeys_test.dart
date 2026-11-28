import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sanad/app/router.dart';
import 'package:sanad/core/session.dart';
import 'package:sanad/core/vault.dart' show vaultKey;
import 'package:shared_preferences/shared_preferences.dart';

import 'support.dart';

/*
  سيناريوهات E2E الإلزامية لتطبيق الجوال — docs/flutter-app-plan.md §9، على جهاز أو محاكٍ وخادم حقيقي:
    flutter test integration_test --dart-define=SANAD_API_BASE=http://10.0.2.2:5080
  (الخادم في Development بحسابات العرض؛ راجع README.)
*/
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final api = TestApiClient();

  Future<Map<String, dynamic>?> companionState() async {
    final raw = (await SharedPreferences.getInstance()).getString('sanad.companion.v1');
    return raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;
  }

  testWidgets('1) بدء «أساس التحصين» بلا حساب، وإنجاز مهمة، ثم إعادة الفتح: التقدّم محفوظ', (tester) async {
    await boot(tester);
    // تصميم v2: «اليوم» يعرض بطاقة «الآن»، ومهام الخطة وبدايتها في /plan
    await openPlan(tester);
    expect(find.text('ابدأ رحلتك بخطوة صغيرة'), findsOneWidget);
    await tapVisible(tester, find.text('ابدأ بـ«أساس التحصين» (٧ أيام)'));
    expect(find.textContaining('أساس التحصين · اليوم ١ من ٧'), findsOneWidget);

    await tapVisible(tester, find.byKey(const ValueKey('check')));
    final done = (await companionState())!['done'] as Map;
    expect(done, hasLength(1));

    // إعادة الفتح: حاوية جديدة تقرأ من تخزين الجهاز نفسه
    await boot(tester, clean: false);
    await openPlan(tester);
    expect(find.textContaining('أساس التحصين · اليوم ١ من ٧'), findsOneWidget);
    expect((await companionState())!['done'], done);
  });

  testWidgets('2) بلا شبكة: يومي والبرامج والسكينة تعمل، وما يحتاج الخادم يقول ذلك بوضوح', (tester) async {
    await boot(tester, offline: true);
    await openPlan(tester);
    await tapVisible(tester, find.text('ابدأ بـ«أساس التحصين» (٧ أيام)'));
    expect(find.textContaining('اليوم ١ من ٧'), findsOneWidget);

    router.go('/programs');
    await settle(tester);
    expect(find.textContaining('أساس التحصين'), findsWidgets);

    // كما يفتحها التطبيق من «اليوم»: فوق شاشة أخرى، فيظهر زر خروجها
    router.push('/sakina');
    await settle(tester);
    // شاشة السكينة كاملة دون خادم: زر خروجها ظاهر ولا رسالة تعذّر
    expect(find.text('→ خروج'), findsOneWidget);
    expect(find.text('تعذّر عرض هذه الصفحة'), findsNothing);
  });

  testWidgets('3) المذكّرة: إنشاء برمز، حفظ مشفّر، قفل، رفض الرمز الخاطئ وفتح بالصحيح', (tester) async {
    await boot(tester);
    router.go('/journal');
    await settle(tester);
    expect(find.text('أنشئ مذكّرتك الخاصة'), findsOneWidget);

    Finder pin(String key) => find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(TextField));
    await typeInto(tester, pin('pin'), '2468');
    await typeInto(tester, pin('pin2'), '2468');
    await tapVisible(tester, find.text('إنشاء المذكّرة'));
    await waitFor(tester, find.text('اكتب خاطرة جديدة'));

    // المذكّرة للكتابة: خاطرة بعنوان، تُحفظ مشفّرة وتظهر في القائمة
    await tapVisible(tester, find.byKey(const ValueKey('new-entry')));
    await typeInto(tester, find.byKey(const ValueKey('entry-title')), 'شكر');
    await typeInto(tester, find.byKey(const ValueKey('entry-text')), 'يوم هادئ والحمد لله');
    await tapVisible(tester, find.byKey(const ValueKey('save-entry')));
    await waitFor(tester, find.text('يوم هادئ والحمد لله'));
    expect((await SharedPreferences.getInstance()).getString(vaultKey), isNot(contains('هادئ')));

    await tapVisible(tester, find.text('🔒 قفل'));
    await waitFor(tester, find.text('افتح مذكّرتك'));
    await typeInto(tester, pin('pin'), '0000');
    await tapVisible(tester, find.text('فتح'));
    await waitFor(tester, find.text('الرمز غير صحيح.'));
    await typeInto(tester, pin('pin'), '2468');
    await tapVisible(tester, find.text('فتح'));
    await waitFor(tester, find.text('🔒 قفل')); // زر القفل لا يظهر إلا والمذكّرة مفتوحة
    // الخاطرة باقية بعد الفتح (أعلى القائمة، تحت زر الكتابة)
    await waitFor(tester, find.text('يوم هادئ والحمد لله'), scroll: true);
    expect(find.text('شكر'), findsOneWidget);
  });

  testWidgets('4) الوضع المتحفّظ: تسميات محايدة وزر خروج سريع، ويُحفظ ثم يُعاد', (tester) async {
    await boot(tester);
    router.go('/privacy-mode');
    await settle(tester);
    await tapVisible(tester, find.byKey(const ValueKey('discreet')));
    expect((await SharedPreferences.getInstance()).getString('sanad.discreet'), 'true');

    router.go('/today');
    await settle(tester);
    expect(find.text('وِردي'), findsOneWidget);
    expect(find.text('ارقِ نفسك'), findsNothing);
    expect(find.byKey(const ValueKey('quick-exit')), findsOneWidget);

    // إعادة الأيقونة والاسم: لا يبقى المحاكي بأيقونة «ملاحظاتي»
    router.go('/privacy-mode');
    await settle(tester);
    await tapVisible(tester, find.byKey(const ValueKey('discreet')));
    expect((await SharedPreferences.getInstance()).getString('sanad.discreet'), 'false');
  });

  testWidgets('5) حذف الحساب يمسح كل شيء على الجهاز وفي الخادم', (tester) async {
    final user = await api.register();
    await boot(tester, session: user.refresh);
    await openPlan(tester);
    await tapVisible(tester, find.text('ابدأ بـ«أساس التحصين» (٧ أيام)'));
    expect(await companionState(), isNotNull);

    router.go('/account');
    await waitFor(tester, find.text('مستفيد الرحلات'));
    await tester.scrollUntilVisible(find.byKey(const ValueKey('delete-confirm')), 300,
        scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first);
    await typeInto(tester, find.byKey(const ValueKey('delete-confirm')), 'احذف حسابي');
    await settle(tester);
    await tapVisible(tester, find.byKey(const ValueKey('delete-account')));
    // بعد الحذف يعود إلى «اليوم» كأول فتح، وقد مُسح جواب سؤال البداية
    await waitFor(tester, find.byKey(const ValueKey('open-settings')));
    expect((await SharedPreferences.getInstance()).getString('sanad.onboarding.v1'), isNull);

    expect(await SecureRefreshTokenStore().read(), isNull);
    expect(await companionState(), isNull);
    expect(await api.refreshAccepted(user.refresh), isFalse);
    await expectLater(api.login(user.email, 'Strong-Pass-123'), throwsA(isA<Exception>()));
  });

  testWidgets('6) لا عنصر دفع أو اشتراك في أي شاشة', (tester) async {
    final me = await api.login(beneficiaryEmail);
    await boot(tester, session: me.refresh);
    final forbidden = RegExp(r'(?:^|[\s\p{P}])[وفبل]?(ادفع|الدفع|السعر|الأسعار|اشترك الآن|باقة)|\b(payment|subscribe|checkout)\b', unicode: true, caseSensitive: false);
    for (final path in ['/today', '/programs', '/ruqyah', '/awareness', '/account', '/library']) {
      router.go(path);
      await settle(tester, const Duration(seconds: 4));
      final text = screenText(tester);
      expect(forbidden.hasMatch(text), isFalse, reason: 'المسار $path: ${forbidden.firstMatch(text)?.group(0)}');
    }
  });
}
