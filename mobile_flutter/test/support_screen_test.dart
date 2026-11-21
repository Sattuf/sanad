import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sanad/features/support/support_billing.dart';
import 'package:sanad/features/support/support_screen.dart';
import 'package:sanad/theme/theme.dart';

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
  Future<void> buy(SupportOffer offer) async => bought.add(offer.dollars);

  void emit(SupportOutcome o) => _out.add(o);

  @override
  Stream<SupportOutcome> get outcomes => _out.stream;

  @override
  void dispose() {}
}

Future<void> _pump(WidgetTester tester, FakeBilling billing) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [supportBillingProvider.overrideWithValue(billing)],
      child: MaterialApp(
        locale: const Locale('ar'),
        theme: buildTheme(Brightness.light),
        builder: (context, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
        home: const SupportScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('حدود المبلغ: من 1 إلى 1000 دولار صحيحة، ومعرّف المنتج support_<المبلغ>', () {
    expect(validSupportAmount(1), isTrue);
    expect(validSupportAmount(1000), isTrue);
    expect(validSupportAmount(0), isFalse);
    expect(validSupportAmount(1001), isFalse);
    expect(supportProductId(37), 'support_37');
    expect(supportPresets, [5, 10]);
  });

  testWidgets('البطاقتان تعرضان السعر بعملة المتجر، واختيار بطاقة ثم الدعم يشتري المبلغ نفسه', (tester) async {
    final billing = FakeBilling();
    await _pump(tester, billing);
    expect(find.text('18.75 ر.س'), findsOneWidget); // 5 دولار
    expect(find.text('37.5 ر.س'), findsOneWidget); // 10 دولار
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
  });

  testWidgets('مبلغ حرّ صحيح يُجلب سعره ويُشترى، وخارج الحدود يُرفض برسالة ولا يُفعَّل الزر', (tester) async {
    final billing = FakeBilling();
    await _pump(tester, billing);

    await tester.enterText(find.byKey(const ValueKey('support-custom')), '1001');
    await tester.pump();
    expect(find.byKey(const ValueKey('support-message')), findsOneWidget);
    expect(find.text('اختر مبلغاً'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('support-custom')), '0');
    await tester.pump();
    expect(find.byKey(const ValueKey('support-message')), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('support-custom')), '37');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('ادعم بمبلغ 138.75 ر.س'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('support-buy')));
    await tester.pumpAndSettle();
    expect(billing.bought, [37]);
  });

  testWidgets('مبلغ لم يُنشأ منتجه في المتجر: رسالة واضحة بلا شراء', (tester) async {
    final billing = FakeBilling(missing: {250});
    await _pump(tester, billing);
    await tester.enterText(find.byKey(const ValueKey('support-custom')), '250');
    await tester.pump(const Duration(milliseconds: 400));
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
