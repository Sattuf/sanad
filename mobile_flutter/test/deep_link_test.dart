import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sanad/core/features.dart';
import 'package:sanad/app/router.dart';

import 'today_screen_test.dart' show pumpApp;

/// رابط يصل من النظام كما يصل sanad://open/… من صفحة ويب أو تطبيق آخر.
Future<void> openExternal(WidgetTester tester, String url) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    'flutter/navigation',
    const JSONMethodCodec().encodeMethodCall(MethodCall('pushRouteInformation', {'location': url, 'state': null})),
    (_) {},
  );
  await tester.pumpAndSettle();
}

String location() => router.routerDelegate.currentConfiguration.uri.path;

void main() {
  // الختمة وخطط الشيوخ مخفيتان في الإصدار الأول؛ هذه الاختبارات تشغّل شاشاتهما فتُظهرهما
  setUp(() {
    showKhatma = true;
    showSheikhPlans = true;
  });
  tearDown(() {
    showKhatma = false;
    showSheikhPlans = false;
  });

  test('الروابط الخارجية: دعوة الختمة فقط، وما عداها «اليوم»؛ والتنقل الداخلي كما هو', () {
    expect(guardRoute(Uri.parse('sanad://open/khatma/join?code=ABCDEFGHJK')), isNull);
    for (final url in [
      'sanad://open/wird/morning?from=نص من خارج التطبيق',
      'sanad://open/khatma/new?title=عنوان من خارج التطبيق',
      'sanad://open/login/two-factor',
      'sanad://open/journal',
      'sanad://open/privacy-mode',
      'sanad://open/account',
      'https://example.com/sakina?for=x',
      '//open/library?q=x',
    ]) {
      expect(guardRoute(Uri.parse(url)), '/today', reason: url);
    }
    for (final path in ['/wird/morning?from=اليوم', '/khatma/new?title=x', '/journal', '/khatma/join?code=ABCDEFGHJK', '/account']) {
      expect(guardRoute(Uri.parse(path)), isNull, reason: path);
    }
    expect(guardRoute(Uri.parse('/directory')), '/today');
  });

  testWidgets('رابط خارجي إلى ورد بنص مدسوس يفتح «اليوم» ولا يعرض النص', (tester) async {
    await pumpApp(tester);
    await openExternal(tester, 'sanad://open/wird/morning?from=${Uri.encodeComponent('نص مدسوس')}');
    expect(location(), '/today');
    expect(find.text('نص مدسوس'), findsNothing);
  });

  testWidgets('رابط دعوة الختمة الخارجي يفتح صفحة الانضمام بالرمز', (tester) async {
    await pumpApp(tester);
    await openExternal(tester, 'sanad://open/khatma/join?code=ABCDEFGHJK');
    expect(location(), '/khatma/join');
    expect(find.text('ABCDEFGHJK'), findsOneWidget);
  });

  testWidgets('شاشة رمز التحقق بلا تذكرة تعود إلى الدخول بدل شاشة خطأ', (tester) async {
    await pumpApp(tester);
    router.go('/login/two-factor');
    await tester.pumpAndSettle();
    expect(location(), '/login');
    expect(tester.takeException(), isNull);
  });
}
