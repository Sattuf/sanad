import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// أبواب الشريط السفلي: يُنتقل إليها (go) فلا تُفتح نسخة من الشريط فوق نفسه.
const _shellRoots = ['/today', '/ruqyah', '/programs', '/awareness', '/library'];

bool isShellPath(String to) {
  final path = Uri.parse(to).path;
  return _shellRoots.any((r) => path == r || path.startsWith('$r/'));
}

/// يفتح مساراً داخلياً: أبواب الشريط بالانتقال، وما سواها شاشة فوق الحالية يُرجع منها.
void openRoute(BuildContext context, String to) => isShellPath(to) ? context.go(to) : context.push(to);
