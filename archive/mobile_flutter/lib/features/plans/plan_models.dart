/*
  خطط الرقية التي يعدّها الشيوخ (ADR-0021): تُنشر من الخادم بعد المراجعة وإذن المعدّ المكتوب.
  نظير ServerPlan في ruqyah-app/src/api/companion.ts. لا شيء هنا عن حال المستخدم: التسجيل أيام مكتملة وتاريخ آخر ورد فقط،
  والانقطاع لا يُعاقَب — «أكمل من حيث توقفت».
*/

class PlanAuthor {
  const PlanAuthor({required this.id, required this.displayName, required this.bio, required this.consentDate});

  factory PlanAuthor.fromJson(Map<String, dynamic> j) =>
      PlanAuthor(id: j['id'] as String, displayName: j['displayName'] as String, bio: j['bio'] as String, consentDate: j['consentDate'] as String?);

  final String id;
  final String displayName;
  final String bio;

  /// تاريخ إذن المعدّ المكتوب (YYYY-MM-DD).
  final String? consentDate;
}

class PlanSummary {
  const PlanSummary({required this.id, required this.key, required this.version, required this.title, required this.summary, required this.durationDays, required this.minutesPerDay, required this.author});

  factory PlanSummary.fromJson(Map<String, dynamic> j) => PlanSummary(
        id: j['id'] as String,
        key: j['key'] as String,
        version: j['version'] as int,
        title: j['title'] as String,
        summary: j['summary'] as String,
        durationDays: j['durationDays'] as int,
        minutesPerDay: j['minutesPerDay'] as int,
        author: PlanAuthor.fromJson(j['author'] as Map<String, dynamic>),
      );

  final String id;
  final String key;
  final int version;
  final String title;
  final String summary;
  final int durationDays;
  final int minutesPerDay;
  final PlanAuthor author;
}

enum PlanItemKind { quran, dhikr, note }

/// بند في ورد اليوم: مقطع قرآني بمفتاحه، أو ذكر بنصه ومصدره، أو ملاحظة. [repeat] مرات القراءة (الملاحظة لا تُعدّ).
class PlanItem {
  const PlanItem({required this.kind, required this.title, this.quranKey, this.text, this.source, this.note, this.repeat = 1});

  factory PlanItem.fromJson(Map<String, dynamic> j) => PlanItem(
        kind: switch (j['kind']) {
          'Quran' => PlanItemKind.quran,
          'Dhikr' => PlanItemKind.dhikr,
          _ => PlanItemKind.note,
        },
        title: (j['title'] as String?) ?? '',
        quranKey: j['quranKey'] as String?,
        text: j['text'] as String?,
        source: j['source'] as String?,
        note: j['note'] as String?,
        repeat: (j['repeat'] as int?) ?? 1,
      );

  final PlanItemKind kind;
  final String title;
  final String? quranKey;
  final String? text;
  final String? source;
  final String? note;
  final int repeat;

  bool get countable => kind != PlanItemKind.note;

  /// المطلوب لإتمام البند: عدد مرات القراءة، وللملاحظة صفر.
  int get target => countable ? repeat.clamp(1, 1000) : 0;
}

class PlanDay {
  const PlanDay({required this.day, required this.items});
  factory PlanDay.fromJson(Map<String, dynamic> j) =>
      PlanDay(day: j['day'] as int, items: [for (final i in (j['items'] as List).cast<Map<String, dynamic>>()) PlanItem.fromJson(i)]);

  final int day;
  final List<PlanItem> items;
}

class Plan extends PlanSummary {
  const Plan({
    required super.id,
    required super.key,
    required super.version,
    required super.title,
    required super.summary,
    required super.durationDays,
    required super.minutesPerDay,
    required super.author,
    required this.contents,
    required this.days,
  });

  factory Plan.fromJson(Map<String, dynamic> j) {
    final s = PlanSummary.fromJson(j);
    return Plan(
      id: s.id,
      key: s.key,
      version: s.version,
      title: s.title,
      summary: s.summary,
      durationDays: s.durationDays,
      minutesPerDay: s.minutesPerDay,
      author: s.author,
      contents: (j['contents'] as String?) ?? '',
      days: [for (final d in (j['days'] as List).cast<Map<String, dynamic>>()) PlanDay.fromJson(d)],
    );
  }

  /// نص تعريف الخطة بقلم معدّها (ما قبل الأيام).
  final String contents;
  final List<PlanDay> days;

  PlanDay? dayAt(int day) => days.where((d) => d.day == day).firstOrNull;
}

/// تسجيل المستخدم في خطة على هذا الجهاز: أيام مكتملة وتاريخ آخر ورد، ومعرّفه في الحساب إن زامَنه.
class PlanEnrollment {
  const PlanEnrollment({
    required this.planId,
    required this.planKey,
    required this.planVersion,
    required this.durationDays,
    required this.title,
    required this.authorName,
    required this.startedAt,
    this.completedDays = const [],
    this.lastCompletedOn,
    this.remoteId,
  });

  factory PlanEnrollment.fromJson(Map<String, dynamic> j) => PlanEnrollment(
        planId: j['planId'] as String,
        planKey: j['planKey'] as String,
        planVersion: j['planVersion'] as int,
        durationDays: j['durationDays'] as int,
        title: j['title'] as String,
        authorName: j['authorName'] as String,
        startedAt: j['startedAt'] as String,
        completedDays: (j['completedDays'] as List).cast<int>(),
        lastCompletedOn: j['lastCompletedOn'] as String?,
        remoteId: j['remoteId'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'planId': planId,
        'planKey': planKey,
        'planVersion': planVersion,
        'durationDays': durationDays,
        'title': title,
        'authorName': authorName,
        'startedAt': startedAt,
        'completedDays': completedDays,
        'lastCompletedOn': lastCompletedOn,
        'remoteId': remoteId,
      };

  final String planId;
  final String planKey;
  final int planVersion;
  final int durationDays;
  final String title;
  final String authorName;
  final String startedAt;
  final List<int> completedDays;
  final String? lastCompletedOn;
  final String? remoteId;

  PlanEnrollment copyWith({List<int>? completedDays, String? lastCompletedOn, String? remoteId}) => PlanEnrollment(
        planId: planId,
        planKey: planKey,
        planVersion: planVersion,
        durationDays: durationDays,
        title: title,
        authorName: authorName,
        startedAt: startedAt,
        completedDays: completedDays ?? this.completedDays,
        lastCompletedOn: lastCompletedOn ?? this.lastCompletedOn,
        remoteId: remoteId ?? this.remoteId,
      );

  /// اليوم التالي: أول يوم لم يكتمل.
  int get currentDay {
    for (var d = 1; d <= durationDays; d++) {
      if (!completedDays.contains(d)) return d;
    }
    return durationDays;
  }

  bool get isFinished => completedDays.length >= durationDays;

  /// هل أُتمّ ورد اليوم التقويمي [today] (YYYY-MM-DD)؟
  bool doneToday(String today) => lastCompletedOn == today;

  /// يوم يُتمّ بعد اكتمال بنوده: لا يتجاوز ورداً واحداً في اليوم التقويمي.
  PlanEnrollment completeDay(String today) {
    if (isFinished || doneToday(today)) return this;
    return copyWith(completedDays: [...completedDays, currentDay]..sort(), lastCompletedOn: today);
  }

  /// دمج أيام من جهاز آخر (اتحاد): لا يضيع يوم ولا يُحذف.
  PlanEnrollment mergeDays(List<int> days, String? last) {
    final merged = {...completedDays, ...days}.toList()..sort();
    final lasts = [lastCompletedOn, last].whereType<String>().toList()..sort();
    return copyWith(completedDays: merged, lastCompletedOn: lasts.isEmpty ? null : lasts.last);
  }
}
