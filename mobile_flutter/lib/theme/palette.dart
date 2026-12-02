import 'package:flutter/material.dart';

part 'palette.g.dart';

/*
  ألوان «سند 2» — من تصميم v2 (ورق دافئ، حبر، طين، ذهب الفجر).
  القيم مولَّدة من frontend/src/styles/index.css (--p-*) في palette.g.dart — الويب والتطبيق من مصدر واحد.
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

  static const light = _palLight;

  static const dark = _palDark;

  @override
  Pal copyWith() => this;

  @override
  Pal lerp(Pal? other, double t) => t < 0.5 ? this : (other ?? this);
}

extension PalX on BuildContext {
  Pal get p => Theme.of(this).extension<Pal>()!;
}
