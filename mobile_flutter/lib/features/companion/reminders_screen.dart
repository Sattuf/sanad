import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/audio.dart';
import '../../theme/theme.dart';
import '../../ui/v2.dart';
import '../ruqyah/ruqyah_reminders.dart' show RuqyahReminderCard, ruqyahRemindersProvider;
import '../seasons/seasons.dart' show fridayReminderProvider;
import 'companion_store.dart';
import 'reminder_sound.dart';
import 'reminders.dart';

/// التذكيرات من ورقة الإعدادات: صوت التذكير، وأوقات الورد، وتذكير الخطة إن كانت لك خطة جارية.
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
          const _ReminderSoundCard(),
          const SizedBox(height: 16),
          const RuqyahReminderCard(),
          if (hasProgram) ...[const SizedBox(height: 16), const RemindersCard()],
        ],
      ),
    );
  }
}

/// صوت التذكير: طنّة قصيرة أو «الله أكبر» (الملف نفسه الذي في تنبيه الصلاة)، مع تجربة الاستماع.
class _ReminderSoundCard extends ConsumerStatefulWidget {
  const _ReminderSoundCard();

  @override
  ConsumerState<_ReminderSoundCard> createState() => _ReminderSoundCardState();
}

class _ReminderSoundCardState extends ConsumerState<_ReminderSoundCard> {
  late final RecitationAudio _audio = ref.read(recitationAudioProvider);
  bool previewing = false;

  @override
  void dispose() {
    if (previewing) _audio.stop();
    super.dispose();
  }

  Future<void> _set(bool takbir) async {
    await ref.read(reminderTakbirProvider.notifier).set(takbir);
    // ما فُعّل من التذكيرات يُعاد جدولته فيأخذ الصوت الجديد
    await ref.read(remindersProvider.notifier).refresh();
    await ref.read(ruqyahRemindersProvider.notifier).refresh();
    await ref.read(fridayReminderProvider.notifier).refresh();
  }

  Future<void> _preview(bool takbir) async {
    if (previewing) {
      setState(() => previewing = false);
      await _audio.stop();
      return;
    }
    setState(() => previewing = true);
    _audio.claim(() {
      if (mounted) setState(() => previewing = false);
    });
    try {
      await _audio.playToEnd('android.resource://app.sanad/raw/${takbir ? 'prayer_takbir' : 'ting'}', stream: true, info: (title: takbir ? 'الله أكبر' : 'طنّة قصيرة', subtitle: 'سند'));
    } catch (_) {
      // تعذّر التشغيل (غير أندرويد مثلاً): لا شيء
    }
    if (mounted) setState(() => previewing = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final takbir = ref.watch(reminderTakbirProvider);
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(Radii.x3l), border: Border.all(color: t.border)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(header: true, child: const Text('صوت التذكير', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700))),
          const SizedBox(height: 4),
          Text('لتذكيرات الأذكار والخطة والجمعة.', style: TextStyle(fontSize: 14, color: t.muted)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              PillChip(key: const ValueKey('reminder-sound-ting'), label: 'طنّة قصيرة', selected: !takbir, onTap: () => _set(false)),
              PillChip(key: const ValueKey('reminder-sound-takbir'), label: 'الله أكبر', selected: takbir, onTap: () => _set(true)),
            ],
          ),
          TextButton.icon(
            key: const ValueKey('reminder-sound-preview'),
            onPressed: () => _preview(takbir),
            icon: Icon(previewing ? Icons.stop_rounded : Icons.play_arrow_rounded),
            label: Text(previewing ? 'إيقاف' : 'استمع'),
          ),
        ],
      ),
    );
  }
}
