using System.Security.Cryptography;
using System.Text;
using FluentValidation;
using MediatR;
using Microsoft.EntityFrameworkCore;
using Sanad.Application.Common.Access;
using Sanad.Application.Common.Exceptions;
using Sanad.Application.Common.Interfaces;
using Sanad.Application.Common.Messaging;
using Sanad.Domain.Directory;
using Sanad.Domain.Exceptions;
using Sanad.Domain.Identity;
using Sanad.Domain.Verification;

namespace Sanad.Application.Modules.Verification;

/*
  انضمام الشيوخ بدعوة إدارية (ADR-0025): المنسق يتحقق بنفسه ثم يدعو، والشيخ يقبل من حسابه الذي أنشأه.
  القبول ينشئ توثيقاً معتمداً لسنة وملفاً (مسودة) ويمنح الدور — والنشر بعد الميثاق وإكمال الملف كأي مختص.
*/

internal static class InvitationCodes
{
    // بلا أحرف ملتبسة (0/O، 1/I/L): 31 حرفاً × 12 ≈ 59 بت
    private const string Alphabet = "ABCDEFGHJKMNPQRSTUVWXYZ23456789";

    public static string New()
    {
        Span<char> code = stackalloc char[12];
        for (var i = 0; i < code.Length; i++) code[i] = Alphabet[RandomNumberGenerator.GetInt32(Alphabet.Length)];
        return new string(code);
    }

    /// <summary>يقبل الرمز بأحرف صغيرة أو بشرطات أو مسافات كما قد يكتبه الشيخ.</summary>
    public static string Hash(string code)
    {
        var normalized = new string(code.Where(char.IsLetterOrDigit).Select(char.ToUpperInvariant).ToArray());
        return Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(normalized)));
    }
}

public sealed record ProviderInvitationDto(Guid Id, string DisplayName, string DeclaredTitle, string PractitionerType, string Method,
    string VerificationNote, string Status, DateTimeOffset CreatedAtUtc, DateTimeOffset ExpiresAtUtc, bool IsExpired, DateTimeOffset? AcceptedAtUtc)
{
    public static ProviderInvitationDto From(ProviderInvitation i, DateTimeOffset now) => new(i.Id, i.DisplayName, i.DeclaredTitle,
        i.PractitionerType.ToString(), i.Method.ToString(), i.VerificationNote, i.Status.ToString(), i.CreatedAtUtc, i.ExpiresAtUtc,
        i.Status == ProviderInvitationStatus.Pending && now >= i.ExpiresAtUtc, i.AcceptedAtUtc);
}

/// <summary>الرمز يُعاد هنا مرة واحدة فقط — لا يُخزَّن إلا بالـ Hash.</summary>
public sealed record CreatedProviderInvitationDto(ProviderInvitationDto Invitation, string Code);

// ── إنشاء دعوة ───────────────────────────────────────────────────────────────
[RequireRoles(SanadRoles.Coordinator, RequireMfa = true)]
public sealed record CreateProviderInvitationCommand(string DisplayName, string DeclaredTitle, AdministrativeVerificationMethod Method,
    string VerificationNote, PractitionerType PractitionerType = PractitionerType.ReligiousPractitioner) : ICommand<CreatedProviderInvitationDto>;

public sealed class CreateProviderInvitationCommandValidator : AbstractValidator<CreateProviderInvitationCommand>
{
    public CreateProviderInvitationCommandValidator()
    {
        RuleFor(x => x.DisplayName).NotEmpty().MaximumLength(150);
        RuleFor(x => x.DeclaredTitle).NotEmpty().MaximumLength(200);
        RuleFor(x => x.VerificationNote).NotEmpty().MaximumLength(1000).WithMessage("اكتب كيف تحققت منه: من زكّاه، ومتى قوبل.");
        RuleFor(x => x.Method).IsInEnum();
        RuleFor(x => x.PractitionerType).IsInEnum();
    }
}

public sealed class CreateProviderInvitationCommandHandler(IApplicationDbContext db, AccessContext access, IDateTime clock, IAuditLogger audit)
    : IRequestHandler<CreateProviderInvitationCommand, CreatedProviderInvitationDto>
{
    public async Task<CreatedProviderInvitationDto> Handle(CreateProviderInvitationCommand request, CancellationToken cancellationToken)
    {
        var code = InvitationCodes.New();
        var now = clock.UtcNow;
        var invitation = ProviderInvitation.Create(access.UserId, request.PractitionerType, request.DisplayName, request.DeclaredTitle,
            request.Method, request.VerificationNote, InvitationCodes.Hash(code), now);
        db.ProviderInvitations.Add(invitation);
        await db.SaveChangesAsync(cancellationToken);
        await audit.LogAsync("Verification.ProviderInvitationCreated", "ProviderInvitation", invitation.Id, new { Method = request.Method.ToString() }, ct: cancellationToken);
        return new CreatedProviderInvitationDto(ProviderInvitationDto.From(invitation, now), code);
    }
}

// ── قائمة الدعوات ─────────────────────────────────────────────────────────────
[RequireRoles(SanadRoles.Coordinator, RequireMfa = true)]
public sealed record GetProviderInvitationsQuery : IQuery<IReadOnlyList<ProviderInvitationDto>>;

public sealed class GetProviderInvitationsQueryHandler(IApplicationDbContext db, IDateTime clock)
    : IRequestHandler<GetProviderInvitationsQuery, IReadOnlyList<ProviderInvitationDto>>
{
    public async Task<IReadOnlyList<ProviderInvitationDto>> Handle(GetProviderInvitationsQuery request, CancellationToken cancellationToken)
    {
        var now = clock.UtcNow;
        var list = await db.ProviderInvitations.AsNoTracking().OrderByDescending(i => i.CreatedAtUtc).Take(200).ToListAsync(cancellationToken);
        return list.Select(i => ProviderInvitationDto.From(i, now)).ToList();
    }
}

// ── إلغاء دعوة لم تُقبل ───────────────────────────────────────────────────────
[RequireRoles(SanadRoles.Coordinator, RequireMfa = true)]
public sealed record RevokeProviderInvitationCommand(Guid Id) : ICommand<ProviderInvitationDto>;

public sealed class RevokeProviderInvitationCommandHandler(IApplicationDbContext db, IDateTime clock, IAuditLogger audit)
    : IRequestHandler<RevokeProviderInvitationCommand, ProviderInvitationDto>
{
    public async Task<ProviderInvitationDto> Handle(RevokeProviderInvitationCommand request, CancellationToken cancellationToken)
    {
        var invitation = await db.ProviderInvitations.FirstOrDefaultAsync(i => i.Id == request.Id, cancellationToken)
            ?? throw new NotFoundException("الدعوة", request.Id);
        invitation.Revoke(clock.UtcNow);
        await db.SaveChangesAsync(cancellationToken);
        await audit.LogAsync("Verification.ProviderInvitationRevoked", "ProviderInvitation", invitation.Id, ct: cancellationToken);
        return ProviderInvitationDto.From(invitation, clock.UtcNow);
    }
}

// ── قبول الدعوة من حساب الشيخ ─────────────────────────────────────────────────
public sealed record AcceptProviderInvitationCommand(string Code) : ICommand<AcceptedProviderInvitationDto>;

public sealed record AcceptedProviderInvitationDto(Guid ProviderProfileId);

public sealed class AcceptProviderInvitationCommandValidator : AbstractValidator<AcceptProviderInvitationCommand>
{
    public AcceptProviderInvitationCommandValidator() => RuleFor(x => x.Code).NotEmpty().MaximumLength(40);
}

public sealed class AcceptProviderInvitationCommandHandler(IApplicationDbContext db, IIdentityService identity, AccessContext access,
    IDateTime clock, IAuditLogger audit) : IRequestHandler<AcceptProviderInvitationCommand, AcceptedProviderInvitationDto>
{
    public async Task<AcceptedProviderInvitationDto> Handle(AcceptProviderInvitationCommand request, CancellationToken cancellationToken)
    {
        var userId = access.UserId;
        var now = clock.UtcNow;
        var hash = InvitationCodes.Hash(request.Code);
        // رسالة واحدة لكل حالات الرفض، فلا يُستدل بها على وجود رمز
        var invitation = await db.ProviderInvitations.FirstOrDefaultAsync(i => i.CodeHash == hash, cancellationToken);
        if (invitation is null || !invitation.IsOpen(now))
        {
            await audit.LogAsync("Verification.ProviderInvitationAcceptFailed", "ProviderInvitation", invitation?.Id, succeeded: false, ct: cancellationToken);
            throw new DomainException("رمز الدعوة غير صالح أو منتهٍ.", "invalid_invitation");
        }
        if (await db.ProviderProfiles.AnyAsync(p => p.UserId == userId, cancellationToken))
            throw new DomainException("لديك ملف مختص قائم بالفعل.", "invalid_invitation");

        var record = VerificationRecord.FromAcceptedInvitation(invitation, userId, now);
        var profile = ProviderProfile.CreateFromApprovedUpgrade(record, invitation.DisplayName, now);
        invitation.Accept(userId, profile.Id, now);
        db.VerificationRecords.Add(record);
        db.ProviderProfiles.Add(profile);
        await db.SaveChangesAsync(cancellationToken);

        // المنح باسم منشئ الدعوة: سجل التدقيق يربط الدور بالمنسق الذي تحقق
        await identity.AssignRoleAsync(userId, SanadRole.Practitioner, invitation.CreatedByUserId, cancellationToken);
        await audit.LogAsync("Verification.ProviderInvitationAccepted", "ProviderInvitation", invitation.Id, new { ProviderProfileId = profile.Id }, ct: cancellationToken);
        return new AcceptedProviderInvitationDto(profile.Id);
    }
}
