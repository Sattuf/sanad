import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../theme/palette.dart';
import 'support_billing.dart';
import 'support_reminder.dart';

/// شارة «ادعم سند» في «اليوم»: كل خمسة أيام مرة، تختفي بالإغلاق أو باللمس. لا تظهر حيث لا يُتاح الدعم.
class SupportBanner extends ConsumerWidget {
  const SupportBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!(ref.watch(supportAvailableProvider).value ?? false)) return const SizedBox.shrink();
    if (!ref.watch(supportBannerProvider)) return const SizedBox.shrink();
    final p = context.p;
    final banner = ref.read(supportBannerProvider.notifier);
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Material(
        color: p.sand,
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          key: const ValueKey('support-banner'),
          borderRadius: BorderRadius.circular(24),
          onTap: () {
            banner.dismiss();
            context.push('/support');
          },
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 4, 12),
            child: Row(
              children: [
                Icon(Icons.favorite_rounded, color: p.clayDeep, size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('سند مجاني بفضل الله ثم بدعمكم', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.ink)),
                      Text('إن نفعك فادعم استمراره', style: TextStyle(fontSize: 13, color: p.muted)),
                    ],
                  ),
                ),
                IconButton(
                  key: const ValueKey('support-banner-close'),
                  tooltip: 'إغلاق',
                  onPressed: banner.dismiss,
                  icon: Icon(Icons.close_rounded, size: 20, color: p.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
