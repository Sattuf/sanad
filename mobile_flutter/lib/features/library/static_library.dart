import 'library_screens.dart';

/*
  المكتبة الصوتية في الوضع بلا خادم (SANAD_SERVERLESS): قائمة داخلية من الباقة الأساسية نفسها التي يستوردها الخادم
  (StarterAudioPack.cs)، لكن بالقرّاء الأربعة ذوي المجلدات الثابتة في everyayah.com فقط — لا فهرس حيّ هنا يُحلّ منه غيرهم.
  كل مقطع قائمة آيات تُشغَّل بالترتيب وتُحفظ على الجهاز عند أول استماع، فتعمل بعدها بلا شبكة.
  الوصف وصفي فقط: لا وعد بنتيجة (ADR-0015 §7).
*/

typedef _Passage = (int surah, int from, int to);

class _Reciter {
  const _Reciter(this.name, this.folder);
  final String name;
  final String folder;
}

const _alafasy = _Reciter('مشاري راشد العفاسي', 'Alafasy_128kbps');
const _husary = _Reciter('محمود خليل الحصري', 'Husary_128kbps');
const _minshawy = _Reciter('محمد صديق المنشاوي', 'Minshawy_Murattal_128kbps');
const _abdulBasit = _Reciter(
  'عبد الباسط عبد الصمد',
  'Abdul_Basit_Murattal_192kbps',
);

class _Work {
  const _Work(this.title, this.description, this.passages, this.reciters);
  final String title;
  final String description;
  final List<_Passage> passages;
  final List<_Reciter> reciters;
}

const _works = <_Work>[
  _Work(
    'الرقية الشرعية كاملة',
    'آيات الرقية الشرعية في «سند» متتابعة في مقطع واحد: الفاتحة، وأول البقرة وآية الكرسي وخواتيمها، وآيات إبطال السحر من الأعراف ويونس وطه، وخواتيم المؤمنون، وأول الصافات، والجن، والمعوّذات.',
    [
      (1, 1, 7),
      (2, 1, 5),
      (2, 102, 102),
      (2, 163, 164),
      (2, 255, 255),
      (2, 285, 286),
      (3, 18, 19),
      (7, 54, 56),
      (7, 117, 122),
      (10, 79, 82),
      (20, 65, 69),
      (23, 115, 118),
      (37, 1, 10),
      (46, 29, 32),
      (55, 33, 36),
      (59, 21, 24),
      (72, 1, 9),
      (112, 1, 4),
      (113, 1, 5),
      (114, 1, 6),
    ],
    [_alafasy, _husary, _minshawy, _abdulBasit],
  ),
  _Work(
    'سورة البقرة كاملة',
    'سورة البقرة كاملة — «إن الشيطان ينفر من البيت الذي تُقرأ فيه سورة البقرة» (صحيح مسلم 780).',
    [(2, 1, 286)],
    [_alafasy, _husary],
  ),
  _Work(
    'آية الكرسي',
    'آية الكرسي، سورة البقرة: 255.',
    [(2, 255, 255)],
    [_alafasy, _husary],
  ),
  _Work(
    'خواتيم سورة البقرة',
    'الآيتان 285 و286 من سورة البقرة.',
    [(2, 285, 286)],
    [_alafasy],
  ),
  _Work(
    'المعوّذتان والإخلاص',
    'سورة الإخلاص وسورة الفلق وسورة الناس.',
    [(112, 1, 4), (113, 1, 5), (114, 1, 6)],
    [_alafasy, _minshawy],
  ),
  _Work(
    'سورة الفاتحة',
    'سورة الفاتحة كاملة.',
    [(1, 1, 7)],
    [_alafasy, _minshawy],
  ),
  _Work('سورة الملك', 'سورة الملك كاملة.', [(67, 1, 30)], [_alafasy]),
  _Work(
    'سورة الكهف كاملة',
    'سورة الكهف كاملة — «من قرأ سورة الكهف يوم الجمعة أضاء له من النور ما بين الجمعتين» (رواه الحاكم 3392، وصحّحه الألباني).',
    [(18, 1, 110)],
    [_alafasy, _husary],
  ),
];

/// كل مقطع = (عمل × قارئ)، بمعرّف ثابت.
final List<AudioTrack> staticLibrary = [
  for (var w = 0; w < _works.length; w++)
    for (final r in _works[w].reciters)
      AudioTrack(
        id: 'static-$w-${r.folder}',
        title: _works[w].title,
        sourceLabel: r.name,
        description: _works[w].description,
        category: 'QuranRecitation',
        durationSeconds: 0,
        mediaKind: 'AyahSequence',
        reciter: r.folder,
        ayahs: [
          for (final p in _works[w].passages)
            for (var a = p.$2; a <= p.$3; a++) (surah: p.$1, ayah: a),
        ],
      ),
];

/// تصفية القائمة الداخلية بالتصنيف والبحث كما يفعل الخادم (القائمة كلها تلاوات، فأي تصنيف غيرها يعيد فارغاً).
List<AudioTrack> staticLibraryTracks({
  required String category,
  required String q,
}) => [
  for (final t in staticLibrary)
    if ((category.isEmpty || category == t.category) &&
        (q.isEmpty || '${t.title} ${t.sourceLabel}'.contains(q)))
      t,
];
