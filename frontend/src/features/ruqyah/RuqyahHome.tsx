import { useState } from "react";
import { Link, useNavigate } from "react-router-dom";
import { collections, methodGuides, guidePath, type Collection, type SceneTheme } from "@sanad/shared/content/ruqyah";
import { countCompleted } from "@sanad/shared/content/wird";
import { GUIDE_MODES, type GuideMode } from "@sanad/shared/content/companion/guide";
import { PROGRAMS } from "@sanad/shared/content/companion/programs";
import { DisplayTitle, Icon, PaperList, PillChip, SectionLabel } from "../../components/v2";
import { arNum } from "../../lib/dates";
import { useCollectionEntries, useDailyProgress } from "./progress";
import { Scene } from "./Scene";

/*
  باب «الرقية» (تصميم v2) — نظير RuqyahHomeScreen في mobile_flutter/lib/features/ruqyah/ruqyah_home.dart بالنصوص نفسها:
  سؤال واحد «من سترقي اليوم؟» ثم ابدأ، وتحته كل الأوراد في قائمة واحدة، ثم «تعلّم وخطّط» (ميزان الوعي والخطط) والأدلة المختصرة.
*/

/** صورة المشهد؛ المخطوطة بلا صورة فتأخذ صورة القنديل — sceneAsset في التطبيق. */
const sceneImage = (theme: SceneTheme) => `/library/${theme === "manuscript" ? "lantern" : theme}.jpg`;

export function RuqyahHome() {
  const navigate = useNavigate();
  const [who, setWho] = useState<GuideMode>("self");
  const mode = GUIDE_MODES.find((m) => m.id === who)!;
  const days = PROGRAMS.map((p) => p.days).sort((a, b) => a - b);

  return (
    <div className="mx-auto max-w-xl">
      <DisplayTitle title="الرقية" sub="آيات وأدعية يُرقى بها المسلم نفسه وأهله، كما رقى النبي ﷺ ورُقي." />

      <Scene theme="mihrab" className="mt-6 rounded-[32px] px-5.5 py-6">
        <p className="text-[13px] font-semibold text-p-gold">ابدأ من هنا</p>
        <p className="display mt-2.5 text-[1.75rem] text-white">من سترقي اليوم؟</p>
        <div className="mt-3.5 flex flex-wrap gap-2" role="group" aria-label="من سترقي اليوم؟">
          {GUIDE_MODES.map((m) => (
            <PillChip key={m.id} onDark selected={m.id === who} onClick={() => setWho(m.id)}>
              {m.title.replace("أرقي ", "")}
            </PillChip>
          ))}
        </div>
        <p className="mt-3.5 text-sm leading-7 text-white/85">{mode.sub}</p>
        <button
          type="button"
          onClick={() => navigate(`/self-ruqyah?mode=${who}`)}
          className="mt-3.5 flex min-h-[52px] w-full items-center justify-center gap-2 rounded-full bg-p-gold px-6 font-semibold text-p-on-gold transition-transform hover:-translate-y-0.5"
        >
          <Icon name="play" />
          ابدأ الجلسة
        </button>
      </Scene>

      <section className="mt-6" aria-labelledby="all-wirds">
        <SectionLabel id="all-wirds">كل الأوراد</SectionLabel>
        <PaperList>
          {collections.map((c) => <CollectionRow key={c.id} collection={c} />)}
        </PaperList>
      </section>

      <section className="mt-6" aria-labelledby="learn-plan">
        <SectionLabel id="learn-plan">تعلّم وخطّط</SectionLabel>
        <div className="grid grid-cols-2 gap-3">
          <Link to="/awareness" className="flex flex-col rounded-3xl bg-p-peach p-[18px] transition-transform hover:-translate-y-0.5">
            <Icon name="balance" size={30} className="text-p-peach-ink" />
            <span className="mt-[18px] text-[15px] font-bold text-p-ink">ميزان الوعي</span>
            <span className="text-xs text-p-peach-ink">هل هذا صحيح شرعاً؟</span>
          </Link>
          <Link to="/programs" className="flex flex-col rounded-3xl bg-p-sand p-[18px] transition-transform hover:-translate-y-0.5">
            <Icon name="calendar" size={30} className="text-p-muted" />
            <span className="mt-[18px] text-[15px] font-bold text-p-ink">الخطط</span>
            <span className="text-xs text-p-muted">{days.length ? `${arNum(days[0])} إلى ${arNum(days[days.length - 1])} يوماً` : ""}</span>
          </Link>
        </div>
      </section>

      {methodGuides.length > 0 && (
        <section className="mt-6" aria-labelledby="short-guides">
          <SectionLabel id="short-guides">أدلة مختصرة</SectionLabel>
          <PaperList className="rounded-3xl">
            {methodGuides.map((g) => (
              <li key={g.id}>
                <Link to={guidePath(g)} className="flex min-h-[60px] items-center gap-3 rounded-[20px] px-4 py-2.5 hover:bg-p-sand/60">
                  <span className="min-w-0 flex-1">
                    <span className="block text-[15px] font-semibold text-p-ink">{g.title}</span>
                    <span className="block truncate text-[12.5px] text-p-muted">{g.subtitle}</span>
                  </span>
                  <Icon name="chevron-next" className="text-p-faint" />
                </Link>
              </li>
            ))}
          </PaperList>
        </section>
      )}

      <p className="mt-5.5 text-center text-[12.5px] text-p-faint">الرقية عبادة ودعاء، والشفاء بيد الله وحده.</p>
    </div>
  );
}

function CollectionRow({ collection: c }: { collection: Collection }) {
  const entries = useCollectionEntries(c.id, c.items);
  const { counts } = useDailyProgress(c.id, entries);
  const done = entries.length > 0 && countCompleted(entries, counts) === entries.length;
  return (
    <li>
      <Link
        to={`/wird/${c.id}?from=${encodeURIComponent("الأوراد")}`}
        className="flex min-h-[72px] items-center gap-3.5 rounded-[22px] px-3 py-2.5 hover:bg-p-sand/60"
      >
        <img src={sceneImage(c.theme)} alt="" width={52} height={52} loading="lazy" className="h-[52px] w-[52px] shrink-0 rounded-full bg-p-night object-cover" />
        <span className="min-w-0 flex-1">
          <span className="block font-bold text-p-ink">{c.title}</span>
          <span className="block truncate text-[12.5px] text-p-muted">{c.subtitle}</span>
        </span>
        {done ? (
          <span className="text-p-done" title="أُتمّ اليوم">
            <Icon name="check-circle" size={20} />
            <span className="sr-only">أُتمّ اليوم</span>
          </span>
        ) : (
          <span className="shrink-0 text-xs text-p-faint">{arNum(entries.length)} {entries.length > 10 ? "مقطعاً" : "مقاطع"}</span>
        )}
      </Link>
    </li>
  );
}
