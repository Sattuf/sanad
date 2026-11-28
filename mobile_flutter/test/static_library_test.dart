import 'package:flutter_test/flutter_test.dart';
import 'package:sanad/features/library/static_library.dart';

void main() {
  test('القائمة الداخلية: معرّفات فريدة وكل مقطع قائمة آيات', () {
    expect(staticLibrary.map((t) => t.id).toSet().length, staticLibrary.length);
    expect(staticLibrary.length, 4 + 2 + 2 + 1 + 2 + 2 + 1 + 2);
    for (final t in staticLibrary) {
      expect(t.isSequence, isTrue);
      expect(t.playable, isTrue);
      expect(t.streamUrl, isNull); // لا تنزيل ولا بث لملف واحد: كل آية تُحفظ عند أول استماع
      expect(t.sequenceUrls, isNotEmpty);
    }
  });

  test('عدد الآيات: البقرة 286، آية الكرسي 1، خواتيم البقرة 2، المعوّذات والإخلاص 15، الملك 30', () {
    int count(String title) => staticLibrary.firstWhere((t) => t.title == title).ayahs!.length;
    expect(count('سورة البقرة كاملة'), 286);
    expect(count('آية الكرسي'), 1);
    expect(count('خواتيم سورة البقرة'), 2);
    expect(count('المعوّذتان والإخلاص'), 4 + 5 + 6);
    expect(count('سورة الملك'), 30);
    expect(count('سورة الفاتحة'), 7);
    expect(count('سورة الكهف كاملة'), 110);
  });

  test('الرقية الكاملة بقرّائها الأربعة، وأول آية الفاتحة 1 وآخرها الناس 6', () {
    final ruqyah = staticLibrary.where((t) => t.title == 'الرقية الشرعية كاملة').toList();
    expect(ruqyah.map((t) => t.reciter), ['Alafasy_128kbps', 'Husary_128kbps', 'Minshawy_Murattal_128kbps', 'Abdul_Basit_Murattal_192kbps']);
    expect(ruqyah.first.ayahs!.first, (surah: 1, ayah: 1));
    expect(ruqyah.first.ayahs!.last, (surah: 114, ayah: 6));
  });

  test('التصفية بالتصنيف والبحث', () {
    expect(staticLibraryTracks(category: '', q: '').length, staticLibrary.length);
    expect(staticLibraryTracks(category: 'Dua', q: ''), isEmpty);
    expect(staticLibraryTracks(category: '', q: 'الكرسي').map((t) => t.title).toSet(), {'آية الكرسي'});
    expect(staticLibraryTracks(category: 'QuranRecitation', q: 'الحصري'), isNotEmpty);
    // تذكير الجمعة يفتح /library?q=الكهف
    expect(staticLibraryTracks(category: '', q: 'الكهف').map((t) => t.title).toSet(), {'سورة الكهف كاملة'});
  });
}
