using System.Text.RegularExpressions;
using Sanad.Domain.Common;
using Sanad.Domain.Exceptions;

namespace Sanad.Domain.Ruqyah;

/// <summary>
/// مجموع ذكرٍ واحد للمستخدم عبر حياة التطبيق (مثلاً: كم مرة قال «أستغفر الله» في سند)، يتابعه من أي جهاز ويصفّره متى شاء.
/// شخصي بالكامل: لا يراه أحد غيره، ولا يُستخدم في أي ترتيب أو مقارنة، ويُحذف مع حذف الحساب.
/// الأجهزة ترسل <b>زيادات</b> لا مجاميع، فلا يضيع عدّ جهازين يعملان معاً.
/// </summary>
public sealed partial class DhikrTally : BaseEntity
{
    /// <summary>أقصى زيادة في طلب واحد لذكر واحد — جلسة ذكر طويلة جداً، لا أكثر.</summary>
    public const int MaxIncrement = 100_000;

    /// <summary>سقف المجموع: يحمي من قيم عبثية، وهو أكبر من عمر إنسان من الذكر.</summary>
    public const long MaxTotal = 1_000_000_000;

    private DhikrTally() { }

    public Guid UserId { get; private set; }
    public string DhikrKey { get; private set; } = null!;
    public long Total { get; private set; }

    /// <summary>آخر تصفير — يعرض للمستخدم «منذ متى» يحسب.</summary>
    public DateTimeOffset? ResetAtUtc { get; private set; }

    public static DhikrTally Start(Guid userId, string dhikrKey, DateTimeOffset nowUtc) => new()
    {
        UserId = Guard.NotEmpty(userId, "المستخدم"),
        DhikrKey = ValidKey(dhikrKey),
        CreatedAtUtc = nowUtc,
    };

    public void Add(int count, DateTimeOffset nowUtc)
    {
        if (count is < 1 or > MaxIncrement) throw new DomainException("عدد الذكر غير صالح.");
        Total = Math.Min(MaxTotal, Total + count);
        UpdatedAtUtc = nowUtc;
    }

    public void Reset(DateTimeOffset nowUtc)
    {
        Total = 0;
        ResetAtUtc = nowUtc;
        UpdatedAtUtc = nowUtc;
    }

    public static bool IsValidKey(string? value) => value is not null && KeyPattern().IsMatch(value);

    private static string ValidKey(string? value) =>
        IsValidKey(value) ? value! : throw new DomainException("معرّف الذكر غير صالح.");

    [GeneratedRegex("^[a-z0-9][a-z0-9-]{0,39}$")]
    private static partial Regex KeyPattern();
}
