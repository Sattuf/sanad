# أصوات التنبيه

الملفات في `android/app/src/main/res/raw/` (أندرويد يطلبها بالاسم، و`keep.xml` يحميها من حذف الموارد في نسخة الإصدار):

| الملف | ما هو | المدة | المصدر والرخصة |
|---|---|---|---|
| `takbir.ogg` | التكبير الأول من الأذان فقط (الله أكبر ×٤)، لتنبيه الصلاة (الافتراضي) | ٠:٢٩ | مقتطع (٠٫٩–٣٠٫٢ ث) من [Beautiful adhan.ogg](https://commons.wikimedia.org/wiki/File:Beautiful_adhan.ogg) على Wikimedia Commons، للمستخدم Adam-synagda، برخصة **CC0** (ملك عام، بلا شرط نسبة) |
| `prayer_voice.ogg` | «حانَ الآنَ وقتُ الصَّلاة» مرتين | ٠:٠٤ | مولَّد لسند بـ ElevenLabs (صوت «Mousa – Deep and calm»، نموذج eleven_multilingual_v2) |
| `chime.ogg` | رنّة خفيفة من نغمتين لبقية التذكيرات | ٠:٠٢ | مولَّدة رقمياً لسند (`chime.py`) — عمل أصلي |

## إعادة البناء

```bash
curl -L -o Beautiful_adhan.ogg https://upload.wikimedia.org/wikipedia/commons/b/b0/Beautiful_adhan.ogg
```

```bash
ffmpeg -i Beautiful_adhan.ogg -ac 1 -af "atrim=start=0.9:end=30.2,asetpts=N/SR/TB,loudnorm=I=-16:TP=-1.5:LRA=11,afade=t=in:d=0.3,areverse,afade=t=in:d=1.2,areverse" -c:a libvorbis -q:a 3 takbir.ogg
```

`voice.mp3` هو المقطع المولَّد (١٫٦ ث):

```bash
ffmpeg -i voice.mp3 -i voice.mp3 -filter_complex "[0:a]aresample=44100,pan=mono|c0=c0,apad=pad_dur=0.8[a];[1:a]aresample=44100,pan=mono|c0=c0[b];[a][b]concat=n=2:v=0:a=1,loudnorm=I=-16:TP=-1.5:LRA=11,afade=t=in:d=0.05,areverse,afade=t=in:d=0.3,areverse,apad=pad_dur=0.3" -c:a libvorbis -q:a 4 prayer_voice.ogg
```

```bash
python3 chime.py && ffmpeg -i chime.wav -c:a libvorbis -q:a 4 chime.ogg
```

قنوات الإشعار في أندرويد (`lib/core/platform_services.dart`): صوت القناة لا يتغيّر بعد إنشائها، فلكل صوت قناة:
`prayer_takbir` و`prayer_voice` و`prayer` (منبّه الجهاز) للصلاة — بلا أذان كامل، و`daily_soft` (الرنّة) لبقية التذكيرات بدل القناة القديمة `daily`.
