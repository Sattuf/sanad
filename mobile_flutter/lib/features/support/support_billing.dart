import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../companion/companion_store.dart' show prefsProvider;

/*
  دعم سند الاختياري عبر Google Play Billing. لا يفتح شيئاً ولا يُنقص شيئاً من التطبيق، ولا يمر بخادم سند ولا يُخزَّن عنه شيء.
  ثلاثة مبالغ فقط: 5 و10 و50 دولاراً، كلٌّ منها منتج مستهلَك معرّفه support_<المبلغ> (docs/play/support-products.csv)،
  وتعرض Google سعره بعملة بلد المستخدم وتحوّله بنفسها.
  يجوز الدعم أكثر من مرة، بشرط مرور يوم كامل على آخر دعم ([supportCooldown]). يُحفظ وقت آخر دعم على الجهاز وحده.
*/

/// المبالغ الثلاثة بالدولار، وهي وحدها المعروضة.
const supportPresets = [5, 10, 50];

/// أقل مدة بين دعمين من الجهاز نفسه.
const supportCooldown = Duration(days: 1);

String supportProductId(int dollars) => 'support_$dollars';

/// عرض سعر جاهز للشراء: price نص جاهز بعملة المستخدم من المتجر.
class SupportOffer {
  const SupportOffer({required this.dollars, required this.price, this.raw});
  final int dollars;
  final String price;
  final Object? raw;
}

enum SupportOutcome { thanks, canceled, failed }

/// الساعة، لتُستبدل في الاختبارات.
final supportClockProvider = Provider<DateTime Function()>((_) => DateTime.now);

/// يحفظ وقت آخر دعم ناجح، ويقول متى يُتاح الدعم التالي.
class SupportLimit {
  SupportLimit(this._prefs, this._now);
  final SharedPreferences _prefs;
  final DateTime Function() _now;

  static const key = 'sanad.support.last_at';

  DateTime? get lastAt {
    final ms = _prefs.getInt(key);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  /// كم بقي حتى يُتاح الدعم مرة أخرى؛ null إن كان متاحاً الآن.
  Duration? get waitLeft {
    final last = lastAt;
    if (last == null) return null;
    final left = last.add(supportCooldown).difference(_now());
    return left > Duration.zero ? left : null;
  }

  bool get canSupport => waitLeft == null;

  Future<void> record() => _prefs.setInt(key, _now().millisecondsSinceEpoch);
}

final supportLimitProvider = Provider<SupportLimit>((ref) => SupportLimit(ref.read(prefsProvider), ref.read(supportClockProvider)));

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
  PlaySupportBilling({this.onSupported}) {
    _sub = InAppPurchase.instance.purchaseStream.listen(_onPurchases, onError: (Object _) => _finish(SupportOutcome.failed));
  }

  /// يُستدعى مرة لكل شراء ناجح (ولو كانت شاشة الدعم مغلقة حينها)، ليُحفظ وقت آخر دعم.
  final Future<void> Function()? onSupported;

  final _out = StreamController<SupportOutcome>.broadcast();
  final _seen = <String>{};
  StreamSubscription<List<PurchaseDetails>>? _sub;

  /// عملية شراء جارية: يُتجاهل أي طلب شراء آخر حتى تنتهي، فلا يُدفع مرتين بضغطتين متتاليتين.
  /// وإن لم يصل ردّ من Play خلال عشر دقائق تُعدّ منتهية، كي لا يبقى الباب مغلقاً.
  DateTime? _busySince;
  bool get _busy => _busySince != null && DateTime.now().difference(_busySince!) < const Duration(minutes: 10);

  @override
  Stream<SupportOutcome> get outcomes => _out.stream;

  @override
  Future<bool> isAvailable() async => Platform.isAndroid && await InAppPurchase.instance.isAvailable();

  @override
  Future<SupportOffer?> offer(int dollars) async {
    if (!supportPresets.contains(dollars)) return null;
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
    if (_busy) return;
    final details = offer.raw;
    if (details is! ProductDetails) {
      _out.add(SupportOutcome.failed);
      return;
    }
    _busySince = DateTime.now();
    try {
      final started = await InAppPurchase.instance.buyConsumable(purchaseParam: PurchaseParam(productDetails: details));
      if (!started) _finish(SupportOutcome.failed);
    } on Object {
      _finish(SupportOutcome.failed);
    }
  }

  void _finish(SupportOutcome o) {
    _busySince = null;
    _out.add(o);
  }

  Future<void> _onPurchases(List<PurchaseDetails> purchases) async {
    for (final p in purchases) {
      switch (p.status) {
        case PurchaseStatus.pending:
          break;
        case PurchaseStatus.purchased:
          // قد يصل الشراء نفسه أكثر من مرة (عند إعادة فتح التطبيق مثلاً)؛ يُحسب مرة واحدة.
          final id = p.purchaseID ?? p.verificationData.serverVerificationData;
          if (_seen.add(id)) {
            await onSupported?.call();
            _finish(SupportOutcome.thanks);
          }
        case PurchaseStatus.restored:
          break;
        case PurchaseStatus.canceled:
          _finish(SupportOutcome.canceled);
        case PurchaseStatus.error:
          _finish(SupportOutcome.failed);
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
  final SupportBilling billing = Platform.isAndroid ? PlaySupportBilling(onSupported: () => ref.read(supportLimitProvider).record()) : NoSupportBilling();
  ref.onDispose(billing.dispose);
  return billing;
});

/// هل يُعرض باب الدعم أصلاً: أندرويد فقط في هذا الإصدار، وبعد التأكد أن Play متاح.
final supportAvailableProvider = FutureProvider<bool>((ref) => ref.read(supportBillingProvider).isAvailable());
