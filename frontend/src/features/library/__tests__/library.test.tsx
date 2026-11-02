import { fireEvent, screen, waitFor } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { fakeServer, renderRoute, signIn, signOutLocally } from "../../../test/harness";
import { LibraryPage } from "../LibraryPages";

beforeEach(() => signIn());
afterEach(() => {
  signOutLocally();
  vi.unstubAllGlobals();
});

describe("المكتبة الصوتية", () => {
  it("تفتح بالقسم والبحث من الرابط (?category=&q=) — كما يفتحها المساعد", async () => {
    const api = fakeServer({ "GET /api/v1/library": [], "GET /api/v1/me/favorites": [] });
    renderRoute("/library?category=Dua&q=دعاء الكرب", "/library", <LibraryPage />);

    await waitFor(() => expect(api.to("GET /api/v1/library")).toHaveLength(1));
    const q = api.to("GET /api/v1/library")[0].query;
    expect(q.get("category")).toBe("Dua");
    expect(q.get("q")).toBe("دعاء الكرب");
    expect(screen.getByRole("button", { name: "أدعية" })).toHaveAttribute("aria-pressed", "true");
    expect(screen.getByLabelText("بحث في المكتبة")).toHaveValue("دعاء الكرب");

    // تغيير القسم يحدّث الرابط ويُبقي البحث
    fireEvent.click(screen.getByRole("button", { name: "الكل" }));
    expect(screen.getByTestId("location").textContent).toBe(`/library?${new URLSearchParams({ q: "دعاء الكرب" })}`);
  });

  it("قسم غير معروف يُهمل", async () => {
    const api = fakeServer({ "GET /api/v1/library": [], "GET /api/v1/me/favorites": [] });
    renderRoute("/library?category=Nope", "/library", <LibraryPage />);
    await waitFor(() => expect(api.to("GET /api/v1/library")).toHaveLength(1));
    expect(api.to("GET /api/v1/library")[0].query.get("category")).toBeNull();
    expect(screen.getByRole("button", { name: "الكل" })).toHaveAttribute("aria-pressed", "true");
  });
});
