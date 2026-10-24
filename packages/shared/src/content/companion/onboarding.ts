/*
  سؤال البداية — «ماذا تريد الآن؟» عند أول فتح بلا برنامج.
  يسأل عن نيّة المستخدم لا عن حاله: لا أعراض ولا تشخيص (references/SKILL.md البند 2)، ويقوده لأحد الأبواب.
  مشترك بين الويب وتطبيق Flutter (ADR-0023): يُصدَّر إلى JSON بـ scripts/export-dart.mjs.
*/

export type OnboardingIntent = "protect" | "self" | "sheikh";

export interface OnboardingChoice {
  id: OnboardingIntent;
  title: string;
  sub: string;
  /** البديل في وضع التمويه */
  discreetTitle?: string;
  to: string;
}

export const ONBOARDING = {
  title: "ماذا تريد الآن؟",
  sub: "اختر ما يناسبك اليوم، وتستطيع تغييره متى شئت.",
  skip: "أتصفّح أولاً",
  /** مفتاح التخزين المحلي — منفصل عن تقدّم البرامج، ويحفظ النيّة المختارة أو "skip" */
  storageKey: "sanad.onboarding.v1",
  choices: [
    { id: "protect", title: "أتحصّن كل يوم", sub: "وِرد قصير من أذكار الصباح والمساء والنوم — ٧ أيام", to: "/programs/foundation-7" },
    { id: "self", title: "أرقي نفسي أو أهلي", discreetTitle: "جلسة هادئة بنفسي", sub: "آيات وأدعية مأثورة بمرشد يقودك خطوة بخطوة", to: "/self-ruqyah" },
    { id: "sheikh", title: "أبحث عن شيخ موثوق", discreetTitle: "أبحث في الدليل", sub: "رقاة وراقيات موثّقون إدارياً، بضوابط واضحة", to: "/directory" },
  ] satisfies OnboardingChoice[],
};
