import { Card, PageHeader } from "../../components/ui";

const LEGAL_BASE = "https://sattuf.github.io/sanad";

function LegalPage({ title, summary, path }: { title: string; summary: string[]; path: string }) {
  return (
    <div className="mx-auto max-w-3xl">
      <PageHeader title={title} />
      <Card>
        <ul className="list-inside list-disc space-y-2 leading-8">
          {summary.map((s) => (
            <li key={s}>{s}</li>
          ))}
        </ul>
        <a className="mt-4 inline-block text-primary underline" href={`${LEGAL_BASE}${path}/`} target="_blank" rel="noopener noreferrer">
          النص الكامل
        </a>
      </Card>
    </div>
  );
}

export function TermsPage() {
  return (
    <LegalPage
      title="شروط الاستخدام"
      path="/terms"
      summary={[
        "سند مكتبة محتوى شرعي ورفيق للرقية والأذكار وطبقة حجز مع مختصين؛ لا يعد بأي نتيجة، والشفاء بيد الله وحده.",
        "لا يقدّم تشخيصاً ولا علاجاً طبياً، ولا يغني عن الطبيب.",
        "توثيق المختصين إداري، ولا يعني حكماً مهنياً أو شرعياً.",
        "سند مجاني بالكامل؛ لا اشتراكات ولا مدفوعات داخله.",
      ]}
    />
  );
}

export function PrivacyPage() {
  return (
    <LegalPage
      title="سياسة الخصوصية"
      path="/privacy"
      summary={[
        "لا إعلانات ولا متتبّعات، ولا نبيع بياناتك.",
        "مذكّرتك وتقدّمك على جهازك فقط؛ ملاحظتك للمختص ورسائلك محفوظة مشفّرة.",
        "كل اطلاع على ملاحظتك غير المختص يُسجَّل وتراه في حسابك.",
        "تحذف حسابك أو تصدّر بياناتك متى شئت من «حسابي».",
      ]}
    />
  );
}
