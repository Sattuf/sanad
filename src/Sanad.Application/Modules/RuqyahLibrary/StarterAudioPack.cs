using MediatR;
using Microsoft.EntityFrameworkCore;
using Sanad.Application.Common.Access;
using Sanad.Application.Common.Interfaces;
using Sanad.Application.Common.Messaging;
using Sanad.Domain.Common;
using Sanad.Domain.Identity;
using Sanad.Domain.RuqyahLibrary;

namespace Sanad.Application.Modules.RuqyahLibrary;

/*
  «حزمة الرقية الأساسية»: زر واحد لمدير المحتوى يستورد مجموعة ثابتة من المصادر المعتمدة نفسها (ADR-0015)،
  فلا تبقى المكتبة الصوتية فارغة: لكل قارئ «الرقية الشرعية كاملة» و«سورة البقرة كاملة»، وأذكار حصن المسلم الصوتية.
  يجري في الخلفية لأنه مئات التنزيلات، ويتخطى ما استُورد سابقاً (بمصدره)، فيُعاد تشغيله بأمان.
*/

public sealed record AyahPassage(int Surah, int FromAyah, int ToAyah);

public static class StarterAudioPack
{
    /// <summary>قارئ في الحزمة: مجلده معروف سلفاً (من <see cref="RecitationReciters"/>)، أو يُحلّ من فهرس everyayah.com بكلمة في اسم مجلده.</summary>
    public sealed record PackReciter(string ArabicName, string? Folder, string? Keyword);

    // قرّاء المجلدات الثابتة المعتمدة في تطبيقي الويب والجوال
    public static readonly PackReciter Alafasy = new("مشاري راشد العفاسي", "Alafasy_128kbps", null);
    public static readonly PackReciter Husary = new("محمود خليل الحصري", "Husary_128kbps", null);
    public static readonly PackReciter Minshawy = new("محمد صديق المنشاوي", "Minshawy_Murattal_128kbps", null);
    public static readonly PackReciter AbdulBasit = new("عبد الباسط عبد الصمد", "Abdul_Basit_Murattal_192kbps", null);

    // قرّاء يُحلّون من فهرس everyayah.com وقت الاستيراد: لا معرّف مجلد مثبّت هنا، فتغيّر تهجئته عند المصدر لا يكسر شيئاً
    public static readonly PackReciter Sudais = new("عبد الرحمن السديس", null, "Sudais");
    public static readonly PackReciter Shuraym = new("سعود الشريم", null, "Shuraym");
    public static readonly PackReciter Muaiqly = new("ماهر المعيقلي", null, "Muaiqly");
    public static readonly PackReciter Dussary = new("ياسر الدوسري", null, "Dussary");
    public static readonly PackReciter Ghamadi = new("سعد الغامدي", null, "Ghamadi");
    public static readonly PackReciter Qatami = new("ناصر القطامي", null, "Qatami");
    public static readonly PackReciter Rifai = new("هاني الرفاعي", null, "Rifai");
    public static readonly PackReciter Ajamy = new("أحمد العجمي", null, "Ajamy");

    /// <summary>عمل صوتي في الحزمة: مقاطع آيات تُدمج في ملف واحد لكل قارئ. <see cref="SourceTag"/> لما يجمع أكثر من سورة.</summary>
    public sealed record PackWork(string Title, string Description, AyahPassage[] Passages, string? SourceTag, PackReciter[] Reciters);

    /// <summary>
    /// آيات «الرقية الشرعية» بترتيب مجموعة «آيات الرقية الشرعية» في packages/shared/src/content/ruqyah.ts (ruqyah-quran)،
    /// كل مقطع مرة واحدة.
    /// </summary>
    public static readonly AyahPassage[] RuqyahVerses =
    [
        new(1, 1, 7), new(2, 1, 5), new(2, 102, 102), new(2, 163, 164), new(2, 255, 255), new(2, 285, 286),
        new(3, 18, 19), new(7, 54, 56), new(7, 117, 122), new(10, 79, 82), new(20, 65, 69), new(23, 115, 118),
        new(37, 1, 10), new(46, 29, 32), new(55, 33, 36), new(59, 21, 24), new(72, 1, 9),
        new(112, 1, 4), new(113, 1, 5), new(114, 1, 6),
    ];

    /// <summary>
    /// أوصاف المقاطع وصفية فقط: لا وعد بنتيجة ولا نصوص أحاديث منقولة من الكود (ADR-0015 §7)؛ الأدلة تُضاف بعد المراجعة الشرعية.
    /// </summary>
    public const string RuqyahDescription =
        "آيات الرقية الشرعية في «سند» متتابعة في مقطع واحد: الفاتحة، وأول البقرة وآية الكرسي وخواتيمها، وآيات إبطال السحر من الأعراف ويونس وطه، "
        + "وخواتيم المؤمنون، وأول الصافات، والجن، والمعوّذات.";

    public const string BaqarahDescription = "سورة البقرة كاملة — «إن الشيطان ينفر من البيت الذي تُقرأ فيه سورة البقرة» (صحيح مسلم 780).";

    public static readonly PackWork[] Works =
    [
        new("الرقية الشرعية كاملة", RuqyahDescription, RuqyahVerses, "ruqyah-sanad-v1",
            [Alafasy, Husary, Minshawy, AbdulBasit, Sudais, Shuraym, Muaiqly, Dussary]),
        new("سورة البقرة كاملة", BaqarahDescription, [new(2, 1, 286)], null, [Alafasy, Husary, Minshawy, Ghamadi, Qatami, Rifai]),
        new("آية الكرسي", "آية الكرسي، سورة البقرة: 255.", [new(2, 255, 255)], null, [Alafasy, Husary, Sudais, Muaiqly]),
        new("خواتيم سورة البقرة", "الآيتان 285 و286 من سورة البقرة.", [new(2, 285, 286)], null, [Alafasy, Shuraym, Ghamadi]),
        new("المعوّذتان والإخلاص", "سورة الإخلاص وسورة الفلق وسورة الناس.", [new(112, 1, 4), new(113, 1, 5), new(114, 1, 6)], "muawwidhat-sanad-v1",
            [Alafasy, Minshawy, Dussary, Ajamy]),
        new("سورة الفاتحة", "سورة الفاتحة كاملة.", [new(1, 1, 7)], null, [Alafasy, Minshawy]),
        new("سورة الملك", "سورة الملك كاملة.", [new(67, 1, 30)], null, [Alafasy, Shuraym]),
    ];

    /// <summary>أبواب حصن المسلم الصوتية الأساسية — تُطابَق بعناوين الفهرس؛ غياب أحدها يُسجَّل تعذّراً.</summary>
    public static readonly string[] AdhkarTitles = ["أذكار الصباح والمساء", "أذكار النوم"];

    /// <summary>أبواب إضافية: العنوان الحرفي في الفهرس غير مضمون، فما لا يُطابَق منها يُتخطّى بلا تعذّر.</summary>
    public static readonly string[] OptionalAdhkarTitles = ["دخول المنزل", "الخروج من المنزل", "الكرب"];

    /// <summary>مصدر المقطع (للإسناد ومنع التكرار): آية واحدة بصيغة رابط ملفها، ونطاق بصيغة رابط الاستيراد اليدوي نفسها، فيتعرّف التكرار.</summary>
    public static string Source(string folder, AyahPassage[] passages, string? tag)
    {
        if (tag is not null) return $"https://everyayah.com/data/{folder}/#{tag}";
        var p = passages[0];
        return p.FromAyah == p.ToAyah
            ? $"https://everyayah.com/data/{folder}/{p.Surah:000}{p.FromAyah:000}.mp3"
            : $"https://everyayah.com/data/{folder}/#{p.Surah:000}{p.FromAyah:000}-{p.Surah:000}{p.ToAyah:000}";
    }

    /// <summary>أفضل مجلد في الفهرس يحوي <paramref name="keyword"/> في معرّفه: الأعلى جودة (kbps) ثم الأقدم ترتيباً. null إن لم يوجد.</summary>
    public static string? ResolveFolder(IReadOnlyList<CatalogAyahReciterDto> reciters, string keyword) =>
        reciters.Where(r => r.Id.Contains(keyword, StringComparison.OrdinalIgnoreCase))
            .OrderByDescending(r => Bitrate(r.Id)).ThenBy(r => r.Id, StringComparer.Ordinal)
            .Select(r => r.Id).FirstOrDefault();

    private static int Bitrate(string folder)
    {
        var at = folder.IndexOf("kbps", StringComparison.OrdinalIgnoreCase);
        if (at <= 0) return 0;
        var start = at;
        while (start > 0 && char.IsAsciiDigit(folder[start - 1])) start--;
        return int.TryParse(folder.AsSpan(start, at - start), out var n) ? n : 0;
    }
}

public sealed record StarterPackStatusDto(bool Running, int Total, int Done, int Imported, int Skipped,
    IReadOnlyList<string> Failures, DateTimeOffset? StartedAtUtc, DateTimeOffset? FinishedAtUtc);

/// <summary>منفّذ الحزمة في الخلفية — نسخة واحدة تعمل في كل مرة.</summary>
public interface IStarterAudioPackRunner
{
    StarterPackStatusDto Status { get; }

    /// <summary>يبدأ الاستيراد إن لم يكن جارياً؛ false إن كان جارياً بالفعل.</summary>
    bool TryStart(Guid requestedByUserId);
}

[RequireRoles(SanadRoles.ContentManager, RequireMfa = true)]
public sealed record StartStarterAudioPackCommand : ICommand<StarterPackStatusDto>;

public sealed class StartStarterAudioPackCommandHandler(IStarterAudioPackRunner runner, AccessContext access)
    : IRequestHandler<StartStarterAudioPackCommand, StarterPackStatusDto>
{
    public Task<StarterPackStatusDto> Handle(StartStarterAudioPackCommand request, CancellationToken cancellationToken)
    {
        runner.TryStart(access.UserId);
        return Task.FromResult(runner.Status);
    }
}

[RequireRoles(SanadRoles.ContentManager, RequireMfa = true)]
public sealed record GetStarterAudioPackStatusQuery : IQuery<StarterPackStatusDto>;

public sealed class GetStarterAudioPackStatusQueryHandler(IStarterAudioPackRunner runner) : IRequestHandler<GetStarterAudioPackStatusQuery, StarterPackStatusDto>
{
    public Task<StarterPackStatusDto> Handle(GetStarterAudioPackStatusQuery request, CancellationToken cancellationToken) =>
        Task.FromResult(runner.Status);
}

/// <summary>خطوة واحدة من الحزمة: ما يُجلب، وكيف يُسمّى ويُصنَّف.</summary>
public sealed record StarterPackItem(string Label, string SourceUrl, AudioTrackCategory Category, string Title, string? Description,
    Func<ILibraryCatalog, CancellationToken, Task<CatalogAudio>> Fetch);

/// <summary>منطق الاستيراد نفسه، في نطاق خدمات واحد لكل تشغيل — تستدعيه المهمة الخلفية.</summary>
public sealed class StarterAudioPackImporter(ILibraryCatalog catalog, FileUploadService uploads, IApplicationDbContext db,
    IContentPolicyChecker policy, IDateTime clock, IDirectorySearchCache cache)
{
    public async Task<IReadOnlyList<StarterPackItem>> PlanAsync(CancellationToken ct)
    {
        var items = new List<StarterPackItem>();
        var index = await catalog.GetCatalogAsync(ct);

        // قرّاء everyayah.com من الفهرس الحي: كلمة في المعرّف ← أفضل مجلد. فهرس فارغ ومصدره معلَن تعذّره ⇐ تعذّر واحد يُسجَّل
        var folders = new Dictionary<StarterAudioPack.PackReciter, string>();
        var extras = StarterAudioPack.Works.SelectMany(w => w.Reciters).Where(r => r.Folder is null).Distinct().ToList();
        if (index.AyahReciters.Count == 0)
        {
            if (index.Unavailable.Contains("everyayah.com"))
                items.Add(Missing("قرّاء everyayah.com الإضافيون", "فهرس everyayah.com غير متاح الآن؛ تُستورد الحزمة بالقرّاء الأساسيين وتُعاد بعد عودته."));
        }
        else
        {
            foreach (var reciter in extras)
            {
                if (StarterAudioPack.ResolveFolder(index.AyahReciters, reciter.Keyword!) is { } folder) folders[reciter] = folder;
                else items.Add(Missing(reciter.ArabicName, $"«{reciter.ArabicName}» غير موجود في فهرس everyayah.com الآن."));
            }
        }

        foreach (var work in StarterAudioPack.Works)
            foreach (var reciter in work.Reciters)
            {
                var folder = reciter.Folder ?? (folders.TryGetValue(reciter, out var f) ? f : null);
                if (folder is null) continue;
                var name = reciter.Folder is null ? reciter.ArabicName : RecitationReciters.All.First(r => r.Id == folder).Name;
                var title = $"{work.Title} — {name}";
                var source = StarterAudioPack.Source(folder, work.Passages, work.SourceTag);
                items.Add(new(title, source, AudioTrackCategory.QuranRecitation, title, work.Description,
                    (c, t) => c.FetchAyahSequenceAsync(folder, work.Passages, title, source, t, name)));
            }

        // الأذكار من فهرس حصن المسلم بالعنوان؛ ما لا يوجد في الفهرس يُسجَّل تعذّراً ولا يوقف البقية
        foreach (var wanted in StarterAudioPack.AdhkarTitles)
        {
            var entry = index.Adhkar.FirstOrDefault(a => a.Title.Contains(wanted, StringComparison.Ordinal));
            if (entry is null)
            {
                items.Add(Missing(wanted, $"«{wanted}» غير موجود في فهرس حصن المسلم الآن."));
                continue;
            }
            items.Add(AdhkarItem(entry));
        }
        foreach (var wanted in StarterAudioPack.OptionalAdhkarTitles)
            if (index.Adhkar.FirstOrDefault(a => a.Title.Contains(wanted, StringComparison.Ordinal)) is { } entry)
                items.Add(AdhkarItem(entry));
        return items;
    }

    private static StarterPackItem Missing(string label, string reason) =>
        new(label, $"missing:{label}", AudioTrackCategory.QuranRecitation, label, null, (_, _) => throw new InvalidOperationException(reason));

    private static StarterPackItem AdhkarItem(CatalogAdhkarDto entry)
    {
        var id = entry.Id;
        return new(entry.Title, $"hisnmuslim:{id}", AudioTrackCategory.Adhkar, entry.Title, null, (c, t) => c.FetchAdhkarAsync(id, t));
    }

    /// <summary>يستورد عنصراً واحداً؛ false إن كان مستورداً من قبل.</summary>
    public async Task<bool> ImportAsync(StarterPackItem item, Guid userId, CancellationToken ct)
    {
        if (!item.SourceUrl.StartsWith("hisnmuslim:", StringComparison.Ordinal) && await db.AudioTracks.AnyAsync(t => t.SourceUrl == item.SourceUrl, ct))
            return false;

        await using var audio = await item.Fetch(catalog, ct);
        if (await db.AudioTracks.AnyAsync(t => t.SourceUrl == audio.SourceUrl, ct)) return false;

        var file = await uploads.StoreAsync(userId, UploadKind.LibraryAudioImport, StoredFilePurpose.LibraryAudio, "library-audio",
            audio.Content, audio.Content.Length, ct);
        var track = AudioTrack.Create(ImportCatalogTrackCommandHandler.Pick(item.Title, audio.SuggestedTitle), audio.SourceLabel, item.Description,
            item.Category, file.StorageKey, file.ContentType, audio.DurationSeconds, userId, policy, audio.SourceUrl);
        track.Publish(policy, clock.UtcNow);
        db.AudioTracks.Add(track);
        await db.SaveChangesAsync(ct);
        await cache.InvalidateAsync(CacheKeys.LibraryPrefix, ct);
        return true;
    }
}
