using FluentAssertions;
using Sanad.Application.Modules.RuqyahLibrary;

namespace Sanad.Application.UnitTests;

public sealed class StarterAudioPackTests
{
    private static readonly CatalogAyahReciterDto[] Everyayah =
    [
        new("Abdurrahmaan_As-Sudais_64kbps", "Abdurrahmaan As-Sudais (64kbps)"),
        new("Abdurrahmaan_As-Sudais_192kbps", "Abdurrahmaan As-Sudais (192kbps)"),
        new("Saood_ash-Shuraym_128kbps", "Saood ash-Shuraym (128kbps)"),
        new("Maher_AlMuaiqly_128kbps", "Maher Al Muaiqly (128kbps)"),
        new("Yasser_Ad-Dussary_128kbps", "Yasser Ad-Dussary (128kbps)"),
        new("Ghamadi_40kbps", "Saad Al-Ghamdi (40kbps)"),
        new("Nasser_Alqatami_128kbps", "Nasser Alqatami (128kbps)"),
        new("Hani_Rifai_192kbps", "Hani Rifai (192kbps)"),
        new("Ahmed_ibn_Ali_al-Ajamy_128kbps_ketaballah.net", "Ahmed ibn Ali al-Ajamy (128kbps)"),
        new("Alafasy_128kbps", "Alafasy (128kbps)"),
    ];

    [Fact]
    public void Folder_is_resolved_by_keyword_preferring_the_highest_bitrate()
    {
        StarterAudioPack.ResolveFolder(Everyayah, "Sudais").Should().Be("Abdurrahmaan_As-Sudais_192kbps");
        StarterAudioPack.ResolveFolder(Everyayah, "shuraym").Should().Be("Saood_ash-Shuraym_128kbps");
        StarterAudioPack.ResolveFolder(Everyayah, "Ajamy").Should().Be("Ahmed_ibn_Ali_al-Ajamy_128kbps_ketaballah.net");
        StarterAudioPack.ResolveFolder(Everyayah, "NoSuchReciter").Should().BeNull();
    }

    [Fact]
    public void Every_extra_reciter_keyword_resolves_in_a_catalog_that_has_them()
    {
        var keywords = StarterAudioPack.Works.SelectMany(w => w.Reciters).Where(r => r.Folder is null).Select(r => r.Keyword!).Distinct();
        foreach (var keyword in keywords)
            StarterAudioPack.ResolveFolder(Everyayah, keyword).Should().NotBeNull(keyword);
    }

    [Fact]
    public void Works_cover_valid_passages_within_the_merge_limit_and_have_unique_titles_per_reciter()
    {
        foreach (var work in StarterAudioPack.Works)
        {
            work.Passages.Should().NotBeEmpty(work.Title);
            foreach (var p in work.Passages)
            {
                p.Surah.Should().BeInRange(1, 114);
                p.FromAyah.Should().BeGreaterThanOrEqualTo(1);
                p.ToAyah.Should().BeInRange(p.FromAyah, QuranAyahCounts.Of(p.Surah), work.Title);
            }
            work.Passages.Sum(p => p.ToAyah - p.FromAyah + 1).Should().BeLessThanOrEqualTo(300, work.Title);
            work.Reciters.Select(r => r.ArabicName).Should().OnlyHaveUniqueItems(work.Title);
            if (work.Passages.Select(p => p.Surah).Distinct().Count() > 1) work.SourceTag.Should().NotBeNull(work.Title);
        }
        StarterAudioPack.Works.Select(w => w.Title).Should().OnlyHaveUniqueItems();
    }

    [Fact]
    public void Sources_match_the_formats_used_by_manual_imports_so_duplicates_are_recognised()
    {
        StarterAudioPack.Source("Alafasy_128kbps", [new(2, 1, 286)], null).Should().Be("https://everyayah.com/data/Alafasy_128kbps/#002001-002286");
        StarterAudioPack.Source("Alafasy_128kbps", [new(2, 255, 255)], null).Should().Be("https://everyayah.com/data/Alafasy_128kbps/002255.mp3");
        StarterAudioPack.Source("Alafasy_128kbps", StarterAudioPack.RuqyahVerses, "ruqyah-sanad-v1").Should().Be("https://everyayah.com/data/Alafasy_128kbps/#ruqyah-sanad-v1");
    }

    [Fact]
    public async Task Plan_adds_resolved_reciters_and_reports_the_ones_the_index_lacks()
    {
        var withoutAjamy = Everyayah.Where(r => !r.Id.Contains("Ajamy", StringComparison.Ordinal)).ToArray();
        var plan = await new StarterAudioPackImporter(new IndexOnly(withoutAjamy, []), null!, null!, null!, null!, null!).PlanAsync(default);

        plan.Should().Contain(i => i.Title == "آية الكرسي — عبد الرحمن السديس" && i.SourceUrl == "https://everyayah.com/data/Abdurrahmaan_As-Sudais_192kbps/002255.mp3");
        plan.Should().Contain(i => i.Title == "سورة الملك — سعود الشريم");
        plan.Where(i => i.SourceUrl.StartsWith("missing:", StringComparison.Ordinal)).Select(i => i.Label).Should().Contain("أحمد العجمي")
            .And.NotContain("عبد الرحمن السديس");
        plan.Where(i => i.Category == Sanad.Domain.RuqyahLibrary.AudioTrackCategory.QuranRecitation && !i.SourceUrl.StartsWith("missing:", StringComparison.Ordinal))
            .Select(i => i.SourceUrl).Should().OnlyHaveUniqueItems();
    }

    [Fact]
    public async Task Plan_with_an_unavailable_everyayah_keeps_the_core_reciters_and_records_one_failure()
    {
        var plan = await new StarterAudioPackImporter(new IndexOnly([], ["everyayah.com"]), null!, null!, null!, null!, null!).PlanAsync(default);

        plan.Count(i => i.SourceUrl.StartsWith("missing:", StringComparison.Ordinal) && i.Label.Contains("everyayah", StringComparison.Ordinal)).Should().Be(1);
        plan.Should().Contain(i => i.Title == "الرقية الشرعية كاملة — مشاري راشد العفاسي");
        plan.Should().NotContain(i => i.Title.Contains("السديس", StringComparison.Ordinal));
    }

    private sealed class IndexOnly(IReadOnlyList<CatalogAyahReciterDto> reciters, IReadOnlyList<string> unavailable) : ILibraryCatalog
    {
        public Task<LibraryCatalogDto> GetCatalogAsync(CancellationToken ct) =>
            Task.FromResult(new LibraryCatalogDto([], [], reciters, [new CatalogAdhkarDto(1, "أذكار الصباح والمساء"), new CatalogAdhkarDto(2, "أذكار النوم")], unavailable, []));

        public Task<CatalogAudio> FetchSurahAsync(int reciterId, int moshafId, int surah, CancellationToken ct) => throw new NotSupportedException();
        public Task<CatalogAudio> FetchAyatAsync(string ayahReciterId, int surah, int fromAyah, int toAyah, CancellationToken ct) => throw new NotSupportedException();
        public Task<CatalogAudio> FetchAyahSequenceAsync(string reciterFolder, IReadOnlyList<AyahPassage> passages, string title, string sourceUrl, CancellationToken ct,
            string? reciterName = null) => throw new NotSupportedException();
        public Task<CatalogAudio> FetchAyahAsync(string reciterFolder, int surah, int ayah, CancellationToken ct) => throw new NotSupportedException();
        public Task<CatalogAudio> FetchAdhkarAsync(int adhkarId, CancellationToken ct) => throw new NotSupportedException();
    }
}
