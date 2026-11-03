import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/prayer/prayer_screen.dart';
import '../features/account/account_screen.dart';
import '../features/account/login_screen.dart';
import '../features/care/booking_screens.dart';
import '../features/care/chat_screens.dart';
import '../features/care/directory_screens.dart';
import '../features/care/sign_in_gate.dart';
import '../features/library/library_screens.dart';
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
final router = GoRouter(
  // تصميم v2: ثلاثة أبواب — اليوم، الرقية، استمع — والتطبيق يفتح على «اليوم»
  initialLocation: '/today',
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
    GoRoute(path: '/account', builder: (_, _) => Scaffold(appBar: AppBar(), body: const AccountScreen())),
    // الدليل مخفيّ من الشريط الآن (directoryVisible)؛ مساراته باقية للروابط القديمة وتُفتح فوق الشاشة الحالية
    GoRoute(path: '/directory', builder: (_, state) => DirectoryScreen(initialTrack: state.uri.queryParameters['track'] ?? '')),
    GoRoute(path: '/providers/:id', builder: (_, state) => ProviderScreen(id: state.pathParameters['id']!)),
    GoRoute(path: '/organizations/:id', builder: (_, state) => OrganizationScreen(id: state.pathParameters['id']!)),
    GoRoute(path: '/self-ruqyah', builder: (_, state) => SelfRuqyahScreen(initialMode: state.uri.queryParameters['mode'])),
    GoRoute(path: '/journal', builder: (_, _) => const JournalScreen()),
    GoRoute(path: '/privacy-mode', builder: (_, _) => const PrivacyScreen()),
    GoRoute(
      path: '/login',
      builder: (_, _) => const LoginScreen(),
      routes: [GoRoute(path: 'two-factor', builder: (_, state) => TwoFactorScreen(ticket: state.extra! as String))],
    ),
    GoRoute(path: '/consent', builder: (_, _) => const ConsentScreen()),
    GoRoute(path: '/favorites', builder: (_, _) => const FavoritesScreen()),
    // الحجز والمحادثة والتوصيات والإشعارات والبلاغ تطلب الدخول (الأسابيع 7–9)
    GoRoute(
      path: '/book/:providerId',
      builder: (_, state) => SignInGate(child: BookScreen(providerId: state.pathParameters['providerId']!, offeringId: state.uri.queryParameters['offering'])),
    ),
    GoRoute(
      path: '/bookings',
      builder: (_, _) => const SignInGate(child: MyBookingsScreen()),
      routes: [GoRoute(path: ':id', builder: (_, state) => SignInGate(child: BookingDetailScreen(id: state.pathParameters['id']!)))],
    ),
    GoRoute(path: '/conversations/:id', builder: (_, state) => SignInGate(child: ConversationScreen(id: state.pathParameters['id']!))),
    GoRoute(path: '/recommendations', builder: (_, _) => const SignInGate(child: RecommendationsScreen())),
    GoRoute(path: '/notifications', builder: (_, _) => const SignInGate(child: NotificationsScreen())),
    GoRoute(
      path: '/report',
      builder: (_, state) => SignInGate(child: ReportScreen(targetType: state.uri.queryParameters['targetType'], targetId: state.uri.queryParameters['targetId'])),
    ),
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
