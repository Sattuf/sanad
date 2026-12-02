import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'companion_store.dart';

/*
  صوت التذكير: طنّة قصيرة (الافتراضي) أو «الله أكبر» — لتذكيرات الورد والأذكار والخطة والجمعة.
  تذكير الدعم يبقى بالطنّة، وتنبيه الصلاة له اختياره في «مواقيت الصلاة».
  يُختار من «التذكيرات»، ويُعاد بعده جدولة ما فُعّل لتأخذ التذكيرات الصوت الجديد.
*/
const reminderTakbirKey = 'sanad.reminders.takbir';

class ReminderTakbirNotifier extends Notifier<bool> {
  @override
  bool build() => ref.read(prefsProvider).getBool(reminderTakbirKey) ?? false;

  Future<void> set(bool takbir) async {
    await ref.read(prefsProvider).setBool(reminderTakbirKey, takbir);
    state = takbir;
  }
}

final reminderTakbirProvider = NotifierProvider<ReminderTakbirNotifier, bool>(ReminderTakbirNotifier.new);
