import { describe, expect, it } from "vitest";
import { DOOR_ORDER, doorOf, linkVisible } from "../doors";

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
    expect(doorOf("/directory")).toBe("directory");
    expect(doorOf("/providers/p1")).toBe("directory");
    expect(doorOf("/book/p1")).toBe("directory");
    expect(doorOf("/bookings/b1")).toBe("directory");
  });

  it("الأبواب: اليوم، الرقية، استمع — والدليل مخفيّ وروابطه معه", () => {
    expect(DOOR_ORDER).toEqual(["today", "ruqyah", "listen"]);
    expect(linkVisible("/directory")).toBe(false);
    expect(linkVisible("/directory?track=DawahGuidance")).toBe(false);
    expect(linkVisible("/directoryx")).toBe(true);
    expect(linkVisible("/self-ruqyah")).toBe(true);
  });

  it("الصفحات العامة خارج الأبواب", () => {
    expect(doorOf("/")).toBeNull();
    expect(doorOf("/account")).toBeNull();
    expect(doorOf("/bookingsx")).toBeNull();
  });
});
