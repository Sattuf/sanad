import { useQuery } from "@tanstack/react-query";
import { motion, useReducedMotion } from "framer-motion";
import { useCallback, useEffect, useRef, useState, type ReactNode } from "react";
import { Link, useLocation, useNavigate, useSearchParams } from "react-router-dom";
import { API_BASE, ApiError, api } from "../../api/client";
import { useCompleteSignIn } from "../../api/hooks";
import type { AuthProviders, AuthResponse } from "@sanad/shared/api/types";
import { Banner, Button, Field, Input } from "../../components/ui";
import { SignInStages } from "./SignInStages";

/*
  الدخول على الويب بحساب جوجل فقط: زر واحد، بلا كلمات مرور ولا رموز هاتف ولا نماذج تسجيل.
  الحساب يُنشأ عند أول دخول بدور مستفيد (لا مستندات — البند 8).
  فريق العمل (حسابات إدارية بالبريد وتحقق ثنائي، ADR-0010) يدخل من /staff/login غير المربوط بأي واجهة عامة.
  تطبيقا الجوال وruqyah-app يحتفظان بطرقهما؛ نقاط الخادم لم تتغيّر.
*/

type RouteState = { from?: string; stage?: AuthResponse } | null;

/** مراحل ما بعد الدخول (تغيير كلمة مرور مؤقتة / تحقق ثنائي) — تصل من رد جوجل أيضاً لحسابات الفريق. */
function useSignInFlow() {
  const location = useLocation();
  const routeState = location.state as RouteState;
  const [stage, setStage] = useState<AuthResponse | null>(routeState?.stage ?? null);
  const complete = useCompleteSignIn();
  const navigate = useNavigate();
  const from = routeState?.from ?? "/dashboard";
  const onResult = async (res: AuthResponse) => {
    if (await complete(res)) navigate(res.isNewUser ? "/onboarding/consent" : from, { replace: true });
    else setStage(res);
  };
  return { stage, setStage, onResult, from };
}

/** غلاف شاشات الدخول: الشعار وحده على ورق الهوية، بلا أي نص (الويب مطابق للتطبيق). */
function AuthShell({ children }: { children: ReactNode }) {
  const reduce = useReducedMotion();
  return (
    <div className="flex min-h-dvh items-center justify-center bg-bg px-6 py-10">
      <motion.main
        initial={reduce ? false : { opacity: 0, y: 12 }}
        animate={{ opacity: 1, y: 0 }}
        transition={{ duration: 0.5, ease: "easeOut" }}
        className="flex w-full max-w-[22rem] flex-col items-center"
      >
        <Link to="/" aria-label="سند — الرئيسية">
          <img src="/icons/icon.svg" alt="سند" width={112} height={112} className="rounded-[28px] shadow-lg" />
        </Link>
        <div className="mt-12 w-full">{children}</div>
      </motion.main>
    </div>
  );
}

function GoogleMark() {
  return (
    <svg width="20" height="20" viewBox="0 0 48 48" aria-hidden>
      <path fill="var(--google-yellow)" d="M43.6 20.5H42V20H24v8h11.3C33.7 32.7 29.2 36 24 36c-6.6 0-12-5.4-12-12s5.4-12 12-12c3.1 0 5.8 1.2 7.9 3.1l5.7-5.7C34 6.1 29.3 4 24 4 12.9 4 4 12.9 4 24s8.9 20 20 20 20-8.9 20-20c0-1.3-.1-2.4-.4-3.5z" />
      <path fill="var(--google-red)" d="m6.3 14.7 6.6 4.8C14.7 15.1 19 12 24 12c3.1 0 5.8 1.2 7.9 3.1l5.7-5.7C34 6.1 29.3 4 24 4 16.3 4 9.7 8.3 6.3 14.7z" />
      <path fill="var(--google-green)" d="M24 44c5.2 0 9.9-2 13.4-5.2l-6.2-5.2C29.2 35.1 26.7 36 24 36c-5.2 0-9.6-3.3-11.3-8l-6.5 5C9.5 39.6 16.2 44 24 44z" />
      <path fill="var(--google-blue)" d="M43.6 20.5H42V20H24v8h11.3c-.8 2.2-2.2 4.2-4.1 5.6l6.2 5.2C37 39.2 44 34 44 24c0-1.3-.1-2.4-.4-3.5z" />
    </svg>
  );
}

/*
  زر جوجل بضغطة واحدة: Google Identity Services يعرض زراً باسم حساب جوجل المفتوح في المتصفح (وOne Tap)،
  وضغطة واحدة تعيد رمز هوية يتحقق منه الخادم في /google/native — بلا مغادرة الصفحة.
  حتى تجهز مكتبة جوجل (أو إن تعذّر تحميلها) يعمل الزر نفسه شكلاً بمسار التحويل المعتاد (/google/challenge).
*/
type Gis = {
  accounts: {
    id: {
      initialize: (o: Record<string, unknown>) => void;
      renderButton: (el: HTMLElement, o: Record<string, unknown>) => void;
      prompt: () => void;
    };
  };
};

let gisScript: Promise<Gis> | null = null;
function loadGis(): Promise<Gis> {
  gisScript ??= new Promise<Gis>((resolve, reject) => {
    const w = window as unknown as { google?: Gis };
    if (w.google?.accounts?.id) return resolve(w.google);
    const el = document.createElement("script");
    el.src = "https://accounts.google.com/gsi/client?hl=ar"; // لغة الزر من الرابط، لا من خيارات renderButton
    el.async = true;
    el.onload = () => (w.google?.accounts?.id ? resolve(w.google) : reject(new Error("gis")));
    el.onerror = () => reject(new Error("gis"));
    document.head.appendChild(el);
  }).catch((e) => {
    gisScript = null;
    throw e;
  });
  return gisScript;
}

function GoogleOneClick({ clientId, onResult, disabled }: { clientId: string | null; onResult: (r: AuthResponse) => Promise<void>; disabled: boolean }) {
  const slot = useRef<HTMLDivElement>(null);
  const [mode, setMode] = useState<"gis" | "redirect">("redirect");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    if (!clientId || disabled) return;
    let alive = true;
    loadGis()
      .then((g) => {
        if (!alive || !slot.current) return;
        g.accounts.id.initialize({
          client_id: clientId,
          ux_mode: "popup",
          context: "signin",
          auto_select: true,
          itp_support: true,
          use_fedcm_for_prompt: true,
          callback: async ({ credential }: { credential?: string }) => {
            if (!credential) return;
            setBusy(true);
            setError(null);
            try {
              await onResult(await api.post<AuthResponse>("/api/v1/auth/google/native", { idToken: credential }, { auth: false }));
            } catch (err) {
              setError(err instanceof ApiError ? err.friendly : "تعذّر الدخول بجوجل.");
            } finally {
              setBusy(false);
            }
          },
        });
        const width = Math.min(352, slot.current.clientWidth || 320);
        g.accounts.id.renderButton(slot.current, { type: "standard", theme: "outline", size: "large", shape: "pill", text: "continue_with", locale: "ar", width });
        g.accounts.id.prompt();
        setMode("gis");
      })
      .catch(() => alive && setMode("redirect"));
    return () => {
      alive = false;
    };
  }, [clientId, disabled, onResult]);

  return (
    <div className="flex flex-col items-center gap-4">
      {/* مكان زر جوجل: ظاهر دائماً حتى يقيس جوجل عرضه، وLTR لأن عناصره الداخلية تنزاح في RTL */}
      <div ref={slot} dir="ltr" className={busy ? "hidden" : "flex w-full justify-center empty:hidden"} />
      {(mode !== "gis" || busy) && (
        <button
          type="button"
          disabled={disabled || busy}
          onClick={() => {
            setBusy(true);
            window.location.href = `${API_BASE}/api/v1/auth/google/challenge`;
          }}
          aria-label="المتابعة باستخدام Google"
          className="flex min-h-12 w-full items-center justify-center gap-3 rounded-full border border-[var(--google-border)] bg-[var(--google-surface)] px-5 font-semibold text-[var(--google-text)] shadow-sm transition-shadow hover:shadow-md disabled:opacity-60"
        >
          {busy ? <span className="h-5 w-5 animate-spin rounded-full border-2 border-[var(--google-text)] border-t-transparent" aria-hidden /> : <GoogleMark />}
          <span>Google</span>
        </button>
      )}
      {error && <p role="alert" className="text-sm text-danger">{error}</p>}
    </div>
  );
}

export function LoginScreen() {
  const { stage, setStage, onResult } = useSignInFlow();
  const [params] = useSearchParams();
  const providers = useQuery({ queryKey: ["auth-providers"], queryFn: () => api.get<AuthProviders>("/api/v1/auth/providers", { auth: false }) });
  const googleOff = providers.data ? !providers.data.google : false;
  const handle = useCallback((r: AuthResponse) => onResult(r), [onResult]);

  if (stage)
    return (
      <AuthShell>
        <SignInStages result={stage} onResult={onResult} onRestart={() => setStage(null)} />
      </AuthShell>
    );

  return (
    <AuthShell>
      <h1 className="sr-only">الدخول إلى سند</h1>
      {providers.isLoading ? (
        <div className="h-12" aria-hidden />
      ) : (
        <GoogleOneClick clientId={providers.data?.googleClientId ?? null} onResult={handle} disabled={googleOff} />
      )}
      {(params.get("error") === "google" || googleOff) && (
        <p role="alert" className="mt-4 text-center text-sm text-muted">
          {googleOff ? "الدخول بجوجل غير مُفعّل في هذه البيئة." : "تعذّر إكمال الدخول بجوجل. حاول مجدداً."}
        </p>
      )}
      {import.meta.env.DEV && (
        <p className="mt-10 text-center text-xs">
          <Link to="/staff/login" className="text-muted underline">دخول بحسابات العرض (التطوير فقط)</Link>
        </p>
      )}
    </AuthShell>
  );
}

/** دخول فريق العمل بالبريد وكلمة المرور ثم التحقق الثنائي (ADR-0010) — صفحة غير مربوطة بالواجهة العامة. */
export function StaffLoginScreen() {
  const { stage, setStage, onResult } = useSignInFlow();
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  if (stage)
    return (
      <AuthShell>
        <SignInStages result={stage} onResult={onResult} onRestart={() => setStage(null)} />
      </AuthShell>
    );

  const submit = async (e: React.FormEvent) => {
    e.preventDefault();
    setBusy(true);
    setError(null);
    try {
      await onResult(await api.post<AuthResponse>("/api/v1/auth/login/email", { email, password }, { auth: false }));
    } catch (err) {
      setError(err instanceof ApiError ? err.friendly : "تعذّر الدخول.");
    } finally {
      setBusy(false);
    }
  };

  return (
    <AuthShell>
      <h1 className="text-center text-2xl font-bold">دخول فريق العمل</h1>
      <p className="mt-2 text-center text-sm text-muted">للحسابات الإدارية فقط، ويتبعه التحقق الثنائي.</p>
      <form onSubmit={submit} className="mt-6 grid gap-4" noValidate>
        <Field label="البريد الإلكتروني" htmlFor="email">
          <Input id="email" type="email" autoComplete="username" dir="ltr" value={email} onChange={(e) => setEmail(e.target.value)} required />
        </Field>
        <Field label="كلمة المرور" htmlFor="password">
          <Input id="password" type="password" autoComplete="current-password" dir="ltr" value={password} onChange={(e) => setPassword(e.target.value)} required />
        </Field>
        {error && <Banner tone="danger" role="alert">{error}</Banner>}
        <Button type="submit" busy={busy}>
          دخول
        </Button>
      </form>
      <p className="mt-5 text-center text-sm">
        <Link to="/login" className="text-muted underline">الدخول بحساب جوجل</Link>
      </p>
    </AuthShell>
  );
}
