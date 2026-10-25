import 'package:flutter/material.dart';

import '../../content/arabic.dart';
import '../../content/content_repository.dart';
import '../library/library_screens.dart' show AudioTrack;

/*
  المساعد: وصول سريع لما في التطبيق — يفهم ما يكتبه المستخدم ويطابقه بالمحتوى نفسه
  (الصوتيات والأدعية والبرامج والآيات والأدلة) ويعطيه أزراراً مباشرة.
  بلا نموذج ذكاء ولا اتصال: لا يؤلّف نصاً دينياً، ولا يفتي ولا يشخّص، ولا يرسل ما يُكتب لأي جهة.
  المواضيع والنصوص من packages/shared (content/companion/assistant.ts) عبر companion.json، كالويب تماماً.
*/

typedef AssistantLink = ({String title, String sub, String to, IconData icon});

class AssistantReply {
  const AssistantReply(this.text, this.links, {this.urgent = false});
  final String text;
  final List<AssistantLink> links;

  /// رسالة سلامة: تُعرض بلون تنبيه ولا تُستبدل بنتائج المحتوى.
  final bool urgent;
}

const _icons = <String, IconData>{
  'library': Icons.headphones_rounded,
  'self': Icons.self_improvement_rounded,
  'programs': Icons.event_note_rounded,
  'ruqyah': Icons.menu_book_rounded,
  'sakina': Icons.waves_rounded,
  'journal': Icons.edit_note_rounded,
  'quiz': Icons.quiz_outlined,
  'awareness': Icons.balance_rounded,
  'guide': Icons.article_outlined,
};

AssistantLink _link(AssistantTopicData t) => (title: t.title, sub: t.sub, to: t.to, icon: _icons[t.icon] ?? Icons.arrow_back_rounded);

/// رد المساعد على ما كتبه المستخدم — نظير assistantAnswer في content/companion/assistant.ts،
/// والمواضيع ونصوص الرد من companion.json. tracks: مقاطع المكتبة إن كان داخلاً (تتطلب الحساب).
AssistantReply assistantAnswer(String query, ContentRepository content, {List<AudioTrack> tracks = const []}) {
  final a = content.assistant;
  final q = normalizeArabic(query);
  if (a.crisisWords.any((w) => q.contains(normalizeArabic(w)))) return AssistantReply(a.crisisReply, a.crisisLinks.map(_link).toList(), urgent: true);

  final topics = <AssistantTopicData>[
    ...a.topics,
    for (final t in tracks)
      (title: t.title, sub: 'استمع — ${t.sourceLabel}', to: Uri(path: '/library', queryParameters: {'q': t.title}).toString(), icon: 'library', keywords: const []),
  ];
  final scored = [
    for (var i = 0; i < topics.length; i++) (topic: topics[i], score: matchScore(query, [topics[i].title, ...topics[i].keywords]), index: i),
  ].where((x) => x.score > 0).toList()
    ..sort((a, b) => b.score != a.score ? b.score.compareTo(a.score) : a.index.compareTo(b.index));

  final seen = <String>{};
  final links = [
    for (final x in scored)
      if (seen.add(x.topic.to)) _link(x.topic),
  ].take(a.maxLinks).toList();
  if (links.isNotEmpty) return AssistantReply(a.found, links);

  // لا تطابق: أبواب البداية بدل رد فارغ
  return AssistantReply(a.notFound, topics.where((t) => a.fallback.contains(t.to)).map(_link).toList());
}
