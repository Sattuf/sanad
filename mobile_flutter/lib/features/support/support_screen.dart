import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/palette.dart';
import '../../ui/v2.dart';
import 'support_billing.dart';
import 'support_reminder.dart';

/*
  «ادعم سند»: ثلاث بطاقات فقط (5 و10 و50 دولاراً أو ما يعادلها بعملة بلدك).
  السعر المعروض يأتي من Google Play بعملة بلد المستخدم. الدعم اختياري ولا يفتح ولا يحجب شيئاً.
  يجوز الدعم مرة أخرى بعد مرور يوم على آخر دعم؛ وفي أثناء الشراء يُقفل الزر فلا تُدفع ضغطتان مرتين.
*/

/// «بعد ساعتين»، «بعد 5 ساعات»...
String supportWaitText(Duration left) {
  final minutes = left.inMinutes;
  if (minutes < 60) return 'بعد أقل من ساعة';
  final h = (minutes / 60).ceil();
  if (h == 1) return 'بعد ساعة';
  if (h == 2) return 'بعد ساعتين';
  if (h <= 10) return 'بعد $h ساعات';
  return 'بعد $h ساعة';
}

class SupportScreen extends ConsumerStatefulWidget {
  const SupportScreen({super.key});

  @override
  ConsumerState<SupportScreen> createState() => _SupportScreenState();
}

enum _Phase { choosing, buying, thanks, waiting }

class _SupportScreenState extends ConsumerState<SupportScreen> {
  final _offers = <int, SupportOffer?>{};
  StreamSubscription<SupportOutcome>? _sub;
  int? selected;
  String? message;
  bool? available;
  _Phase phase = _Phase.choosing;

  Duration? waitLeft;

  SupportBilling get _billing => ref.read(supportBillingProvider);
  SupportLimit get _limit => ref.read(supportLimitProvider);

  @override
  void initState() {
    super.initState();
    _sub = _billing.outcomes.listen((o) => unawaited(_onOutcome(o)));
    waitLeft = _limit.waitLeft;
    if (waitLeft != null) phase = _Phase.waiting;
    unawaited(_load());
  }

  Future<void> _load() async {
    final ok = await _billing.isAvailable();
    if (!mounted) return;
    setState(() => available = ok);
    if (!ok) return;
    for (final d in supportPresets) {
      await _fetch(d);
    }
  }

  Future<void> _fetch(int dollars) async {
    if (_offers.containsKey(dollars)) return;
    final offer = await _billing.offer(dollars);
    if (!mounted) return;
    setState(() => _offers[dollars] = offer);
  }

  Future<void> _onOutcome(SupportOutcome o) async {
    if (o == SupportOutcome.thanks) {
      await _limit.record();
      // بعد الدعم يسكت التذكير ثلاثين يوماً
      unawaited(ref.read(supportReminderProvider.notifier).refresh());
    }
    if (!mounted) return;
    setState(() {
      switch (o) {
        case SupportOutcome.thanks:
          phase = _Phase.thanks;
          message = null;
        case SupportOutcome.canceled:
          phase = _Phase.choosing;
          message = null;
        case SupportOutcome.failed:
          phase = _Phase.choosing;
          message = 'تعذّر إتمام العملية. لم يُخصم منك شيء.';
      }
    });
  }

  void _pick(int dollars) {
    if (phase != _Phase.choosing) return;
    setState(() {
      selected = dollars;
      message = null;
    });
  }

  Future<void> _buy() async {
    // الضغطة الثانية تصل والحالة «جارٍ الشراء» فتُتجاهل؛ وحدّ اليوم يُعاد فحصه هنا أيضاً.
    if (phase != _Phase.choosing) return;
    final offer = selected == null ? null : _offers[selected!];
    if (offer == null) return;
    final left = _limit.waitLeft;
    if (left != null) {
      setState(() {
        waitLeft = left;
        phase = _Phase.waiting;
      });
      return;
    }
    setState(() {
      phase = _Phase.buying;
      message = null;
    });
    await _billing.buy(offer);
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final offer = selected == null ? null : _offers[selected!];
    final missing = selected != null && _offers.containsKey(selected) && offer == null;
    return Scaffold(
      appBar: AppBar(title: const Text('ادعم سند', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          const DisplayTitle('ادعم سند', sub: 'سند مجانية وستبقى كذلك. إن نفعتك وأحببت أن تعين على استمرارها فالدعم اختياري، ولا يفتح لك ميزة ولا يحجب عنك شيئاً.'),
          const SizedBox(height: 22),
          if (phase == _Phase.thanks) ...[
            Container(
              key: const ValueKey('support-thanks'),
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(color: p.sage, borderRadius: BorderRadius.circular(24)),
              child: Text('جزاك الله خيراً، وتقبّل منك.', style: TextStyle(fontSize: 18, height: 1.8, fontWeight: FontWeight.w700, color: p.ink)),
            ),
            const SizedBox(height: 12),
            Text('يمكنك الدعم مرة أخرى بعد يوم إن شئت.', style: TextStyle(fontSize: 14, height: 1.8, color: p.muted)),
          ] else if (phase == _Phase.waiting) ...[
            Container(
              key: const ValueKey('support-wait'),
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(color: p.sage, borderRadius: BorderRadius.circular(24)),
              child: Text(
                'شكر الله لك دعمك. يُتاح الدعم مرة كل يوم، فيمكنك الدعم مرة أخرى ${supportWaitText(waitLeft ?? supportCooldown)}.',
                style: TextStyle(fontSize: 16, height: 1.8, fontWeight: FontWeight.w600, color: p.ink),
              ),
            ),
          ] else if (available == null) ...[
            const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())),
          ] else if (available == false) ...[
            Text('الدعم غير متاح الآن على هذا الجهاز.', key: const ValueKey('support-unavailable'), style: TextStyle(fontSize: 15, height: 1.8, color: p.muted)),
          ] else ...[
            Row(
              children: [
                for (final d in supportPresets) ...[
                  Expanded(child: _PresetCard(dollars: d, offer: _offers[d], loaded: _offers.containsKey(d), selected: selected == d, onTap: () => _pick(d))),
                  if (d != supportPresets.last) const SizedBox(width: 10),
                ],
              ],
            ),
            const SizedBox(height: 18),
            if (missing)
              Text('هذا المبلغ غير متاح الآن. جرّب مبلغاً آخر.', key: const ValueKey('support-missing'), style: TextStyle(fontSize: 14, height: 1.7, color: p.danger)),
            if (message != null) Text(message!, key: const ValueKey('support-message'), style: TextStyle(fontSize: 14, height: 1.7, color: p.danger)),
            const SizedBox(height: 8),
            Opacity(
              opacity: offer != null && phase == _Phase.choosing ? 1 : 0.5,
              child: GoldButton(
                key: const ValueKey('support-buy'),
                label: phase == _Phase.buying ? 'جارٍ الدعم…' : (offer == null ? 'اختر مبلغاً' : 'ادعم بمبلغ ${offer.price}'),
                icon: Icons.favorite_rounded,
                expand: true,
                onPressed: offer != null && phase == _Phase.choosing ? _buy : () {},
              ),
            ),
          ],
          if (available == true) ...[
            const SizedBox(height: 20),
            Material(
              color: p.card,
              borderRadius: BorderRadius.circular(20),
              child: SwitchListTile(
                key: const ValueKey('support-reminder'),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                title: Text('ذكّرني بالدعم كل ٣ أيام', style: TextStyle(fontSize: 14.5, color: p.ink)),
                subtitle: Text('إشعار لطيف يفتح هذه الصفحة، ويسكت شهراً بعد كل دعم.', style: TextStyle(fontSize: 12.5, color: p.muted)),
                value: ref.watch(supportReminderProvider),
                onChanged: (v) => ref.read(supportReminderProvider.notifier).set(v),
              ),
            ),
          ],
          const SizedBox(height: 20),
          Text(
            'تتم العملية عبر Google Play، ولا يصلنا عنك شيء ولا يُطلب منك حساب في سند. ويُحفظ وقت آخر دعم على جهازك فقط.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, height: 1.8, color: p.faint),
          ),
        ],
      ),
    );
  }
}

class _PresetCard extends StatelessWidget {
  const _PresetCard({required this.dollars, required this.offer, required this.loaded, required this.selected, required this.onTap});
  final int dollars;
  final SupportOffer? offer;
  final bool loaded;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final price = offer?.price ?? (loaded ? '—' : '…');
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? p.gold : p.card,
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          key: ValueKey('support-preset-$dollars'),
          borderRadius: BorderRadius.circular(24),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 6),
            alignment: Alignment.center,
            child: FittedBox(fit: BoxFit.scaleDown, child: Text(price, textDirection: TextDirection.ltr, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: selected ? p.onGold : p.ink))),
          ),
        ),
      ),
    );
  }
}
