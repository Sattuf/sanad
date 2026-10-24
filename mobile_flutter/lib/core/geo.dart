import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

/*
  اقتراح «مدينتي» من موقع الجهاز (ADR-0025) — نظير packages/shared/src/lib/geo.ts بالقاعدة والحدّ نفسيهما.
  الموقع تقريبي، ويُقرأ بطلب المستخدم فقط، ويُقارن بالقائمة على الجهاز — لا يُرسل لأي خادم.
*/

/// أبعد من هذا لا نقترح شيئاً: المستخدم غالباً خارج المدن المدرجة.
const nearestCityMaxKm = 150.0;

typedef CityPoint = ({String name, double? latitude, double? longitude});

/// المسافة على سطح الأرض بالكيلومتر (Haversine).
double distanceKm(double lat1, double lng1, double lat2, double lng2) {
  double rad(double d) => d * pi / 180;
  final dLat = rad(lat2 - lat1);
  final dLng = rad(lng2 - lng1);
  final a = pow(sin(dLat / 2), 2) + cos(rad(lat1)) * cos(rad(lat2)) * pow(sin(dLng / 2), 2);
  return 6371 * 2 * asin(min(1.0, sqrt(a)));
}

/// أقرب مدينة لها إحداثيات، أو null إن كانت كلها أبعد من [nearestCityMaxKm].
CityPoint? nearestCity(double lat, double lng, List<CityPoint> cities) {
  CityPoint? best;
  var bestKm = double.infinity;
  for (final c in cities) {
    if (c.latitude == null || c.longitude == null) continue;
    final km = distanceKm(lat, lng, c.latitude!, c.longitude!);
    if (km < bestKm) {
      best = c;
      bestKm = km;
    }
  }
  return bestKm <= nearestCityMaxKm ? best : null;
}

/// موقع الجهاز التقريبي بإذن المستخدم، أو null إن رفض أو تعذّر. يُستبدل في الاختبارات.
final deviceLocationProvider = Provider<Future<({double lat, double lng})?> Function()>((ref) => () async {
      try {
        if (!await Geolocator.isLocationServiceEnabled()) return null;
        var permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) return null;
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.low, timeLimit: Duration(seconds: 15)),
        );
        return (lat: pos.latitude, lng: pos.longitude);
      } catch (_) {
        return null;
      }
    });
