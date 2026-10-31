import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sanad/app/router.dart';
import 'package:sanad/features/assistant/assistant.dart';
import 'package:sanad/features/library/library_screens.dart';

import 'today_screen_test.dart' show pumpApp;
import 'vectors_test.dart' show loadContent;

void main() {
  final content = loadContent();
  List<String> routes(String q, {List<AudioTrack> tracks = const []}) => assistantAnswer(q, content, tracks: tracks).links.map((l) => l.to).toList();

  test('يطابق ما يُكتب بمحتوى التطبيق: صوتيات وأدعية وبرامج وسكينة', () {
    expect(routes('أريد الرقية الشرعية كاملة').first, '/library?q=الرقية الشرعية كاملة');
    expect(routes('سورة البقرة').first, '/library?q=سورة البقرة');
    expect(routes('أدعية'), contains('/library?category=Dua'));
    expect(routes('برنامج'), contains('/programs'));
    expect(routes('لا أستطيع النوم'), contains('/sakina?for=sleep'));
    expect(routes('العين والحسد'), contains('/ruqyah/ayn-hasad'));
    expect(routes('اليوغا'), contains('/awareness/guide/yoga'));
  });

  test('مقاطع المكتبة بأسمائها لمن هو داخل', () {
    const track = AudioTrack(id: 't1', title: 'دعاء الكرب', sourceLabel: 'حصن المسلم', category: 'Dua', durationSeconds: 60, mediaKind: 'Audio');
    expect(routes('دعاء الكرب', tracks: [track]), contains('/library?q=%D8%AF%D8%B9%D8%A7%D8%A1+%D8%A7%D9%84%D9%83%D8%B1%D8%A8'));
  });

  test('بلا تطابق: أبواب البداية بدل رد فارغ', () {
    final reply = assistantAnswer('زززز', content);
    expect(reply.links.map((l) => l.to), containsAll(['/library', '/ruqyah', '/programs', '/self-ruqyah']));
  });

  test('عبارات إيذاء النفس: رسالة سلامة قبل أي نتيجة', () {
    final reply = assistantAnswer('أفكر في الانتحار', content);
    expect(reply.urgent, isTrue);
    expect(reply.text, content.assistant.crisisReply);
  });

  testWidgets('المساعد من الإعدادات يفتح المحادثة، واقتراح يعطي رابطاً يفتح الصفحة', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('open-settings')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-assistant')));
    await tester.pumpAndSettle();
    expect(find.text(content.assistant.greeting), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('assistant-suggestion-برنامج رقية')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('assistant-link-/programs')));
    await tester.pumpAndSettle();
    expect(router.routerDelegate.currentConfiguration.uri.path, '/programs');
    expect(find.text(content.assistant.greeting), findsNothing);
  });

  testWidgets('الكتابة والإرسال', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('open-settings')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-assistant')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('assistant-input')), 'أشعر بضيق');
    await tester.tap(find.byKey(const ValueKey('assistant-send')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('assistant-link-/sakina?for=distress')));
    // نبض سكينة دائم فلا يستقر pumpAndSettle
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    // سكينة شاشة تُفتح فوق الحالية (push) على حالة الضيق
    expect(find.text('→ خروج'), findsOneWidget);
    expect(find.text(loadContent().sakinaNeeds.firstWhere((n) => n.id == 'distress').label), findsOneWidget);
  });
}
