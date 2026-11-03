import 'dart:math';

/*
  مواقيت الصلاة على الجهاز — حساب فلكي بلا شبكة ولا مكتبة خارجية.
  الخوارزمية المعروفة (موضع الشمس، ومعادلة الزمن، والميل) كما في PrayTimes.org،
  بزوايا الفجر والعشاء للطرق المعتمدة. المدخل إحداثيات تقريبية تبقى على الجهاز (ADR-0025).
*/

enum Prayer { fajr, dhuhr, asr, maghrib, isha }

const prayerNames = {
  Prayer.fajr: 'الفجر',
  Prayer.dhuhr: 'الظهر',
  Prayer.asr: 'العصر',
  Prayer.maghrib: 'المغرب',
  Prayer.isha: 'العشاء',
};

/// طريقة الحساب: زاوية الفجر، والعشاء بزاوية أو بدقائق بعد المغرب.
class PrayerMethod {
  const PrayerMethod(this.id, this.label, this.fajrAngle, {this.ishaAngle, this.ishaMinutes});
  final String id;
  final String label;
  final double fajrAngle;
  final double? ishaAngle;
  final int? ishaMinutes;
}

const prayerMethods = [
  PrayerMethod('umm-al-qura', 'أم القرى (مكة المكرمة)', 18.5, ishaMinutes: 90),
  PrayerMethod('mwl', 'رابطة العالم الإسلامي', 18, ishaAngle: 17),
  PrayerMethod('egypt', 'الهيئة المصرية العامة للمساحة', 19.5, ishaAngle: 17.5),
  PrayerMethod('karachi', 'جامعة العلوم الإسلامية بكراتشي', 18, ishaAngle: 18),
  PrayerMethod('isna', 'الجمعية الإسلامية لأمريكا الشمالية', 15, ishaAngle: 15),
];

PrayerMethod prayerMethodById(String? id) => prayerMethods.firstWhere((m) => m.id == id, orElse: () => prayerMethods.first);

/// مواقيت يوم واحد بتوقيت UTC، والشروق للعرض فقط. قيمة null حين لا يتحقق الوقت فلكياً (خطوط العرض العالية).
class DayTimes {
  const DayTimes(this.times, this.sunrise);
  final Map<Prayer, DateTime?> times;
  final DateTime? sunrise;
}

double _rad(double d) => d * pi / 180;
double _deg(double r) => r * 180 / pi;
double _fix(double a, double b) {
  final r = a - b * (a / b).floorToDouble();
  return r < 0 ? r + b : r;
}

/// ميل الشمس ومعادلة الزمن (بالساعات) ليوم جولياني.
({double decl, double eqt}) _sun(double jd) {
  final d = jd - 2451545.0;
  final g = _fix(357.529 + 0.98560028 * d, 360);
  final q = _fix(280.459 + 0.98564736 * d, 360);
  final l = _fix(q + 1.915 * sin(_rad(g)) + 0.020 * sin(_rad(2 * g)), 360);
  final e = 23.439 - 0.00000036 * d;
  final ra = _fix(_deg(atan2(cos(_rad(e)) * sin(_rad(l)), cos(_rad(l)))) / 15, 24);
  return (decl: _deg(asin(sin(_rad(e)) * sin(_rad(l)))), eqt: q / 15 - ra);
}

double _julian(int y, int m, int d) {
  if (m <= 2) {
    y -= 1;
    m += 12;
  }
  final a = (y / 100).floor();
  final b = 2 - a + (a / 4).floor();
  return (365.25 * (y + 4716)).floor() + (30.6001 * (m + 1)).floor() + d + b - 1524.5;
}

/// مواقيت [date] (اليوم التقويمي فقط) عند [lat]/[lng] بطريقة [method]، والعصر بالمذهب الجمهوري (ظل المثل).
DayTimes prayerTimes(DateTime date, double lat, double lng, PrayerMethod method) {
  final jd = _julian(date.year, date.month, date.day) - lng / (15 * 24);

  double midDay(double t) => _fix(12 - _sun(jd + t).eqt, 24);

  // الساعة (بالتوقيت الشمسي عند خط الطول صفر) التي تكون فيها الشمس تحت الأفق بـ[angle] درجة
  double? angleTime(double angle, double t, {required bool beforeNoon}) {
    final decl = _sun(jd + t).decl;
    final c = (-sin(_rad(angle)) - sin(_rad(decl)) * sin(_rad(lat))) / (cos(_rad(decl)) * cos(_rad(lat)));
    if (c < -1 || c > 1) return null;
    final h = _deg(acos(c)) / 15;
    return midDay(t) + (beforeNoon ? -h : h);
  }

  double? asrTime(double t) {
    final decl = _sun(jd + t).decl;
    final angle = -_deg(atan(1 / (1 + tan(_rad((lat - decl).abs())))));
    return angleTime(angle, t, beforeNoon: false);
  }

  final fajr = angleTime(method.fajrAngle, 5 / 24, beforeNoon: true);
  final sunrise = angleTime(0.833, 6 / 24, beforeNoon: true);
  final dhuhr = midDay(12 / 24);
  final asr = asrTime(13 / 24);
  final maghrib = angleTime(0.833, 18 / 24, beforeNoon: false);
  final isha = method.ishaMinutes != null
      ? (maghrib == null ? null : maghrib + method.ishaMinutes! / 60)
      : angleTime(method.ishaAngle!, 18 / 24, beforeNoon: false);

  // من التوقيت الشمسي إلى UTC، مقرّباً للدقيقة التالية كما تفعل التقاويم
  final base = DateTime.utc(date.year, date.month, date.day);
  DateTime? at(double? hours) {
    if (hours == null || hours.isNaN) return null;
    final minutes = ((hours - lng / 15) * 60).ceil();
    return base.add(Duration(minutes: minutes));
  }

  return DayTimes({
    Prayer.fajr: at(fajr),
    Prayer.dhuhr: at(dhuhr + 1 / 60), // دقيقة بعد الزوال احتياطاً
    Prayer.asr: at(asr),
    Prayer.maghrib: at(maghrib),
    Prayer.isha: at(isha),
  }, at(sunrise));
}

/// الصلاة القادمة بعد [now] (اليوم أو فجر الغد).
({Prayer prayer, DateTime at})? nextPrayer(DateTime now, double lat, double lng, PrayerMethod method) {
  for (final day in [now, now.add(const Duration(days: 1))]) {
    final times = prayerTimes(DateTime(day.year, day.month, day.day), lat, lng, method).times;
    for (final p in Prayer.values) {
      final at = times[p];
      if (at != null && at.isAfter(now.toUtc())) return (prayer: p, at: at);
    }
  }
  return null;
}
