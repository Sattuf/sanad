import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

/*
  دعم سند الاختياري عبر Google Play Billing. لا يفتح شيئاً ولا يُنقص شيئاً من التطبيق، ولا يمر بخادم سند ولا يُخزَّن عنه شيء.
  كل مبلغ بالدولار الصحيح من 1 إلى 1000 منتج مستهلَك معرّفه support_<المبلغ> (docs/play/support-products.csv)،
  وتعرض Google سعره بعملة بلد المستخدم وتحوّله بنفسها. المبلغ الحرّ يعني منتجاً آخر لا ضرب كمية.
*/

const minSupportDollars = 1;
const maxSupportDollars = 1000;

/// المبلغان الجاهزان بالبطاقتين.
const supportPresets = [5, 10];

String supportProductId(int dollars) => 'support_$dollars';

bool validSupportAmount(int dollars) => dollars >= minSupportDollars && dollars <= maxSupportDollars;

/// عرض سعر جاهز للشراء: price نص جاهز بعملة المستخدم من المتجر.
class SupportOffer {
  const SupportOffer({required this.dollars, required this.price, this.raw});
  final int dollars;
  final String price;
  final Object? raw;
}

enum SupportOutcome { thanks, canceled, failed }

abstract class SupportBilling {
  /// المتجر متاح على هذا الجهاز (أندرويد وPlay موجود).
  Future<bool> isAvailable();

  /// null إن لم يوجد المنتج في المتجر (لم يُنشأ أو لم يُنشر بعد).
  Future<SupportOffer?> offer(int dollars);

  /// يبدأ الشراء؛ النتيجة تصل في [outcomes].
  Future<void> buy(SupportOffer offer);

  Stream<SupportOutcome> get outcomes;

  void dispose();
}

class PlaySupportBilling implements SupportBilling {
  PlaySupportBilling() {
    _sub = InAppPurchase.instance.purchaseStream.listen(_onPurchases, onError: (Object _) => _out.add(SupportOutcome.failed));
  }

  final _out = StreamController<SupportOutcome>.broadcast();
  StreamSubscription<List<PurchaseDetails>>? _sub;

  @override
  Stream<SupportOutcome> get outcomes => _out.stream;

  @override
  Future<bool> isAvailable() async => Platform.isAndroid && await InAppPurchase.instance.isAvailable();

  @override
  Future<SupportOffer?> offer(int dollars) async {
    if (!validSupportAmount(dollars)) return null;
    try {
      final res = await InAppPurchase.instance.queryProductDetails({supportProductId(dollars)});
      if (res.error != null || res.productDetails.isEmpty) return null;
      final d = res.productDetails.first;
      return SupportOffer(dollars: dollars, price: d.price, raw: d);
    } on Object {
      return null;
    }
  }

  @override
  Future<void> buy(SupportOffer offer) async {
    final details = offer.raw;
    if (details is! ProductDetails) {
      _out.add(SupportOutcome.failed);
      return;
    }
    try {
      await InAppPurchase.instance.buyConsumable(purchaseParam: PurchaseParam(productDetails: details));
    } on Object {
      _out.add(SupportOutcome.failed);
    }
  }

  Future<void> _onPurchases(List<PurchaseDetails> purchases) async {
    for (final p in purchases) {
      switch (p.status) {
        case PurchaseStatus.pending:
          break;
        case PurchaseStatus.purchased || PurchaseStatus.restored:
          _out.add(SupportOutcome.thanks);
        case PurchaseStatus.canceled:
          _out.add(SupportOutcome.canceled);
        case PurchaseStatus.error:
          _out.add(SupportOutcome.failed);
      }
      if (p.pendingCompletePurchase) await InAppPurchase.instance.completePurchase(p);
    }
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    unawaited(_out.close());
  }
}

/// غير أندرويد (iOS في هذا الإصدار، وسطح المكتب والاختبارات): لا متجر، فلا يظهر باب الدعم.
class NoSupportBilling implements SupportBilling {
  @override
  Future<bool> isAvailable() async => false;
  @override
  Future<SupportOffer?> offer(int dollars) async => null;
  @override
  Future<void> buy(SupportOffer offer) async {}
  @override
  Stream<SupportOutcome> get outcomes => const Stream.empty();
  @override
  void dispose() {}
}

final supportBillingProvider = Provider<SupportBilling>((ref) {
  final SupportBilling billing = Platform.isAndroid ? PlaySupportBilling() : NoSupportBilling();
  ref.onDispose(billing.dispose);
  return billing;
});

/// هل يُعرض باب الدعم أصلاً: أندرويد فقط في هذا الإصدار، وبعد التأكد أن Play متاح.
final supportAvailableProvider = FutureProvider<bool>((ref) => ref.read(supportBillingProvider).isAvailable());
