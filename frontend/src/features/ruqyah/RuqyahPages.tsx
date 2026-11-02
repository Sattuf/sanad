import { motion } from "framer-motion";
import { Link, useParams } from "react-router-dom";
import { NotFoundPage } from "../../app/NotFoundPage";
import { linkVisible } from "../../app/layout/doors";
import { awarenessGuides, findGuide, guidePath, methodGuides, type Guide } from "@sanad/shared/content/ruqyah";
import { Scene } from "./Scene";

/*
  أدلة المنهج والتوعية. باب «الرقية» نفسه في RuqyahHome.tsx، والورد بالعدّاد في WirdPage.tsx (تصميم v2 كالتطبيق).
*/

const arNum = (n: number) => n.toLocaleString("ar-EG");
const ease = [0.22, 1, 0.36, 1] as const;

export function GuideGrid({ items, action }: { items: Guide[]; action: string }) {
  return (
    <ul className="mt-5 grid gap-4 md:grid-cols-3">
      {items.map((g, i) => (
        <motion.li key={g.id} initial={{ opacity: 0, y: 18 }} whileInView={{ opacity: 1, y: 0 }} viewport={{ once: true }} transition={{ duration: 0.5, delay: i * 0.08, ease }}>
          <Link to={guidePath(g)} className="group block h-full">
            <Scene theme={g.theme} className="flex h-full min-h-44 flex-col justify-end rounded-2xl p-5 ring-1 ring-white/10 transition-all duration-300 group-hover:-translate-y-1 group-hover:ring-lamp-glow/60">
              <h3 className="text-lg font-bold">{g.title}</h3>
              <p className="mt-1 text-sm text-[var(--scene-muted)]">{g.subtitle}</p>
              <span className="mt-3 text-sm font-semibold text-lamp-glow">{action}</span>
            </Scene>
          </Link>
        </motion.li>
      ))}
    </ul>
  );
}

// ── صفحة المنهج ─────────────────────────────────────────────────────────────

/** مسار التنقل والأدلة ذات الصلة لكل قسم. */
const guideSections: Record<NonNullable<Guide["kind"]>, { root: { to: string; label: string }; crumb?: string; tag: string; list: Guide[] }> = {
  method: { root: { to: "/ruqyah", label: "الرقية والتحصين" }, crumb: "المنهج", tag: "منهج", list: methodGuides },
  awareness: { root: { to: "/awareness", label: "الوعي" }, crumb: "توعية وتحذير", tag: "توعية", list: awarenessGuides },
};

export function RuqyahGuidePage() {
  const { guideId } = useParams();
  const g = findGuide(guideId);
  if (!g) return <NotFoundPage />;
  const kind = g.kind ?? "method";
  const meta = guideSections[kind];
  const related = meta.list.filter((x) => x.id !== g.id);

  return (
    <motion.div key={g.id} initial={{ opacity: 0 }} animate={{ opacity: 1 }} transition={{ duration: 0.4 }}>
      <Scene theme={g.theme} pan className="rounded-3xl px-6 py-10 md:px-12 md:py-14">
        <nav aria-label="مسار التنقل" className="text-sm text-[var(--scene-muted)]">
          <Link to={meta.root.to} className="hover:text-lamp-glow">{meta.root.label}</Link>
          {meta.crumb && <> <span aria-hidden>/</span> {meta.crumb}</>}
        </nav>
        <h1 className="mt-3 text-3xl font-bold md:text-4xl">{g.title}</h1>
        <p className="mt-3 max-w-2xl leading-8 text-[var(--scene-soft)]">{g.intro}</p>
      </Scene>


      <div className="mt-8 flex flex-col gap-6">
        {g.sections.map((s, si) => (
          <motion.section
            key={s.heading}
            initial={{ opacity: 0, y: 20 }}
            whileInView={{ opacity: 1, y: 0 }}
            viewport={{ once: true, margin: "-40px" }}
            transition={{ duration: 0.5, ease }}
            className="rounded-2xl border border-border bg-surface p-5 md:p-7"
          >
            <h2 className="flex items-center gap-3 text-xl font-bold">
              <span className="grid h-8 w-8 place-items-center rounded-lg bg-primary text-sm text-primary-contrast">{arNum(si + 1)}</span>
              {s.heading}
            </h2>
            <ul className="mt-4 flex flex-col gap-4">
              {s.points.map((p) => (
                <li key={p.text} className="flex gap-3">
                  <span className="mt-2.5 h-2 w-2 shrink-0 rotate-45 bg-lamp" aria-hidden />
                  <div>
                    <p className="leading-8">{p.text}</p>
                    {p.evidence && <p className="mt-1 border-s-2 border-lamp/50 ps-3 font-naskh text-[1.05rem] leading-8 text-muted">{p.evidence}</p>}
                  </div>
                </li>
              ))}
            </ul>
            {s.cta && linkVisible(s.cta.to) && (
              <Link
                to={s.cta.to}
                className="mt-5 inline-block rounded-xl bg-primary px-4 py-2 text-sm font-semibold text-primary-contrast"
              >
                {s.cta.label}
              </Link>
            )}
          </motion.section>
        ))}
      </div>

      <div className="mt-8 grid gap-3 sm:grid-cols-2">
        {related.map((x) => (
          <Link key={x.id} to={guidePath(x)} className="group">
            <Scene theme={x.theme} className="rounded-2xl p-5 ring-1 ring-white/10 transition-all group-hover:ring-lamp-glow/60">
              <p className="text-xs text-[var(--scene-muted)]">{meta.tag}</p>
              <p className="font-bold">{x.title}</p>
            </Scene>
          </Link>
        ))}
      </div>
    </motion.div>
  );
}
