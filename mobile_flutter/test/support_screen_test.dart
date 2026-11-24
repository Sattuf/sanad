import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sanad/features/companion/companion_store.dart' show prefsProvider;
import 'package:sanad/features/support/support_billing.dart';
import 'package:sanad/features/support/support_screen.dart';
import 'package:sanad/theme/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// متجر وهمي: يقدّم كل مبلغ بسعر مكتوب بعملة افتراضية، ويسجّل ما اشتُري.
class FakeBilling implements SupportBilling {
  FakeBilling({this.available = true, this.missing = const {}});
  final bool available;
  final Set<int> missing;
  final bought = <int>[];
  final _out = StreamController<SupportOutcome>.broadcast();

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<SupportOffer?> offer(int dollars) async => missing.contains(dollars) ? null : SupportOffer(dollars: dollars, price: '${dollars * 3.75} ر.س');

  @override
  Future<void> buy(SupportOffer offer) async {
    bought.add(offer.dollars);
    // يحاكي نافذة Play المفتوحة: لا ردّ قبل أن يُطلق الاختبار [emit].
    await Future<void>.delayed(Duration.zero);
  }

  void emit(SupportOutcome o) => _out.add(o);

  @override
  Stream<SupportOutcome> get outcomes => _out.stream;

  @override
  void dispose() {}
}

final _t0 = DateTime(2026, 11, 24, 10);

Future<SharedPreferences> _pump(WidgetTester tester, FakeBilling billing, {DateTime? now, DateTime? lastSupport}) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({if (lastSupport != null) SupportLimit.key: lastSupport.millisecondsSinceEpoch});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        supportBillingProvider.overrideWithValue(billing),
        prefsProvider.overrideWithValue(prefs),
        supportClockProvider.overrideWithValue(() => now ?? _t0),
      ],
      child: MaterialApp(
        locale: const Locale('ar'),
        theme: buildTheme(Brightness.light),
        builder: (context, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
        home: const SupportScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return prefs;
}

void main() {
  test('ثلاثة مبالغ فقط: 5 و10 و50، ومعرّف المنتج support_<المبلغ>، والانتظار يوم', () {
    expect(supportPresets, [5, 10, 50]);
    expect(supportProductId(50), 'support_50');
    expect(supportCooldown, const Duration(days: 1));
  });

  test('نص الوقت المتبقي', () {
    expect(supportWaitText(const Duration(minutes: 20)), 'بعد أقل من ساعة');
    expect(supportWaitText(const Duration(minutes: 60)), 'بعد ساعة');
    expect(supportWaitText(const Duration(minutes: 90)), 'بعد ساعتين');
    expect(supportWaitText(const Duration(hours: 5)), 'بعد 5 ساعات');
    expect(supportWaitText(const Duration(hours: 23, minutes: 10)), 'بعد 24 ساعة');
  });

  testWidgets('البطاقات الثلاث تعرض السعر بعملة المتجر، ولا حقل لمبلغ حرّ، واختيار بطاقة ثم الدعم يشتري المبلغ نفسه ويحفظ وقته', (tester) async {
    final billing = FakeBilling();
    final prefs = await _pump(tester, billing);
    expect(find.text('18.75 ر.س'), findsOneWidget); // 5 دولار
    expect(find.text('37.5 ر.س'), findsOneWidget); // 10 دولار
    expect(find.text('187.5 ر.س'), findsOneWidget); // 50 دولار
    expect(find.byKey(const ValueKey('support-custom')), findsNothing);
    expect(find.text('اختر مبلغاً'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('support-preset-10')));
    await tester.pumpAndSettle();
    expect(find.text('ادعم بمبلغ 37.5 ر.س'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('support-buy')));
    await tester.pumpAndSettle();
    expect(billing.bought, [10]);

    billing.emit(SupportOutcome.thanks);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('support-thanks')), findsOneWidget);
    expect(prefs.getInt(SupportLimit.key), _t0.millisecondsSinceEpoch);
  });

  testWidgets('ضغطتان متتاليتان على زر الدعم لا تشتريان إلا مرة', (tester) async {
    final billing = FakeBilling();
    await _pump(tester, billing);
    await tester.tap(find.byKey(const ValueKey('support-preset-50')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('support-buy')));
    await tester.tap(find.byKey(const ValueKey('support-buy')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('support-buy')));
    await tester.pumpAndSettle();
    expect(billing.bought, [50]);
    expect(find.text('جارٍ الدعم…'), findsOneWidget);
  });

  testWidgets('قبل مرور يوم على آخر دعم: رسالة بالوقت المتبقي ولا شراء', (tester) async {
    final billing = FakeBilling();
    await _pump(tester, billing, lastSupport: _t0.subtract(const Duration(hours: 19)));
    expect(find.byKey(const ValueKey('support-wait')), findsOneWidget);
    expect(find.textContaining('بعد 5 ساعات'), findsOneWidget);
    expect(find.byKey(const ValueKey('support-buy')), findsNothing);
    expect(find.byKey(const ValueKey('support-preset-5')), findsNothing);
    expect(billing.bought, isEmpty);
  });

  testWidgets('بعد مرور يوم كامل على آخر دعم: يُتاح الدعم مرة أخرى', (tester) async {
    final billing = FakeBilling();
    await _pump(tester, billing, lastSupport: _t0.subtract(const Duration(days: 1, minutes: 1)));
    expect(find.byKey(const ValueKey('support-wait')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('support-preset-5')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('support-buy')));
    await tester.pumpAndSettle();
    expect(billing.bought, [5]);
  });

  testWidgets('مبلغ لم يُنشأ منتجه في المتجر: رسالة واضحة بلا شراء', (tester) async {
    final billing = FakeBilling(missing: {50});
    await _pump(tester, billing);
    await tester.tap(find.byKey(const ValueKey('support-preset-50')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('support-missing')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('support-buy')));
    await tester.pumpAndSettle();
    expect(billing.bought, isEmpty);
  });

  testWidgets('فشل العملية يظهر برسالة ويعيد الاختيار، والإلغاء يعيده بلا رسالة', (tester) async {
    final billing = FakeBilling();
    await _pump(tester, billing);
    await tester.tap(find.byKey(const ValueKey('support-preset-5')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('support-buy')));
    await tester.pumpAndSettle();
    billing.emit(SupportOutcome.failed);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('support-message')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('support-buy')));
    await tester.pumpAndSettle();
    billing.emit(SupportOutcome.canceled);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('support-message')), findsNothing);
    expect(find.byKey(const ValueKey('support-buy')), findsOneWidget);
  });

  testWidgets('متجر غير متاح: لا بطاقات ولا زر شراء', (tester) async {
    await _pump(tester, FakeBilling(available: false));
    expect(find.byKey(const ValueKey('support-unavailable')), findsOneWidget);
    expect(find.byKey(const ValueKey('support-buy')), findsNothing);
    expect(find.byKey(const ValueKey('support-preset-5')), findsNothing);
  });
}
