import { expect, type APIRequestContext, type Page } from "@playwright/test";

export const API = process.env.SANAD_API_URL ?? "http://localhost:5080";
export const DEMO_PASSWORD = "Demo-Pass-123";

/** دخول بالبريد عبر الواجهة الحقيقية (شاشة المصباح)، مع رمز التحقق الثنائي إن طُلب. */
export async function loginViaUi(page: Page, email: string, password = DEMO_PASSWORD) {
  await page.goto("/staff/login");
  await page.getByLabel("البريد الإلكتروني").fill(email);
  await page.getByLabel("كلمة المرور").fill(password);
  await page.getByRole("button", { name: "دخول", exact: true }).click();
  await expect(page).toHaveURL(/\/(today|onboarding)/);
}

export async function apiLogin(request: APIRequestContext, email: string, password = DEMO_PASSWORD) {
  const res = await request.post(`${API}/api/v1/auth/login/email`, { data: { email, password } });
  expect(res.ok()).toBeTruthy();
  const body = await res.json();
  return body.accessToken as string;
}
