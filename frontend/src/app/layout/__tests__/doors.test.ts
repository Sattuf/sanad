import { describe, expect, it } from "vitest";
import { DOOR_ORDER, doorOf } from "../doors";

describe("الأبواب (تصميم v2 كالتطبيق)", () => {
  it("كل صفحة تنتمي لبابها، والروابط القديمة كما هي", () => {
    expect(doorOf("/today")).toBe("today");
    expect(doorOf("/plan")).toBe("today");
    expect(doorOf("/journal")).toBe("today");
    expect(doorOf("/sakina")).toBe("today");
    expect(doorOf("/ruqyah")).toBe("ruqyah");
    expect(doorOf("/ruqyah/sleep")).toBe("ruqyah");
    expect(doorOf("/ruqyah/guide/treatment")).toBe("ruqyah");
    expect(doorOf("/self-ruqyah")).toBe("ruqyah");
    expect(doorOf("/programs")).toBe("ruqyah");
    expect(doorOf("/programs/daily-ruqyah-30")).toBe("ruqyah");
    expect(doorOf("/awareness")).toBe("ruqyah");
    expect(doorOf("/awareness/quiz")).toBe("ruqyah");
    expect(doorOf("/library")).toBe("listen");
    expect(doorOf("/favorites")).toBe("listen");
    // لا باب للدليل ولا للحجز بعد حذف «شيخ موثوق» (ADR-0027)
    for (const gone of ["/directory", "/providers/p1", "/book/p1", "/bookings/b1"]) expect(doorOf(gone)).toBeNull();
  });

  it("الأبواب: اليوم، الرقية، استمع", () => {
    expect(DOOR_ORDER).toEqual(["today", "ruqyah", "listen"]);
  });

  it("الصفحات العامة خارج الأبواب", () => {
    expect(doorOf("/")).toBeNull();
    expect(doorOf("/account")).toBeNull();
    expect(doorOf("/bookingsx")).toBeNull();
  });
});
