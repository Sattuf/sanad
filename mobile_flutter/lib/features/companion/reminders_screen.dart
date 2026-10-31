import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ruqyah/ruqyah_reminders.dart' show RuqyahReminderCard;
import 'companion_store.dart';
import 'reminders.dart';

/// التذكيرات من ورقة الإعدادات: أوقات الورد، وتذكير الخطة إن كانت لك خطة جارية.
class RemindersScreen extends ConsumerWidget {
  const RemindersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasProgram = ref.watch(companionProvider).activeProgramId != null;
    return Scaffold(
      appBar: AppBar(
        title: const Text('التذكيرات', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          const RuqyahReminderCard(),
          if (hasProgram) ...[const SizedBox(height: 16), const RemindersCard()],
        ],
      ),
    );
  }
}
