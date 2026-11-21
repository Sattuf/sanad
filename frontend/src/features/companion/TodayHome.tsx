import { Link } from "react-router-dom";
import { findCollection, suggestedWird, type SceneTheme } from "@sanad/shared/content/ruqyah";
import { countCompleted, slotForHour, slots } from "@sanad/shared/content/wird";
import { Scene } from "../ruqyah/Scene";
import { useCollectionEntries, useDailyProgress } from "../ruqyah/progress";
import { programById } from "../../content/programs";
import { arNum } from "../../lib/dates";
import { currentDay, useCompanion } from "../../stores/companion";

/*
  باب «اليوم» (تصميم v2) — نظير TodayScreen في mobile_flutter/lib/features/companion/home_screen.dart بالنصوص نفسها:
  التحية بخط أميري، وبطاقة «الآن» (ورد الوقت بصورة مشهده وتحته شريط الخطة)، ثم «حين تحتاج» (سكينة، جلسة رقية).
  مهام الخطة اليومية في /plan كالتطبيق.
*/

const WEEKDAYS = ["الأحد", "الاثنين", "الثلاثاء", "الأربعاء", "الخميس", "الجمعة", "السبت"];
const MONTHS = ["يناير", "فبراير", "مارس", "أبريل", "مايو", "يونيو", "يوليو", "أغسطس", "سبتمبر", "أكتوبر", "نوفمبر", "ديسمبر"];

function greeting(hour: number) {
  if (hour < 5) return "ليلة هادئة";
  if (hour < 12) return "صباح الخير";
  if (hour < 17) return "طاب يومك";
  if (hour < 21) return "مساء الخير";
  return "مساء السكينة";
}

export function TodayHome() {
  const now = new Date();
  return (
    <div className="mx-auto max-w-xl">
      <header>
        <div>
          <p className="text-sm text-p-muted">
            {WEEKDAYS[now.getDay()]}، {arNum(now.getDate())} {MONTHS[now.getMonth()]}
          </p>
          <h1 className="display text-[2.4rem] text-p-ink">{greeting(now.getHours())}</h1>
        </div>
      </header>

      <NowCard hour={now.getHours()} />

      <h2 className="mb-2.5 mt-6 text-[15px] font-bold text-p-ink2">حين تحتاج</h2>
      <div className="grid grid-cols-2 gap-3">
        <Link
          to="/sakina"
          className="flex min-h-40 flex-col justify-end rounded-[28px] p-5 transition-transform hover:-translate-y-0.5"
          style={{ background: "linear-gradient(135deg, #2B2318, #1B1713)" }}
        >
          <WavesIcon className="mb-auto self-end text-[#F2C675]" />
          <span className="display text-2xl text-[#F8EFDD]">سكينة</span>
          <span className="text-sm text-[#F2C675]">ضيق، فزع، أرق</span>
        </Link>
        <Link to="/self-ruqyah" className="flex min-h-40 flex-col justify-end rounded-[28px] bg-p-sage p-5 transition-transform hover:-translate-y-0.5">
          <SessionIcon className="mb-auto self-end text-p-sage-ink" />
          <span className="display text-2xl text-p-ink">جلسة رقية</span>
          <span className="text-sm text-p-sage-ink">لك أو لأهلك</span>
        </Link>
      </div>
    </div>
  );
}

/** بطاقة «الآن»: ورد الوقت بصورة مشهده، وتحته شريط الخطة الجارية — _NowCard في التطبيق. */
function NowCard({ hour }: { hour: number }) {
  const slot = slotForHour(hour);
  const suggested = suggestedWird(hour);
  const collection = findCollection(slot?.collection ?? suggested.id)!;
  const label = slot?.label ?? suggested.label;
  const entries = useCollectionEntries(collection.id, collection.items);
  const { counts } = useDailyProgress(collection.id, entries);
  const done = entries.length > 0 && countCompleted(entries, counts) === entries.length;
  const next = slot ? slots[slots.findIndex((s) => s.id === slot.id) + 1] : undefined;
  const theme: SceneTheme = slot?.id === "morning" ? "dawn" : slot?.id === "evening" ? "dusk" : slot?.id === "sleep" ? "night" : collection.theme;
  const title = done
    ? "تقبّل الله منك"
    : slot?.id === "morning"
      ? "ابدأ يومك محصّناً"
      : slot?.id === "evening"
        ? "اختم يومك بالتحصين"
        : slot?.id === "sleep"
          ? "نَم على ذكر الله"
          : collection.title;
  const meta = done
    ? next
      ? `التالي: ${next.label}.`
      : "نلقاك غداً بإذن الله."
    : `${arNum(entries.length)} ${entries.length > 10 ? "ذكراً" : "أذكار"} · قراءة واستماع وعدّ`;

  return (
    <Scene theme={theme === "manuscript" ? "lantern" : theme} className="mt-6 rounded-[32px] p-6 pt-24">
      <p className="flex items-center gap-2 text-[13px] font-semibold text-p-gold">
        <span className="h-2 w-2 rounded-full bg-p-gold" aria-hidden />
        {done ? `أتممت ${label}` : `الآن · ${label}`}
      </p>
      <p className="display mt-2.5 text-[2rem] text-white">{title}</p>
      <p className="mt-1.5 text-sm text-[#E6DFD0]">{meta}</p>
      <Link
        to={`/wird/${collection.id}?from=${encodeURIComponent("الآن")}`}
        className="mt-4 inline-flex items-center gap-2 rounded-full bg-p-gold px-6 py-3 font-semibold text-p-on-gold transition-transform hover:-translate-y-0.5"
      >
        <svg width="18" height="18" viewBox="0 0 24 24" fill="currentColor" aria-hidden>
          {done ? <path d="M12 5V2L7 6l5 4V7a5 5 0 1 1-5 5H5a7 7 0 1 0 7-7Z" /> : <path d="M8 5v14l11-7z" />}
        </svg>
        {done ? "اقرأه مرة أخرى" : "ابدأ الورد"}
      </Link>
      <PlanStrip />
    </Scene>
  );
}

function PlanStrip() {
  const { activeProgramId, startedOn } = useCompanion();
  const program = programById(activeProgramId);
  const ink = "#F4EFE4";

  if (!program)
    return (
      <Link to="/programs" className="mt-3 flex items-center gap-2 rounded-[20px] px-3.5 py-3" style={{ background: `${ink}1A`, color: ink }}>
        <span className="flex-1 text-[13px]">اختر خطة صغيرة تثبّت وِردك</span>
        <span className="text-[13px] font-semibold text-p-gold">الخطط ←</span>
      </Link>
    );

  const day = currentDay(startedOn, program.days);
  // نافذة أسبوع: سبع نقاط حول اليوم الحالي
  const start = Math.floor((day - 1) / 7) * 7;
  const end = Math.min(start + 7, program.days);
  const dots = Array.from({ length: end - start }, (_, i) => start + i + 1);
  return (
    <Link to="/plan" aria-label={`خطتك: ${program.title}`} className="mt-3 block rounded-[20px] px-3.5 py-3" style={{ background: `${ink}1A`, color: ink }}>
      <span className="flex items-center gap-2 text-[13px]">
        <span className="flex-1">{program.title}</span>
        <span className="font-semibold text-p-gold">
          اليوم {arNum(day)} من {arNum(program.days)}
        </span>
      </span>
      <span className="mt-2 flex gap-[5px]" aria-hidden>
        {dots.map((d) => (
          <span key={d} className="h-1.5 flex-1 rounded-full" style={{ background: d < day ? "#AEBF92" : d === day ? "var(--p-gold)" : `${ink}38` }} />
        ))}
      </span>
    </Link>
  );
}

function WavesIcon({ className }: { className?: string }) {
  return (
    <svg width="34" height="34" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" className={className} aria-hidden>
      <path d="M3 8c3-3 6-3 9 0s6 3 9 0M3 13c3-3 6-3 9 0s6 3 9 0M3 18c3-3 6-3 9 0s6 3 9 0" />
    </svg>
  );
}

/** كتاب مفتوح — لا رسم لإنسان في وضعية تأمّل (كالتطبيق). */
function SessionIcon({ className }: { className?: string }) {
  return (
    <svg width="34" height="34" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinejoin="round" className={className} aria-hidden>
      <path d="M12 6c-2-1.5-5-2-8-1.5v13c3-.5 6 0 8 1.5 2-1.5 5-2 8-1.5v-13c-3-.5-6 0-8 1.5Z" />
      <path d="M12 6v13" />
    </svg>
  );
}
