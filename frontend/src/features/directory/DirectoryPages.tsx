import { keepPreviousData, useQuery } from "@tanstack/react-query";
import { useState } from "react";
import { useTranslation } from "react-i18next";
import { Link, useParams, useSearchParams } from "react-router-dom";
import { api } from "../../api/client";
import { useMe } from "../../api/hooks";
import type { City, DirectoryItem, OrganizationPublic, Paged, ProviderPublic, VerificationBadge as Badge_ } from "@sanad/shared/api/types";
import { formatDate } from "@sanad/shared/lib/format";
import { nearestCity } from "@sanad/shared/lib/geo";
import { readJson, writeJson } from "../../lib/safeStorage";
import { VerificationBadge } from "../../components/safety";
import { Badge, Button, Card, EmptyState, ErrorState, Input, Loading, PageHeader, Select } from "../../components/ui";

export function DirectoryPage() {
  const { t } = useTranslation();
  const [params, setParams] = useSearchParams();
  const [q, setQ] = useState(params.get("q") ?? "");
  const page = Number(params.get("page") ?? "1");
  const [myCity, setMyCity] = useState(() => readJson<string | null>(MY_CITY_KEY, null));
  // «مدينتي» هي المدينة الافتراضية، و«كل المدن» يُحفظ في الرابط صراحة (city=)
  const city = params.has("city") ? (params.get("city") ?? "") : (myCity ?? "");
  const query = new URLSearchParams(params);
  if (city) query.set("city", city);
  else query.delete("city");
  query.set("pageSize", "12");

  const { data, isLoading, error, refetch, isFetching } = useQuery({
    queryKey: ["directory", query.toString()],
    queryFn: () => api.get<Paged<DirectoryItem>>(`/api/v1/directory?${query.toString()}`, { auth: false }),
    placeholderData: keepPreviousData,
  });
  // المدن من الملفات المنشورة فعلاً، فلا يكتب المستخدم مدينة لا نتائج فيها
  const { data: cities } = useQuery({
    queryKey: ["directory-cities"],
    queryFn: () => api.get<string[]>("/api/v1/directory/cities", { auth: false }),
    staleTime: 10 * 60_000,
  });

  const setParam = (key: string, value: string) => {
    const next = new URLSearchParams(params);
    if (value || key === "city") next.set(key, value);
    else next.delete(key);
    next.delete("page");
    setParams(next);
  };
  const chooseMyCity = (name: string) => {
    writeJson(MY_CITY_KEY, name);
    setMyCity(name);
    const next = new URLSearchParams(params);
    next.delete("city");
    next.delete("page");
    setParams(next);
  };
  const cityOptions = [...new Set([...(myCity ? [myCity] : []), ...(cities ?? [])])];

  return (
    <div>
      <PageHeader title="الدليل" subtitle="جهات ومقدّمو خدمة موثّقون إدارياً. الترتيب من مطابقة بحثك وحالة التوثيق فقط — لا ترتيب مموَّل." />
      <MyCityBar myCity={myCity} onChoose={chooseMyCity} />
      <form
        className="grid gap-3 rounded-2xl border border-border bg-surface p-4 sm:grid-cols-2 lg:grid-cols-[2fr_1fr_1fr_1fr_1fr_auto]"
        onSubmit={(e) => {
          e.preventDefault();
          setParam("q", q.trim());
        }}
        role="search"
      >
        <label className="sr-only" htmlFor="dq">بحث</label>
        <Input id="dq" placeholder="ابحث باسم أو خدمة أو نطاق…" value={q} onChange={(e) => setQ(e.target.value)} />
        <Select aria-label="المسار" value={params.get("track") ?? ""} onChange={(e) => setParam("track", e.target.value)}>
          <option value="">كل المسارات</option>
          {(["WaqfFree", "DawahGuidance", "IndependentConsultant"] as const).map((k) => (
            <option key={k} value={k}>{t(`track.${k}`)}</option>
          ))}
        </Select>
        <Select aria-label="طريقة التقديم" value={params.get("deliveryMode") ?? ""} onChange={(e) => setParam("deliveryMode", e.target.value)}>
          <option value="">أي طريقة</option>
          <option value="Remote">{t("deliveryMode.Remote")}</option>
          <option value="InPerson">{t("deliveryMode.InPerson")}</option>
        </Select>
        <Select aria-label="المدينة" value={city} onChange={(e) => setParam("city", e.target.value)}>
          <option value="">كل المدن</option>
          {cityOptions.map((c) => <option key={c} value={c}>{c === myCity ? `${c} (مدينتي)` : c}</option>)}
        </Select>
        <Select aria-label="راقٍ أو راقية" value={params.get("gender") ?? ""} onChange={(e) => setParam("gender", e.target.value)}>
          <option value="">راقٍ أو راقية</option>
          <option value="Female">{t("gender.Female")} — للنساء</option>
          <option value="Male">{t("gender.Male")}</option>
        </Select>
        <Button type="submit" busy={isFetching}>بحث</Button>
      </form>

      <div className="mt-6">
        {isLoading ? (
          <Loading />
        ) : error ? (
          <ErrorState error={error} onRetry={() => void refetch()} />
        ) : !data || data.items.length === 0 ? (
          <EmptyState title="لا نتائج مطابقة بعد">جرّب كلمات أخرى أو أزل بعض عوامل التصفية.</EmptyState>
        ) : (
          <>
            <p className="mb-3 text-sm text-muted"><span className="num">{data.total}</span> نتيجة</p>
            <ul className="grid gap-4 md:grid-cols-2">
              {data.items.map((item) => (
                <li key={`${item.kind}-${item.id}`}><DirectoryCard item={item} /></li>
              ))}
            </ul>
            <Pagination page={page} total={data.total} pageSize={data.pageSize} onPage={(p) => { const n = new URLSearchParams(params); n.set("page", String(p)); setParams(n); }} />
          </>
        )}
      </div>
    </div>
  );
}

const MY_CITY_KEY = "sanad.myCity";

/**
 * «مدينتي» (ADR-0025): يختارها المستخدم مرة، أو يقترحها جهازه من موقعه التقريبي.
 * الموقع يُقرأ بإذنه ويُقارن بالقائمة على الجهاز نفسه — لا يُرسل لأي خادم.
 */
function MyCityBar({ myCity, onChoose }: { myCity: string | null; onChoose: (name: string) => void }) {
  const [editing, setEditing] = useState(false);
  const [note, setNote] = useState<string | null>(null);
  const [locating, setLocating] = useState(false);
  const { data: cities } = useQuery({ queryKey: ["cities"], queryFn: () => api.get<City[]>("/api/v1/cities", { auth: false }), staleTime: 10 * 60_000 });

  if (myCity && !editing) {
    return (
      <p className="mb-3 text-sm text-muted">
        مدينتي: <strong className="text-text">{myCity}</strong> ·{" "}
        <button type="button" className="font-semibold text-primary" onClick={() => setEditing(true)}>تغيير</button>
      </p>
    );
  }

  const suggest = () => {
    setNote(null);
    if (!("geolocation" in navigator) || !cities) return setNote("اختر مدينتك من القائمة.");
    setLocating(true);
    navigator.geolocation.getCurrentPosition(
      (pos) => {
        setLocating(false);
        const found = nearestCity(pos.coords.latitude, pos.coords.longitude, cities);
        if (found) {
          onChoose(found.name);
          setEditing(false);
        } else setNote("لم نجد مدينة قريبة منك في القائمة — اخترها يدوياً.");
      },
      () => {
        setLocating(false);
        setNote("لم نتمكن من معرفة موقعك — اختر مدينتك من القائمة.");
      },
      { enableHighAccuracy: false, maximumAge: 30 * 60_000, timeout: 15_000 },
    );
  };

  return (
    <Card className="mb-4">
      <h2 className="font-bold">في أي مدينة أنت؟</h2>
      <p className="mt-1 text-sm text-muted">نعرض لك شيوخ مدينتك أولاً. يُحفظ اختيارك على جهازك فقط.</p>
      <div className="mt-3 flex flex-wrap items-center gap-2">
        <Select aria-label="مدينتي" value={myCity ?? ""} onChange={(e) => { if (e.target.value) { onChoose(e.target.value); setEditing(false); } }} className="w-auto">
          <option value="">اختر مدينتك</option>
          {cities?.map((c) => <option key={c.id} value={c.name}>{c.name}</option>)}
        </Select>
        <Button variant="secondary" busy={locating} onClick={suggest}>اقترح من موقعي</Button>
      </div>
      <p className="mt-2 text-xs text-muted">الاقتراح يُحسب على جهازك، ولا نرسل موقعك إلى أي مكان.</p>
      {note && <p className="mt-2 text-sm text-muted" role="status">{note}</p>}
    </Card>
  );
}

function DirectoryCard({ item }: { item: DirectoryItem }) {
  const { t } = useTranslation();
  const href = item.kind === "Provider" ? `/providers/${item.id}` : `/organizations/${item.id}`;
  // نمط "الرابط الممتد": الرابط داخل العنوان (اسم وصفي لقارئ الشاشة) ويغطي البطاقة كلها بصرياً
  return (
    <div className="relative h-full">
      <Card as="article" className="h-full transition-colors hover:border-primary focus-within:border-primary">
        <div className="flex flex-wrap items-start justify-between gap-2">
          <div>
            <h2 className="text-lg font-bold">
              <Link to={href} className="after:absolute after:inset-0 after:rounded-2xl focus-visible:outline-none">
                {item.displayName}
              </Link>
            </h2>
            {item.title && <p className="text-sm text-muted">{item.title}</p>}
          </div>
          <VerificationBadge verification={item.verification} />
        </div>
        <p className="mt-3 text-sm leading-7 text-muted">{item.summary}</p>
        <div className="mt-3 flex flex-wrap gap-2">
          <Badge tone="primary">{item.kind === "Organization" ? "جهة" : t(`practitionerType.${item.practitionerType}`)}</Badge>
          {item.gender && <Badge>{t(`gender.${item.gender}`)}</Badge>}
          <Badge>{t(`track.${item.track}`)}</Badge>
          {item.deliveryMode && <Badge>{t(`deliveryMode.${item.deliveryMode}`)}</Badge>}
          {item.city && <Badge>{item.city}</Badge>}
          {item.organizationName && <Badge>ضمن: {item.organizationName}</Badge>}
        </div>
      </Card>
    </div>
  );
}

function Pagination({ page, total, pageSize, onPage }: { page: number; total: number; pageSize: number; onPage: (p: number) => void }) {
  const pages = Math.ceil(total / pageSize);
  if (pages <= 1) return null;
  return (
    <nav className="mt-6 flex items-center justify-center gap-2" aria-label="الصفحات">
      <Button variant="secondary" disabled={page <= 1} onClick={() => onPage(page - 1)}>السابق</Button>
      <span className="num text-sm text-muted">{page} / {pages}</span>
      <Button variant="secondary" disabled={page >= pages} onClick={() => onPage(page + 1)}>التالي</Button>
    </nav>
  );
}

export function ProviderPage() {
  const { id } = useParams();
  const { t } = useTranslation();
  const { data: me } = useMe();
  const { data, isLoading, error } = useQuery({
    queryKey: ["provider", id],
    queryFn: () => api.get<ProviderPublic>(`/api/v1/providers/${id}`, { auth: false }),
  });
  if (isLoading) return <Loading />;
  if (error || !data) return <ErrorState error={error ?? new Error("غير موجود")} />;

  return (
    <div className="grid gap-6 lg:grid-cols-[2fr_1fr]">
      <div className="grid gap-4">
        <Card>
          <div className="flex flex-wrap items-start justify-between gap-3">
            <div>
              <h1 className="text-2xl font-bold">{data.displayName}</h1>
              <p className="text-muted">{data.declaredTitle}</p>
            </div>
            <VerificationBadge verification={data.verification} />
          </div>
          <div className="mt-3 flex flex-wrap gap-2">
            <Badge tone="primary">{t(`practitionerType.${data.practitionerType}`)}</Badge>
            {data.gender && <Badge>{t(`gender.${data.gender}`)}</Badge>}
            <Badge>{t(`track.${data.track}`)}</Badge>
            <Badge>{t(`deliveryMode.${data.deliveryMode}`)}</Badge>
            {data.city && <Badge>{data.city}</Badge>}
            {data.languages.map((l) => <Badge key={l}>{l}</Badge>)}
          </div>
          {data.organizationName && (
            <p className="mt-3 text-sm">ضمن جهة: <Link to={`/organizations/${data.organizationId}`} className="font-semibold text-primary">{data.organizationName}</Link></p>
          )}
        </Card>
        <Card>
          <h2 className="font-bold">نطاق الممارسة</h2>
          <p className="mt-2 whitespace-pre-line leading-8">{data.practiceScope}</p>
          <h2 className="mt-5 font-bold">حدود الممارسة المهنية</h2>
          <p className="mt-2 whitespace-pre-line leading-8 text-muted">{data.professionalBoundariesNote}</p>
        </Card>
        <SessionExpectations />

        <section aria-labelledby="offerings">
          <h2 id="offerings" className="mb-3 text-xl font-bold">الخدمات</h2>
          {data.offerings.length === 0 ? (
            <EmptyState title="لا خدمات منشورة بعد" />
          ) : (
            <ul className="grid gap-3">
              {data.offerings.map((o) => (
                <li key={o.id}>
                  <Card>
                    <div className="flex flex-wrap items-center justify-between gap-2">
                      <h3 className="font-bold">{o.category}</h3>
                      <span className="text-sm text-muted"><span className="num">{o.sessionDurationMinutes}</span> دقيقة — مجانية</span>
                    </div>
                    <p className="mt-2 leading-8">{o.description}</p>
                    <p className="mt-2 text-sm text-muted">سياسة الإلغاء: {o.cancellationPolicy}</p>
                    {o.explicitExclusions.length > 0 && <p className="mt-1 text-sm text-muted">لا تشمل: {o.explicitExclusions.join("، ")}</p>}
                    <div className="mt-3">
                      <Link to={me ? `/book/${data.id}?offering=${o.id}` : "/login"} state={{ from: `/book/${data.id}?offering=${o.id}` }} className="inline-flex rounded-xl bg-primary px-4 py-2 text-sm font-semibold text-primary-contrast">
                        احجز موعداً
                      </Link>
                    </div>
                  </Card>
                </li>
              ))}
            </ul>
          )}
        </section>
      </div>
      <aside className="grid content-start gap-4">
        <VerifiedMeaning verification={data.verification} />
        <Card>
          <h2 className="font-bold">لاحظت مخالفة؟</h2>
          <p className="mt-2 text-sm leading-7 text-muted">انتحال صفة، ادعاء علاجي، طلب مال، أو شيء من علامات المشعوذين — أبلغنا، ونراجعه.</p>
          <Link
            to={me ? `/report?targetType=ProviderProfile&targetId=${data.id}` : "/login"}
            state={{ from: `/report?targetType=ProviderProfile&targetId=${data.id}` }}
            className="mt-3 inline-flex rounded-xl border border-border px-4 py-2 text-sm font-semibold text-primary"
          >
            أبلغ عن مخالفة
          </Link>
        </Card>
      </aside>
    </div>
  );
}

/** ما الذي تحققنا منه فعلاً — بلا جهة الإصدار ولا المستند نفسه. */
function VerifiedMeaning({ verification: v }: { verification: Badge_ }) {
  const { t } = useTranslation();
  return (
    <Card>
      <h2 className="font-bold">ما معنى «موثّق»؟</h2>
      <ul className="mt-2 grid gap-1.5 text-sm leading-7 text-muted">
        <li>
          راجع منسق في سند {v.documentType ? <strong className="text-text">{t(`documentType.${v.documentType}`)}</strong> : "مستنداً شرعياً"} وجهة إصداره.
        </li>
        {v.lastCheckedAtUtc && <li>آخر مراجعة: <span className="num">{formatDate(v.lastCheckedAtUtc)}</span></li>}
        {v.expiresAtUtc && <li>صالح حتى: <span className="num">{formatDate(v.expiresAtUtc)}</span>، ثم يختفي الملف حتى يُجدَّد.</li>}
        {v.isConditional && <li>اعتماد مشروط: ما زال أمامه استكمال إداري.</li>}
        <li>التوثيق إداري: لا يقيّم الكفاءة ولا يعد بنتيجة، والشفاء بيد الله وحده.</li>
      </ul>
      <Link to="/about-verification" className="mt-3 inline-block text-sm font-semibold text-primary">كيف نوثّق؟</Link>
    </Card>
  );
}

/** ضوابط الجلسة الشرعية — ليطمئن المستفيد ويعرف متى يتوقف ويبلّغ. */
function SessionExpectations() {
  return (
    <Card>
      <h2 className="font-bold">ما تتوقعه في الجلسة</h2>
      <ul className="mt-3 grid gap-2 text-sm leading-7">
        <li>✓ قراءة جهرية تسمعها: القرآن والأدعية الثابتة، بلا كلام غير مفهوم.</li>
        <li>✓ لا خلوة: تحضر المرأة مع محرم، ولا لمس ولا كشف لما لا يحلّ.</li>
        <li>✓ لا سؤال عن اسم الأم، ولا طلب أثر أو صورة، ولا تشخيص بالغيب.</li>
        <li>✓ الخدمات في سند مجانية، ولا يُطلب منك مال عبر المنصة.</li>
      </ul>
      <p className="mt-3 text-sm leading-7 text-muted">
        إن رأيت خلاف ذلك فأوقف الجلسة وأبلغنا. وراجع{" "}
        <Link to="/ruqyah/guide/kuhhan" className="font-semibold text-primary">علامات الساحر المتستّر بالرقية</Link>.
      </p>
    </Card>
  );
}

export function OrganizationPage() {
  const { id } = useParams();
  const { t } = useTranslation();
  const { data, isLoading, error } = useQuery({
    queryKey: ["organization", id],
    queryFn: () => api.get<OrganizationPublic>(`/api/v1/organizations/${id}`, { auth: false }),
  });
  if (isLoading) return <Loading />;
  if (error || !data) return <ErrorState error={error ?? new Error("غير موجود")} />;
  return (
    <div className="grid gap-4">
      <Card>
        <div className="flex flex-wrap items-start justify-between gap-3">
          <div>
            <h1 className="text-2xl font-bold">{data.displayName}</h1>
            {data.displayName !== data.legalName && <p className="text-muted">{data.legalName}</p>}
          </div>
          <VerificationBadge verification={data.verification} />
        </div>
        <div className="mt-3 flex flex-wrap gap-2">
          <Badge tone="primary">{t(`track.${data.track}`)}</Badge>
          {data.city && <Badge>{data.city}</Badge>}
        </div>
        <p className="mt-4 whitespace-pre-line leading-8">{data.publicDescription}</p>
        {data.verificationSourceUrl && (
          <a href={data.verificationSourceUrl} target="_blank" rel="noreferrer noopener" className="mt-3 inline-block text-sm text-primary underline">مصدر التحقق الرسمي</a>
        )}
      </Card>
      <h2 className="text-xl font-bold">مقدّمو الخدمة في هذه الجهة</h2>
      {data.providers.length === 0 ? (
        <EmptyState title="لا مقدّمي خدمة منشورين بعد" />
      ) : (
        <ul className="grid gap-4 md:grid-cols-2">
          {data.providers.map((p) => <li key={p.id}><DirectoryCard item={p} /></li>)}
        </ul>
      )}
    </div>
  );
}
