import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/palette.dart';
import '../../ui/v2.dart';
import 'support_billing.dart';

/*
  «ادعم سند»: بطاقتان جاهزتان (5 و10 دولار أو ما يعادلهما بعملة بلدك) أو مبلغ تحدده أنت من 1 إلى 1000 دولار.
  السعر المعروض يأتي من Google Play بعملة بلد المستخدم. الدعم اختياري ولا يفتح ولا يحجب شيئاً.
*/

class SupportScreen extends ConsumerStatefulWidget {
  const SupportScreen({super.key});

  @override
  ConsumerState<SupportScreen> createState() => _SupportScreenState();
}

enum _Phase { choosing, buying, thanks }

class _SupportScreenState extends ConsumerState<SupportScreen> {
  final _custom = TextEditingController();
  final _offers = <int, SupportOffer?>{};
  StreamSubscription<SupportOutcome>? _sub;
  Timer? _debounce;
  int? selected;
  String? message;
  bool? available;
  _Phase phase = _Phase.choosing;

  SupportBilling get _billing => ref.read(supportBillingProvider);

  @override
  void initState() {
    super.initState();
    _sub = _billing.outcomes.listen(_onOutcome);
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

  void _onOutcome(SupportOutcome o) {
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

  void _typed(String text) {
    _debounce?.cancel();
    final n = int.tryParse(text);
    if (n == null || !validSupportAmount(n)) {
      setState(() {
        selected = null;
        message = text.isEmpty ? null : 'اكتب مبلغاً من $minSupportDollars إلى $maxSupportDollars دولار.';
      });
      return;
    }
    setState(() {
      selected = n;
      message = null;
    });
    _debounce = Timer(const Duration(milliseconds: 350), () => _fetch(n));
  }

  void _pick(int dollars) {
    _custom.clear();
    setState(() {
      selected = dollars;
      message = null;
    });
  }

  Future<void> _buy() async {
    final offer = selected == null ? null : _offers[selected!];
    if (offer == null) return;
    setState(() {
      phase = _Phase.buying;
      message = null;
    });
    await _billing.buy(offer);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    unawaited(_sub?.cancel());
    _custom.dispose();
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
          ] else if (available == null) ...[
            const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())),
          ] else if (available == false) ...[
            Text('الدعم غير متاح الآن على هذا الجهاز.', key: const ValueKey('support-unavailable'), style: TextStyle(fontSize: 15, height: 1.8, color: p.muted)),
          ] else ...[
            Row(
              children: [
                for (final d in supportPresets) ...[
                  Expanded(child: _PresetCard(dollars: d, offer: _offers[d], loaded: _offers.containsKey(d), selected: selected == d, onTap: () => _pick(d))),
                  if (d != supportPresets.last) const SizedBox(width: 12),
                ],
              ],
            ),
            const SizedBox(height: 18),
            TextField(
              key: const ValueKey('support-custom'),
              controller: _custom,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
              textDirection: TextDirection.ltr,
              onChanged: _typed,
              decoration: InputDecoration(
                labelText: 'مبلغ آخر بالدولار ($minSupportDollars – $maxSupportDollars)',
                helperText: 'يظهر لك المبلغ بعملة بلدك قبل التأكيد.',
                suffixText: r'$',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(18)),
              ),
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
                label: offer == null ? 'اختر مبلغاً' : 'ادعم بمبلغ ${offer.price}',
                icon: Icons.favorite_rounded,
                expand: true,
                onPressed: offer != null && phase == _Phase.choosing ? _buy : () {},
              ),
            ),
          ],
          const SizedBox(height: 20),
          Text(
            'تتم العملية عبر Google Play ولا نحفظ عنك شيئاً ولا يُطلب منك حساب في سند.',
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
            padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 12),
            alignment: Alignment.center,
            child: Text(price, textDirection: TextDirection.ltr, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: selected ? p.onGold : p.ink)),
          ),
        ),
      ),
    );
  }
}
