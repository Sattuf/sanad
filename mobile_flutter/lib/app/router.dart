import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/account/account_screen.dart';
import '../features/assistant/assistant_sheet.dart';
import '../features/account/login_screen.dart';
import '../features/care/booking_screens.dart';
import '../features/care/chat_screens.dart';
import '../features/care/directory_screens.dart';
import '../features/care/sign_in_gate.dart';
import '../features/library/library_screens.dart';
import '../features/companion/awareness_screen.dart';
import '../features/companion/companion_store.dart';
import '../features/companion/programs_screen.dart';
import '../features/companion/sakina_screen.dart';
import '../features/companion/self_ruqyah_screen.dart';
import '../features/companion/today_screen.dart';
import '../features/journal/journal_screen.dart';
import '../features/privacy/discreet.dart';
import '../features/privacy/privacy_screen.dart';
import '../features/ruqyah/ruqyah_screens.dart';
import '../theme/theme.dart';

/*
  المسارات نفسها في الويب (docs/flutter-app-plan.md §4)، فتعمل الروابط العميقة بالشكل نفسه.
  الرفيق بلا حساب كاملاً، والرقية والمكتبة، والدليل والحجز والمحادثة والتوصيات والإشعارات (الأسابيع 7–9).
*/
final router = GoRouter(
  // التطبيق يفتح لكل قادم على «ارقِ نفسك ← الآيات والأذكار»: الباب الأوسط في الشريط السفلي
  initialLocation: '/ruqyah',
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => AppShell(shell: shell, location: state.uri.path),
      branches: [
        StatefulShellBranch(routes: [GoRoute(path: '/today', builder: (_, _) => const TodayScreen())]),
        StatefulShellBranch(routes: [
          GoRoute(path: '/sakina', builder: (_, state) => SakinaScreen(need: state.uri.queryParameters['for'])),
        ]),
        // الأبواب (doors في النصوص المشتركة): يومي، سكينة، ارقِ نفسك (الوسط والبداية)، الوعي — ثم حسابي
        StatefulShellBranch(routes: [
          GoRoute(
            path: '/ruqyah',
            builder: (_, _) => const RuqyahHubScreen(),
            routes: [
              GoRoute(path: 'guide/:guideId', builder: (_, state) => GuideScreen(guideId: state.pathParameters['guideId']!)),
              // مفتاح بالمعرّف: المجموعة التالية تفتح من أعلاها بحالة جديدة لا بتمرير السابقة
              GoRoute(
                path: ':collectionId',
                builder: (_, state) => CollectionScreen(key: ValueKey(state.pathParameters['collectionId']), collectionId: state.pathParameters['collectionId']!),
              ),
            ],
          ),
          GoRoute(
            path: '/programs',
            builder: (_, _) => const ProgramsScreen(),
            routes: [GoRoute(path: ':id', builder: (_, state) => ProgramDetailScreen(id: state.pathParameters['id']!))],
          ),
        ]),
        // أدلة «توعية وتحذير» من باب الوعي، ورابطها على /ruqyah/guide يعمل أيضاً كالويب
        StatefulShellBranch(routes: [
          GoRoute(
            path: '/awareness',
            builder: (_, _) => const AwarenessScreen(),
            routes: [
              GoRoute(path: 'quiz', builder: (_, _) => const QuizScreen()),
              GoRoute(path: 'guide/:guideId', builder: (_, state) => GuideScreen(guideId: state.pathParameters['guideId']!)),
            ],
          ),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: '/account', builder: (_, _) => const AccountScreen()),
        ]),
      ],
    ),
    // الدليل مخفيّ من الشريط الآن (directoryVisible)؛ مساراته باقية للروابط القديمة وتُفتح فوق الشاشة الحالية
    GoRoute(path: '/directory', builder: (_, state) => DirectoryScreen(initialTrack: state.uri.queryParameters['track'] ?? '')),
    GoRoute(path: '/providers/:id', builder: (_, state) => ProviderScreen(id: state.pathParameters['id']!)),
    GoRoute(path: '/organizations/:id', builder: (_, state) => OrganizationScreen(id: state.pathParameters['id']!)),
    GoRoute(path: '/self-ruqyah', builder: (_, _) => const SelfRuqyahScreen()),
    GoRoute(path: '/journal', builder: (_, _) => const JournalScreen()),
    GoRoute(path: '/privacy-mode', builder: (_, _) => const PrivacyScreen()),
    GoRoute(
      path: '/login',
      builder: (_, _) => const LoginScreen(),
      routes: [GoRoute(path: 'two-factor', builder: (_, state) => TwoFactorScreen(ticket: state.extra! as String))],
    ),
    GoRoute(path: '/consent', builder: (_, _) => const ConsentScreen()),
    // ?q= و?category= يفتحان المكتبة على مقطع أو قسم بعينه (من المساعد)
    GoRoute(
      path: '/library',
      builder: (_, state) => LibraryScreen(initialQuery: state.uri.queryParameters['q'] ?? '', initialCategory: state.uri.queryParameters['category'] ?? ''),
    ),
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
    final t = context.t;
    final discreet = ref.watch(discreetProvider);
    final content = ref.watch(contentProvider);
    // اسم الباب من النصوص المشتركة؛ ما بعد «|» اسمه في وضع التمويه
    String door(String id) {
      final names = content.label('doors.$id').split('|');
      return discreet && names.length > 1 ? names[1] : names[0];
    }
    return Scaffold(
      // الخروج السريع في الوضع المتحفّظ (✕ أعلى الشاشة كالويب): في شريط رفيع خاص به فوق المحتوى،
      // لا عائماً فوقه — كان يغطّي زاوية بطاقات المشاهد في صفحات الرقية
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
                      icon: Icon(Icons.close_rounded, color: t.muted),
                    ),
                  ),
                ),
                Expanded(child: MediaQuery.removePadding(context: context, removeTop: true, child: shell)),
              ],
            ),
      // المساعد حاضر في كل الشاشات، في الجهة نفسها كالويب (يسار الشاشة في RTL): وصول سريع للصوتيات والأدعية والبرامج.
      // يغيب عن سكينة (شاشة هادئة) وعن صفحة البرنامج (لها شريط إجراء ثابت في الأسفل)
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton: location.startsWith('/programs/') || location == '/sakina' ? null : FloatingActionButton.extended(
        key: const ValueKey('assistant-fab'),
        heroTag: 'assistant',
        onPressed: () => showAssistant(context),
        backgroundColor: t.surface,
        foregroundColor: t.text,
        elevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.full), side: BorderSide(color: t.border)),
        icon: CircleAvatar(radius: 16, backgroundColor: t.sky, child: Icon(Icons.chat_bubble_outline_rounded, size: 17, color: t.skyStrong)),
        label: const Text('مساعد', style: TextStyle(fontWeight: FontWeight.w600)),
        tooltip: 'المساعد: اكتب ما تبحث عنه — صوتيات أو أدعية أو برامج رقية',
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(border: Border(top: BorderSide(color: t.border))),
        child: NavigationBar(
          selectedIndex: shell.currentIndex,
          onDestinationSelected: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
          destinations: [
            NavigationDestination(icon: const Icon(Icons.wb_twilight_outlined), selectedIcon: const Icon(Icons.wb_twilight), label: door('today')),
            const NavigationDestination(icon: Icon(Icons.waves_outlined), selectedIcon: Icon(Icons.waves_rounded), label: 'سكينة'),
            NavigationDestination(icon: const Icon(Icons.menu_book_outlined), selectedIcon: const Icon(Icons.menu_book), label: door('ruqyah')),
            NavigationDestination(icon: const Icon(Icons.balance_outlined), selectedIcon: const Icon(Icons.balance), label: door('awareness')),
            const NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'حسابي'),
          ],
        ),
      ),
    );
  }
}
