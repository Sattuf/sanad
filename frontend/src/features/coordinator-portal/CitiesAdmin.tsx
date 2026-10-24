import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useState } from "react";
import { ApiError, api } from "../../api/client";
import type { CityAdmin } from "@sanad/shared/api/types";
import { Badge, Banner, Button, Card, ErrorState, Field, Input, Loading, PageHeader } from "../../components/ui";

/*
  قائمة المدن الثابتة (ADR-0025): منها يختار المختص مدينته، ويختار المستخدم «مدينتي».
  الإحداثيات مركز تقريبي — بها يقترح جهاز المستخدم أقرب مدينة، دون أن يُرسل موقعه.
*/
export function CitiesAdminPage() {
  const qc = useQueryClient();
  const list = useQuery({ queryKey: ["admin-cities"], queryFn: () => api.get<CityAdmin[]>("/api/v1/admin/cities") });
  const [form, setForm] = useState({ name: "", latitude: "", longitude: "" });
  const [error, setError] = useState<string | null>(null);
  const refresh = () => qc.invalidateQueries({ queryKey: ["admin-cities"] });
  const onError = (err: unknown) => setError(err instanceof ApiError ? err.friendly : "تعذّر الحفظ.");
  const num = (s: string) => (s.trim() ? Number(s) : null);

  const create = useMutation({
    mutationFn: () => api.post("/api/v1/admin/cities", { name: form.name.trim(), latitude: num(form.latitude), longitude: num(form.longitude) }),
    onSuccess: () => { setForm({ name: "", latitude: "", longitude: "" }); void refresh(); },
    onError,
  });
  const toggle = useMutation({
    mutationFn: (c: CityAdmin) => api.put(`/api/v1/admin/cities/${c.id}`, { ...c, isActive: !c.isActive }),
    onSuccess: refresh,
    onError,
  });

  if (list.isLoading) return <Loading />;
  if (list.error) {
    if (list.error instanceof ApiError && list.error.code === "mfa_required")
      return <Banner tone="warning" title="يتطلب تحققاً ثنائياً">سجّل الخروج ثم ادخل مجدداً لإكمال إعداد التحقق الثنائي.</Banner>;
    return <ErrorState error={list.error} />;
  }

  return (
    <div className="grid gap-4 lg:grid-cols-[3fr_2fr]">
      <div>
        <PageHeader title="المدن" subtitle="يختار الشيوخ مدينتهم من هذه القائمة فقط، ويختار المستخدم «مدينتي» منها. المعطّلة تختفي من الاختيار." />
        {error && <Banner tone="danger">{error}</Banner>}
        <ul className="mt-3 grid gap-2 sm:grid-cols-2">
          {(list.data ?? []).map((c) => (
            <li key={c.id}>
              <Card className="flex items-center justify-between gap-2">
                <div>
                  <p className="font-bold">{c.name}</p>
                  <p className="num text-xs text-muted" dir="ltr">{c.latitude != null ? `${c.latitude}, ${c.longitude}` : "بلا إحداثيات"}</p>
                </div>
                <div className="flex items-center gap-2">
                  <Badge tone={c.isActive ? "success" : "neutral"}>{c.isActive ? "مفعّلة" : "معطّلة"}</Badge>
                  <Button variant="ghost" busy={toggle.isPending} onClick={() => toggle.mutate(c)}>{c.isActive ? "تعطيل" : "تفعيل"}</Button>
                </div>
              </Card>
            </li>
          ))}
        </ul>
      </div>
      <Card className="content-start">
        <h2 className="font-bold">إضافة مدينة</h2>
        <form className="mt-3 grid gap-3" onSubmit={(e) => { e.preventDefault(); setError(null); create.mutate(); }}>
          <Field label="الاسم" htmlFor="cn"><Input id="cn" value={form.name} onChange={(e) => setForm({ ...form, name: e.target.value })} maxLength={100} /></Field>
          <div className="grid grid-cols-2 gap-3">
            <Field label="خط العرض" htmlFor="clat" hint="اختياري، مثل 24.71">
              <Input id="clat" dir="ltr" inputMode="decimal" value={form.latitude} onChange={(e) => setForm({ ...form, latitude: e.target.value })} />
            </Field>
            <Field label="خط الطول" htmlFor="clng" hint="مثل 46.67">
              <Input id="clng" dir="ltr" inputMode="decimal" value={form.longitude} onChange={(e) => setForm({ ...form, longitude: e.target.value })} />
            </Field>
          </div>
          <p className="text-xs text-muted">بلا إحداثيات تبقى المدينة في القائمة، لكن لا يقترحها الجهاز من الموقع.</p>
          <div><Button type="submit" busy={create.isPending} disabled={!form.name.trim()}>إضافة</Button></div>
        </form>
      </Card>
    </div>
  );
}
