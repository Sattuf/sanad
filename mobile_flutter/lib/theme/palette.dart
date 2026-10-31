import 'package:flutter/material.dart';

/*
  ألوان «سند ٢» — من تصميم v2 (ورق دافئ، حبر، طين، ذهب الفجر).
  الرموز المولَّدة (tokens.g.dart) تبقى للشاشات القديمة؛ الأبواب الثلاثة وما يتصل بها تأخذ ألوانها من هنا.
*/
class Pal extends ThemeExtension<Pal> {
  const Pal({
    required this.paper,
    required this.card,
    required this.sand,
    required this.ink,
    required this.ink2,
    required this.muted,
    required this.faint,
    required this.line,
    required this.clay,
    required this.clayDeep,
    required this.onClay,
    required this.peach,
    required this.peachInk,
    required this.gold,
    required this.onGold,
    required this.sage,
    required this.sageInk,
    required this.olive,
    required this.done,
    required this.track,
    required this.danger,
    required this.dangerBg,
    required this.night,
  });

  final Color paper;
  final Color card;
  final Color sand;
  final Color ink;
  final Color ink2;
  final Color muted;
  final Color faint;
  final Color line;
  final Color clay;
  final Color clayDeep;
  final Color onClay;
  final Color peach;
  final Color peachInk;
  final Color gold;
  final Color onGold;
  final Color sage;
  final Color sageInk;
  final Color olive;
  final Color done;
  final Color track;
  final Color danger;
  final Color dangerBg;

  /// خلفية بطاقات المشاهد قبل تحميل الصورة
  final Color night;

  static const light = Pal(
    paper: Color(0xFFF5EAD8),
    card: Color(0xFFF9F4ED),
    sand: Color(0xFFEBDDC5),
    ink: Color(0xFF201E1D),
    ink2: Color(0xFF474238),
    muted: Color(0xFF645C50),
    // أغمق قليلاً من التصميم (82796A) ليبلغ تباين 4.5 على الورق
    faint: Color(0xFF6E6557),
    line: Color(0x2E201E1D),
    // أغمق قليلاً من التصميم (B2622D) ليبلغ نصّ الأزرار تباين 4.5
    clay: Color(0xFF9E5324),
    clayDeep: Color(0xFFC67139),
    onClay: Color(0xFFFFF9F2),
    peach: Color(0xFFFFE1D0),
    peachInk: Color(0xFF8C491A),
    gold: Color(0xFFF2C675),
    onGold: Color(0xFF1D1A12),
    sage: Color(0xFFE1EECC),
    sageInk: Color(0xFF56633F),
    olive: Color(0xFF7A8A5E),
    done: Color(0xFF8FA073),
    track: Color(0xFFDCD3C4),
    danger: Color(0xFF7A1F1F),
    dangerBg: Color(0xFFFDEAEA),
    night: Color(0xFF0E1E24),
  );

  static const dark = Pal(
    paper: Color(0xFF171512),
    card: Color(0xFF221F1B),
    sand: Color(0xFF2E2A24),
    ink: Color(0xFFF2EADD),
    ink2: Color(0xFFD8CFC0),
    muted: Color(0xFFB4A996),
    faint: Color(0xFF8F8574),
    line: Color(0x33F2EADD),
    clay: Color(0xFFD98A55),
    clayDeep: Color(0xFFD98A55),
    onClay: Color(0xFF1D1208),
    peach: Color(0xFF3B2617),
    peachInk: Color(0xFFF0A877),
    gold: Color(0xFFF2C675),
    onGold: Color(0xFF1D1A12),
    sage: Color(0xFF27301D),
    sageInk: Color(0xFFB9CC98),
    olive: Color(0xFF8FA073),
    done: Color(0xFF8FA073),
    track: Color(0xFF3A352D),
    danger: Color(0xFFF2A3A3),
    dangerBg: Color(0xFF3A1A1A),
    night: Color(0xFF0E1E24),
  );

  @override
  Pal copyWith() => this;

  @override
  Pal lerp(Pal? other, double t) => t < 0.5 ? this : (other ?? this);
}

extension PalX on BuildContext {
  Pal get p => Theme.of(this).extension<Pal>()!;
}
