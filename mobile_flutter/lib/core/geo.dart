import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

/*
  موقع الجهاز التقريبي لمواقيت الصلاة فقط: يُقرأ بطلب المستخدم، ويُحسب على الجهاز، ولا يُرسل لأي خادم.
*/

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
