import 'package:flutter/material.dart';
import '../../core/audio.dart' show serverless;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api.dart';
import '../../core/platform_services.dart';
import '../../core/session.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../assistant/assistant_sheet.dart';
import '../privacy/discreet.dart';
import '../support/support_billing.dart';
import 'auth.dart';
import 'login_screen.dart' show legalUrl;

/// حساب سند على إنستغرام.
const instagramHandle = 'SANADMKH';
final instagramUrl = Uri.https('www.instagram.com', '/sanadmkh/');

/// صفحة التطبيق العامة على Google Play (تعمل للجميع بعد النشر؛ أثناء الاختبار المغلق للمختبِرين المسجَّلين فقط).
const playStoreUrl = 'https://play.google.com/store/apps/details?id=app.sanad';

/// رسالة «شارك تطبيق سند».
const shareAppMessage = 'تطبيق «سند» رفيقك اليومي للرقية الشرعية والتحصين: آيات وأدعية مأثورة بتلاوة مسموعة، مجاناً بلا إعلانات.\n'
    'حمّله من Google Play:\n$playStoreUrl';

/*
  الإعدادات والدخول (تصميم v2): لا صفحة دخول في الطريق.
  «حسابي» صار زراً أعلى «اليوم» يفتح هذه الورقة، والدخول بلمسة جوجل في ورقة تظهر عند الحاجة فقط:
  حفظ مفضلة أو مزامنة الورد.
*/

enum SignInReason { favorite, sync, khatma }

/// ورقة الدخول. تُرجع true إن اكتمل الدخول (وقد تفتح الموافقات أو التحقق بخطوتين بعدها).
Future<bool> showSignInSheet(BuildContext context, {SignInReason reason = SignInReason.sync}) async {
  if (serverless) return false; // الوضع بلا خادم: لا حسابات
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    builder: (_) => _SignInSheet(reason: reason),
  );
  return ok ?? false;
}

class _SignInSheet extends ConsumerStatefulWidget {
  const _SignInSheet({required this.reason});
  final SignInReason reason;

  @override
  ConsumerState<_SignInSheet> createState() => _SignInSheetState();
}

class _SignInSheetState extends ConsumerState<_SignInSheet> {
  bool busy = false;
  String? error;

  Future<void> _google() async {
    setState(() {
      busy = true;
      error = null;
    });
    final router = GoRouter.of(context);
    final nav = Navigator.of(context);
    try {
      final outcome = await ref.read(authProvider).withGoogle();
      if (!mounted) return;
      switch (outcome) {
        case null:
          break; // ألغى المستخدم
        case SignedIn():
          final me = await ref.read(meProvider.future);
          nav.pop(true);
          if (me != null && me.needsConsent) router.push('/consent');
        case NeedsTwoFactor(:final ticket):
          nav.pop(false);
          router.push('/login/two-factor', extra: ticket);
        case WebOnly():
          setState(() => error = webOnlyMessage);
      }
    } on ApiError catch (e) {
      if (mounted) setState(() => error = e.friendly);
    } catch (_) {
      if (mounted) setState(() => error = 'تعذّر إكمال الدخول. حاول مجدداً.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final (icon, title) = switch (widget.reason) {
      SignInReason.favorite => (Icons.favorite_rounded, 'احفظها في مفضلتك'),
      SignInReason.sync => (Icons.cloud_sync_rounded, 'وِردك ومفضلتك على كل أجهزتك'),
      SignInReason.khatma => (Icons.groups_rounded, 'ختمتك مع أسرتك على كل أجهزتك'),
    };
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(shape: BoxShape.circle, color: p.peach),
              child: Icon(icon, size: 32, color: p.peachInk),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontFamily: kNaskh, fontSize: 26, height: 1.3, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text('بلمسة واحدة، بلا كلمة مرور.', style: TextStyle(fontSize: 14, color: p.muted)),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                key: const ValueKey('sheet-google'),
                onPressed: busy ? null : _google,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(44, 54),
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xFF1F1F1F),
                  side: const BorderSide(color: Color(0xFFDADCE0)),
                ),
                child: busy
                    ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'G',
                            style: TextStyle(fontFamily: 'Arial', fontSize: 20, fontWeight: FontWeight.w700, color: Color(0xFF1976D2)),
                          ),
                          SizedBox(width: 10),
                          Flexible(child: Text('المتابعة بحساب Google', textAlign: TextAlign.center)),
                        ],
                      ),
              ),
            ),
            if (error != null) ...[
              const SizedBox(height: 10),
              Text(
                error!,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: p.danger),
              ),
            ],
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                TextButton(
                  onPressed: () {
                    final router = GoRouter.of(context);
                    Navigator.of(context).pop(false);
                    router.push('/login');
                  },
                  style: TextButton.styleFrom(foregroundColor: p.muted),
                  child: const Text('طرق أخرى'),
                ),
                TextButton(
                  key: const ValueKey('sheet-not-now'),
                  onPressed: () => Navigator.of(context).pop(false),
                  style: TextButton.styleFrom(foregroundColor: p.muted),
                  child: const Text('ليس الآن'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// ورقة الإعدادات من زر «اليوم».
Future<void> showSettingsSheet(BuildContext context) =>
    showModalBottomSheet<void>(context: context, isScrollControlled: true, useRootNavigator: true, builder: (_) => const _SettingsSheet());

class _SettingsSheet extends ConsumerWidget {
  const _SettingsSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.p;
    final signedIn = ref.watch(signedInProvider);
    final me = ref.watch(meProvider).value;
    final discreet = ref.watch(discreetProvider);
    final router = GoRouter.of(context);
    void open(String to) {
      Navigator.of(context).pop();
      router.push(to);
    }

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.92,
      builder: (context, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 34),
        children: [
          Semantics(
            header: true,
            child: const Text(
              'الإعدادات',
              style: TextStyle(fontFamily: kNaskh, fontSize: 28, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 14),
          // الحساب: اختياري، والتطبيق كله يعمل بلا حساب
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(24)),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: signedIn ? p.clayDeep : p.sand),
                  child: Icon(signedIn ? Icons.person_rounded : Icons.cloud_off_rounded, size: 21, color: signedIn ? p.onClay : p.ink),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        signedIn ? (me?.displayName ?? 'متصل بحسابك') : 'على هذا الجهاز فقط',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                      Text(signedIn ? 'الورد والمفضلة يُزامَنان' : 'كل شيء يعمل بلا حساب', style: TextStyle(fontSize: 12.5, color: p.muted)),
                    ],
                  ),
                ),
                if (serverless)
                  const SizedBox.shrink()
                else if (signedIn)
                  OutlinedButton(
                        key: const ValueKey('logout'),
                        onPressed: () => ref.read(authProvider).signOut(),
                        style: OutlinedButton.styleFrom(minimumSize: const Size(44, 38), padding: const EdgeInsets.symmetric(horizontal: 14)),
                        child: const Text('خروج', style: TextStyle(fontSize: 13)),
                      )
                else
                  FilledButton(
                        key: const ValueKey('sync'),
                        onPressed: () => showSignInSheet(context),
                        style: FilledButton.styleFrom(
                          backgroundColor: p.ink,
                          foregroundColor: p.paper,
                          minimumSize: const Size(44, 38),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                        ),
                        child: const Text('مزامنة', style: TextStyle(fontSize: 13)),
                      ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(24)),
            child: Column(
              children: [
                _Row(icon: Icons.edit_note_rounded, title: 'مذكّرتي', sub: 'خواطرك وكتاباتك، مشفّرة على جهازك', onTap: () => open('/journal')),
                _Row(icon: Icons.notifications_rounded, title: 'التذكيرات', sub: 'أوقات الورد وتذكير الخطة', onTap: () => open('/reminders')),
                _Row(
                  icon: Icons.visibility_off_rounded,
                  title: 'الوضع المتحفّظ',
                  sub: 'اسم وأيقونة محايدان، وخروج سريع',
                  toggle: discreet,
                  onTap: () => ref.read(discreetProvider.notifier).set(!discreet),
                ),
                _Row(
                  icon: Icons.delete_sweep_rounded,
                  title: 'الخصوصية ومسح البيانات',
                  sub: 'ما يُحفظ على جهازك وكيف تمسحه',
                  onTap: () => open('/privacy-mode'),
                ),
                if (ref.watch(supportAvailableProvider).value ?? false)
                  _Row(key: const ValueKey('settings-support'), icon: Icons.favorite_rounded, title: 'ادعم سند', sub: 'اختياري: 5 أو 10 أو 50 دولاراً', onTap: () => open('/support')),
                if (signedIn)
                  if (!serverless) _Row(icon: Icons.manage_accounts_rounded, title: 'حسابي وبياناتي', sub: 'الاسم، الموافقات، التصدير والحذف', onTap: () => open('/account')),
                _Row(
                  key: const ValueKey('settings-assistant'),
                  icon: Icons.chat_bubble_outline_rounded,
                  title: 'المساعد',
                  sub: 'اكتب ما تبحث عنه: تلاوة، دعاء، خطة',
                  onTap: () {
                    Navigator.of(context).pop();
                    showAssistant(router.routerDelegate.navigatorKey.currentContext ?? context);
                  },
                ),
                _Row(
                  key: const ValueKey('settings-share-app'),
                  icon: Icons.share_rounded,
                  title: 'شارك تطبيق سند',
                  sub: 'ادعُ من تحب إلى الرقية والتحصين',
                  onTap: () => ref.read(outboundProvider).shareText(shareAppMessage),
                ),
                _Row(
                  key: const ValueKey('settings-instagram'),
                  icon: Icons.camera_alt_rounded,
                  title: 'تابعنا على إنستغرام',
                  sub: '@$instagramHandle',
                  onTap: () => ref.read(outboundProvider).openUrl(instagramUrl),
                ),
                _Row(
                  icon: Icons.shield_rounded,
                  title: 'الشروط والخصوصية',
                  sub: 'ما نحفظه ولماذا',
                  onTap: () => ref.read(outboundProvider).openUrl(legalUrl('/privacy')),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'سند مجانية بالكامل: لا اشتراكات ولا ميزات مدفوعة، والدعم اختياري.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: p.faint),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({super.key, required this.icon, required this.title, required this.sub, required this.onTap, this.toggle});
  final IconData icon;
  final String title;
  final String sub;
  final VoidCallback onTap;

  /// مفتاح تبديل بدل السهم
  final bool? toggle;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return Semantics(
      button: toggle == null,
      toggled: toggle,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              SizedBox(width: 28, child: Icon(icon, size: 22, color: p.muted)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                    Text(sub, style: TextStyle(fontSize: 12, color: p.muted)),
                  ],
                ),
              ),
              if (toggle != null)
                ExcludeSemantics(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: 46,
                    height: 28,
                    padding: const EdgeInsets.all(3),
                    alignment: toggle! ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
                    decoration: BoxDecoration(color: toggle! ? p.olive : p.track, borderRadius: BorderRadius.circular(Radii.full)),
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
                    ),
                  ),
                )
              else
                Icon(Icons.chevron_left_rounded, size: 22, color: p.faint),
            ],
          ),
        ),
      ),
    );
  }
}
