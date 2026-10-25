import 'package:flutter/material.dart';

import '../../content/arabic.dart';
import '../../content/content_repository.dart';
import '../library/library_screens.dart' show AudioTrack;

/*
  المساعد: وصول سريع لما في التطبيق — يفهم ما يكتبه المستخدم ويطابقه بالمحتوى نفسه
  (الصوتيات والأدعية والبرامج والآيات والأدلة) ويعطيه أزراراً مباشرة.
  بلا نموذج ذكاء ولا اتصال: لا يؤلّف نصاً دينياً، ولا يفتي ولا يشخّص، ولا يرسل ما يُكتب لأي جهة.
*/

typedef AssistantLink = ({String title, String sub, String to, IconData icon});

class AssistantReply {
  const AssistantReply(this.text, this.links, {this.urgent = false});
  final String text;
  final List<AssistantLink> links;

  /// رسالة سلامة: تُعرض بلون تنبيه ولا تُستبدل بنتائج المحتوى.
  final bool urgent;
}

const assistantGreeting = 'أنا مساعد سند: اكتب ما تبحث عنه وأدلّك عليه — تلاوة أو دعاء أو ذكر أو برنامج رقية. '
    'أدلّك على ما في التطبيق فقط؛ لا أفتي ولا أشخّص.';

/// اقتراحات البداية — كل واحدة تُرسل كأن المستخدم كتبها.
const assistantSuggestions = ['الرقية الشرعية كاملة', 'سورة البقرة', 'دعاء الكرب', 'أذكار الصباح والمساء', 'برنامج رقية', 'أشعر بضيق'];

/// عبارات إيذاء النفس: تُقدَّم السلامة على أي نتيجة.
const _crisis = ['انتحر', 'انتحار', 'اقتل نفسي', 'أؤذي نفسي', 'اذي نفسي', 'أنهي حياتي', 'لا أريد أن أعيش', 'لا اريد العيش', 'اموت نفسي'];

const crisisReply = 'سلامتك أهم من كل شيء. إن كنت تفكّر في إيذاء نفسك فاتصل الآن بالطوارئ ٩١١، '
    'أو اطلب من شخص تثق به أن يكون معك. لستَ وحدك.';

typedef _Topic = ({String title, String sub, String to, IconData icon, List<String> keywords});

const _libraryIcon = Icons.headphones_rounded;

List<_Topic> _topics(ContentRepository content, List<AudioTrack> tracks) {
  const sakinaWords = {
    'distress': ['ضيق', 'هم', 'حزن', 'كرب', 'قلق', 'خوف', 'توتر', 'اختناق', 'خنقة'],
    'night': ['فزع', 'كابوس', 'كوابيس', 'خوف في الليل', 'وحشة', 'استيقظت خائفا'],
    'sleep': ['أرق', 'نوم', 'لا أنام', 'سهر', 'لا أستطيع النوم'],
  };
  return [
    (title: 'الرقية الشرعية كاملة', sub: 'تلاوة كاملة بأصوات القرّاء', to: '/library?q=الرقية الشرعية كاملة', icon: _libraryIcon,
        keywords: ['الرقية الشرعية كاملة', 'رقية كاملة', 'صوت الرقية', 'تلاوة الرقية', 'رقية مسموعة']),
    (title: 'سورة البقرة كاملة', sub: 'بأصوات القرّاء', to: '/library?q=سورة البقرة', icon: _libraryIcon, keywords: ['سورة البقرة', 'البقرة']),
    (title: 'الأدعية المسجّلة', sub: 'في الاستماع', to: '/library?category=Dua', icon: _libraryIcon, keywords: ['دعاء', 'أدعية', 'دعوات', 'أدعية مسجلة']),
    (title: 'الأذكار الصوتية', sub: 'في الاستماع', to: '/library?category=Adhkar', icon: _libraryIcon, keywords: ['أذكار صوتية', 'أذكار مسموعة', 'استماع الأذكار']),
    (title: 'الاستماع', sub: 'كل الصوتيات', to: '/library', icon: _libraryIcon,
        keywords: ['صوت', 'صوتيات', 'استماع', 'اسمع', 'تلاوة', 'قارئ', 'قراء', 'مقاطع', 'العفاسي', 'الحصري', 'المنشاوي']),
    (title: 'جلسة رقية ذاتية', sub: 'مرشد خطوة بخطوة', to: '/self-ruqyah', icon: Icons.self_improvement_rounded,
        keywords: ['أرقي نفسي', 'رقية نفسي', 'جلسة رقية', 'كيف أرقي', 'الرقية الذاتية', 'نفث', 'أرقي أهلي']),
    (title: 'برامج الرقية', sub: 'خطط يومية واضحة', to: '/programs', icon: Icons.event_note_rounded,
        keywords: ['برنامج', 'برامج', 'خطة', 'خطط', 'التزام', 'ورد يومي']),
    (title: 'الآيات والأذكار', sub: 'الرقية والتحصين', to: '/ruqyah', icon: Icons.menu_book_rounded,
        keywords: ['آيات', 'آيات الرقية', 'أذكار', 'تحصين', 'حصن', 'أذكار الصباح', 'أذكار المساء', 'أذكار النوم']),
    for (final n in content.sakinaNeeds)
      (title: 'سكينة: ${n.label}', sub: 'ذكر وآيات بصوت هادئ', to: '/sakina?for=${n.id}', icon: Icons.waves_rounded, keywords: [n.label, ...?sakinaWords[n.id]]),
    (title: 'مذكّرتي', sub: 'تابع حالك يوماً بيوم', to: '/journal', icon: Icons.edit_note_rounded, keywords: ['مذكرة', 'مذكرتي', 'يومياتي', 'أكتب', 'متابعة حالتي']),
    (title: 'اختبر وعيك', sub: 'يقترح عليك البرنامج الأنسب', to: '/awareness/quiz', icon: Icons.quiz_outlined,
        keywords: ['اختبار', 'اختبر', 'من أين أبدأ', 'لا أعرف من أين أبدأ']),
    (title: 'الميزان والأدلة', sub: 'ما يصح وما لا يصح', to: '/awareness', icon: Icons.balance_rounded,
        keywords: ['خرافة', 'صحيح', 'هل يجوز', 'شبهة', 'بدعة', 'ميزان', 'سحر', 'عين', 'حسد']),
    for (final c in content.ruqyah.collections)
      (title: c.title, sub: c.subtitle, to: '/ruqyah/${c.id}', icon: Icons.menu_book_rounded, keywords: const []),
    for (final g in content.ruqyah.guides)
      (title: g.title, sub: g.subtitle, to: g.kind == 'awareness' ? '/awareness/guide/${g.id}' : '/ruqyah/guide/${g.id}', icon: Icons.article_outlined, keywords: const []),
    for (final p in content.programs) (title: p.title, sub: p.tagline, to: '/programs/${p.id}', icon: Icons.event_note_rounded, keywords: const []),
    for (final t in tracks)
      (title: t.title, sub: 'استمع — ${t.sourceLabel}', to: Uri(path: '/library', queryParameters: {'q': t.title}).toString(), icon: _libraryIcon, keywords: const []),
  ];
}

/// رد المساعد على ما كتبه المستخدم. tracks: مقاطع المكتبة إن كان داخلاً (تتطلب الحساب).
AssistantReply assistantAnswer(String query, ContentRepository content, {List<AudioTrack> tracks = const []}) {
  final q = normalizeArabic(query);
  if (_crisis.any((w) => q.contains(normalizeArabic(w)))) {
    final distress = content.sakinaNeeds.where((n) => n.id == 'distress');
    return AssistantReply(crisisReply, [
      for (final n in distress) (title: 'سكينة: ${n.label}', sub: 'ذكر وآيات بصوت هادئ', to: '/sakina?for=${n.id}', icon: Icons.waves_rounded),
    ], urgent: true);
  }

  final topics = _topics(content, tracks);
  final scored = [
    for (var i = 0; i < topics.length; i++) (topic: topics[i], score: matchScore(query, [topics[i].title, ...topics[i].keywords]), index: i),
  ].where((x) => x.score > 0).toList()
    ..sort((a, b) => b.score != a.score ? b.score.compareTo(a.score) : a.index.compareTo(b.index));

  final seen = <String>{};
  final links = <AssistantLink>[
    for (final x in scored)
      if (seen.add(x.topic.to)) (title: x.topic.title, sub: x.topic.sub, to: x.topic.to, icon: x.topic.icon),
  ].take(5).toList();
  if (links.isNotEmpty) return AssistantReply('هذا ما وجدته لك:', links);

  // لا تطابق: أبواب البداية بدل رد فارغ
  return AssistantReply('لم أجد شيئاً بهذا الاسم. جرّب كلمة أخرى، أو ابدأ من هنا:', [
    for (final t in topics.where((t) => const ['/library', '/ruqyah', '/programs', '/self-ruqyah'].contains(t.to)))
      (title: t.title, sub: t.sub, to: t.to, icon: t.icon),
  ]);
}
