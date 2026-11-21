import 'package:integration_test/integration_test_driver.dart';

/// مشغّل `flutter drive` لاختبارات المحاكي: لا يحتاج تيار المقارنة الذهبية الذي يتعثّر مع `--no-dds`.
Future<void> main() => integrationDriver();
