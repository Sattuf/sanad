import { describe, expect, it } from "vitest";
import { ASSISTANT, ASSISTANT_TOPICS, assistantAnswer } from "../companion/assistant";

const routes = (q: string, tracks: Array<{ title: string; sourceLabel: string }> = []) => assistantAnswer(q, tracks).links.map((l) => l.to);

describe("المساعد", () => {
  it("يطابق ما يُكتب بمحتوى التطبيق: صوتيات وأدعية وبرامج وسكينة", () => {
    expect(routes("أريد الرقية الشرعية كاملة")[0]).toBe("/library?q=الرقية الشرعية كاملة");
    expect(routes("سورة البقرة")[0]).toBe("/library?q=سورة البقرة");
    expect(routes("أدعية")).toContain("/library?category=Dua");
    expect(routes("برنامج")).toContain("/programs");
    expect(routes("لا أستطيع النوم")).toContain("/sakina?for=sleep");
    expect(routes("العين والحسد")).toContain("/ruqyah/ayn-hasad");
    expect(routes("اليوغا")).toContain("/awareness/guide/yoga");
  });

  it("مقاطع المكتبة بأسمائها لمن هو داخل", () => {
    expect(routes("دعاء الكرب", [{ title: "دعاء الكرب", sourceLabel: "حصن المسلم" }])).toContain("/library?q=%D8%AF%D8%B9%D8%A7%D8%A1+%D8%A7%D9%84%D9%83%D8%B1%D8%A8");
  });

  it("لا يزيد على خمسة روابط ولا يكرر رابطاً", () => {
    const r = routes("رقية");
    expect(r.length).toBeLessThanOrEqual(ASSISTANT.maxLinks);
    expect(new Set(r).size).toBe(r.length);
  });

  it("بلا تطابق: أبواب البداية بدل رد فارغ", () => {
    const reply = assistantAnswer("زززز");
    expect(reply.text).toBe(ASSISTANT.notFound);
    expect(reply.links.map((l) => l.to)).toEqual(expect.arrayContaining(ASSISTANT.fallback));
  });

  it("عبارات إيذاء النفس: رسالة سلامة قبل أي نتيجة", () => {
    const reply = assistantAnswer("أفكر في الانتحار");
    expect(reply.urgent).toBe(true);
    expect(reply.text).toBe(ASSISTANT.crisisReply);
    expect(reply.links.map((l) => l.to)).toEqual(["/sakina?for=distress"]);
  });

  it("لا يدل على الدليل ولا على خارج التطبيق", () => {
    for (const t of ASSISTANT_TOPICS) expect(t.to).toMatch(/^\/(?!directory)/);
  });
});
