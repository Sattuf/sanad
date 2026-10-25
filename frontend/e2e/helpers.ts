import { createHmac } from "node:crypto";
import { expect, type APIRequestContext, type Page } from "@playwright/test";

export const API = process.env.SANAD_API_URL ?? "http://localhost:5080";
export const DEMO_PASSWORD = "Demo-Pass-123";

/**
 * الشيخ التجريبي مختص، والتحقق الثنائي إلزامي له (ADR-0025). بذور التطوير تعدّ له مفتاحاً ثابتاً من هذا النص
 * (DevDataSeeder.DemoSheikhTotpSeed)، فنحسب منه رمز TOTP هنا كما يفعل تطبيق المصادقة.
 */
const DEMO_SHEIKH_TOTP_SEED = "sanad-dev-sheikh-totp";

/** رمز TOTP بست خانات (RFC 6238، SHA-1، 30 ثانية) — المفتاح هو بايتات النص نفسها. */
export function totp(seed = DEMO_SHEIKH_TOTP_SEED, at = Date.now()): string {
  const counter = Buffer.alloc(8);
  counter.writeBigUInt64BE(BigInt(Math.floor(at / 1000 / 30)));
  const h = createHmac("sha1", Buffer.from(seed, "ascii")).update(counter).digest();
  const o = h[h.length - 1] & 0xf;
  return String((h.readUInt32BE(o) & 0x7fffffff) % 1_000_000).padStart(6, "0");
}

/** دخول بالبريد عبر الواجهة الحقيقية (شاشة المصباح)، مع رمز التحقق الثنائي إن طُلب. */
export async function loginViaUi(page: Page, email: string, password = DEMO_PASSWORD) {
  await page.goto("/staff/login");
  await page.getByLabel("البريد الإلكتروني").fill(email);
  await page.getByLabel("كلمة المرور").fill(password);
  await page.getByRole("button", { name: "دخول", exact: true }).click();
  const signedIn = /\/(dashboard|onboarding)/;
  const code = page.getByLabel("الرمز", { exact: true });
  // إما يدخل مباشرة (مستفيد)، أو تظهر خطوة رمز التحقق الثنائي (مختص)
  const next = await Promise.race([
    page.waitForURL(signedIn).then(() => "in" as const),
    code.waitFor({ state: "visible" }).then(() => "code" as const),
  ]);
  if (next === "code") {
    await code.fill(totp());
    await page.getByRole("button", { name: "دخول", exact: true }).click();
  }
  await expect(page).toHaveURL(signedIn);
}

export async function apiLogin(request: APIRequestContext, email: string, password = DEMO_PASSWORD) {
  const res = await request.post(`${API}/api/v1/auth/login/email`, { data: { email, password } });
  expect(res.ok()).toBeTruthy();
  let body = await res.json();
  if (body.stage === "RequiresTwoFactorCode") {
    const verify = await request.post(`${API}/api/v1/auth/login/2fa/verify`, { data: { ticket: body.ticket, code: totp() } });
    expect(verify.ok(), await verify.text()).toBeTruthy();
    body = await verify.json();
  }
  return body.accessToken as string;
}

/** حجز مقبول بين المستفيد التجريبي والشيخ التجريبي — عبر الـ API لتسريع التهيئة. */
export async function acceptedBookingWithSheikh(request: APIRequestContext) {
  const beneficiary = await apiLogin(request, "beneficiary@sanad.local");
  const sheikh = await apiLogin(request, "sheikh@sanad.local");
  const dir = await (await request.get(`${API}/api/v1/directory?practitionerType=ReligiousPractitioner`)).json();
  const providerId = dir.items[0].id as string;
  const provider = await (await request.get(`${API}/api/v1/providers/${providerId}`)).json();
  const slots = await (await request.get(`${API}/api/v1/providers/${providerId}/availability`, { headers: { Authorization: `Bearer ${beneficiary}` } })).json();
  const booking = await request.post(`${API}/api/v1/bookings`, {
    headers: { Authorization: `Bearer ${beneficiary}`, "Idempotency-Key": crypto.randomUUID() },
    data: { serviceOfferingId: provider.offerings[0].id, availabilitySlotId: slots[0].id, consentToSensitiveNoteProcessing: false },
  });
  expect(booking.ok()).toBeTruthy();
  const { id } = await booking.json();
  const accept = await request.post(`${API}/api/v1/bookings/${id}/accept`, { headers: { Authorization: `Bearer ${sheikh}` } });
  expect(accept.ok()).toBeTruthy();
  return id as string;
}
