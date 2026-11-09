import { act, fireEvent, screen, waitFor } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import { PACED_DHIKR } from "@sanad/shared/content/companion/sakina";
import { fakeServer, renderRoute, signIn, signOutLocally, type FakeRequest } from "../../../test/harness";
import { SakinaPage } from "../SakinaPage";
import { DHIKR_TALLIES_KEY, useDhikrTallies, wipeDhikrTallies } from "../dhikrTally";

afterEach(() => {
  signOutLocally();
  wipeDhikrTallies();
  vi.unstubAllGlobals();
  vi.useRealTimers();
});

const circle = () => screen.getByRole("button", { name: /اضغط مع كل مرة/ });

describe("عدّاد الذكر عبر حياة التطبيق", () => {
  it("لكل ذكر مجموعه على الجهاز، ويُصفَّر بعد تأكيد", () => {
    renderRoute("/sakina", "/sakina", <SakinaPage />);
    const first = PACED_DHIKR[0];
    expect(first.id).toBe("istighfar");
    for (let i = 0; i < 3; i++) fireEvent.click(circle());
    expect(screen.getByText(/قلتَ «أستغفر الله» في سند/).textContent).toContain("٣");
    expect(screen.getByText(/على هذا الجهاز/)).toBeTruthy();
    expect(JSON.parse(localStorage.getItem(DHIKR_TALLIES_KEY)!).totals).toEqual({ istighfar: 3 });

    // ذكر آخر بمجموعه المستقل
    fireEvent.click(screen.getByRole("button", { name: PACED_DHIKR[1].text }));
    expect(screen.getByText(/قلتَ «لا إله إلا الله» في سند/).textContent).toContain("٠");
    expect(screen.queryByRole("button", { name: "تصفير" })).toBeNull();

    fireEvent.click(screen.getByRole("button", { name: first.text }));
    fireEvent.click(screen.getByRole("button", { name: "تصفير" }));
    fireEvent.click(screen.getByRole("button", { name: "إلغاء" }));
    expect(screen.getByText(/قلتَ «أستغفر الله» في سند/).textContent).toContain("٣");
    fireEvent.click(screen.getByRole("button", { name: "تصفير" }));
    fireEvent.click(screen.getByRole("button", { name: "صفّر" }));
    expect(screen.getByText(/قلتَ «أستغفر الله» في سند/).textContent).toContain("٠");
  });

  it("مع الحساب: ضغطات الجهاز تُرسل زيادات في طلب واحد، والتصفير يصل الحساب", async () => {
    const api = fakeServer({
      "GET /api/v1/me/dhikr": { totals: { istighfar: 1000 }, resetAt: {} },
      "POST /api/v1/me/dhikr": (r: FakeRequest) => ({ totals: { istighfar: 1000 + (r.body as { increments: { istighfar: number } }).increments.istighfar }, resetAt: {} }),
      "DELETE /api/v1/me/dhikr/istighfar": { totals: { istighfar: 0 }, resetAt: { istighfar: "2026-11-09T10:00:00Z" } },
    });
    signIn();
    renderRoute("/sakina", "/sakina", <SakinaPage />);
    await waitFor(() => expect(screen.getByText(/قلتَ «أستغفر الله» في سند/).textContent).toContain("١٠٠٠"));
    expect(screen.getByText(/محفوظ في حسابك/)).toBeTruthy();

    vi.useFakeTimers();
    fireEvent.click(circle());
    fireEvent.click(circle());
    expect(api.to("POST /api/v1/me/dhikr")).toHaveLength(0);
    await act(async () => {
      await vi.advanceTimersByTimeAsync(2500);
    });
    vi.useRealTimers();
    await waitFor(() => expect(api.to("POST /api/v1/me/dhikr")).toHaveLength(1));
    expect(api.to("POST /api/v1/me/dhikr")[0].body).toEqual({ increments: { istighfar: 2 } });
    await waitFor(() => expect(screen.getByText(/قلتَ «أستغفر الله» في سند/).textContent).toContain("١٠٠٢"));
    expect(useDhikrTallies.getState().pending).toEqual({});

    fireEvent.click(screen.getByRole("button", { name: "تصفير" }));
    fireEvent.click(screen.getByRole("button", { name: "صفّر" }));
    await waitFor(() => expect(api.to("DELETE /api/v1/me/dhikr/istighfar")).toHaveLength(1));
    await waitFor(() => expect(screen.getByText(/قلتَ «أستغفر الله» في سند/).textContent).toContain("٠"));
  });
});
