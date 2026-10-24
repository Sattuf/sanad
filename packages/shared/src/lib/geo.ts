/*
  اقتراح «مدينتي» من موقع الجهاز (ADR-0025): الحساب كله على الجهاز، ولا تُرسل الإحداثيات لأي خادم.
  نظيره في Dart: mobile_flutter/lib/core/geo.dart — بالقاعدة والحدّ نفسيهما.
*/

export interface CityPoint { name: string; latitude: number | null; longitude: number | null }

/** أبعد من هذا لا نقترح شيئاً: المستخدم غالباً خارج المدن المدرجة. */
export const NEAREST_CITY_MAX_KM = 150;

/** المسافة على سطح الأرض بالكيلومتر (Haversine). */
export function distanceKm(lat1: number, lng1: number, lat2: number, lng2: number): number {
  const rad = (d: number) => (d * Math.PI) / 180;
  const dLat = rad(lat2 - lat1);
  const dLng = rad(lng2 - lng1);
  const a = Math.sin(dLat / 2) ** 2 + Math.cos(rad(lat1)) * Math.cos(rad(lat2)) * Math.sin(dLng / 2) ** 2;
  return 6371 * 2 * Math.asin(Math.min(1, Math.sqrt(a)));
}

/** أقرب مدينة لها إحداثيات، أو null إن كانت كلها أبعد من [NEAREST_CITY_MAX_KM]. */
export function nearestCity<T extends CityPoint>(lat: number, lng: number, cities: readonly T[]): T | null {
  let best: { city: T; km: number } | null = null;
  for (const c of cities) {
    if (c.latitude == null || c.longitude == null) continue;
    const km = distanceKm(lat, lng, c.latitude, c.longitude);
    if (!best || km < best.km) best = { city: c, km };
  }
  return best && best.km <= NEAREST_CITY_MAX_KM ? best.city : null;
}
