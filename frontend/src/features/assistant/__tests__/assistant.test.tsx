import { act, fireEvent, screen, waitFor } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import { ASSISTANT } from "@sanad/shared/content/companion/assistant";
import { fakeServer, renderRoute, signIn, signOutLocally } from "../../../test/harness";
import { AssistantButton } from "../Assistant";
import { useAssistant } from "../../../stores/assistant";

afterEach(() => {
  signOutLocally();
  vi.unstubAllGlobals();
  useAssistant.getState().setOpen(false);
});

const open = () => fireEvent.click(screen.getByRole("button", { name: /المساعد/ }));

describe("المساعد", () => {
  it("يفتح المحادثة، واقتراح يعطي رابطاً يفتح الصفحة ويغلق اللوحة", () => {
    renderRoute("/ruqyah", "/ruqyah", <AssistantButton />);
    open();
    expect(screen.getByText(ASSISTANT.greeting)).toBeTruthy();

    fireEvent.click(screen.getByRole("button", { name: "برنامج رقية" }));
    fireEvent.click(screen.getByRole("link", { name: /برامج الرقية/ }));
    expect(screen.getByTestId("location").textContent).toBe("/programs");
    expect(screen.queryByRole("dialog")).toBeNull();
  });

  it("الكتابة والإرسال، ورسالة السلامة قبل أي نتيجة", () => {
    renderRoute("/ruqyah", "/ruqyah", <AssistantButton />);
    open();
    const input = screen.getByLabelText("ما الذي تبحث عنه؟");
    fireEvent.change(input, { target: { value: "أفكر في الانتحار" } });
    fireEvent.click(screen.getByRole("button", { name: "إرسال" }));
    expect(screen.getByRole("alert").textContent).toContain(ASSISTANT.crisisReply);
    expect(screen.getByRole("link", { name: /ضيق مفاجئ/ }).getAttribute("href")).toBe("/sakina?for=distress");
  });

  it("للداخل: مقاطع المكتبة بأسمائها", async () => {
    signIn();
    const api = fakeServer({
      "GET /api/v1/me": { id: "u1", displayName: "سالم", roles: ["Beneficiary"] },
      "GET /api/v1/library": [{ id: "t1", title: "دعاء الكرب", sourceLabel: "حصن المسلم", category: "Dua", durationSeconds: 60 }],
    });
    renderRoute("/today", "/today", <AssistantButton />);
    open();
    const input = screen.getByLabelText("ما الذي تبحث عنه؟");
    await waitFor(() => expect(api.to("GET /api/v1/library")).toHaveLength(1));
    await act(async () => {}); // يصل ردّ المكتبة
    fireEvent.change(input, { target: { value: "دعاء الكرب" } });
    fireEvent.click(screen.getByRole("button", { name: "إرسال" }));
    expect(screen.getByRole("link", { name: /استمع — حصن المسلم/ }).getAttribute("href")).toBe(`/library?${new URLSearchParams({ q: "دعاء الكرب" })}`);
  });
});
