import '../core/features.dart';
import '../features/support/support_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/prayer/prayer_screen.dart';
import '../features/account/account_screen.dart';
import '../features/account/login_screen.dart';
import '../features/khatma/khatma_screens.dart';
import '../features/library/library_screens.dart';
import '../features/plans/plan_screens.dart';
import '../features/companion/awareness_screen.dart';
import '../features/companion/programs_screen.dart';
import '../features/companion/sakina_screen.dart';
import '../features/companion/self_ruqyah_screen.dart';
import '../features/companion/home_screen.dart';
import '../features/companion/reminders_screen.dart';
import '../features/companion/today_screen.dart';
import '../features/journal/journal_screen.dart';
import '../features/privacy/discreet.dart';
import '../features/privacy/privacy_screen.dart';
import '../features/ruqyah/ruqyah_home.dart';
import '../features/ruqyah/ruqyah_screens.dart';
import '../features/ruqyah/wird_screen.dart';
import '../theme/palette.dart';

/*
  المسارات نفسها في الويب (docs/flutter-app-plan.md §4)، فتعمل الروابط العميقة بالشكل نفسه.
  الرفيق بلا حساب كاملاً، والرقية والمكتبة، والدليل والحجز والمحادثة والتوصيات والإشعارات (الأسابيع 7–9).
*/
/// صفحات «شيخ موثوق» (الدليل والحجز والمحادثة والتوصيات والبلاغات) حُذفت من سند (ADR-0027). الروابط القديمة إليها
/// (إشعار قديم، رابط مشاركة) تفتح «اليوم» بدل صفحة خطأ.
const _removedPrefixes = ['/directory', '/providers', '/organizations', '/book', '/bookings', '/conversations', '/recommendations', '/notifications', '/report'];

/// رابط من خارج التطبيق (sanad://open/… من صفحة ويب أو تطبيق آخر) يحمل مخططاً ومضيفاً؛ التنقل الداخلي مسار فقط.
/// أي صفحة ويب تستطيع فتح هذه الروابط، فلا يُقبل منها إلا دعوة الختمة (والرمز فيها يُنقّى قبل استعماله).
/// غيرها يفتح «اليوم»: فلا يملأ رابطٌ خارجي نصاً في شاشة ورد أو عنوان ختمة، ولا يفتح شاشة تنتظر بيانات داخلية.
const _externalPaths = {'/khatma/join'};

@visibleForTesting
String? guardRoute(Uri uri) {
  final path = uri.path;
  if ((uri.hasScheme || uri.host.isNotEmpty) && !_externalPaths.contains(path)) return '/today';
  return _removedPrefixes.any((p) => path == p || path.startsWith('$p/')) ? '/today' : null;
}

/// ميزات مخفية في هذا الإصدار (lib/core/features.dart): أي رابط إليها يفتح «اليوم».
String? _hiddenFeature(String path) {
  bool under(String p) => path == p || path.startsWith('$p/');
  if ((!showKhatma && under('/khatma')) || (!showSheikhPlans && under('/sheikh-plans'))) return '/today';
  return null;
}

final router = GoRouter(
  // تصميم v2: ثلاثة أبواب — اليوم، الرقية، استمع — والتطبيق يفتح على «اليوم»
  initialLocation: '/today',
  // رابط لا يطابق مساراً (رابط قديم، أو عنوان رجوع من مزود دخول) يفتح «اليوم» بدل صفحة خطأ
  onException: (_, _, router) => router.go('/today'),
  redirect: (_, state) => guardRoute(state.uri) ?? _hiddenFeature(state.uri.path),
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => AppShell(shell: shell, location: state.uri.path),
      branches: [
        StatefulShellBranch(routes: [GoRoute(path: '/today', builder: (_, _) => const TodayScreen())]),
        // الرقية: الأوراد، والخطط، وميزان الوعي — والشريط ظاهر فيها كلها
        StatefulShellBranch(routes: [
          GoRoute(
            path: '/ruqyah',
            builder: (_, _) => const RuqyahHomeScreen(),
            routes: [
              GoRoute(path: 'guide/:guideId', builder: (_, state) => GuideScreen(guideId: state.pathParameters['guideId']!)),
              // الروابط القديمة (والتذكيرات) لمجموعة بعينها تفتح الورد بالعدّاد
              GoRoute(path: ':collectionId', redirect: (_, state) => '/wird/${state.pathParameters['collectionId']}'),
            ],
          ),
          GoRoute(
            path: '/programs',
            builder: (_, _) => const ProgramsScreen(),
            routes: [GoRoute(path: ':id', builder: (_, state) => ProgramDetailScreen(id: state.pathParameters['id']!))],
          ),
          GoRoute(
            path: '/awareness',
            builder: (_, _) => const AwarenessScreen(),
            routes: [
              GoRoute(path: 'quiz', builder: (_, _) => const QuizScreen()),
              GoRoute(path: 'guide/:guideId', builder: (_, state) => GuideScreen(guideId: state.pathParameters['guideId']!)),
            ],
          ),
        ]),
        // استمع: الاستماع بلا حساب؛ ?q= و?category= يفتحانه على مقطع أو قسم بعينه (من المساعد)
        StatefulShellBranch(routes: [
          GoRoute(
            path: '/library',
            builder: (_, state) => LibraryScreen(initialQuery: state.uri.queryParameters['q'] ?? '', initialCategory: state.uri.queryParameters['category'] ?? ''),
          ),
        ]),
      ],
    ),
    // الورد بالعدّاد وسكينة شاشتان كاملتان فوق الأبواب
    GoRoute(
      path: '/wird/:collectionId',
      builder: (_, state) => WirdScreen(
        key: ValueKey(state.pathParameters['collectionId']),
        collectionId: state.pathParameters['collectionId']!,
        kicker: state.uri.queryParameters['from'],
      ),
    ),
    GoRoute(path: '/sakina', builder: (_, state) => SakinaScreen(need: state.uri.queryParameters['for'])),
    GoRoute(path: '/plan', builder: (_, _) => const PlanDayScreen()),
    GoRoute(path: '/reminders', builder: (_, _) => const RemindersScreen()),
    GoRoute(path: '/prayer', builder: (_, _) => const PrayerScreen()),
    GoRoute(path: '/support', builder: (_, _) => const SupportScreen()),
    GoRoute(path: '/account', builder: (_, _) => Scaffold(appBar: AppBar(), body: const AccountScreen())),
    // الختمة: القائمة، ثم الجديدة والانضمام (قبل :id حتى لا تُقرأ كمعرّف)
    GoRoute(
      path: '/khatma',
      builder: (_, _) => const KhatmaListScreen(),
      routes: [
        GoRoute(path: 'new', builder: (_, state) => NewKhatmaScreen(title: state.uri.queryParameters['title'])),
        GoRoute(path: 'join', builder: (_, state) => JoinKhatmaScreen(code: state.uri.queryParameters['code'])),
        GoRoute(path: ':id', builder: (_, state) => KhatmaScreen(id: state.pathParameters['id']!)),
      ],
    ),
    // خطط الشيوخ: القراءة قبل :id حتى لا تُقرأ كمعرّف
    GoRoute(
      path: '/sheikh-plans',
      builder: (_, _) => const SheikhPlansScreen(),
      routes: [
        GoRoute(path: 'read', builder: (_, _) => const SheikhPlanReaderScreen()),
        GoRoute(path: ':id', builder: (_, state) => SheikhPlanDetailScreen(id: state.pathParameters['id']!)),
      ],
    ),
    GoRoute(path: '/self-ruqyah', builder: (_, state) => SelfRuqyahScreen(initialMode: state.uri.queryParameters['mode'])),
    GoRoute(path: '/journal', builder: (_, _) => const JournalScreen()),
    GoRoute(path: '/privacy-mode', builder: (_, _) => const PrivacyScreen()),
    GoRoute(
      path: '/login',
      builder: (_, _) => const LoginScreen(),
      routes: [
        GoRoute(
          path: 'two-factor',
          // التذكرة تأتي من شاشة الدخول فقط؛ بلا تذكرة (استعادة مسار، رابط) لا شاشة تُبنى
          redirect: (_, state) => state.extra is String ? null : '/login',
          builder: (_, state) => TwoFactorScreen(ticket: state.extra! as String),
        ),
      ],
    ),
    GoRoute(path: '/consent', builder: (_, _) => const ConsentScreen()),
    GoRoute(path: '/favorites', builder: (_, _) => const FavoritesScreen()),
  ],
);

class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.shell, required this.location});
  final StatefulNavigationShell shell;
  final String location;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.p;
    final discreet = ref.watch(discreetProvider);
    return Scaffold(
      // الخروج السريع في الوضع المتحفّظ: في شريط رفيع خاص به فوق المحتوى، لا عائماً فوقه
      body: !discreet
          ? shell
          : Column(
              children: [
                SafeArea(
                  bottom: false,
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: IconButton(
                      key: const ValueKey('quick-exit'),
                      onPressed: () => quickExit(ref, GoRouter.of(context)),
                      tooltip: 'خروج سريع',
                      icon: Icon(Icons.close_rounded, color: p.muted),
                    ),
                  ),
                ),
                Expanded(child: MediaQuery.removePadding(context: context, removeTop: true, child: shell)),
              ],
            ),
      // المشغّل المصغّر فوق الأبواب، ثم الأبواب الثلاثة
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ColoredBox(color: p.paper, child: const MiniPlayer()),
          DecoratedBox(
            decoration: BoxDecoration(border: Border(top: BorderSide(color: p.ink.withValues(alpha: 0.08)))),
            child: NavigationBar(
              selectedIndex: shell.currentIndex,
              onDestinationSelected: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
              destinations: [
                const NavigationDestination(icon: Icon(Icons.wb_twilight_outlined), selectedIcon: Icon(Icons.wb_twilight), label: 'اليوم'),
                NavigationDestination(icon: const Icon(Icons.menu_book_outlined), selectedIcon: const Icon(Icons.menu_book), label: discreet ? 'وِردي' : 'الرقية'),
                const NavigationDestination(icon: Icon(Icons.headphones_outlined), selectedIcon: Icon(Icons.headphones), label: 'استمع'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
