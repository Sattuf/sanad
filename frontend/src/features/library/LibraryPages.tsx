import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useEffect, useState } from "react";
import { useTranslation } from "react-i18next";
import { Link, useNavigate, useParams, useSearchParams } from "react-router-dom";
import { ApiError, api } from "../../api/client";
import { useMe } from "../../api/hooks";
import type { AudioCategory, AudioTrack, PublicSharedTrack, SharedLink } from "@sanad/shared/api/types";
import { formatDuration } from "@sanad/shared/lib/format";
import { TrackMedia } from "../../components/TrackMedia";
import { AnimatedLamp } from "../../components/motion/Lamp";
import { Banner, Button, Card, EmptyState, ErrorState, Loading, PageHeader } from "../../components/ui";
import { DisplayTitle, Icon, PaperList, PillChip, Sheet } from "../../components/v2";
import { cx } from "../../lib/cx";
import { useLibraryPlayer } from "./player";

const categories: Array<AudioCategory | ""> = ["", "QuranRecitation", "Dua", "Adhkar"];
/** «المفضلة» شريحة بجانب الأقسام (تصميم v2) */
const FAVORITES = "favorites";

/*
  باب «استمع» (تصميم v2) — نظير LibraryScreen في mobile_flutter/lib/features/library/library_screens.dart بالنصوص نفسها:
  بحث وشرائح أقسام وقائمة مدمجة، والمشغّل المصغّر ثابت فوق الأبواب. الاستماع بلا حساب؛ القلب وحده يطلب الدخول.
*/
export function LibraryPage() {
  const { t } = useTranslation();
  const { data: me } = useMe();
  const navigate = useNavigate();
  // القسم والبحث في الرابط (/library?q=…&category=…) — يفتح بهما المساعد مقطعاً أو قسماً بعينه
  const [params, setParams] = useSearchParams();
  const raw = params.get("category");
  const favoritesChip = raw === FAVORITES && Boolean(me);
  const category = categories.find((c) => c && c === raw) ?? "";
  const search = params.get("q")?.trim() ?? "";
  const [draft, setDraft] = useState(search);
  const [syncedSearch, setSyncedSearch] = useState(search);
  // البحث يتغيّر من خارج الصفحة (المساعد) ⇐ الحقل يتبعه
  if (search !== syncedSearch) {
    setSyncedSearch(search);
    setDraft(search);
  }
  const update = (key: "category" | "q", value: string) => {
    const next = new URLSearchParams(params);
    if (value) next.set(key, value);
    else next.delete(key);
    setParams(next, { replace: true });
  };
  // كالتطبيق: يُبحث بعد توقّف الكتابة بقليل
  useEffect(() => {
    if (draft.trim() === search) return;
    const id = window.setTimeout(() => {
      const next = new URLSearchParams(params);
      if (draft.trim()) next.set("q", draft.trim());
      else next.delete("q");
      setParams(next, { replace: true });
    }, 400);
    return () => window.clearTimeout(id);
  }, [draft, search, params, setParams]);

  const qs = new URLSearchParams();
  if (category) qs.set("category", category);
  if (search) qs.set("q", search);
  const tracks = useQuery({
    queryKey: ["library", category, search],
    queryFn: () => api.get<AudioTrack[]>(`/api/v1/library?${qs.toString()}`, { auth: Boolean(me) }),
    enabled: !favoritesChip,
  });
  const favorites = useQuery({ queryKey: ["favorites"], queryFn: () => api.get<AudioTrack[]>("/api/v1/me/favorites"), enabled: Boolean(me) });
  const favIds = new Set(favorites.data?.map((f) => f.id));
  const state = favoritesChip ? favorites : tracks;
  const list = favoritesChip ? favorites.data?.filter((x) => !search || `${x.title} ${x.sourceLabel}`.includes(search)) : tracks.data;

  return (
    <div className="mx-auto max-w-xl">
      <DisplayTitle title="استمع" />
      <form
        role="search"
        className="mt-4.5 flex min-h-[50px] items-center gap-2.5 rounded-full bg-p-card px-4.5 shadow-sm"
        onSubmit={(e) => {
          e.preventDefault();
          update("q", draft.trim());
        }}
      >
        <Icon name="search" className="shrink-0 text-p-faint" />
        <label htmlFor="lq" className="sr-only">بحث في المكتبة</label>
        <input
          id="lq"
          type="search"
          value={draft}
          onChange={(e) => setDraft(e.target.value)}
          placeholder="سورة، دعاء، أو اسم قارئ"
          className="min-w-0 flex-1 bg-transparent py-2 text-[15px] text-p-ink outline-none placeholder:text-p-faint"
        />
      </form>
      <div className="-mx-4 mt-4.5 flex gap-2 overflow-x-auto px-4 [scrollbar-width:none]" role="group" aria-label="التصنيف">
        {categories.map((c) => (
          <PillChip key={c || "all"} selected={!favoritesChip && category === c} onClick={() => update("category", c)}>
            {c ? t(`audioCategory.${c}`) : "الكل"}
          </PillChip>
        ))}
        <PillChip
          selected={favoritesChip}
          onClick={() => (me ? update("category", FAVORITES) : navigate("/login", { state: { from: "/library?category=favorites" } }))}
        >
          المفضلة
        </PillChip>
      </div>
      <div className="mt-4.5">
        {state.isLoading ? <Loading /> : state.error ? <ErrorState error={state.error} onRetry={() => void state.refetch()} /> : (
          <PaperList label="المقاطع">
            {list?.map((track) => <TrackRow key={track.id} track={track} isFavorite={favIds.has(track.id)} />)}
            {!list?.length && (
              <li className="px-4 py-7 text-center text-sm text-p-muted">
                {favoritesChip && !search
                  ? "لم تضف مقاطع بعد. المس القلب بجانب أي مقطع."
                  : search
                    ? "لا نتائج. جرّب كلمة أخرى."
                    : "لا مقاطع هنا بعد — يضيف فريق المحتوى مقاطع جديدة بعد مراجعتها."}
              </li>
            )}
          </PaperList>
        )}
      </div>
      <p className="mt-4.5 text-[12.5px] leading-[1.7] text-p-faint">تلاوات وأدعية بأصوات القرّاء من مصادر موثوقة، تُراجَع قبل نشرها.</p>
      {me?.roles.includes("ContentManager") && (
        <Link to={`/staff/library?folder=${category || "QuranRecitation"}`} className="mt-3 inline-block text-sm font-semibold text-p-clay">+ إضافة مقطع</Link>
      )}
    </div>
  );
}

/** القلب: بلا حساب يذهب للدخول أولاً، ثم يُحفظ المقطع. */
function useFavoriteToggle(track: AudioTrack, isFavorite: boolean) {
  const { data: me } = useMe();
  const navigate = useNavigate();
  const qc = useQueryClient();
  const fav = useMutation({
    mutationFn: () => (isFavorite ? api.del(`/api/v1/me/favorites/${track.id}`) : api.post("/api/v1/me/favorites", { audioTrackId: track.id })),
    onSuccess: () => qc.invalidateQueries({ queryKey: ["favorites"] }),
  });
  return () => (me ? fav.mutate() : navigate("/login", { state: { from: "/library" } }));
}

/** صف المقطع — _TrackRow في التطبيق: تشغيل، العنوان (يفتح التفاصيل والمشاركة)، المدة، والقلب. */
function TrackRow({ track, isFavorite }: { track: AudioTrack; isFavorite: boolean }) {
  const { t } = useTranslation();
  const { track: current, status, toggle } = useLibraryPlayer();
  const [details, setDetails] = useState(false);
  const toggleFavorite = useFavoriteToggle(track, isFavorite);
  const mine = current?.id === track.id;
  const playing = mine && (status === "playing" || status === "loading");
  const failed = mine && status === "error";
  const youTube = track.mediaKind === "YouTube" && track.youTubeVideoId ? track.youTubeVideoId : null;
  const playLabel = youTube ? `تشغيل ${track.title} من YouTube` : playing ? `إيقاف ${track.title}` : `تشغيل ${track.title}`;

  return (
    <li className={cx("flex min-h-[68px] items-center gap-3 rounded-[22px] px-2.5 py-2.5", mine && "bg-p-sand")}>
      {youTube ? (
        // كالتطبيق: لا يُحمَّل شيء من YouTube قبل الضغط، ثم يُفتح خارج سند
        <a
          href={`https://www.youtube.com/watch?v=${encodeURIComponent(youTube)}`}
          target="_blank"
          rel="noopener noreferrer"
          aria-label={playLabel}
          title={playLabel}
          className="flex h-[46px] w-[46px] shrink-0 items-center justify-center rounded-full bg-p-sand text-p-ink"
        >
          <Icon name="youtube" size={24} />
        </a>
      ) : (
        <button
          type="button"
          disabled={!track.audioUrl}
          onClick={() => toggle(track)}
          aria-label={playLabel}
          title={playLabel}
          className={cx("flex h-[46px] w-[46px] shrink-0 items-center justify-center rounded-full", mine ? "bg-p-clay text-p-on-clay" : "bg-p-sand text-p-ink")}
        >
          <Icon name={playing ? "pause" : "play"} size={22} />
        </button>
      )}
      <button type="button" onClick={() => setDetails(true)} className="min-w-0 flex-1 text-start">
        <span className="block text-[15px] font-bold text-p-ink">{track.title}</span>
        <span className={cx("block truncate text-[12.5px]", failed ? "text-p-danger" : "text-p-muted")}>
          {failed ? "تعذّر التشغيل" : `${track.sourceLabel} · ${t(`audioCategory.${track.category}`)}`}
        </span>
      </button>
      <span className="num shrink-0 text-xs text-p-faint" dir="ltr">{formatDuration(track.durationSeconds)}</span>
      <button
        type="button"
        onClick={toggleFavorite}
        aria-pressed={isFavorite}
        aria-label={isFavorite ? "إزالة من المفضلة" : "أضف للمفضلة"}
        className={cx("flex h-11 w-11 shrink-0 items-center justify-center rounded-full", isFavorite ? "text-p-clay" : "text-p-faint hover:text-p-clay")}
      >
        <Icon name={isFavorite ? "heart-filled" : "heart"} />
      </button>
      {details && (
        <Sheet label={track.title} onClose={() => setDetails(false)}>
          <TrackCard track={track} isFavorite={isFavorite} />
        </Sheet>
      )}
    </li>
  );
}

/** المشغّل المصغّر فوق شريط الأبواب ما دام في المكتبة مقطع جارٍ — MiniPlayer في التطبيق. */
export function MiniPlayer() {
  const { track, status, position, duration, toggle, stop } = useLibraryPlayer();
  if (!track) return null;
  const playing = status === "playing" || status === "loading";
  const total = duration || track.durationSeconds;
  return (
    <section
      aria-label="المشغّل"
      className="fixed inset-x-3 bottom-[calc(76px+env(safe-area-inset-bottom))] z-30 mx-auto max-w-md rounded-3xl bg-p-ink p-2 text-p-paper shadow-lg md:bottom-5"
    >
      <div className="flex items-center gap-2.5">
        <button
          type="button"
          onClick={() => toggle(track)}
          aria-label={playing ? "إيقاف مؤقت" : "تشغيل"}
          className="flex h-[42px] w-[42px] shrink-0 items-center justify-center rounded-full bg-p-gold text-p-on-gold"
        >
          <Icon name={playing ? "pause" : "play"} size={22} />
        </button>
        <div className="min-w-0 flex-1">
          <p className="truncate text-sm font-semibold">{track.title}</p>
          <p className="truncate text-[11.5px] text-p-paper/70">{status === "error" ? "تعذّر التشغيل" : track.sourceLabel}</p>
        </div>
        <span className="num shrink-0 text-xs text-p-paper/70" dir="ltr">
          {formatDuration(position)} / {formatDuration(total)}
        </span>
        <button type="button" onClick={stop} aria-label="إغلاق المشغّل" className="flex h-9 w-9 shrink-0 items-center justify-center rounded-full text-p-paper/70 hover:text-p-paper">
          <Icon name="close" size={20} />
        </button>
      </div>
      <div className="mx-2 mb-0.5 mt-1 h-[3px] overflow-hidden rounded-full bg-p-paper/15" aria-hidden>
        <div className="h-full rounded-full bg-p-gold" style={{ width: `${total < 1 ? 0 : Math.min(100, (position / total) * 100)}%` }} />
      </div>
    </section>
  );
}

function TrackCard({ track, isFavorite }: { track: AudioTrack; isFavorite: boolean }) {
  const { t } = useTranslation();
  const { data: me } = useMe();
  const navigate = useNavigate();
  const qc = useQueryClient();
  const [link, setLink] = useState<string | null>(null);
  const [copied, setCopied] = useState(false);
  const fav = useMutation({
    mutationFn: () => (isFavorite ? api.del(`/api/v1/me/favorites/${track.id}`) : api.post("/api/v1/me/favorites", { audioTrackId: track.id })),
    onSuccess: () => qc.invalidateQueries({ queryKey: ["favorites"] }),
  });
  const share = useMutation({
    mutationFn: () => api.post<SharedLink>(`/api/v1/library/tracks/${track.id}/share-link`),
    onSuccess: (l) => setLink(`${window.location.origin}${l.publicPath}`),
  });

  return (
    <Card as="article">
      <div className="flex items-start justify-between gap-2">
        <div>
          <h2 className="font-bold">{track.title}</h2>
          <p className="text-sm text-muted">{track.sourceLabel} · {t(`audioCategory.${track.category}`)}</p>
        </div>
        <button
          type="button"
          onClick={() => (me ? fav.mutate() : navigate("/login", { state: { from: "/library" } }))}
          aria-pressed={isFavorite}
          aria-label={isFavorite ? "إزالة من المفضلة" : "أضف للمفضلة"}
          className={cx("text-xl", isFavorite ? "text-lamp" : "text-muted hover:text-lamp")}
        >
          {isFavorite ? "★" : "☆"}
        </button>
      </div>
      {track.description && <p className="mt-2 text-sm leading-7 text-muted">{track.description}</p>}
      <div className="mt-3"><TrackMedia track={track} /></div>
      <div className="mt-3">
        {link ? (
          <div className="flex flex-wrap items-center gap-2">
            <code dir="ltr" className="num flex-1 truncate rounded-lg bg-surface-2 px-3 py-2 text-xs">{link}</code>
            <Button
              variant="secondary"
              onClick={async () => {
                try {
                  await navigator.clipboard.writeText(link);
                  setCopied(true);
                } catch {
                  setCopied(false);
                }
              }}
            >
              {copied ? "نُسخ ✓" : "نسخ الرابط"}
            </Button>
          </div>
        ) : (
          <Button variant="ghost" busy={share.isPending} onClick={() => (me ? share.mutate() : navigate("/login", { state: { from: "/library" } }))}>شارك هذا المقطع</Button>
        )}
        {share.error && <p className="mt-1 text-xs text-danger">{share.error instanceof ApiError ? share.error.friendly : "تعذّر إنشاء الرابط"}</p>}
      </div>
    </Card>
  );
}

export function FavoritesPage() {
  const { data, isLoading, error } = useQuery({ queryKey: ["favorites"], queryFn: () => api.get<AudioTrack[]>("/api/v1/me/favorites") });
  if (isLoading) return <Loading />;
  if (error) return <ErrorState error={error} />;
  return (
    <div>
      <PageHeader title="المفضلة" subtitle="قائمتك الشخصية — لا يراها أحد غيرك." />
      {!data?.length ? <EmptyState title="لم تضف مقاطع بعد"><Link to="/library" className="text-primary underline">تصفّح المكتبة</Link></EmptyState> : (
        <ul className="grid gap-3 md:grid-cols-2">{data.map((t) => <li key={t.id}><TrackCard track={t} isFavorite /></li>)}</ul>
      )}
    </div>
  );
}

/**
 * صفحة الاستماع العامة (/public/shared/:code) — بلا مصادقة، بلا أي عنصر من الواجهة المصادَقة،
 * ولا بيانات عن منشئ الرابط. دعوة لطيفة للتسجيل المجاني فقط.
 */
export function PublicSharePage() {
  const { shortCode } = useParams();
  const { data, isLoading, error } = useQuery({
    queryKey: ["shared", shortCode],
    queryFn: () => api.get<PublicSharedTrack>(`/api/v1/public/shared/${shortCode}`, { auth: false }),
    retry: false,
  });
  if (isLoading) return <Loading />;
  if (error || !data)
    return <Banner tone="warning" title="الرابط غير متاح">ربما سُحب المقطع من المكتبة. <Link to="/" className="underline">زر سند</Link></Banner>;
  const t = data.track;
  return (
    <div className="flex flex-col items-center text-center">
      <AnimatedLamp size={70} />
      <h1 className="mt-2 text-2xl font-bold">{t.title}</h1>
      <p className="text-muted">{t.sourceLabel}</p>
      {t.description && <p className="mt-3 max-w-md leading-8 text-muted">{t.description}</p>}
      <div className="mt-6 w-full"><TrackMedia track={t} /></div>
      <div className="mt-8 rounded-2xl border border-border bg-surface p-5">
        <p className="font-semibold">المزيد من التلاوات والأدعية في مكتبة سند</p>
        <p className="mt-1 text-sm text-muted">مجانية بالكامل، بلا اشتراكات ولا إعلانات.</p>
        <Link to="/login" className="mt-3 inline-block rounded-xl bg-primary px-4 py-2 text-sm font-semibold text-primary-contrast">ادخل بجوجل مجاناً</Link>
      </div>
    </div>
  );
}
