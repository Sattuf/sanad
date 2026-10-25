import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// «شيخ موثوق» (الدليل والحجز) مخفيّ مؤقتاً من الواجهة: لا باب في الشريط ولا روابط إليه.
/// مساراته باقية فتعمل الروابط القديمة، وإعادته بتغيير هذه القيمة وإرجاع الباب إلى router.dart.
const directoryVisible = false;

/// أبواب الشريط السفلي: يُنتقل إليها (go) فلا تُفتح نسخة من الشريط فوق نفسه.
const _shellRoots = ['/today', '/sakina', '/programs', '/ruqyah', '/awareness', '/account'];

bool isShellPath(String to) {
  final path = Uri.parse(to).path;
  return _shellRoots.any((r) => path == r || path.startsWith('$r/'));
}

/// يفتح مساراً داخلياً: أبواب الشريط بالانتقال، وما سواها شاشة فوق الحالية يُرجع منها.
void openRoute(BuildContext context, String to) => isShellPath(to) ? context.go(to) : context.push(to);
