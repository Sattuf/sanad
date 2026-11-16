import { test } from "@playwright/test";
import { loginViaUi } from "./helpers";

// لقطات مراجعة بصرية (ليست اختبارات مقارنة بكسلية) — تُحفظ في test-results/screens
const shot = (name: string, project: string) => ({ path: `test-results/screens/${project}-${name}.png`, fullPage: true });

test("لقطات الشاشات الرئيسية", async ({ page }, info) => {
  const p = info.project.name;
  await page.emulateMedia({ colorScheme: "dark" });
  await page.goto("/login");
  await page.waitForTimeout(800);
  await page.screenshot(shot("login-dark", p));

  await page.emulateMedia({ colorScheme: "light" });
  await page.goto("/");
  await page.waitForTimeout(600);
  await page.screenshot(shot("home-light", p));

  await page.goto("/sakina");
  await page.waitForTimeout(600);
  await page.screenshot(shot("sakina", p));

  await page.goto("/ruqyah");
  await page.waitForTimeout(600);
  await page.screenshot(shot("ruqyah-hub", p));
  await page.goto("/wird/ruqyah-quran");
  await page.waitForTimeout(600);
  await page.screenshot(shot("wird", p));
  await page.goto("/today");
  await page.getByRole("button", { name: /^الإعدادات/ }).click();
  await page.waitForTimeout(300);
  await page.screenshot({ path: `test-results/screens/${p}-settings.png` });
  await page.keyboard.press("Escape");

  await page.goto("/ruqyah");
  // المساعد زر عائم على الشاشات العريضة، وصفّ في ورقة الإعدادات على الجوال
  const assistantFab = page.getByTestId("assistant-fab");
  if (await assistantFab.isVisible()) {
    await assistantFab.click();
  } else {
    await page.getByRole("button", { name: /^الإعدادات/ }).click();
    await page.getByRole("button", { name: /^المساعد/ }).click();
  }
  await page.getByRole("button", { name: "الرقية الشرعية كاملة" }).click();
  await page.screenshot({ path: `test-results/screens/${p}-assistant.png` });


  await loginViaUi(page, "beneficiary@sanad.local");
  await page.goto("/library");
  await page.waitForLoadState("networkidle");
  await page.screenshot(shot("library", p));
});
