import 'package:flutter_test/flutter_test.dart';
import 'package:sanad/core/geo.dart';

// نظير packages/shared/src/lib/__tests__/geo.test.ts بالأرقام نفسها.
void main() {
  const cities = <CityPoint>[
    (name: 'الرياض', latitude: 24.7136, longitude: 46.6753),
    (name: 'جدة', latitude: 21.4858, longitude: 39.1925),
    (name: 'بلا إحداثيات', latitude: null, longitude: null),
  ];

  test('المسافة بين الرياض وجدة نحو 850 كم', () {
    final km = distanceKm(24.7136, 46.6753, 21.4858, 39.1925);
    expect(km, greaterThan(800));
    expect(km, lessThan(900));
  });

  test('يقترح المدينة الأقرب، ويتجاهل ما لا إحداثيات له', () {
    expect(nearestCity(24.80, 46.70, cities)?.name, 'الرياض');
    expect(nearestCity(21.55, 39.17, cities)?.name, 'جدة');
  });

  test('لا يقترح شيئاً إن كان المستخدم بعيداً عن كل المدن', () {
    expect(nearestCity(30.04, 31.24, cities), isNull); // القاهرة
  });
}
