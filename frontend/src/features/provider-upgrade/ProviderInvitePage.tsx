import { useMutation } from "@tanstack/react-query";
import { useState } from "react";
import { useNavigate, useSearchParams } from "react-router-dom";
import { ApiError, api } from "../../api/client";
import { useSignOut } from "../../api/hooks";
import { Banner, Button, Card, Field, Input, PageHeader } from "../../components/ui";

/**
 * قبول دعوة إدارية لشيخ (ADR-0025). بعد القبول يُمنح الدور وتُبطل الجلسة، فيدخل الشيخ مجدداً
 * ويُطلب منه إعداد التحقق الثنائي، ثم يكمل ملفه ويوافق على الميثاق في بوابة المختص.
 */
export function ProviderInvitePage() {
  const [params] = useSearchParams();
  const [code, setCode] = useState(params.get("code") ?? "");
  const [error, setError] = useState<string | null>(null);
  const signOut = useSignOut();
  const navigate = useNavigate();
  const accept = useMutation({
    mutationFn: () => api.post<{ providerProfileId: string }>("/api/v1/me/provider-invitation/accept", { code: code.trim() }),
    onError: (err) => setError(err instanceof ApiError ? err.friendly : "تعذّر قبول الدعوة."),
  });

  return (
    <div className="mx-auto max-w-xl">
      <PageHeader title="دعوة للانضمام شيخاً في سند" subtitle="أرسلت لك إدارة سند رمزاً بعد التحقق منك. اكتبه هنا لتفعيل ملفك." />
      {accept.isSuccess ? (
        <Card>
          <h2 className="font-bold">قُبلت الدعوة، بارك الله فيك</h2>
          <ol className="mt-3 grid list-decimal gap-1.5 ps-5 text-sm leading-7">
            <li>ادخل مجدداً، وفعّل التحقق الثنائي بتطبيق المصادقة — إلزامي لحسابات الشيوخ حمايةً لك ولمن يثق بك.</li>
            <li>أكمل ملفك في «بوابة المختص»: نطاق الرقية، والحدود، والمدينة.</li>
            <li>اقرأ ميثاق سند ووافق عليه، ثم انشر ملفك في الدليل.</li>
          </ol>
          <Button
            className="mt-4"
            onClick={async () => {
              await signOut().catch(() => undefined);
              navigate("/login", { state: { from: "/provider" } });
            }}
          >
            ادخل مجدداً
          </Button>
        </Card>
      ) : (
        <Card>
          <form className="grid gap-3" onSubmit={(e) => { e.preventDefault(); setError(null); accept.mutate(); }}>
            <Field label="رمز الدعوة" htmlFor="invc" hint="١٢ حرفاً ورقماً، كما وصلك.">
              <Input id="invc" dir="ltr" autoComplete="one-time-code" value={code} onChange={(e) => setCode(e.target.value)} maxLength={40} className="text-center text-lg tracking-widest" />
            </Field>
            {error && <Banner tone="danger" role="alert">{error}</Banner>}
            <div><Button type="submit" busy={accept.isPending} disabled={!code.trim()}>قبول الدعوة</Button></div>
          </form>
        </Card>
      )}
    </div>
  );
}
