import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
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
  test('الروابط الخارجية كلها «اليوم»؛ والتنقل الداخلي كما هو', () {
    for (final url in [
      'sanad://open/khatma/join?code=ABCDEFGHJK',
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
    for (final path in ['/wird/morning?from=اليوم', '/journal', '/account']) {
      expect(guardRoute(Uri.parse(path)), isNull, reason: path);
    }
    // صفحات محذوفة: «شيخ موثوق»، والختمة وخطط الشيوخ (archive/)
    for (final path in ['/directory', '/khatma', '/khatma/join?code=ABCDEFGHJK', '/sheikh-plans/p1']) {
      expect(guardRoute(Uri.parse(path)), '/today', reason: path);
    }
  });

  testWidgets('رابط خارجي إلى ورد بنص مدسوس يفتح «اليوم» ولا يعرض النص', (tester) async {
    await pumpApp(tester);
    await openExternal(tester, 'sanad://open/wird/morning?from=${Uri.encodeComponent('نص مدسوس')}');
    expect(location(), '/today');
    expect(find.text('نص مدسوس'), findsNothing);
  });

  testWidgets('رابط دعوة ختمة قديم يفتح «اليوم» بدل صفحة خطأ', (tester) async {
    await pumpApp(tester);
    await openExternal(tester, 'sanad://open/khatma/join?code=ABCDEFGHJK');
    expect(location(), '/today');
    expect(tester.takeException(), isNull);
  });

  testWidgets('شاشة رمز التحقق بلا تذكرة تعود إلى الدخول بدل شاشة خطأ', (tester) async {
    await pumpApp(tester);
    router.go('/login/two-factor');
    await tester.pumpAndSettle();
    expect(location(), '/login');
    expect(tester.takeException(), isNull);
  });
}
