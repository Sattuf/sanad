using System.Reflection;
using FluentAssertions;
using Sanad.Domain.Common;
using Sanad.Domain.Exceptions;
using Sanad.Domain.Identity;
using Sanad.Domain.RuqyahLibrary;
using static Sanad.Domain.UnitTests.Builders;

namespace Sanad.Domain.UnitTests;

public class LibraryTests
{
    [Fact]
    public void Share_link_only_for_published_track()
    {
        var act = () => SharedContentLink.Create(Track(published: false), Guid.NewGuid());
        act.Should().Throw<DomainException>();
    }

    [Fact]
    public void Share_code_is_random_and_fixed_length()
    {
        var track = Track(published: true);
        var codes = Enumerable.Range(0, 50).Select(_ => SharedContentLink.Create(track, null).ShortCode).ToList();
        codes.Should().OnlyHaveUniqueItems();
        codes.Should().AllSatisfy(c => c.Should().HaveLength(SharedContentLink.ShortCodeLength));
    }

    [Fact]
    public void Track_with_prohibited_description_cannot_be_created()
    {
        var act = () => AudioTrack.Create("رقية", "مصدر", "شفاء مضمون من كل داء", AudioTrackCategory.Dua, "k/x.mp3", "audio/mpeg", 60, Guid.NewGuid(), Policy);
        act.Should().Throw<ContentPolicyViolationException>();
    }

    [Fact]
    public void YouTube_track_may_have_unknown_duration_but_stored_audio_may_not()
    {
        var video = AudioTrack.CreateFromYouTube("تلاوة", "قناة سند", null, AudioTrackCategory.QuranRecitation, "dQw4w9WgXcQ", 0, Guid.NewGuid(), Policy);
        video.MediaKind.Should().Be(AudioTrackMediaKind.YouTube);
        video.AudioStorageKey.Should().BeNull();
        video.SourceUrl.Should().Be("https://www.youtube.com/watch?v=dQw4w9WgXcQ");

        var stored = () => AudioTrack.Create("تلاوة", "مصدر", null, AudioTrackCategory.QuranRecitation, "k/x.mp3", "audio/mpeg", 0, Guid.NewGuid(), Policy);
        stored.Should().Throw<DomainException>();
    }

    [Theory]
    [InlineData("short")]
    [InlineData("dQw4w9WgXcQ?x")]
    [InlineData("<script>abc")]
    public void YouTube_track_rejects_invalid_video_id(string videoId)
    {
        var act = () => AudioTrack.CreateFromYouTube("تلاوة", "قناة", null, AudioTrackCategory.Dua, videoId, 0, Guid.NewGuid(), Policy);
        act.Should().Throw<DomainException>();
    }

    [Theory]
    [InlineData("http://everyayah.com/data/x/001001.mp3")]
    [InlineData("javascript:alert(1)")]
    public void Track_source_url_must_be_https(string url)
    {
        var act = () => AudioTrack.Create("تلاوة", "مصدر", null, AudioTrackCategory.Dua, "k/x.mp3", "audio/mpeg", 60, Guid.NewGuid(), Policy, url);
        act.Should().Throw<DomainException>();
    }
}

/// <summary>SKILL.md البند 2 و7: لا تصنيف لحالة المستفيد، ولا أي كيان مالي — فحص بنيوي على كامل طبقة Domain.</summary>
public class ArchitecturalGuardrailTests
{
    private static readonly string[] ForbiddenFragments =
    [
        "محسود", "ممسوس", "مسحور", "Diagnos", "Possess", "Envied", "Bewitch", "Treatment", "Cure", "Payment", "Subscription", "Price", "FinanceOfficer",
    ];

    [Fact]
    public void Domain_has_no_classification_diagnosis_or_financial_concepts()
    {
        var assembly = typeof(BaseEntity).Assembly;
        var names = assembly.GetTypes().SelectMany(t => new[] { t.Name }
            .Concat(t.GetProperties(BindingFlags.Public | BindingFlags.Instance | BindingFlags.Static).Select(p => p.Name))
            .Concat(t.IsEnum ? Enum.GetNames(t) : [])).ToList();

        foreach (var fragment in ForbiddenFragments)
            names.Should().NotContain(n => n.Contains(fragment, StringComparison.OrdinalIgnoreCase), $"«{fragment}» ممنوع في Domain");
    }

    [Fact]
    public void Domain_references_no_infrastructure_assembly()
    {
        var refs = typeof(BaseEntity).Assembly.GetReferencedAssemblies().Select(a => a.Name!).ToList();
        refs.Should().NotContain(r => r.StartsWith("Microsoft.EntityFrameworkCore", StringComparison.Ordinal) ||
                                      r.StartsWith("Microsoft.AspNetCore", StringComparison.Ordinal) ||
                                      r.StartsWith("Sanad.", StringComparison.Ordinal));
    }
}
