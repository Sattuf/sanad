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
    /// <summary>قرّاء الحزمة — من مجلدات everyayah.com المعتمدة في <see cref="RecitationReciters"/>.</summary>
    public static readonly string[] Reciters = ["Alafasy_128kbps", "Husary_128kbps", "Minshawy_Murattal_128kbps"];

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

    /// <summary>أبواب حصن المسلم الصوتية المطلوبة — تُطابَق بعناوين الفهرس.</summary>
    public static readonly string[] AdhkarTitles = ["أذكار الصباح والمساء", "أذكار النوم"];

    public const string RuqyahDescription =
        "آيات الرقية الشرعية في «سند» متتابعة في مقطع واحد: الفاتحة، وأول البقرة وآية الكرسي وخواتيمها، وآيات إبطال السحر من الأعراف ويونس وطه، "
        + "وخواتيم المؤمنون، وأول الصافات، والجن، والمعوّذات.";

    public const string BaqarahDescription = "سورة البقرة كاملة — «إن الشيطان ينفر من البيت الذي تُقرأ فيه سورة البقرة» (صحيح مسلم 780).";

    public static string RuqyahSource(string reciter) => $"https://everyayah.com/data/{reciter}/#ruqyah-sanad-v1";

    // بصيغة رابط استيراد النطاق نفسه، فيتعرّف التكرار حتى لو استوردها المدير يدوياً
    public static string BaqarahSource(string reciter) => $"https://everyayah.com/data/{reciter}/#002001-002286";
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
        foreach (var folder in StarterAudioPack.Reciters)
        {
            var name = RecitationReciters.All.First(r => r.Id == folder).Name;
            var ruqyahTitle = $"الرقية الشرعية كاملة — {name}";
            var ruqyahSource = StarterAudioPack.RuqyahSource(folder);
            items.Add(new(ruqyahTitle, ruqyahSource, AudioTrackCategory.QuranRecitation, ruqyahTitle, StarterAudioPack.RuqyahDescription,
                (c, t) => c.FetchAyahSequenceAsync(folder, StarterAudioPack.RuqyahVerses, ruqyahTitle, ruqyahSource, t)));

            var baqarahTitle = $"سورة البقرة كاملة — {name}";
            var baqarahSource = StarterAudioPack.BaqarahSource(folder);
            items.Add(new(baqarahTitle, baqarahSource, AudioTrackCategory.QuranRecitation, baqarahTitle, StarterAudioPack.BaqarahDescription,
                (c, t) => c.FetchAyahSequenceAsync(folder, [new AyahPassage(2, 1, QuranAyahCounts.Of(2))], baqarahTitle, baqarahSource, t)));
        }

        // الأذكار من فهرس حصن المسلم بالعنوان؛ ما لا يوجد في الفهرس يُسجَّل تعذّراً ولا يوقف البقية
        var index = await catalog.GetCatalogAsync(ct);
        foreach (var wanted in StarterAudioPack.AdhkarTitles)
        {
            var entry = index.Adhkar.FirstOrDefault(a => a.Title.Contains(wanted, StringComparison.Ordinal));
            if (entry is null)
            {
                items.Add(new(wanted, $"missing:{wanted}", AudioTrackCategory.Adhkar, wanted, null,
                    (_, _) => throw new InvalidOperationException($"«{wanted}» غير موجود في فهرس حصن المسلم الآن.")));
                continue;
            }
            var id = entry.Id;
            items.Add(new(entry.Title, $"hisnmuslim:{id}", AudioTrackCategory.Adhkar, entry.Title, null, (c, t) => c.FetchAdhkarAsync(id, t)));
        }
        return items;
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
