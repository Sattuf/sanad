import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../theme/theme.dart';
import '../../ui/components.dart';
import 'discreet.dart';
import 'local_data.dart';

/*
  «الوضع المتحفّظ ومسح البيانات»: خانة واحدة في الإعدادات تجمع الأمرين فقط.
  على الجوال يبدّل الوضع المتحفّظ أيقونة التطبيق واسمه فعلاً (أيقونة بديلة).
*/
class PrivacyScreen extends ConsumerStatefulWidget {
  const PrivacyScreen({super.key});

  @override
  ConsumerState<PrivacyScreen> createState() => _PrivacyScreenState();
}

class _PrivacyScreenState extends ConsumerState<PrivacyScreen> {
  bool confirm = false;
  bool wiped = false;

  Future<void> _wipeAll() async {
    await wipeLocalData(ref);
    if (!mounted) return;
    setState(() => wiped = true);
    await Future<void>.delayed(const Duration(milliseconds: 800));
    if (mounted) context.go('/today');
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final on = ref.watch(discreetProvider);
    return Scaffold(
      appBar: AppBar(),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
        children: [
          const PageHeader(title: 'الوضع المتحفّظ ومسح البيانات', subtitle: 'كل بياناتك على جهازك فقط، بلا تتبّع ولا إعلانات.'),
          SanadCard(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: SwitchListTile(
              key: const ValueKey('discreet'),
              value: on,
              onChanged: (v) => ref.read(discreetProvider.notifier).set(v),
              title: const Text('الوضع المتحفّظ', style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(
                'يظهر التطبيق باسم «ملاحظاتي» وبأيقونة محايدة، وتُستبدل التسميات بأخرى عامة، ويظهر زر «✕» للخروج السريع.',
                style: TextStyle(fontSize: 14, color: t.muted),
              ),
            ),
          ),
          const SizedBox(height: 16),
          SanadCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('مسح كل بياناتي من هذا الجهاز', style: TextStyle(fontWeight: FontWeight.w700, color: t.danger)),
                const SizedBox(height: 4),
                Text('يحذف المذكّرة والتقدّم والتذكير والتلاوات المحفوظة. لا يمكن التراجع.', style: TextStyle(fontSize: 14, color: t.muted)),
                const SizedBox(height: 12),
                if (wiped)
                  Semantics(liveRegion: true, child: Text('مُسحت البيانات المحلية.', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: t.success)))
                else if (!confirm)
                  TextButton(onPressed: () => setState(() => confirm = true), style: TextButton.styleFrom(foregroundColor: t.danger), child: const Text('مسح…'))
                else
                  FilledButton(
                    onPressed: _wipeAll,
                    style: FilledButton.styleFrom(backgroundColor: t.danger, foregroundColor: t.primaryContrast),
                    child: const Text('تأكيد المسح النهائي'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
