import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/navigation.dart';
import '../../core/session.dart';
import '../../theme/theme.dart';
import '../companion/companion_store.dart';
import '../library/library_screens.dart' show libraryTracksProvider;
import 'assistant.dart';

/// يفتح المساعد في لوحة سفلية فوق الشاشة الحالية.
Future<void> showAssistant(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => const FractionallySizedBox(heightFactor: 0.85, child: AssistantSheet()),
    );

typedef _Message = ({bool fromUser, String text, List<AssistantLink> links, bool urgent});

class AssistantSheet extends ConsumerStatefulWidget {
  const AssistantSheet({super.key});

  @override
  ConsumerState<AssistantSheet> createState() => _AssistantSheetState();
}

class _AssistantSheetState extends ConsumerState<AssistantSheet> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  late final List<_Message> _messages = [(fromUser: false, text: ref.read(contentProvider).assistant.greeting, links: const [], urgent: false)];

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _send(String text) {
    final q = text.trim();
    if (q.isEmpty) return;
    // مقاطع المكتبة للداخلين فقط (تتطلب الحساب)؛ بدونها يدلّ المساعد على الاستماع عموماً
    final tracks = ref.read(signedInProvider) ? ref.read(libraryTracksProvider((category: '', q: ''))).value ?? const [] : const <Never>[];
    final reply = assistantAnswer(q, ref.read(contentProvider), tracks: tracks);
    setState(() {
      _messages
        ..add((fromUser: true, text: q, links: const [], urgent: false))
        ..add((fromUser: false, text: reply.text, links: reply.links, urgent: reply.urgent));
      _input.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    });
  }

  void _open(String to) {
    final router = GoRouter.of(context);
    Navigator.of(context).pop();
    isShellPath(to) ? router.go(to) : router.push(to);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    // يُجلب مبكراً فتكون المقاطع جاهزة عند أول سؤال
    if (ref.watch(signedInProvider)) ref.watch(libraryTracksProvider((category: '', q: '')));

    return Padding(
      // فوق لوحة المفاتيح إن ظهرت، وإلا فوق أزرار التنقل في النظام — لا الاثنان معاً
      padding: EdgeInsets.only(bottom: math.max(MediaQuery.viewInsetsOf(context).bottom, MediaQuery.viewPaddingOf(context).bottom)),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(
              children: [
                CircleAvatar(radius: 16, backgroundColor: t.sky, child: Icon(Icons.chat_bubble_outline_rounded, size: 17, color: t.skyStrong)),
                const SizedBox(width: 10),
                Semantics(header: true, child: const Text('المساعد', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              children: [
                for (final m in _messages) _Bubble(message: m, onOpen: _open),
                if (_messages.length == 1)
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final s in ref.read(contentProvider).assistant.suggestions)
                        ActionChip(key: ValueKey('assistant-suggestion-$s'), label: Text(s), onPressed: () => _send(s)),
                    ],
                  ),
              ],
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(border: Border(top: BorderSide(color: t.border))),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('assistant-input'),
                      controller: _input,
                      textInputAction: TextInputAction.send,
                      onSubmitted: _send,
                      decoration: const InputDecoration(hintText: 'اكتب ما تبحث عنه…'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    key: const ValueKey('assistant-send'),
                    onPressed: () => _send(_input.text),
                    tooltip: 'إرسال',
                    icon: const Icon(Icons.send_rounded, textDirection: TextDirection.rtl),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message, required this.onOpen});
  final _Message message;
  final void Function(String to) onOpen;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final user = message.fromUser;
    return Align(
      alignment: user ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        constraints: const BoxConstraints(maxWidth: 520),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: user ? t.primary : (message.urgent ? t.sky : t.surface),
          borderRadius: BorderRadius.circular(Radii.x2l),
          border: user ? null : Border.all(color: t.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(message.text, style: TextStyle(color: user ? t.primaryContrast : t.text, height: 1.7, fontWeight: message.urgent ? FontWeight.w600 : null)),
            for (final l in message.links)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Material(
                  color: t.bg,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.xl), side: BorderSide(color: t.border)),
                  child: InkWell(
                    key: ValueKey('assistant-link-${l.to}'),
                    borderRadius: BorderRadius.circular(Radii.xl),
                    onTap: () => onOpen(l.to),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 48),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      child: Row(
                        children: [
                          Icon(l.icon, size: 20, color: t.primary),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(l.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                                if (l.sub.isNotEmpty) Text(l.sub, style: TextStyle(fontSize: 12, color: t.muted)),
                              ],
                            ),
                          ),
                          Icon(Icons.chevron_left_rounded, color: t.muted),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
