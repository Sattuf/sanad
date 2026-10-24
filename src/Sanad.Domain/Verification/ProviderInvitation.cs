using Sanad.Domain.Common;
using Sanad.Domain.Exceptions;
using Sanad.Domain.Identity;

namespace Sanad.Domain.Verification;

/// <summary>كيف تحققت الإدارة من الشيخ بنفسها، بدل المستند (ADR-0025).</summary>
public enum AdministrativeVerificationMethod { InPersonInterview, PhoneInterview, PersonalEndorsement }

public enum ProviderInvitationStatus { Pending, Accepted, Revoked }

public sealed record ProviderInvitationAcceptedEvent(Guid InvitationId, Guid UserId, Guid ProviderProfileId) : IDomainEvent;

/// <summary>
/// دعوة إدارية لشيخ تحققت منه الإدارة مباشرة (ADR-0025). الرمز لا يُخزَّن إلا بالـ Hash ويُعرض مرة واحدة،
/// ويقبلها الشيخ من حسابه الذي أنشأه بنفسه — لا يُحقن الدور في قاعدة البيانات (ADR-0003).
/// </summary>
public sealed class ProviderInvitation : BaseEntity, IAggregateRoot
{
    public static readonly TimeSpan Lifetime = TimeSpan.FromDays(14);

    private ProviderInvitation() { }

    public Guid CreatedByUserId { get; private set; }
    public PractitionerType PractitionerType { get; private set; }
    public string DisplayName { get; private set; } = null!;
    public string DeclaredTitle { get; private set; } = null!;
    public AdministrativeVerificationMethod Method { get; private set; }

    /// <summary>ملاحظة داخلية لفريق العمل فقط: من زكّاه، ومتى قوبل — لا تظهر للشيخ ولا للعموم.</summary>
    public string VerificationNote { get; private set; } = null!;
    public string CodeHash { get; private set; } = null!;
    public DateTimeOffset ExpiresAtUtc { get; private set; }
    public ProviderInvitationStatus Status { get; private set; } = ProviderInvitationStatus.Pending;
    public Guid? AcceptedByUserId { get; private set; }
    public DateTimeOffset? AcceptedAtUtc { get; private set; }
    public DateTimeOffset? RevokedAtUtc { get; private set; }

    public static ProviderInvitation Create(Guid coordinatorId, PractitionerType type, string displayName, string declaredTitle,
        AdministrativeVerificationMethod method, string verificationNote, string codeHash, DateTimeOffset nowUtc)
    {
        if (!Enum.IsDefined(type)) throw new DomainException("نوع الممارسة غير معروف.");
        if (!Enum.IsDefined(method)) throw new DomainException("طريقة التحقق غير معروفة.");
        return new ProviderInvitation
        {
            CreatedByUserId = Guard.NotEmpty(coordinatorId, "المنسق"),
            PractitionerType = type,
            DisplayName = Guard.Required(displayName, "الاسم الظاهر", 150),
            DeclaredTitle = Guard.Required(declaredTitle, "اللقب المهني", 200),
            Method = method,
            VerificationNote = Guard.Required(verificationNote, "ملاحظة التحقق", 1000),
            CodeHash = Guard.Required(codeHash, "رمز الدعوة", 128),
            CreatedAtUtc = nowUtc,
            ExpiresAtUtc = nowUtc.Add(Lifetime),
        };
    }

    public bool IsOpen(DateTimeOffset nowUtc) => Status == ProviderInvitationStatus.Pending && nowUtc < ExpiresAtUtc;

    public void Accept(Guid userId, Guid providerProfileId, DateTimeOffset nowUtc)
    {
        if (!IsOpen(nowUtc)) throw new DomainException("رمز الدعوة غير صالح أو منتهٍ.", "invalid_invitation");
        if (userId == CreatedByUserId) throw new DomainException("لا يقبل المنسق دعوة أنشأها بنفسه.", "invalid_invitation");
        Status = ProviderInvitationStatus.Accepted;
        AcceptedByUserId = Guard.NotEmpty(userId, "المستخدم");
        AcceptedAtUtc = nowUtc;
        Raise(new ProviderInvitationAcceptedEvent(Id, userId, providerProfileId));
    }

    public void Revoke(DateTimeOffset nowUtc)
    {
        if (Status != ProviderInvitationStatus.Pending) throw new DomainException("لا تُلغى إلا دعوة لم تُقبل.", "invalid_state");
        Status = ProviderInvitationStatus.Revoked;
        RevokedAtUtc = nowUtc;
    }
}
