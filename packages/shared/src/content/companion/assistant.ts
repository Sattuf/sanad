/*
  المساعد: وصول سريع لما في التطبيق — يطابق ما يكتبه المستخدم بالمحتوى نفسه
  (الصوتيات والأدعية والبرامج والآيات والأدلة وأحوال السكينة) ويعطيه روابط مباشرة.
  بلا نموذج ذكاء ولا اتصال: لا يؤلّف نصاً دينياً، ولا يفتي ولا يشخّص، ولا يرسل ما يُكتب لأي جهة.
  مشترك بين الويب وتطبيق Flutter (ADR-0023): المواضيع تُصدَّر إلى JSON بـ scripts/export-dart.mjs.
*/
import { matchScore, normalizeArabic } from "../../lib/arabic";
import { collections, guides } from "../ruqyah";
import { PROGRAMS } from "./programs";
import { SAKINA_NEEDS, SAKINA_NEED_ORDER } from "./sakina";

/** اسم الأيقونة — كل تطبيق يرسمها بأيقوناته. */
export type AssistantIcon = "library" | "self" | "programs" | "ruqyah" | "sakina" | "journal" | "quiz" | "awareness" | "guide";

export interface AssistantLink {
  title: string;
  sub: string;
  to: string;
  icon: AssistantIcon;
}

export interface AssistantTopic extends AssistantLink {
  /** كلمات يكتبها الناس للوصول إلى هذا الموضوع، فوق عنوانه */
  keywords: string[];
}

export interface AssistantReply {
  text: string;
  links: AssistantLink[];
  /** رسالة سلامة: تُعرض بلون تنبيه ولا تُستبدل بنتائج المحتوى */
  urgent?: boolean;
}

/** مقطع من المكتبة الصوتية (تتطلب الحساب) — يكفي عنوانه ومصدره. */
export interface AssistantTrack {
  title: string;
  sourceLabel: string;
}

/** كلمات أحوال السكينة فوق اسم الحال نفسه. */
const SAKINA_WORDS: Record<string, string[]> = {
  distress: ["ضيق", "هم", "حزن", "كرب", "قلق", "خوف", "توتر", "اختناق", "خنقة"],
  night: ["فزع", "كابوس", "كوابيس", "خوف في الليل", "وحشة", "استيقظت خائفا"],
  sleep: ["أرق", "نوم", "لا أنام", "سهر", "لا أستطيع النوم"],
};

const sakinaLink = (id: string): AssistantLink => ({ title: `سكينة: ${SAKINA_NEEDS[id as keyof typeof SAKINA_NEEDS].label}`, sub: "ذكر وآيات بصوت هادئ", to: `/sakina?for=${id}`, icon: "sakina" });

export const ASSISTANT = {
  greeting: "أنا مساعد سند: اكتب ما تبحث عنه وأدلّك عليه — تلاوة أو دعاء أو ذكر أو برنامج رقية. أدلّك على ما في التطبيق فقط؛ لا أفتي ولا أشخّص.",
  /** اقتراحات البداية — كل واحدة تُرسل كأن المستخدم كتبها */
  suggestions: ["الرقية الشرعية كاملة", "سورة البقرة", "دعاء الكرب", "أذكار الصباح والمساء", "برنامج رقية", "أشعر بضيق"],
  found: "هذا ما وجدته لك:",
  notFound: "لم أجد شيئاً بهذا الاسم. جرّب كلمة أخرى، أو ابدأ من هنا:",
  /** أبواب البداية حين لا يطابق شيء، بدل رد فارغ */
  fallback: ["/library", "/ruqyah", "/programs", "/self-ruqyah"],
  maxLinks: 5,
  /** عبارات إيذاء النفس: تُقدَّم السلامة على أي نتيجة */
  crisisWords: ["انتحر", "انتحار", "اقتل نفسي", "أؤذي نفسي", "اذي نفسي", "أنهي حياتي", "لا أريد أن أعيش", "لا اريد العيش", "اموت نفسي"],
  crisisReply: "سلامتك أهم من كل شيء. إن كنت تفكّر في إيذاء نفسك فاتصل الآن بالطوارئ ٩١١، أو اطلب من شخص تثق به أن يكون معك. لستَ وحدك.",
  crisisLinks: [sakinaLink("distress")],
};

/** المواضيع بترتيبها — الترتيب يحسم التعادل في الدرجة. مقاطع المكتبة تُلحق بعدها. */
export const ASSISTANT_TOPICS: AssistantTopic[] = [
  { title: "الرقية الشرعية كاملة", sub: "تلاوة كاملة بأصوات القرّاء", to: "/library?q=الرقية الشرعية كاملة", icon: "library", keywords: ["الرقية الشرعية كاملة", "رقية كاملة", "صوت الرقية", "تلاوة الرقية", "رقية مسموعة"] },
  { title: "سورة البقرة كاملة", sub: "بأصوات القرّاء", to: "/library?q=سورة البقرة", icon: "library", keywords: ["سورة البقرة", "البقرة"] },
  { title: "الأدعية المسجّلة", sub: "في الاستماع", to: "/library?category=Dua", icon: "library", keywords: ["دعاء", "أدعية", "دعوات", "أدعية مسجلة"] },
  { title: "الأذكار الصوتية", sub: "في الاستماع", to: "/library?category=Adhkar", icon: "library", keywords: ["أذكار صوتية", "أذكار مسموعة", "استماع الأذكار"] },
  { title: "الاستماع", sub: "كل الصوتيات", to: "/library", icon: "library", keywords: ["صوت", "صوتيات", "استماع", "اسمع", "تلاوة", "قارئ", "قراء", "مقاطع", "العفاسي", "الحصري", "المنشاوي"] },
  { title: "جلسة رقية ذاتية", sub: "مرشد خطوة بخطوة", to: "/self-ruqyah", icon: "self", keywords: ["أرقي نفسي", "رقية نفسي", "جلسة رقية", "كيف أرقي", "الرقية الذاتية", "نفث", "أرقي أهلي"] },
  { title: "برامج الرقية", sub: "خطط يومية واضحة", to: "/programs", icon: "programs", keywords: ["برنامج", "برامج", "خطة", "خطط", "التزام", "ورد يومي"] },
  { title: "الآيات والأذكار", sub: "الرقية والتحصين", to: "/ruqyah", icon: "ruqyah", keywords: ["آيات", "آيات الرقية", "أذكار", "تحصين", "حصن", "أذكار الصباح", "أذكار المساء", "أذكار النوم"] },
  ...SAKINA_NEED_ORDER.map((id) => ({ ...sakinaLink(id), keywords: [SAKINA_NEEDS[id].label, ...(SAKINA_WORDS[id] ?? [])] })),
  { title: "مذكّرتي", sub: "تابع حالك يوماً بيوم", to: "/journal", icon: "journal", keywords: ["مذكرة", "مذكرتي", "يومياتي", "أكتب", "متابعة حالتي"] },
  { title: "اختبر وعيك", sub: "يقترح عليك البرنامج الأنسب", to: "/awareness/quiz", icon: "quiz", keywords: ["اختبار", "اختبر", "من أين أبدأ", "لا أعرف من أين أبدأ"] },
  { title: "الميزان والأدلة", sub: "ما يصح وما لا يصح", to: "/awareness", icon: "awareness", keywords: ["خرافة", "صحيح", "هل يجوز", "شبهة", "بدعة", "ميزان", "سحر", "عين", "حسد"] },
  ...collections.map((c): AssistantTopic => ({ title: c.title, sub: c.subtitle, to: `/ruqyah/${c.id}`, icon: "ruqyah", keywords: [] })),
  ...guides.map((g): AssistantTopic => ({ title: g.title, sub: g.subtitle, to: g.kind === "awareness" ? `/awareness/guide/${g.id}` : `/ruqyah/guide/${g.id}`, icon: "guide", keywords: [] })),
  ...PROGRAMS.map((p): AssistantTopic => ({ title: p.title, sub: p.tagline, to: `/programs/${p.id}`, icon: "programs", keywords: [] })),
];

/** رابط مقطع بعينه في المكتبة. */
export const trackTopic = (t: AssistantTrack): AssistantTopic => ({
  title: t.title,
  sub: `استمع — ${t.sourceLabel}`,
  to: `/library?${new URLSearchParams({ q: t.title })}`,
  icon: "library",
  keywords: [],
});

const link = ({ title, sub, to, icon }: AssistantTopic): AssistantLink => ({ title, sub, to, icon });

/** رد المساعد على ما كتبه المستخدم. tracks: مقاطع المكتبة إن كان داخلاً. */
export function assistantAnswer(query: string, tracks: AssistantTrack[] = []): AssistantReply {
  const q = normalizeArabic(query);
  if (ASSISTANT.crisisWords.some((w) => q.includes(normalizeArabic(w)))) return { text: ASSISTANT.crisisReply, links: ASSISTANT.crisisLinks, urgent: true };

  const topics = [...ASSISTANT_TOPICS, ...tracks.map(trackTopic)];
  const scored = topics
    .map((topic, index) => ({ topic, index, score: matchScore(query, [topic.title, ...topic.keywords]) }))
    .filter((x) => x.score > 0)
    .sort((a, b) => b.score - a.score || a.index - b.index);

  const seen = new Set<string>();
  const links = scored.filter((x) => !seen.has(x.topic.to) && seen.add(x.topic.to)).slice(0, ASSISTANT.maxLinks).map((x) => link(x.topic));
  if (links.length) return { text: ASSISTANT.found, links };

  return { text: ASSISTANT.notFound, links: topics.filter((t) => ASSISTANT.fallback.includes(t.to)).map(link) };
}
