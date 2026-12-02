/*
  الختمة: نظير GroupKhatma في ruqyah-app/src/api/companion.ts، ومن DTOs الخادم (Sanad.Application.Modules.Companion).
  ثلاثون جزءاً؛ الختمة الجماعية تُوزَّع أجزاؤها بين الأعضاء، والفردية كلها لصاحبها.
*/

const juzCount = 30;

/// صفحة الدعوة على موقع سند (site/join): تعرض الرمز وتفتح التطبيق بـ sanad://open/khatma/join?code=…
const inviteBase = String.fromEnvironment('SANAD_INVITE_BASE', defaultValue: 'https://sattuf.github.io/sanad/join/');
String inviteLink(String code) => '$inviteBase?code=$code';

class KhatmaMember {
  const KhatmaMember({required this.memberKey, required this.displayName, required this.isMe, required this.isOwner, required this.assignedJuz, required this.doneJuz});

  factory KhatmaMember.fromJson(Map<String, dynamic> j) => KhatmaMember(
        memberKey: j['memberKey'] as String,
        displayName: j['displayName'] as String,
        isMe: j['isMe'] as bool,
        isOwner: j['isOwner'] as bool,
        assignedJuz: j['assignedJuz'] as int,
        doneJuz: j['doneJuz'] as int,
      );

  final String memberKey;
  final String displayName;
  final bool isMe;
  final bool isOwner;
  final int assignedJuz;
  final int doneJuz;
}

/// حالة جزء واحد. [memberKey] مفتاح مجهول للعضو (لا معرّف حسابه)، وnull = متاح.
class KhatmaJuz {
  const KhatmaJuz({required this.index, required this.memberKey, required this.isMine, required this.done});

  factory KhatmaJuz.fromJson(Map<String, dynamic> j) =>
      KhatmaJuz(index: j['index'] as int, memberKey: j['memberKey'] as String?, isMine: j['isMine'] as bool, done: j['done'] as bool);

  final int index;
  final String? memberKey;
  final bool isMine;
  final bool done;

  bool get isFree => memberKey == null && !done;
}

class Khatma {
  const Khatma({
    required this.id,
    required this.isGroup,
    required this.title,
    required this.intention,
    required this.isOwner,
    required this.round,
    required this.targetDate,
    required this.completedAtUtc,
    required this.doneCount,
    required this.members,
    required this.juz,
    required this.inviteCode,
  });

  factory Khatma.fromJson(Map<String, dynamic> j) => Khatma(
        id: j['id'] as String,
        isGroup: j['mode'] == 'Group',
        title: j['title'] as String,
        intention: j['intention'] as String?,
        isOwner: j['isOwner'] as bool,
        round: j['round'] as int,
        targetDate: j['targetDate'] as String?,
        completedAtUtc: j['completedAtUtc'] as String?,
        doneCount: j['doneCount'] as int,
        members: [for (final m in (j['members'] as List).cast<Map<String, dynamic>>()) KhatmaMember.fromJson(m)],
        juz: [for (final x in (j['juz'] as List).cast<Map<String, dynamic>>()) KhatmaJuz.fromJson(x)],
        inviteCode: j['inviteCode'] as String?,
      );

  final String id;
  final bool isGroup;
  final String title;
  final String? intention;
  final bool isOwner;
  final int round;
  final String? targetDate;
  final String? completedAtUtc;
  final int doneCount;
  final List<KhatmaMember> members;
  final List<KhatmaJuz> juz;
  final String? inviteCode;

  bool get isComplete => doneCount >= juzCount;
  List<KhatmaJuz> get mine => [for (final j in juz) if (j.isMine) j];
  int get freeCount => juz.where((j) => j.isFree).length;

  /// اسم صاحب الجزء لعرضه في وصف الزر (null للمتاح).
  String? ownerNameOf(KhatmaJuz j) {
    if (j.isMine) return 'أنت';
    for (final m in members) {
      if (m.memberKey == j.memberKey) return m.displayName;
    }
    return null;
  }
}

/// معاينة الدعوة: العنوان وعدد الأعضاء فقط، لا النيّة ولا الأسماء.
class InvitePreview {
  const InvitePreview({required this.title, required this.memberCount, required this.doneCount, required this.alreadyMember, required this.khatmaId});

  factory InvitePreview.fromJson(Map<String, dynamic> j) => InvitePreview(
        title: j['title'] as String,
        memberCount: j['memberCount'] as int,
        doneCount: j['doneCount'] as int,
        alreadyMember: j['alreadyMember'] as bool,
        khatmaId: j['khatmaId'] as String?,
      );

  final String title;
  final int memberCount;
  final int doneCount;
  final bool alreadyMember;
  final String? khatmaId;
}

enum KhatmaAction { markDone, markUndone, claim, release, distribute, newRound, rotateInvite, leave, removeMember }

const _alphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

/// يستخرج رمز دعوة (10 حروف من أبجدية الخادم) من نص لصقه المستخدم: الرمز وحده، أو رسالة دعوة كاملة.
String? extractInviteCode(String text) {
  for (final m in RegExp(r'(?<![A-Za-z0-9])[A-Za-z0-9]{10}(?![A-Za-z0-9])').allMatches(text)) {
    final c = m[0]!.toUpperCase();
    if (c.split('').every(_alphabet.contains)) return c;
  }
  return null;
}
