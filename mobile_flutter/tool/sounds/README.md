# أصوات التنبيه

الملفات في `android/app/src/main/res/raw/` (أندرويد يطلبها بالاسم، و`keep.xml` يحميها من حذف الموارد في نسخة الإصدار).
لا أذان ولا تكبير مسجّل في التطبيق.

| الملف | ما هو | المدة | المصدر |
|---|---|---|---|
| `prayer_voice.ogg` | تنبيه دخول وقت الصلاة (الافتراضي) | ١١ ث | تسجيل صوتي قدّمه صاحب سند لاستخدامه في التطبيق، بعد معالجته (الأمر أدناه) |
| `prayer_announce.ogg` | «حانَ الآنَ وقتُ الصَّلاة» مرتين، خيار ثانٍ لتنبيه الصلاة | ٤ ث | مولَّد لسند بـ ElevenLabs (صوت «Mousa – Deep and calm»، نموذج eleven_multilingual_v2) |
| `ting.ogg` | طنّة واحدة قصيرة لبقية التذكيرات (الورد، الأذكار، الجمعة، الدعم) | ٠٫٥٥ ث | مولَّدة رقمياً لسند (`ting.py`) — عمل أصلي |

## إعادة البناء

`recording.m4a` هو التسجيل الأصلي (١٤ ث). المعالجة: حذف ما تحت ٨٠ هرتز وما فوق ١١ ك.هـ، وتنقية الضجيج،
وبوابة تُسكت الفراغات، وحذف الصمت في البداية والنهاية وتقصير الوقفات إلى نحو ٠٫٤ ث، وتسريع ٨٪ دون تغيير طبقة الصوت،
وضغط خفيف، وتوحيد الارتفاع (−16 LUFS):

```bash
ffmpeg -i recording.m4a -ac 1 -ar 44100 -af "highpass=f=80,lowpass=f=11000,afftdn=nr=12:nf=-50:tn=1,agate=threshold=0.012:ratio=4:attack=5:release=180:range=0.06,silenceremove=start_periods=1:start_threshold=-45dB:start_silence=0.05:stop_periods=-1:stop_threshold=-45dB:stop_duration=0.30:stop_silence=0.18,atempo=1.08,acompressor=threshold=-18dB:ratio=1.8:attack=10:release=150:makeup=1,loudnorm=I=-16:TP=-1.5:LRA=9,afade=t=in:d=0.03,areverse,afade=t=in:d=0.25,areverse" -c:a libvorbis -q:a 4 prayer_voice.ogg
```

`announce.mp3` هو المقطع المولَّد (١٫٦ ث)، يُقال مرتين بينهما ٠٫٨ ث:

```bash
ffmpeg -i announce.mp3 -i announce.mp3 -filter_complex "[0:a]aresample=44100,pan=mono|c0=c0,apad=pad_dur=0.8[a];[1:a]aresample=44100,pan=mono|c0=c0[b];[a][b]concat=n=2:v=0:a=1,loudnorm=I=-16:TP=-1.5:LRA=11,afade=t=in:d=0.05,areverse,afade=t=in:d=0.3,areverse,apad=pad_dur=0.3" -c:a libvorbis -q:a 4 prayer_announce.ogg
```

```bash
python3 ting.py && ffmpeg -i ting.wav -c:a libvorbis -q:a 5 ting.ogg
```

قنوات الإشعار في أندرويد (`lib/core/platform_services.dart`): صوت القناة لا يتغيّر بعد إنشائها، فلكل صوت قناة:
`prayer_voice2` (التنبيه الصوتي) و`prayer_announce` («حان وقت الصلاة») و`prayer` (منبّه الجهاز) للصلاة، و`daily_ting` لبقية التذكيرات.
القنوات القديمة من النسخ التجريبية تُحذف عند بدء التطبيق.
