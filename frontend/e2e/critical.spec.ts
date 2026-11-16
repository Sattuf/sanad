import { expect, test } from "@playwright/test";
import { API, apiLogin, loginViaUi } from "./helpers";

// references/10-frontend-architecture.md §10.11 — الاختبارات الحرجة

test("4) صفحة المشاركة العامة تعمل من متصفح بلا أي جلسة وتشغّل المقطع", async ({ browser, request }) => {
  const token = await apiLogin(request, "beneficiary@sanad.local");
  const library = await (await request.get(`${API}/api/v1/library`, { headers: { Authorization: `Bearer ${token}` } })).json();
  const link = await (await request.post(`${API}/api/v1/library/tracks/${library[0].id}/share-link`, { headers: { Authorization: `Bearer ${token}` } })).json();

  const anonymous = await browser.newContext(); // بلا كوكي ولا تخزين سابق
  const page = await anonymous.newPage();
  await page.goto(link.publicPath);
  await expect(page.getByRole("heading", { level: 1 })).toHaveText(library[0].title);
  await expect(page.getByRole("link", { name: /حسابي|الإشعارات/ })).toHaveCount(0);
  await page.getByRole("button", { name: /تشغيل/ }).click();
  await expect(page.getByRole("button", { name: /إيقاف/ })).toBeVisible();
  await anonymous.close();
});

test("5) لا عنصر واجهة يتعلق باشتراك أو دفع في أي شاشة", async ({ page }) => {
  await loginViaUi(page, "beneficiary@sanad.local");
  // كلمات كاملة (مع حرف عطف/جر ملتصق) من النص المرئي بفواصل عناصره؛ textContent يلصق العناصر فتتكوّن كلمات وهمية
  // («وإرشاد» + «فعّالة» ← «…ادفع…»)
  const forbidden = /(?:^|[\s\p{P}])[وفبل]?(ادفع|الدفع|السعر|الأسعار|اشترك الآن|باقة)|\b(payment|subscribe|checkout)\b/iu;
  for (const path of ["/", "/today", "/library", "/account"]) {
    await page.goto(path);
    await page.waitForLoadState("networkidle");
    const text = await page.evaluate(() => document.body.innerText);
    expect(text, `المسار ${path}`).not.toMatch(forbidden);
  }
});


test("6) الجلسة: رمز الوصول في الذاكرة فقط، والخروج يبطل رمز التحديث على الخادم", async ({ page, request }) => {
  await loginViaUi(page, "beneficiary@sanad.local");
  const stored = await page.evaluate(() => ({
    local: JSON.stringify({ ...localStorage }),
    session: JSON.stringify({ ...sessionStorage }),
    cookies: document.cookie,
    refresh: sessionStorage.getItem("sanad.refresh"),
  }));
  // لا JWT (يبدأ بـ eyJ) ولا رمز تحديث في localStorage أو الكوكيز؛ رمز التحديث وحده في sessionStorage (ADR-0014)
  expect(stored.local).not.toMatch(/eyJ|refresh/i);
  expect(stored.cookies).not.toMatch(/eyJ|refresh/i);
  expect(stored.session).not.toMatch(/eyJ/);
  expect(stored.refresh).toBeTruthy();

  // زر الخروج في ورقة الإعدادات، وتُفتح من زر الحساب في الشريط العلوي
  await page.getByRole("button", { name: /^الإعدادات/ }).first().click();
  await page.getByRole("button", { name: "خروج", exact: true }).click();
  await expect.poll(() => page.evaluate(() => sessionStorage.getItem("sanad.refresh"))).toBeNull();
  const reuse = await request.post(`${API}/api/v1/auth/refresh`, { data: { refreshToken: stored.refresh } });
  expect([400, 401]).toContain(reuse.status());

  await page.goto("/account");
  await expect(page).toHaveURL(/\/login/);
});

test("8) الأبواب: اليوم، الرقية، استمع — والمساعد يدلّ على المحتوى بلا إرسال لأي جهة", async ({ page }) => {
  const outbound: string[] = [];
  page.on("request", (r) => {
    if (r.method() !== "GET") outbound.push(`${r.method()} ${r.url()}`);
  });
  await page.setViewportSize({ width: 1280, height: 800 });
  await page.goto("/ruqyah");
  const nav = page.getByRole("navigation", { name: "الأبواب" });
  await expect(nav.getByRole("link")).toHaveText(["اليوم", "الرقية", "استمع"]);

  await page.getByRole("button", { name: /المساعد/ }).click();
  const panel = page.getByRole("dialog", { name: "المساعد" });
  await panel.getByLabel("ما الذي تبحث عنه؟").fill("لا أستطيع النوم");
  await panel.getByRole("button", { name: "إرسال" }).click();
  await panel.getByRole("link", { name: /سكينة: لا أستطيع النوم/ }).click();
  await expect(page).toHaveURL(/\/sakina\?for=sleep$/);
  await expect(page.getByRole("button", { name: "لا أستطيع النوم" })).toHaveAttribute("aria-pressed", "true");
  expect(outbound).toEqual([]);

  // «شيخ موثوق» محذوف (ADR-0027): رابطه القديم يعود إلى «اليوم»
  await page.goto("/directory");
  await expect(page).toHaveURL(/\/today$/);
});

test("9) الورد بالعدّاد والإعدادات كالتطبيق (جوال)", async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  // الرابط القديم لمجموعة يفتح الورد بالعدّاد
  await page.goto("/ruqyah/sleep");
  await expect(page).toHaveURL(/\/wird\/sleep$/);
  const counter = page.getByRole("button", { name: /^عدّ:/ });
  const first = await page.getByRole("heading", { level: 2 }).textContent();
  // عدّ حتى يكتمل الذكر الأول فينتقل وحده إلى التالي
  for (let k = 0; k < 40 && (await page.getByRole("heading", { level: 2 }).textContent()) === first; k++) await counter.click();
  await expect(page.getByRole("heading", { level: 2 })).not.toHaveText(first!);

  // «من سترقي اليوم؟» تبدأ الجلسة بالحال المختارة
  await page.goto("/ruqyah");
  await page.getByRole("button", { name: "أحد أهلي" }).click();
  await page.getByRole("button", { name: "ابدأ الجلسة" }).click();
  await expect(page).toHaveURL(/\/self-ruqyah\?mode=family$/);

  // زر الحساب الدائري يفتح الإعدادات، والوضع المتحفّظ يُبدَّل منها
  await page.getByRole("button", { name: /^الإعدادات/ }).click();
  const sheet = page.getByRole("dialog", { name: "الإعدادات" });
  await expect(sheet.getByText("على هذا الجهاز فقط")).toBeVisible();
  await sheet.getByRole("switch", { name: /الوضع المتحفّظ/ }).click();
  await expect(page).toHaveTitle("ملاحظاتي");
  await sheet.getByRole("switch", { name: /الوضع المتحفّظ/ }).click();
  await page.keyboard.press("Escape");
  await expect(sheet).toHaveCount(0);
});
