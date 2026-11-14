using Sanad.Domain.Common;
using Sanad.Domain.RuqyahLibrary;

namespace Sanad.Domain.UnitTests;

/// <summary>بدائل بسيطة بلا مكتبات Mock — اختبارات Domain نقية.</summary>
internal sealed class ReversingEncryptor : IFieldEncryptor
{
    public string Encrypt(string plainText) => "enc:" + new string(plainText.Reverse().ToArray());
    public string Decrypt(string cipherText) => new(cipherText[4..].Reverse().ToArray());
}

internal sealed class KeywordPolicyChecker : IContentPolicyChecker
{
    public string? FindProhibitedClaim(string text) => text.Contains("مضمون", StringComparison.Ordinal) ? "محظور" : null;
}

internal static class Builders
{
    public static readonly DateTimeOffset Now = new(2026, 9, 1, 9, 0, 0, TimeSpan.Zero);
    public static readonly IContentPolicyChecker Policy = new KeywordPolicyChecker();

    public static AudioTrack Track(bool published)
    {
        var t = AudioTrack.Create("آية الكرسي", "تلاوة", null, AudioTrackCategory.QuranRecitation, $"k/{Guid.NewGuid()}.mp3", "audio/mpeg", 120, Guid.NewGuid(), Policy);
        if (published) t.Publish(Policy, Now);
        return t;
    }
}
