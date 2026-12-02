# أصوات التنبيه

الملفات في `android/app/src/main/res/raw/` (أندرويد يطلبها بالاسم، و`keep.xml` يحميها من حذف الموارد في نسخة الإصدار).
لا أذان كامل في التطبيق؛ تنبيه الصلاة الافتراضي هو التكبير الأول من أذان المسجد النبوي.

| الملف | ما هو | المدة | المصدر |
|---|---|---|---|
| `prayer_takbir.ogg` | تنبيه دخول وقت الصلاة (الافتراضي): «الله أكبر، الله أكبر» | ١٨ ث | النَّفَس الأول من أذان المسجد النبوي، تسجيل [ejaz215 على freesound.org](http://www.freesound.org/people/ejaz215/sounds/33937/) عبر [ويكيميديا كومنز](https://commons.wikimedia.org/wiki/File:33937_ejaz215_call-to-prayer-from-the-prophet-s-mo.ogg)، رخصة [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/) — النسبة ظاهرة تحت اختيار الصوت في «مواقيت الصلاة» |
| `prayer_announce.ogg` | «حانَ الآنَ وقتُ الصَّلاة» مرتين، خيار ثانٍ لتنبيه الصلاة | ٤ ث | مولَّد لسند بـ ElevenLabs (صوت «Mousa – Deep and calm»، نموذج eleven_multilingual_v2) |
| `ting.ogg` | طنّة واحدة قصيرة لبقية التذكيرات (الورد، الأذكار، الجمعة، الدعم) | ٠٫٥٥ ث | مولَّدة رقمياً لسند (`ting.py`) — عمل أصلي |

## إعادة البناء

`madinah.ogg` هو الملف من كومنز (٣ د، ستيريو). المقطع من 0.85 ث إلى 18.6 ث (النفَس الأول: تكبيرتان)، أحادي،
بحذف ما تحت ٧٠ هرتز، وتوحيد الارتفاع (−16 LUFS)، وتلاشٍ قصير في البداية ونصف ثانية في النهاية. لم يُغيَّر الصوت نفسه:

```bash
ffmpeg -ss 0.85 -to 18.6 -i madinah.ogg -ac 1 -ar 44100 -af "highpass=f=70,loudnorm=I=-16:TP=-1.5:LRA=11,afade=t=in:d=0.08,areverse,afade=t=in:d=0.6,areverse" -c:a libvorbis -q:a 5 prayer_takbir.ogg
```

`announce.mp3` هو المقطع المولَّد (١٫٦ ث)، يُقال مرتين بينهما ٠٫٨ ث:

```bash
ffmpeg -i announce.mp3 -i announce.mp3 -filter_complex "[0:a]aresample=44100,pan=mono|c0=c0,apad=pad_dur=0.8[a];[1:a]aresample=44100,pan=mono|c0=c0[b];[a][b]concat=n=2:v=0:a=1,loudnorm=I=-16:TP=-1.5:LRA=11,afade=t=in:d=0.05,areverse,afade=t=in:d=0.3,areverse,apad=pad_dur=0.3" -c:a libvorbis -q:a 4 prayer_announce.ogg
```

```bash
python3 ting.py && ffmpeg -i ting.wav -c:a libvorbis -q:a 5 ting.ogg
```

قنوات الإشعار في أندرويد (`lib/core/platform_services.dart`): صوت القناة لا يتغيّر بعد إنشائها، فلكل صوت قناة:
`prayer_takbir2` (التكبير) و`prayer_announce` («حان وقت الصلاة») و`prayer` (منبّه الجهاز) للصلاة، و`daily_ting` لبقية التذكيرات.
القنوات القديمة من النسخ التجريبية تُحذف عند بدء التطبيق.
