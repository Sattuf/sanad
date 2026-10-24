import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useState } from "react";
import { useTranslation } from "react-i18next";
import { ApiError, api } from "../../api/client";
import type { AdministrativeVerificationMethod, CreatedProviderInvitation, ProviderInvitation } from "@sanad/shared/api/types";
import { Badge, Banner, Button, Card, EmptyState, ErrorState, Field, Input, Loading, PageHeader, Select, Textarea } from "../../components/ui";
import { formatDateTime } from "@sanad/shared/lib/format";

/*
  دعوات الشيوخ بتحقق إداري مباشر (ADR-0025): تحقق من الشيخ بنفسك أولاً، ثم أنشئ الدعوة وأرسل له الرمز.
  الرمز يظهر مرة واحدة فقط هنا؛ الخادم لا يحفظه إلا بالـ Hash.
*/

const METHODS: AdministrativeVerificationMethod[] = ["InPersonInterview", "PhoneInterview", "PersonalEndorsement"];

export function ProviderInvitationsPage() {
  const { t } = useTranslation();
  const qc = useQueryClient();
  const list = useQuery({ queryKey: ["provider-invitations"], queryFn: () => api.get<ProviderInvitation[]>("/api/v1/admin/provider-invitations") });
  const empty = { displayName: "", declaredTitle: "راقٍ شرعي", method: "InPersonInterview" as AdministrativeVerificationMethod, verificationNote: "" };
  const [form, setForm] = useState(empty);
  const [created, setCreated] = useState<CreatedProviderInvitation | null>(null);
  const [copied, setCopied] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const refresh = () => qc.invalidateQueries({ queryKey: ["provider-invitations"] });
  const onError = (err: unknown) => setError(err instanceof ApiError ? err.friendly : "تعذّر التنفيذ.");

  const create = useMutation({
    mutationFn: () => api.post<CreatedProviderInvitation>("/api/v1/admin/provider-invitations", form),
    onSuccess: (r) => { setCreated(r); setCopied(false); setForm(empty); void refresh(); },
    onError,
  });
  const revoke = useMutation({
    mutationFn: (id: string) => api.post(`/api/v1/admin/provider-invitations/${id}/revoke`),
    onSuccess: refresh,
    onError,
  });

  if (list.error) {
    if (list.error instanceof ApiError && list.error.code === "mfa_required")
      return <Banner tone="warning" title="يتطلب تحققاً ثنائياً">سجّل الخروج ثم ادخل مجدداً لإكمال إعداد التحقق الثنائي.</Banner>;
    return <ErrorState error={list.error} />;
  }
  const link = created ? `${location.origin}/provider-invite?code=${created.code}` : "";

  return (
    <div className="grid gap-4 lg:grid-cols-[3fr_2fr]">
      <div>
        <PageHeader
          title="دعوات الشيوخ"
          subtitle="لشيخ تحققتَ منه بنفسك دون مستند. يقبل الدعوة من حسابه، ثم يفعّل التحقق الثنائي ويوافق على الميثاق قبل أن يُنشر."
        />
        {error && <Banner tone="danger">{error}</Banner>}
        {list.isLoading ? <Loading /> : !list.data?.length ? <EmptyState title="لا دعوات بعد" /> : (
          <ul className="mt-3 grid gap-2">
            {list.data.map((i) => {
              const status = i.isExpired ? "Expired" : i.status;
              return (
                <li key={i.id}>
                  <Card>
                    <div className="flex flex-wrap items-start justify-between gap-2">
                      <div>
                        <p className="font-bold">{i.displayName}</p>
                        <p className="text-sm text-muted">{i.declaredTitle} · {t(`verificationMethod.${i.method}`)}</p>
                        <p className="mt-1 text-sm leading-7">{i.verificationNote}</p>
                        <p className="num text-xs text-muted">
                          أُنشئت {formatDateTime(i.createdAtUtc)} · {i.acceptedAtUtc ? `قُبلت ${formatDateTime(i.acceptedAtUtc)}` : `تنتهي ${formatDateTime(i.expiresAtUtc)}`}
                        </p>
                      </div>
                      <div className="flex items-center gap-2">
                        <Badge tone={status === "Accepted" ? "success" : status === "Pending" ? "lamp" : "neutral"}>{t(`invitationStatus.${status}`)}</Badge>
                        {status === "Pending" && (
                          <Button variant="ghost" busy={revoke.isPending} onClick={() => window.confirm("إلغاء هذه الدعوة؟") && revoke.mutate(i.id)}>إلغاء</Button>
                        )}
                      </div>
                    </div>
                  </Card>
                </li>
              );
            })}
          </ul>
        )}
      </div>

      <div className="grid content-start gap-4">
        {created && (
          <Card className="border-primary">
            <h2 className="font-bold">أرسل هذا للشيخ — لن يظهر مرة أخرى</h2>
            <p className="mt-2 text-sm text-muted">ينشئ حسابه في سند، ثم يفتح الرابط أو يكتب الرمز في «حسابي». الدعوة صالحة ١٤ يوماً.</p>
            <p className="num mt-3 rounded-xl bg-surface-2 px-4 py-3 text-center text-2xl font-bold tracking-widest" dir="ltr">{created.code}</p>
            <p className="mt-2 break-all text-xs text-muted" dir="ltr">{link}</p>
            <Button
              variant="secondary"
              className="mt-3"
              onClick={async () => {
                try {
                  await navigator.clipboard.writeText(link);
                  setCopied(true);
                } catch {
                  setCopied(false);
                }
              }}
            >
              {copied ? "نُسخ الرابط ✓" : "انسخ الرابط"}
            </Button>
          </Card>
        )}
        <Card>
          <h2 className="font-bold">دعوة شيخ جديد</h2>
          <form className="mt-3 grid gap-3" onSubmit={(e) => { e.preventDefault(); setError(null); create.mutate(); }}>
            <Field label="الاسم الظاهر" htmlFor="ivn"><Input id="ivn" value={form.displayName} onChange={(e) => setForm({ ...form, displayName: e.target.value })} maxLength={150} /></Field>
            <Field label="اللقب" htmlFor="ivt"><Input id="ivt" value={form.declaredTitle} onChange={(e) => setForm({ ...form, declaredTitle: e.target.value })} maxLength={200} /></Field>
            <Field label="كيف تحققت منه؟" htmlFor="ivm">
              <Select id="ivm" value={form.method} onChange={(e) => setForm({ ...form, method: e.target.value as AdministrativeVerificationMethod })}>
                {METHODS.map((m) => <option key={m} value={m}>{t(`verificationMethod.${m}`)}</option>)}
              </Select>
            </Field>
            <Field label="ملاحظة التحقق" htmlFor="ivno" hint="للفريق فقط: من زكّاه، ومتى وأين قوبل. لا تظهر للشيخ ولا للعموم.">
              <Textarea id="ivno" value={form.verificationNote} onChange={(e) => setForm({ ...form, verificationNote: e.target.value })} maxLength={1000} />
            </Field>
            <div>
              <Button type="submit" busy={create.isPending} disabled={!form.displayName.trim() || !form.declaredTitle.trim() || !form.verificationNote.trim()}>
                أنشئ الدعوة
              </Button>
            </div>
          </form>
        </Card>
      </div>
    </div>
  );
}
