import { fireEvent, screen, waitFor } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { collections } from "@sanad/shared/content/ruqyah";
import { fakeServer, renderRoute, signIn, signOutLocally } from "../../../test/harness";
import { LibraryPage } from "../../library/LibraryPages";
import { localDay } from "../progress";
import { RuqyahHome } from "../RuqyahHome";
import { LegacyCollectionRedirect, WirdPage } from "../WirdPage";

beforeEach(() => {
  localStorage.clear();
  fakeServer({ "GET /api/v1/ruqyah/duas": [] });
});
afterEach(() => {
  signOutLocally();
  vi.unstubAllGlobals();
});

describe("باب «الرقية» (تصميم v2)", () => {
  it("«من سترقي اليوم؟» يبدأ الجلسة بالحال المختارة", () => {
    renderRoute("/ruqyah", "/ruqyah", <RuqyahHome />);
    fireEvent.click(screen.getByRole("button", { name: "طفلي" }));
    expect(screen.getByRole("button", { name: "طفلي" })).toHaveAttribute("aria-pressed", "true");
    fireEvent.click(screen.getByRole("button", { name: "ابدأ الجلسة" }));
    expect(screen.getByTestId("location").textContent).toBe("/self-ruqyah?mode=child");
  });

  it("كل الأوراد في قائمة واحدة، وكلٌّ يفتح الورد بالعدّاد", () => {
    renderRoute("/ruqyah", "/ruqyah", <RuqyahHome />);
    const list = screen.getByRole("heading", { name: "كل الأوراد" }).parentElement!;
    for (const c of collections) expect(list).toHaveTextContent(c.title);
    expect(screen.getByRole("link", { name: new RegExp(collections[0].title) })).toHaveAttribute(
      "href",
      `/wird/${collections[0].id}?from=${encodeURIComponent("الأوراد")}`,
    );
  });
});

describe("الورد بالعدّاد", () => {
  const sleep = collections.find((c) => c.id === "sleep")!;

  it("ذكر واحد في الشاشة، والعدّ يحفظ التقدّم ويتقدّم وحده حين يكتمل", () => {
    renderRoute("/wird/sleep", "/wird/:collectionId", <WirdPage />);
    expect(screen.getByRole("heading", { level: 2 })).toHaveTextContent(sleep.items[0].title);
    const repeat = sleep.items[0].repeat ?? 1;
    for (let k = 0; k < repeat; k++) fireEvent.click(screen.getByRole("button", { name: /^عدّ:/ }));
    expect(JSON.parse(localStorage.getItem(`sanad.ruqyah.progress.sleep.${localDay()}`)!)["0"]).toBe(repeat);
    expect(screen.getByRole("heading", { level: 2 })).toHaveTextContent(sleep.items[1].title);
  });

  it("ورد أُتمّ اليوم يُفتح على «تقبّل الله»، ومنه يُعاد من أوله", () => {
    localStorage.setItem(
      `sanad.ruqyah.progress.sleep.${localDay()}`,
      JSON.stringify(Object.fromEntries(sleep.items.map((it, i) => [String(i), it.repeat ?? 1]))),
    );
    renderRoute("/wird/sleep", "/wird/:collectionId", <WirdPage />);
    expect(screen.getByText("تقبّل الله")).toBeInTheDocument();
    fireEvent.click(screen.getByRole("button", { name: "أعد الورد من أوله" }));
    expect(screen.getByRole("heading", { level: 2 })).toHaveTextContent(sleep.items[0].title);
  });

  it("الروابط القديمة /ruqyah/:id تذهب إلى /wird/:id", () => {
    renderRoute("/ruqyah/sleep", "/ruqyah/:collectionId", <LegacyCollectionRedirect />);
    expect(screen.getByTestId("location").textContent).toBe("/wird/sleep");
  });
});

describe("«استمع» (تصميم v2)", () => {
  it("المفضلة شريحة بجانب الأقسام، وبلا حساب تطلب الدخول", async () => {
    const api = fakeServer({ "GET /api/v1/library": [] });
    renderRoute("/library", "/library", <LibraryPage />);
    await waitFor(() => expect(api.to("GET /api/v1/library")).toHaveLength(1));
    fireEvent.click(screen.getByRole("button", { name: "المفضلة" }));
    expect(screen.getByTestId("location").textContent).toBe("/login");
  });

  it("المفضلة بعد الدخول تعرض قائمتك", async () => {
    signIn();
    const track = { id: "t1", title: "دعاء الكرب", sourceLabel: "مشاري العفاسي", description: null, category: "Dua", durationSeconds: 125, audioUrl: "/a.mp3", mediaKind: "StoredAudio", youTubeVideoId: null, sourceUrl: null };
    fakeServer({ "GET /api/v1/library": [], "GET /api/v1/me/favorites": [track], "GET /api/v1/me": { id: "u1", displayName: "سالم", roles: [] } });
    renderRoute("/library?category=favorites", "/library", <LibraryPage />);
    expect(await screen.findByText("دعاء الكرب")).toBeInTheDocument();
    expect(screen.getByRole("button", { name: "إزالة من المفضلة" })).toHaveAttribute("aria-pressed", "true");
  });
});
