import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sanad/core/audio.dart';
import 'package:sanad/features/account/settings_sheet.dart';
import 'package:sanad/features/companion/companion_store.dart';
import 'package:sanad/features/library/library_screens.dart';
import 'package:sanad/features/library/static_library.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'today_screen_test.dart' show FakeAudio, FakeDevice, pumpApp;

void main() {
  testWidgets('الإعدادات: «شارك تطبيق سند» يرسل رابط Google Play العام، وإنستغرام يفتح حساب سند', (tester) async {
    final device = FakeDevice();
    await pumpApp(tester, device: device);
    await tester.tap(find.byKey(const ValueKey('open-settings')));
    await tester.pumpAndSettle();

    await tester.dragUntilVisible(find.byKey(const ValueKey('settings-share-app')), find.byKey(const ValueKey('settings-assistant')), const Offset(0, -150));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-share-app')));
    await tester.pumpAndSettle();
    expect(device.outbound.sharedTexts.single, contains('https://play.google.com/store/apps/details?id=app.sanad'));
    expect(device.outbound.sharedTexts.single, isNot(contains('testing')));

    expect(find.text('@SANADMKH'), findsOneWidget);
    await tester.dragUntilVisible(find.byKey(const ValueKey('settings-instagram')), find.byKey(const ValueKey('settings-assistant')), const Offset(0, -150));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-instagram')));
    await tester.pumpAndSettle();
    expect(device.outbound.opened.single, Uri.parse('https://www.instagram.com/sanadmkh/'));
    expect(instagramUrl.host, 'www.instagram.com');
  });

  test('cacheAll: ينزّل كل الآيات ويبلّغ بالتقدّم، ويرمي بلا شبكة', () async {
    final audio = FakeAudio();
    final urls = [for (var a = 1; a <= 10; a++) ayahAudioUrl(18, a)];
    final seen = <int>[];
    await cacheAll(audio, urls, onProgress: seen.add);
    expect(audio.cached, containsAll(urls));
    expect(seen.last, urls.length);
    await expectLater(cacheAll(FakeAudio(fail: true), urls), throwsA(anything));
  });

  test('تنزيل مقطع من آيات (الكهف): كل آياته تُحفظ، ويُعدّ منزَّلاً، والإزالة تحذفها', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final audio = FakeAudio();
    final c = ProviderContainer(overrides: [prefsProvider.overrideWithValue(prefs), recitationAudioProvider.overrideWithValue(audio)]);
    addTearDown(c.dispose);
    final kahf = staticLibrary.firstWhere((t) => t.title == 'سورة الكهف كاملة');
    expect(await c.read(downloadsProvider.notifier).download(kahf), isTrue);
    expect(audio.cached.length, 110);
    expect(c.read(downloadsProvider), contains(kahf.id));
    await c.read(downloadsProvider.notifier).remove(kahf);
    expect(audio.cached, isEmpty);
    expect(c.read(downloadsProvider), isNot(contains(kahf.id)));
  });

  testWidgets('الورد: زر التنزيل يحفظ آيات الورد كلها بالقارئ المختار', (tester) async {
    final audio = FakeAudio();
    await pumpApp(tester, location: '/wird/ruqyah-quran', audio: audio);
    await tester.tap(find.byKey(const ValueKey('wird-download')));
    await tester.pumpAndSettle();
    expect(audio.cached, isNotEmpty);
    expect(audio.cached.every((u) => u.contains('Alafasy')), isTrue);
    expect(find.text('نُزّلت آيات الورد — تعمل الآن بلا إنترنت'), findsOneWidget);
    expect(find.byIcon(Icons.download_done_rounded), findsOneWidget);
  });
}
