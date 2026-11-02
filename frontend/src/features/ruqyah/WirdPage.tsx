import { useEffect, useState } from "react";
import { Navigate, useLocation, useNavigate, useParams, useSearchParams } from "react-router-dom";
import { findCollection, type Collection, type Item } from "@sanad/shared/content/ruqyah";
import { quran } from "@sanad/shared/content/quran";
import { countCompleted, target, type Entry } from "@sanad/shared/content/wird";
import { Icon, RoundButton } from "../../components/v2";
import { cx } from "../../lib/cx";
import { arNum } from "../../lib/dates";
import { readJson, writeJson } from "../../lib/safeStorage";
import { NotFoundPage } from "../../app/NotFoundPage";
import { useCollectionEntries, useDailyProgress } from "./progress";
import { reciters, useActiveAyah, useRecitation } from "./recitation";

/*
  الورد بالعدّاد (تصميم v2) — نظير WirdScreen في mobile_flutter/lib/features/ruqyah/wird_screen.dart بالنصوص نفسها:
  ذكر واحد في الشاشة، قراءة واستماع وعدّ معاً. اللمس على الحلقة يعدّ، وحين يكتمل العدد ينتقل إلى التالي وحده.
  التقدّم نفسه المحفوظ يومياً (useDailyProgress)، فيُزامَن مع الحساب ويُحسب الورد تامّاً في «اليوم».
*/

const SIZE_KEY = "sanad.wird.textSize";
const SIZES = [22, 26, 31];

export function WirdPage() {
  const { collectionId } = useParams();
  const c = findCollection(collectionId);
  if (!c) return <NotFoundPage />;
  return <WirdReader key={c.id} collection={c} />;
}

/** الروابط القديمة (والتذكيرات) لمجموعة بعينها تفتح الورد بالعدّاد، كالتطبيق. */
export function LegacyCollectionRedirect() {
  const { collectionId } = useParams();
  return <Navigate to={`/wird/${collectionId}`} replace />;
}

const isDone = (e: Entry, counts: Record<string, number>) => (counts[e.key] ?? 0) >= target(e.item);

function WirdReader({ collection: c }: { collection: Collection }) {
  const navigate = useNavigate();
  const location = useLocation();
  const [params] = useSearchParams();
  const kicker = params.get("from") ?? "ورد";
  const entries = useCollectionEntries(c.id, c.items);
  const { counts, bump, reset } = useDailyProgress(c.id, entries);
  const [size, setSize] = useState(() => Math.min(SIZES.length - 1, Math.max(0, readJson<number>(SIZE_KEY, 0) | 0)));
  // ورد أُتمّ اليوم يُفتح على شاشة الإتمام، ومنها يُعاد من أوله
  const [pos, setPos] = useState(() => {
    const first = entries.findIndex((e) => !isDone(e, counts));
    return entries.length > 0 && first < 0 ? { idx: 0, finished: true } : { idx: Math.max(0, first), finished: false };
  });

  // لا تستمر التلاوة بعد مغادرة الورد
  useEffect(() => () => useRecitation.getState().stop(), []);

  const i = Math.min(pos.idx, entries.length - 1);
  const entry = entries[i];
  const allDone = countCompleted(entries, counts) === entries.length;
  // كالتطبيق: رجوع إلى حيث جاء، وإن فُتح الرابط مباشرة فإلى باب «الرقية»
  const close = () => (location.key !== "default" ? navigate(-1) : navigate("/ruqyah"));
  const go = (to: number) => {
    useRecitation.getState().stop();
    setPos(to >= entries.length ? { idx: i, finished: true } : { idx: Math.max(0, Math.min(entries.length - 1, to)), finished: false });
  };

  const onCount = () => {
    const next = (counts[entry.key] ?? 0) + 1;
    bump(entry.key, target(entry.item));
    try {
      navigator.vibrate?.(next >= target(entry.item) ? [20, 40, 20] : 12);
    } catch {
      /* غير مدعوم */
    }
    if (next >= target(entry.item)) {
      // التالي غير المكتمل؛ وإن اكتمل كل شيء فالإتمام
      const after = entries.findIndex((e, k) => k > i && !isDone(e, counts));
      go(after < 0 ? entries.length : after);
    }
  };

  return (
    <div className="flex min-h-dvh flex-col bg-p-paper text-p-ink">
      <div className="mx-auto flex w-full max-w-xl flex-1 flex-col">
        {/* الرأس الثابت: رجوع، الورد، الموضع، وشريط المقاطع */}
        <header className="px-4 pb-3 pt-1.5">
          <div className="flex items-center gap-2.5">
            <RoundButton label="رجوع" onClick={close}>
              <Icon name="back" size={24} />
            </RoundButton>
            <div className="min-w-0 flex-1">
              <p className="text-xs text-p-muted">{kicker}</p>
              <h1 className="truncate text-[17px] font-bold">{c.title}</h1>
            </div>
            {!pos.finished && (
              <span className="num text-sm font-semibold text-p-muted">
                {arNum(i + 1)} / {arNum(entries.length)}
              </span>
            )}
          </div>
          <div
            className="mt-3 flex gap-[5px]"
            role="progressbar"
            aria-label="التقدّم"
            aria-valuemin={0}
            aria-valuemax={entries.length}
            aria-valuenow={countCompleted(entries, counts)}
            aria-valuetext={`${arNum(countCompleted(entries, counts))} من ${arNum(entries.length)}`}
          >
            {entries.map((e, k) => (
              <span
                key={e.key}
                className={cx("h-1.5 flex-1 rounded-full", isDone(e, counts) ? "bg-p-done" : !pos.finished && k === i ? "bg-p-clay-deep" : "bg-p-track")}
              />
            ))}
          </div>
        </header>

        {pos.finished ? (
          <Finished
            title={c.title}
            complete={allDone}
            onBack={close}
            onRestart={() => {
              reset();
              setPos({ idx: 0, finished: false });
            }}
          />
        ) : (
          <>
            <div className="flex-1 px-4 pb-4 pt-1">
              <ItemCard key={entry.key} index={i} item={entry.item} textSize={SIZES[size]} />
            </div>
            <Dock
              index={i}
              item={entry.item}
              count={counts[entry.key] ?? 0}
              onSize={() => {
                const s = (size + 1) % SIZES.length;
                setSize(s);
                writeJson(SIZE_KEY, s);
              }}
              onCount={onCount}
              onPrev={i === 0 ? undefined : () => go(i - 1)}
              onNext={() => go(i + 1)}
            />
          </>
        )}
      </div>
    </div>
  );
}

function ItemCard({ index, item, textSize }: { index: number; item: Item; textSize: number }) {
  const activeAyah = useActiveAyah(index);
  const passage = item.kind === "quran" ? quran[item.ref] : null;
  const source = passage
    ? `سورة ${passage.surahName} · ${passage.from === passage.to ? `الآية ${arNum(passage.from)}` : `الآيات ${arNum(passage.from)}⁠–⁠${arNum(passage.to)}`}`
    : item.kind === "dua"
      ? item.source
      : null;
  const n = target(item);
  return (
    <article className="rounded-[32px] bg-p-card px-5.5 py-6 shadow-sm">
      <div className="flex items-start gap-2.5">
        <div className="min-w-0 flex-1">
          <h2 className="text-[19px] font-bold">{item.title}</h2>
          {source && <p className="text-[12.5px] text-p-muted">{source}</p>}
        </div>
        <span className="shrink-0 rounded-full bg-p-sage px-3 py-1.5 text-[12.5px] font-semibold text-p-sage-ink">
          {n === 1 ? "مرة واحدة" : `${arNum(n)} ${n > 10 ? "مرة" : "مرات"}`}
        </span>
      </div>
      {passage ? (
        <p className="mt-4 text-justify font-quran leading-[2.15]" style={{ fontSize: textSize }} dir="rtl">
          {passage.ayat.map((a, k) => (
            <span key={k} className={cx("rounded-md [box-decoration-break:clone]", activeAyah === k && "bg-p-gold/30")}>
              {a} <span className="text-p-clay">﴿{arNum(passage.from + k)}﴾</span>{" "}
            </span>
          ))}
        </p>
      ) : item.kind === "dua" ? (
        <p className="mt-4 text-justify font-naskh leading-[2.1]" style={{ fontSize: textSize * 0.95 }}>
          {item.text}
        </p>
      ) : null}
      {item.note && <p className="mt-3.5 text-[13.5px] leading-[1.8] text-p-muted">{item.note}</p>}
    </article>
  );
}

/** الشريط السفلي: الاستماع وحجم الخط، ثم السابق والعدّاد والتالي. */
function Dock({ index, item, count, onSize, onCount, onPrev, onNext }: {
  index: number; item: Item; count: number; onSize: () => void; onCount: () => void; onPrev?: () => void; onNext: () => void;
}) {
  const { reciter, status, setReciter, play, toggle } = useRecitation();
  const mine = useActiveAyah(index) !== null;
  const playing = mine && (status === "playing" || status === "loading");
  const isQuran = item.kind === "quran";
  const label = !isQuran
    ? "الاستماع للآيات فقط"
    : mine && status === "error"
      ? "تعذّر التشغيل — المس للمحاولة"
      : playing
        ? `يُتلى الآن: ${item.title}`
        : "استمع وردّد معه";
  const n = target(item);
  const pct = Math.min(1, count / n) * 100;

  return (
    <div className="sticky bottom-0 bg-linear-to-b from-transparent from-0% to-p-paper to-22% px-4 pb-[max(18px,env(safe-area-inset-bottom))] pt-5.5">
      <div className="flex items-center gap-2.5 rounded-full bg-p-ink py-1.5 pe-3.5 ps-1.5 text-p-paper">
        <button
          type="button"
          disabled={!isQuran}
          onClick={() => (isQuran ? (mine ? toggle() : play([{ itemIndex: index, ref: item.ref }])) : undefined)}
          aria-label={playing ? "إيقاف مؤقت" : "استماع"}
          title={playing ? "إيقاف مؤقت" : "استماع"}
          className="flex h-12 w-12 shrink-0 items-center justify-center rounded-full bg-p-gold text-p-on-gold disabled:opacity-40"
        >
          <Icon name={playing ? "pause" : "play"} size={26} />
        </button>
        <div className="min-w-0 flex-1">
          <p className="truncate text-[13px] font-semibold" aria-live="polite">{label}</p>
          {isQuran && (
            <label className="relative inline-flex max-w-full items-center text-[11.5px] text-p-paper/70">
              <span className="sr-only">القارئ</span>
              <select
                value={reciter}
                onChange={(e) => setReciter(e.target.value)}
                className="max-w-full cursor-pointer appearance-none truncate bg-transparent py-1 pe-4 outline-none"
              >
                {reciters.map((r) => <option key={r.id} value={r.id} className="text-p-ink">{r.name}</option>)}
              </select>
              <Icon name="expand" size={14} className="pointer-events-none absolute end-0" />
            </label>
          )}
        </div>
        <button type="button" onClick={onSize} aria-label="حجم الخط" className="h-9 min-w-11 rounded-full border border-p-paper/25 px-3 text-sm">
          أ±
        </button>
      </div>
      <div className="mt-3.5 flex items-center justify-between">
        <RoundButton label="السابق" bordered disabled={!onPrev} onClick={onPrev}>
          <Icon name="chevron-prev" size={24} />
        </RoundButton>
        <button
          type="button"
          onClick={onCount}
          aria-label={`عدّ: ${arNum(count)} من ${arNum(n)}`}
          className="h-[124px] w-[124px] rounded-full p-[7px] transition-transform active:scale-95"
          style={{ background: `conic-gradient(var(--p-clay) ${pct}%, var(--p-sand) 0)` }}
        >
          <span className="flex h-full w-full flex-col items-center justify-center rounded-full bg-p-card">
            <span className="num text-[30px] font-bold leading-none text-p-ink">
              {arNum(count)}/{arNum(n)}
            </span>
            <span className="mt-1 text-xs text-p-muted">{count === 0 ? "المس بعد كل قراءة" : "المس للتالية"}</span>
          </span>
        </button>
        <RoundButton label="التالي" bordered onClick={onNext}>
          <Icon name="chevron-next" size={24} />
        </RoundButton>
      </div>
    </div>
  );
}

function Finished({ title, complete, onBack, onRestart }: { title: string; complete: boolean; onBack: () => void; onRestart: () => void }) {
  return (
    <div className="flex flex-1 flex-col items-center justify-center px-7 py-10 text-center" role="status">
      <span className="flex h-24 w-24 items-center justify-center rounded-full bg-p-sage text-p-sage-ink">
        <Icon name={complete ? "check" : "flag"} size={48} />
      </span>
      <p className="display mt-3.5 text-[2rem]">{complete ? "تقبّل الله" : "وصلت إلى آخر الورد"}</p>
      <p className="mt-3.5 text-[15px] leading-[1.7] text-p-muted">
        {complete
          ? `أتممت «${title}». الرقية عبادة ودعاء، والشفاء بيد الله وحده.`
          : `بقيت أذكار لم تُعدّ بعد في «${title}». عُد إليها متى شئت، فالمهم أن تستمر.`}
      </p>
      <button type="button" onClick={onBack} className="mt-6 min-h-[52px] min-w-40 rounded-full bg-p-clay px-6 font-semibold text-p-on-clay">
        العودة
      </button>
      <button type="button" onClick={onRestart} className="mt-2 rounded-full px-4 py-2 text-sm font-semibold text-p-peach-ink">
        أعد الورد من أوله
      </button>
    </div>
  );
}
