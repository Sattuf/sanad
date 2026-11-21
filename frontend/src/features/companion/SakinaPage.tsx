import { motion, useReducedMotion } from "framer-motion";
import { useEffect, useState } from "react";
import { useNavigate, useSearchParams } from "react-router-dom";
import { cachedCount, precacheAudio, usePlaylist } from "../../components/companion/audio";
import { PACED_DHIKR, PULSE_SECONDS, SAKINA_NEEDS, SAKINA_NEED_ORDER, SAKINA_REPEAT, type SakinaNeed } from "@sanad/shared/content/companion/sakina";
import { ayahAudioUrl, expandRef, item } from "../../content/library";
import { cx } from "../../lib/cx";
import { arNum } from "../../lib/dates";
import { useSession } from "../../stores/session";
import { countDhikr, useDhikrTallies } from "./dhikrTally";

/*
  وضع السكينة — لمن يشعر بضيق مفاجئ أو فزع ليلي أو أرق.
  شاشة خافتة جداً، ذكر بتمهّل، وآيات وأدعية بصوت هادئ. يعمل بلا إنترنت بعد أول زيارة
  (التطبيق عبر Service Worker، والتلاوات عبر Cache API).
*/
type Need = SakinaNeed;
const NEEDS = SAKINA_NEEDS;

const ALL_AUDIO = [...new Set(Object.values(NEEDS).flatMap((n) => n.verses.flatMap(expandRef).map(ayahAudioUrl)))];

function PacedDhikr() {
  const reduce = useReducedMotion();
  const [which, setWhich] = useState(0);
  const [count, setCount] = useState(0);
  const d = PACED_DHIKR[which];

  return (
    <div className="flex flex-col items-center gap-4">
      <button
        type="button"
        onClick={() => {
          setCount((c) => c + 1);
          countDhikr(d.id);
          navigator.vibrate?.(10);
        }}
        className="relative flex h-64 w-64 items-center justify-center rounded-full"
        aria-label={`${d.text} — اضغط مع كل مرة، العدد ${count}`}
      >
        <motion.span
          aria-hidden
          className="absolute inset-0 rounded-full"
          style={{ background: "radial-gradient(circle, color-mix(in srgb, var(--sakina-glow) 35%, transparent) 0%, color-mix(in srgb, var(--sakina-glow) 8%, transparent) 60%, transparent 72%)" }}
          animate={reduce ? undefined : { scale: [0.6, 1, 0.6] }}
          transition={{ duration: PULSE_SECONDS, repeat: Infinity, ease: "easeInOut" }}
        />
        <motion.span
          aria-hidden
          className="absolute rounded-full border border-[color-mix(in_srgb,var(--sakina-glow)_50%,transparent)]"
          style={{ width: "70%", height: "70%" }}
          animate={reduce ? undefined : { scale: [0.65, 1.1, 0.65], opacity: [0.6, 1, 0.6] }}
          transition={{ duration: PULSE_SECONDS, repeat: Infinity, ease: "easeInOut" }}
        />
        <span className="relative text-center">
          <span className="naskh block px-6 text-[1.7rem] leading-[1.8] text-[var(--sakina-dhikr)]">{d.text}</span>
          <span className="num mt-1 block text-3xl font-light text-[var(--sakina-accent)]">{arNum(count)}</span>
        </span>
      </button>
      <p className="text-sm text-[var(--sakina-muted)]">ردّد بتمهّل مع نبض الدائرة، والمسها مع كل مرة</p>
      <div className="flex flex-wrap justify-center gap-1.5" role="group" aria-label="اختر الذكر">
        {PACED_DHIKR.map((x, i) => (
          <button
            key={x.id}
            type="button"
            aria-pressed={which === i}
            onClick={() => {
              setWhich(i);
              setCount(0);
            }}
            className={cx("rounded-full px-3 py-1 text-xs", which === i ? "bg-[color-mix(in_srgb,var(--sakina-glow)_18%,transparent)] text-white" : "text-[var(--sakina-muted)]")}
          >
            {x.text}
          </button>
        ))}
      </div>
      <p className="text-[11px] text-[var(--sakina-faint)]">{d.source}</p>
      <DhikrLifetime id={d.id} text={d.text} />
    </div>
  );
}

/** كم مرة قال المستخدم هذا الذكر في سند عبر حياة التطبيق — في حسابه إن دخل — مع تصفيره متى شاء. */
function DhikrLifetime({ id, text }: { id: string; text: string }) {
  const n = useDhikrTallies((s) => s.totals[id] ?? 0);
  const all = useDhikrTallies((s) => Object.values(s.totals).reduce((a, b) => a + b, 0));
  const reset = useDhikrTallies((s) => s.reset);
  const signedIn = useSession((s) => Boolean(s.accessToken || s.refreshToken));
  const [confirming, setConfirming] = useState<string | null>(null);

  return (
    <div className="mt-2 flex flex-col items-center gap-1 text-center">
      <p className="text-[13px] font-semibold text-[var(--sakina-muted)]">
        قلتَ «{text}» في سند <span className="num">{arNum(n)}</span> مرة
      </p>
      <p className="flex items-center gap-1 text-[11px] text-[var(--sakina-faint)]">
        {signedIn ? "محفوظ في حسابك" : "على هذا الجهاز"}
        {n > 0 && confirming !== id && (
          <>
            {" · "}
            <button type="button" onClick={() => setConfirming(id)} className="rounded-full px-2 py-1 text-xs text-[var(--sakina-accent)] hover:text-white">
              تصفير
            </button>
          </>
        )}
      </p>
      {confirming === id && (
        <div role="group" aria-label="تأكيد التصفير" className="flex items-center gap-2 text-xs">
          <span className="text-[var(--sakina-muted)]">يعود المجموع إلى صفر — متأكد؟</span>
          <button
            type="button"
            onClick={() => {
              setConfirming(null);
              void reset(id);
            }}
            className="rounded-full bg-[color-mix(in_srgb,var(--sakina-glow)_18%,transparent)] px-3 py-1 text-white"
          >
            صفّر
          </button>
          <button type="button" onClick={() => setConfirming(null)} className="rounded-full px-3 py-1 text-[var(--sakina-muted)]">
            إلغاء
          </button>
        </div>
      )}
      <p className="mt-2 text-[13px] font-semibold text-[var(--sakina-muted)]">
        مجموع أذكارك في سند: <span className="num">{arNum(all)}</span>
      </p>
    </div>
  );
}

export function SakinaPage() {
  const [params, setParams] = useSearchParams();
  const need = (params.get("for") as Need) in NEEDS ? (params.get("for") as Need) : "distress";
  const cfg = NEEDS[need];
  const urls = cfg.verses.flatMap(expandRef).map(ayahAudioUrl);
  const player = usePlaylist(urls, SAKINA_REPEAT);
  const navigate = useNavigate();
  const [idx, setIdx] = useState(0);
  const [offline, setOffline] = useState<{ cached: number; busy: boolean }>({ cached: 0, busy: false });
  const dhikr = item(cfg.items[idx % cfg.items.length]);

  useEffect(() => {
    void cachedCount(ALL_AUDIO).then((n) => setOffline((o) => ({ ...o, cached: n })));
  }, []);

  useEffect(() => {
    const meta = document.createElement("meta");
    meta.name = "theme-color";
    meta.content = "#1b1713";
    document.head.appendChild(meta);
    return () => meta.remove();
  }, []);

  return (
    <div className="min-h-dvh text-[var(--sakina-text)]" style={{ background: "radial-gradient(ellipse at 50% 0%, var(--sakina-bg-top) 0%, var(--sakina-bg) 60%, var(--sakina-bg-deep) 100%)" }}>
      <div className="mx-auto flex min-h-dvh max-w-xl flex-col px-4 py-5">
        <header className="flex items-center justify-between">
          <button type="button" onClick={() => (history.length > 1 ? navigate(-1) : navigate("/"))} className="rounded-full px-3 py-2 text-sm text-[var(--sakina-muted)] hover:text-white">
            → خروج
          </button>
          <p className="text-sm font-semibold text-[var(--sakina-accent)]">سكينة</p>
          <span className="w-16" aria-hidden />
        </header>

        <nav className="mt-4 flex justify-center gap-2" aria-label="ما الذي تمرّ به؟">
          {SAKINA_NEED_ORDER.map((n) => (
            <button
              key={n}
              type="button"
              onClick={() => {
                player.stop();
                setIdx(0);
                setParams({ for: n }, { replace: true });
              }}
              aria-pressed={need === n}
              className={cx("rounded-full px-4 py-2 text-sm", need === n ? "bg-[color-mix(in_srgb,var(--sakina-glow)_18%,transparent)] text-white" : "text-[var(--sakina-muted)]")}
            >
              {NEEDS[n].label}
            </button>
          ))}
        </nav>

        <main className="flex flex-1 flex-col items-center justify-center gap-8 py-6">
          <PacedDhikr />

          <button
            type="button"
            onClick={() => setIdx((i) => i + 1)}
            className="w-full rounded-3xl bg-white/[0.04] px-6 py-6 text-center"
            aria-label="الذكر التالي"
          >
            <p className="text-xs text-[var(--sakina-muted)]">{dhikr.title}</p>
            <p className="naskh mt-2 text-2xl leading-[2.3] text-[var(--sakina-ink)]">{dhikr.text}</p>
            <p className="mt-2 text-[11px] text-[var(--sakina-faint)]">{dhikr.source} · المس للذكر التالي</p>
          </button>

          <div className="flex flex-col items-center gap-2">
            <button
              type="button"
              onClick={() => (player.playing ? player.stop() : player.play())}
              className="flex items-center gap-3 rounded-full border border-[color-mix(in_srgb,var(--sakina-glow)_40%,transparent)] px-6 py-3 text-[var(--sakina-soft)]"
            >
              <span className="flex h-8 w-8 items-center justify-center rounded-full bg-[color-mix(in_srgb,var(--sakina-glow)_25%,transparent)]" aria-hidden>
                {player.playing ? "❚❚" : "▶"}
              </span>
              {player.playing ? (player.loading ? "جارٍ التحميل…" : "إيقاف التلاوة") : need === "distress" ? "استمع لآيات السكينة" : "استمع لآيات التحصين"}
            </button>
            {player.failed && <p className="text-xs text-[var(--sakina-warn)]">تعذّر تشغيل التلاوة — احفظها للاستخدام دون إنترنت حين يتوفر الاتصال.</p>}
          </div>
        </main>

        <footer className="flex flex-col items-center gap-2 pb-2 text-center text-xs text-[var(--sakina-faint)]">
          {offline.cached < ALL_AUDIO.length ? (
            <button
              type="button"
              disabled={offline.busy}
              onClick={async () => {
                setOffline((o) => ({ ...o, busy: true }));
                await precacheAudio(ALL_AUDIO, (n) => setOffline({ cached: n, busy: true }));
                setOffline({ cached: await cachedCount(ALL_AUDIO), busy: false });
              }}
              className="rounded-full px-3 py-1.5 text-[var(--sakina-accent)] underline-offset-4 hover:underline"
            >
              {offline.busy ? `جارٍ الحفظ… ${arNum(offline.cached)}/${arNum(ALL_AUDIO.length)}` : "احفظ التلاوات للاستخدام دون إنترنت"}
            </button>
          ) : (
            <p className="text-[var(--sakina-accent)]">التلاوات محفوظة على جهازك ✓ تعمل دون إنترنت</p>
          )}
        </footer>
      </div>
    </div>
  );
}
