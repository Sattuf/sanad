import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useState } from "react";
import { useTranslation } from "react-i18next";
import { Navigate, NavLink, Outlet, useSearchParams } from "react-router-dom";
import { ApiError, api } from "../../api/client";
import { useMe } from "../../api/hooks";
import type {
  AudioCategory, AudioTrackAdmin, Role, UserPage,
} from "@sanad/shared/api/types";
import { TrackMedia } from "../../components/TrackMedia";
import { LibraryAddPanel } from "./LibraryAddPanel";
import { Badge, Banner, Button, Card, EmptyState, ErrorState, Input, Loading, PageHeader, Select } from "../../components/ui";
import { cx } from "../../lib/cx";

const tabs: Array<{ to: string; label: string; roles: Role[] }> = [
  { to: "/staff/library", label: "المكتبة", roles: ["ContentManager", "SystemAdmin"] },
  { to: "/staff/duas", label: "الأدعية المكتوبة", roles: ["ContentManager"] },
  { to: "/staff/companion-plans", label: "خطط تطبيق سند", roles: ["ContentManager"] },
  { to: "/staff/companion-stats", label: "مؤشرات سند", roles: ["ContentManager", "Coordinator"] },
  { to: "/staff/users", label: "الأدوار", roles: ["SystemAdmin"] },
];

export function StaffLayout() {
  const { data: me } = useMe();
  if (!me) return <Loading />;
  const allowed = tabs.filter((t) => t.roles.some((r) => me.roles.includes(r)));
  const tab = ({ isActive }: { isActive: boolean }) => cx("rounded-lg px-3 py-2 text-sm font-semibold", isActive ? "bg-surface-2 text-primary" : "text-muted hover:text-text");
  return (
    <div>
      <nav className="mb-6 flex flex-wrap gap-1 border-b border-border pb-2" aria-label="الإدارة">
        {allowed.map((t) => <NavLink key={t.to} to={t.to} className={tab}>{t.label}</NavLink>)}
      </nav>
      <Outlet />
    </div>
  );
}

export function StaffIndex() {
  const { data: me } = useMe();
  if (!me) return <Loading />;
  const first = tabs.find((t) => t.roles.some((r) => me.roles.includes(r)));
  return first ? <Navigate to={first.to} replace /> : <Navigate to="/today" replace />;
}

/** رسالة موحّدة عند غياب جلسة 2FA (الخادم يعيد mfa_required). */
function StaffError({ error }: { error: unknown }) {
  if (error instanceof ApiError && error.code === "mfa_required")
    return <Banner tone="warning" title="يتطلب تحققاً ثنائياً">سجّل الخروج ثم ادخل مجدداً لإكمال إعداد التحقق الثنائي.</Banner>;
  return <ErrorState error={error} />;
}

// ── المكتبة (ContentManager) ─────────────────────────────────────────────────
/** مجلدات المكتبة = تصنيفات AudioTrack. كل مجلد يحدد تلقائياً تصنيف ما يُضاف إليه. */
const libraryFolders: Array<{ id: AudioCategory; label: string; sourceHint: string }> = [
  { id: "QuranRecitation", label: "الآيات والتلاوات", sourceHint: "القارئ والرواية، مثلاً: مشاري العفاسي — حفص عن عاصم" },
  { id: "Dua", label: "الأدعية", sourceHint: "المرجع، مثلاً: من القرآن (البقرة 286) أو صحيح البخاري" },
  { id: "Adhkar", label: "الأذكار", sourceHint: "المرجع، مثلاً: حصن المسلم — أذكار المساء" },
];

const isFolder = (v: string | null): v is AudioCategory => libraryFolders.some((f) => f.id === v);

export function LibraryAdminPage() {
  const { data: me } = useMe();
  if (!me) return <Loading />;
  return me.roles.includes("ContentManager") ? <LibraryManager /> : <LibraryAccessGuide />;
}

/** يظهر للمدير: إدارة المكتبة من حساب مدير المحتوى حصراً (فصل المهام: من يمنح الصلاحيات لا ينشر المحتوى). */
function LibraryAccessGuide() {
  return (
    <div className="max-w-2xl">
      <PageHeader title="إضافة الآيات والأدعية" subtitle="الإضافة والنشر في مكتبة الرقية من صلاحية «مدير المحتوى» فقط، ولا يمنح المدير هذا الدور لنفسه." />
      <Card>
        <ol className="grid list-decimal gap-2 ps-5 text-sm leading-7">
          <li>سجّل الخروج، ثم ادخل بحساب مدير المحتوى: <span dir="ltr" className="font-mono">content@sanad.local</span> (بيئة التطوير، كلمة المرور <span dir="ltr" className="font-mono">Demo-Pass-123</span>).</li>
          <li>أكمل إعداد التحقق الثنائي عند أول دخول.</li>
          <li>ادخل «الإدارة ← المكتبة»، اختر المجلد (الآيات والتلاوات، الأدعية، الأذكار)، ثم ارفع المقطع.</li>
        </ol>
        <p className="mt-3 text-sm text-muted">
          أو امنح الدور لحساب آخر من <NavLink to="/staff/users" className="text-primary underline">الأدوار</NavLink>.
        </p>
      </Card>
    </div>
  );
}

interface StarterPackStatus {
  running: boolean; total: number; done: number; imported: number; skipped: number; failures: string[];
  startedAtUtc: string | null; finishedAtUtc: string | null;
}

/**
 * «حزمة الرقية الأساسية»: استيراد بضغطة من المصادر المعتمدة — الرقية كاملة وسورة البقرة كاملة لثلاثة قرّاء، وأذكار حصن المسلم.
 * يجري في الخادم بالخلفية، والصفحة تتابع التقدّم كل بضع ثوانٍ، والمقاطع تُنشر فور جاهزيتها.
 */
function StarterPackCard({ onProgress }: { onProgress: () => void }) {
  const qc = useQueryClient();
  const status = useQuery({
    queryKey: ["starter-pack"],
    queryFn: () => api.get<StarterPackStatus>("/api/v1/admin/library/starter-pack"),
    refetchInterval: (q) => (q.state.data?.running ? 4000 : false),
  });
  const s = status.data;
  const [lastDone, setLastDone] = useState(0);
  if (s && s.done !== lastDone) {
    setLastDone(s.done);
    onProgress();
  }
  const start = useMutation({
    mutationFn: () => api.post<StarterPackStatus>("/api/v1/admin/library/starter-pack"),
    onSuccess: (r) => qc.setQueryData(["starter-pack"], r),
  });

  return (
    <Card className="mb-5">
      <div className="flex flex-wrap items-start justify-between gap-3">
        <div className="max-w-xl">
          <h2 className="font-bold">حزمة الرقية الأساسية</h2>
          <p className="mt-1 text-sm leading-7 text-muted">
            «الرقية الشرعية كاملة» و«سورة البقرة كاملة» بأصوات العفاسي والحصري والمنشاوي من everyayah.com، وأذكار الصباح والمساء والنوم من حصن المسلم —
            تُنشر مباشرة. ما استُورد سابقاً يُتخطّى، فإعادة التشغيل آمنة.
          </p>
        </div>
        <Button busy={start.isPending} disabled={s?.running} onClick={() => start.mutate()}>
          {s?.running ? "جارٍ الاستيراد…" : "استورد الحزمة"}
        </Button>
      </div>
      {s && (s.running || s.finishedAtUtc) && (
        <div className="mt-3 text-sm">
          <p className="num text-muted">
            {s.running ? "جارٍ" : "اكتمل"}: {s.done} من {s.total} · استُورد {s.imported} · موجود مسبقاً {s.skipped}
            {s.running && " — قد يستغرق ذلك دقائق، ويمكنك مغادرة الصفحة."}
          </p>
          {s.failures.length > 0 && (
            <ul className="mt-2 grid gap-1 text-danger">
              {s.failures.map((f) => <li key={f}>تعذّر: {f}</li>)}
            </ul>
          )}
        </div>
      )}
    </Card>
  );
}

function LibraryManager() {
  const { t } = useTranslation();
  const qc = useQueryClient();
  const [params, setParams] = useSearchParams();
  const folderParam = params.get("folder");
  const folder = isFolder(folderParam) ? folderParam : "QuranRecitation";
  const current = libraryFolders.find((f) => f.id === folder)!;
  const list = useQuery({ queryKey: ["admin-library"], queryFn: () => api.get<AudioTrackAdmin[]>("/api/v1/admin/library/tracks") });
  const [error, setError] = useState<string | null>(null);
  const refresh = () => { void qc.invalidateQueries({ queryKey: ["admin-library"] }); void qc.invalidateQueries({ queryKey: ["library"] }); };
  const toggle = useMutation({
    mutationFn: (tr: AudioTrackAdmin) => api.post(`/api/v1/admin/library/tracks/${tr.id}/${tr.isPublished ? "unpublish" : "publish"}`),
    onSuccess: refresh,
    onError: (err) => setError(err instanceof ApiError ? err.friendly : "تعذّر التنفيذ."),
  });
  const openFolder = (id: AudioCategory) => { setParams({ folder: id }, { replace: true }); setError(null); };

  if (list.error) return <StaffError error={list.error} />;
  const all = list.data ?? [];
  const tracks = all.filter((tr) => tr.category === folder);
  return (
    <div>
      <PageHeader title="إدارة مكتبة الرقية" subtitle="كل مقطع يُحفظ مسودة أولاً ولا يظهر للمستخدمين قبل نشره. كل وصف يمر على فلتر الادعاءات عند الإنشاء وقبل النشر." />
      <StarterPackCard onProgress={refresh} />
      <div className="mb-5 grid gap-2 sm:grid-cols-3" role="tablist" aria-label="المجلدات">
        {libraryFolders.map((f) => {
          const items = all.filter((tr) => tr.category === f.id);
          const drafts = items.filter((tr) => !tr.isPublished).length;
          return (
            <button
              key={f.id}
              role="tab"
              aria-selected={folder === f.id}
              onClick={() => openFolder(f.id)}
              className={cx("rounded-xl border p-4 text-start", folder === f.id ? "border-primary bg-surface-2" : "border-border bg-surface hover:border-primary/50")}
            >
              <p className="font-bold">📁 {f.label}</p>
              <p className="mt-1 text-sm text-muted">{items.length - drafts} منشور · {drafts} مسودة</p>
            </button>
          );
        })}
      </div>
      <div className="grid gap-4 lg:grid-cols-[3fr_2fr]">
        <div>
          <h2 className="font-bold">محتوى «{current.label}»</h2>
          {error && <div className="mt-2"><Banner tone="danger">{error}</Banner></div>}
          {list.isLoading ? <Loading /> : !tracks.length ? (
            <div className="mt-3"><EmptyState title="المجلد فارغ">أضف أول مقطع من النموذج المجاور.</EmptyState></div>
          ) : (
            <ul className="mt-3 grid gap-2">
              {tracks.map((tr) => (
                <li key={tr.id}>
                  <Card>
                    <div className="flex flex-wrap items-center justify-between gap-2">
                      <div>
                        <p className="font-bold">{tr.title}</p>
                        <p className="text-sm text-muted">
                          {tr.sourceLabel} · {t(`audioCategory.${tr.category}`)}
                          {tr.sourceUrl && <> · <a href={tr.sourceUrl} target="_blank" rel="noopener noreferrer" className="text-primary underline">المصدر</a></>}
                        </p>
                      </div>
                      <div className="flex gap-2">
                        <Badge tone={tr.isPublished ? "success" : "warning"}>{tr.isPublished ? "منشور" : "مسودة — غير ظاهر للمستخدمين"}</Badge>
                        <Button variant="secondary" busy={toggle.isPending && toggle.variables?.id === tr.id} onClick={() => toggle.mutate(tr)}>{tr.isPublished ? "سحب" : "نشر"}</Button>
                      </div>
                    </div>
                    <div className="mt-3"><TrackMedia track={tr} preview={!tr.isPublished} /></div>
                  </Card>
                </li>
              ))}
            </ul>
          )}
        </div>
        <LibraryAddPanel folder={folder} folderLabel={current.label} sourceHint={current.sourceHint} onAdded={refresh} />
      </div>
    </div>
  );
}

// ── الأدوار (SystemAdmin) — لا خيار لمنح SystemAdmin إطلاقاً (10 §10.9) ─────────
const assignable: Role[] = ["Coordinator", "ContentManager", "PrivacySecurityOfficer"];

export function UsersAdminPage() {
  const { t } = useTranslation();
  const qc = useQueryClient();
  const [search, setSearch] = useState("");
  const [q, setQ] = useState("");
  const [role, setRole] = useState<Role>("Coordinator");
  const [error, setError] = useState<string | null>(null);
  const users = useQuery({ queryKey: ["admin-users", q], queryFn: () => api.get<UserPage>(`/api/v1/admin/users?search=${encodeURIComponent(q)}`) });
  const refresh = () => qc.invalidateQueries({ queryKey: ["admin-users"] });
  const assign = useMutation({
    mutationFn: (userId: string) => api.post(`/api/v1/admin/users/${userId}/roles`, { role }),
    onSuccess: refresh,
    onError: (err) => setError(err instanceof ApiError ? err.friendly : "تعذّر المنح."),
  });
  const revoke = useMutation({
    mutationFn: ({ userId, r }: { userId: string; r: Role }) => api.del(`/api/v1/admin/users/${userId}/roles/${r}`),
    onSuccess: refresh,
  });
  if (users.error) return <StaffError error={users.error} />;
  return (
    <div>
      <PageHeader title="إدارة الأدوار" subtitle="منح الأدوار الإدارية يفرض التحقق الثنائي فوراً ويبطل جلسات المستخدم. SystemAdmin لا يُمنح من الواجهة." />
      <form className="mb-4 flex flex-wrap gap-2" role="search" onSubmit={(e) => { e.preventDefault(); setQ(search.trim()); }}>
        <Input aria-label="بحث" placeholder="بحث بالبريد أو الاسم أو الهاتف" value={search} onChange={(e) => setSearch(e.target.value)} className="max-w-sm" />
        <Button type="submit" variant="secondary">بحث</Button>
        <Select aria-label="الدور المراد منحه" value={role} onChange={(e) => setRole(e.target.value as Role)} className="w-auto">
          {assignable.map((r) => <option key={r} value={r}>{t(`role.${r}`)}</option>)}
        </Select>
      </form>
      {error && <Banner tone="danger">{error}</Banner>}
      {users.isLoading ? <Loading /> : (
        <ul className="grid gap-2">
          {(users.data?.items ?? []).map((u) => (
            <li key={u.id}>
              <Card className="flex flex-wrap items-center justify-between gap-2">
                <div>
                  <p className="font-bold">{u.displayName}</p>
                  <p className="text-sm text-muted" dir="ltr">{u.email ?? u.phoneNumber}</p>
                  <div className="mt-2 flex flex-wrap gap-1">
                    {u.roles.map((r) => (
                      <span key={r} className="inline-flex items-center gap-1">
                        <Badge tone={r === "SystemAdmin" ? "danger" : "primary"}>{t(`role.${r}`)}</Badge>
                        {assignable.includes(r) && <button className="text-xs text-muted underline" onClick={() => revoke.mutate({ userId: u.id, r })}>سحب</button>}
                      </span>
                    ))}
                  </div>
                </div>
                {!u.roles.includes(role) && <Button variant="secondary" busy={assign.isPending && assign.variables === u.id} onClick={() => assign.mutate(u.id)}>منح «{t(`role.${role}`)}»</Button>}
              </Card>
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}
