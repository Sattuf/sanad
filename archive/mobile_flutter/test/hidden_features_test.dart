import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sanad/app/router.dart';
import 'package:sanad/core/features.dart';
import 'package:sanad/features/seasons/seasons.dart';

import 'today_screen_test.dart' show pumpApp;

/// الإصدار الأول يخفي خطط الشيوخ والختمة: لا بابَ ولا مساراً ولا إجراءً موسمياً ينتهي إليهما.
void main() {
  test('الافتراضي: كلتاهما مخفية', () {
    expect(showSheikhPlans, isFalse);
    expect(showKhatma, isFalse);
  });

  testWidgets('شاشة الرقية بلا بابَي خطط الشيوخ والختمة', (tester) async {
    await pumpApp(tester, location: '/ruqyah');
    expect(find.byKey(const ValueKey('sheikh-plans-door')), findsNothing);
    expect(find.byKey(const ValueKey('khatma-door')), findsNothing);
    expect(find.text('خطط الشيوخ'), findsNothing);
    expect(find.text('ختمة مع أسرتك'), findsNothing);
  });

  testWidgets('فتح مساريهما يعيد إلى «اليوم»', (tester) async {
    await pumpApp(tester);
    for (final path in ['/khatma', '/khatma/new', '/khatma/join?code=ABCDEFGHJK', '/sheikh-plans', '/sheikh-plans/read']) {
      router.go(path);
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.path, '/today', reason: path);
    }
  });

  test('الموسم الذي ينتهي إلى الختمة يصير استماعاً إلى القرآن، وتعود الختمة عند إظهارها', () {
    final ramadan = DateTime(2026, 3, 1);
    expect(seasonFor(ramadan)!.route, '/library');
    expect(seasonFor(ramadan)!.action, 'استمع إلى القرآن');
    showKhatma = true;
    addTearDown(() => showKhatma = false);
    expect(seasonFor(ramadan)!.route, startsWith('/khatma'));
  });
}
