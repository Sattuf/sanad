import { describe, expect, it } from "vitest";
import { distanceKm, nearestCity } from "../geo";

const cities = [
  { name: "الرياض", latitude: 24.7136, longitude: 46.6753 },
  { name: "جدة", latitude: 21.4858, longitude: 39.1925 },
  { name: "بلا إحداثيات", latitude: null, longitude: null },
];

describe("أقرب مدينة على الجهاز", () => {
  it("المسافة بين الرياض وجدة نحو 850 كم", () => {
    expect(distanceKm(24.7136, 46.6753, 21.4858, 39.1925)).toBeGreaterThan(800);
    expect(distanceKm(24.7136, 46.6753, 21.4858, 39.1925)).toBeLessThan(900);
  });

  it("يقترح المدينة الأقرب، ويتجاهل ما لا إحداثيات له", () => {
    expect(nearestCity(24.80, 46.70, cities)?.name).toBe("الرياض");
    expect(nearestCity(21.55, 39.17, cities)?.name).toBe("جدة");
  });

  it("لا يقترح شيئاً إن كان المستخدم بعيداً عن كل المدن", () => {
    expect(nearestCity(30.04, 31.24, cities)).toBeNull(); // القاهرة
  });
});
