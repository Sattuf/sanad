import 'package:flutter/material.dart';

import '../content/ruqyah.dart' show SceneTheme;
import '../theme/palette.dart';
import '../theme/theme.dart';

/*
  لبنات تصميم v2 المشتركة: العنوان بخط أميري، رأس الرجوع، الشرائح، الزر الذهبي، وبطاقة المشهد المصوّرة.
*/

/// صورة المشهد؛ المخطوطة بلا صورة فتأخذ صورة القنديل.
String sceneAsset(SceneTheme theme) => 'assets/scenes/${theme == SceneTheme.manuscript ? 'lantern' : theme.name}.jpg';

/// عنوان الصفحة الكبير (أميري ٣٨) وسطره الشارح.
class DisplayTitle extends StatelessWidget {
  const DisplayTitle(this.title, {super.key, this.sub, this.size = 38});
  final String title;
  final String? sub;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: TextStyle(fontFamily: kNaskh, fontSize: size, height: 1.3, fontWeight: FontWeight.w700, color: p.ink),
          ),
        ),
        if (sub != null) Text(sub!, style: TextStyle(fontSize: 14, height: 1.7, color: p.muted)),
      ],
    );
  }
}

/// عنوان قسم صغير («حين تحتاج»، «كل الأوراد»…).
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: context.p.ink2),
      ),
    ),
  );
}

/// زر دائري (رجوع، إعدادات، إغلاق).
class RoundButton extends StatelessWidget {
  const RoundButton({super.key, required this.icon, required this.tooltip, required this.onPressed, this.bg, this.fg, this.size = 48});
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final Color? bg;
  final Color? fg;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: bg ?? p.sand,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: Semantics(
            container: true,
            button: true,
            label: tooltip,
            excludeSemantics: true,
            child: SizedBox.square(
              dimension: size,
              child: Icon(icon, size: 22, color: fg ?? p.ink),
            ),
          ),
        ),
      ),
    );
  }
}

/// رأس الشاشات الفرعية: زر رجوع دائري واسم الشاشة.
class BackHeader extends StatelessWidget {
  const BackHeader({super.key, required this.title, required this.onBack, this.trailing});
  final String title;
  final VoidCallback onBack;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      RoundButton(icon: Icons.arrow_forward_rounded, tooltip: 'رجوع', onPressed: onBack),
      const SizedBox(width: 10),
      Expanded(
        child: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
      ),
      ?trailing,
    ],
  );
}

/// شريحة اختيار: محبّرة حين تُختار، محدّدة بخط رفيع حين لا.
class PillChip extends StatelessWidget {
  const PillChip({super.key, required this.label, required this.selected, required this.onTap, this.onDark = false});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// على خلفية مشهد داكنة (اختيار «من سترقي؟»)
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final (bg, fg, border) = onDark
        ? (
            selected ? p.gold : Colors.white.withValues(alpha: 0.08),
            selected ? p.onGold : const Color(0xFFF4EFE4),
            selected ? p.gold : Colors.white.withValues(alpha: 0.3),
          )
        : (selected ? p.ink : Colors.transparent, selected ? p.paper : p.ink2, selected ? p.ink : p.line);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: bg,
        shape: StadiumBorder(side: BorderSide(color: border)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              // بعرض النص لا بعرض السطر
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Text(label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: fg)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// صف شرائح يمرّر أفقياً.
class ChipRow extends StatelessWidget {
  const ChipRow({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (final (i, c) in children.indexed)
          Padding(
            padding: EdgeInsetsDirectional.only(end: i == children.length - 1 ? 0 : 8),
            child: c,
          ),
      ],
    ),
  );
}

/// الزر الذهبي الرئيس فوق المشاهد.
class GoldButton extends StatelessWidget {
  const GoldButton({super.key, required this.label, required this.icon, required this.onPressed, this.expand = false});
  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return FilledButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 22),
      label: Text(label),
      style: FilledButton.styleFrom(
        backgroundColor: p.gold,
        foregroundColor: p.onGold,
        minimumSize: Size(expand ? double.infinity : 44, 52),
        padding: const EdgeInsets.symmetric(horizontal: 22),
        textStyle: const TextStyle(fontFamily: kSans, fontSize: 16, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// بطاقة مشهد مصوّرة بتدرّج داكن من الأسفل — بطاقة «الآن» و«ابدأ من هنا».
class PhotoCard extends StatelessWidget {
  const PhotoCard({
    super.key,
    required this.image,
    required this.child,
    this.opacity = 0.85,
    this.minHeight = 0,
    this.padding = const EdgeInsets.fromLTRB(24, 26, 24, 24),
  });
  final String image;
  final Widget child;
  final double opacity;
  final double minHeight;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return ClipRRect(
      borderRadius: BorderRadius.circular(32),
      child: Container(
        color: p.night,
        constraints: BoxConstraints(minHeight: minHeight),
        child: Stack(
          children: [
            Positioned.fill(
              child: Opacity(
                opacity: opacity,
                child: Image.asset(image, fit: BoxFit.cover, excludeFromSemantics: true, errorBuilder: (_, _, _) => const SizedBox.shrink()),
              ),
            ),
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x0D08141A), Color(0x8C08141A), Color(0xEB08141A)],
                    stops: [0, 0.45, 1],
                  ),
                ),
              ),
            ),
            Padding(
              padding: padding,
              child: DefaultTextStyle.merge(
                style: const TextStyle(color: Color(0xFFF4EFE4)),
                child: child,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// بطاقة ورقية فاتحة تحمل قائمة صفوف.
class PaperList extends StatelessWidget {
  const PaperList({super.key, required this.children, this.radius = 28});
  final List<Widget> children;
  final double radius;

  @override
  Widget build(BuildContext context) => Material(
    color: context.p.card,
    borderRadius: BorderRadius.circular(radius),
    child: Padding(
      padding: const EdgeInsets.all(6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    ),
  );
}

/// بطاقة باب ملوّنة: أيقونة في الأعلى، عنوان وسطر في الأسفل.
class DoorTile extends StatelessWidget {
  const DoorTile({
    super.key,
    required this.icon,
    required this.title,
    required this.sub,
    required this.onTap,
    required this.bg,
    required this.fg,
    required this.accent,
    this.gradient,
    this.minHeight = 150,
    this.radius = 28,
  });
  final IconData icon;
  final String title;
  final String sub;
  final VoidCallback onTap;
  final Color bg;
  final Color fg;
  final Color accent;
  final Gradient? gradient;
  final double minHeight;
  final double radius;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(color: bg, gradient: gradient, borderRadius: BorderRadius.circular(radius)),
        child: InkWell(
          borderRadius: BorderRadius.circular(radius),
          onTap: onTap,
          child: Container(
            constraints: BoxConstraints(minHeight: minHeight),
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Icon(icon, size: 30, color: accent),
                SizedBox(height: minHeight > 120 ? 40 : 18),
                Text(
                  title,
                  style: TextStyle(fontSize: minHeight > 120 ? 18 : 15, fontWeight: FontWeight.w700, color: fg),
                ),
                Text(sub, style: TextStyle(fontSize: 12, color: accent)),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
