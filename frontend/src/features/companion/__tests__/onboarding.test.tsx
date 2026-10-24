import { fireEvent, render, screen } from "@testing-library/react";
import { MemoryRouter, Route, Routes } from "react-router-dom";
import { beforeEach, describe, expect, it } from "vitest";
import { TodayPage } from "../ProgramPages";

function renderToday() {
  return render(
    <MemoryRouter initialEntries={["/today"]}>
      <Routes>
        <Route path="/today" element={<TodayPage />} />
        <Route path="/directory" element={<p>صفحة الدليل</p>} />
      </Routes>
    </MemoryRouter>,
  );
}

describe("سؤال البداية", () => {
  beforeEach(() => localStorage.clear());

  it("يسأل عن النيّة عند أول فتح، والاختيار يقود لبابه ويُحفظ فلا يتكرر", () => {
    renderToday();
    expect(screen.getByText("ماذا تريد الآن؟")).toBeTruthy();
    fireEvent.click(screen.getByText("أبحث عن شيخ موثوق"));
    expect(screen.getByText("صفحة الدليل")).toBeTruthy();
    expect(JSON.parse(localStorage.getItem("sanad.onboarding.v1")!)).toBe("sheikh");
  });

  it("«أتصفّح أولاً» يعرض البداية المعتادة، ولا يعود السؤال", () => {
    const { unmount } = renderToday();
    fireEvent.click(screen.getByText("أتصفّح أولاً"));
    expect(screen.getByText("ابدأ رحلتك بخطوة صغيرة")).toBeTruthy();
    unmount();
    renderToday();
    expect(screen.queryByText("ماذا تريد الآن؟")).toBeNull();
  });
});
