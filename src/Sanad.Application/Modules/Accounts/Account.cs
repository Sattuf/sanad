using FluentValidation;
using MediatR;
using Microsoft.EntityFrameworkCore;
using Sanad.Application.Common.Access;
using Sanad.Application.Common.Exceptions;
using Sanad.Application.Common.Interfaces;
using Sanad.Application.Common.Messaging;
using Sanad.Domain.Audit;
using Sanad.Domain.Common;
using Sanad.Domain.Consent;
using Sanad.Domain.Identity;

namespace Sanad.Application.Modules.Accounts;

public sealed record MyProfileDto(Guid Id, string? Email, bool EmailConfirmed, string? PhoneNumber, string DisplayName, IReadOnlyList<string> Roles,
    bool TwoFactorEnabled, IReadOnlyList<string> ActiveConsents, int? QuietHoursStartHourUtc, int? QuietHoursEndHourUtc);

public sealed record GetMyProfileQuery : IQuery<MyProfileDto>;

public sealed class GetMyProfileQueryHandler(IIdentityService identity, IApplicationDbContext db, AccessContext access)
    : IRequestHandler<GetMyProfileQuery, MyProfileDto>
{
    public async Task<MyProfileDto> Handle(GetMyProfileQuery request, CancellationToken cancellationToken)
    {
        var user = await identity.GetUserAsync(access.UserId, cancellationToken) ?? throw new UnauthenticatedException();
        var consents = await db.ConsentRecords.AsNoTracking()
            .Where(c => c.UserId == user.Id && c.RevokedAtUtc == null).Select(c => c.Type).Distinct().ToListAsync(cancellationToken);

        return new MyProfileDto(user.Id, user.Email, user.EmailConfirmed, user.PhoneNumber, user.DisplayName, user.Roles, user.TwoFactorEnabled,
            consents.Select(c => c.ToString()).ToList(), user.QuietHoursStartHourUtc, user.QuietHoursEndHourUtc);
    }
}

public sealed record UpdateMyProfileCommand(string DisplayName) : ICommand<Unit>;

public sealed class UpdateMyProfileCommandValidator : AbstractValidator<UpdateMyProfileCommand>
{
    public UpdateMyProfileCommandValidator() => RuleFor(x => x.DisplayName).NotEmpty().MaximumLength(100);
}

public sealed class UpdateMyProfileCommandHandler(IIdentityService identity, AccessContext access) : IRequestHandler<UpdateMyProfileCommand, Unit>
{
    public async Task<Unit> Handle(UpdateMyProfileCommand request, CancellationToken cancellationToken)
    {
        await identity.UpdateDisplayNameAsync(access.UserId, request.DisplayName.Trim(), cancellationToken);
        return Unit.Value;
    }
}

// ── تفضيلات الخصوصية والإشعارات ──────────────────────────────────────────────────
public sealed record UpdatePrivacyPreferencesCommand(int? QuietHoursStartHourUtc, int? QuietHoursEndHourUtc) : ICommand<Unit>;

public sealed class UpdatePrivacyPreferencesCommandValidator : AbstractValidator<UpdatePrivacyPreferencesCommand>
{
    public UpdatePrivacyPreferencesCommandValidator()
    {
        RuleFor(x => x.QuietHoursStartHourUtc).InclusiveBetween(0, 23).When(x => x.QuietHoursStartHourUtc is not null);
        RuleFor(x => x.QuietHoursEndHourUtc).InclusiveBetween(0, 23).When(x => x.QuietHoursEndHourUtc is not null);
        RuleFor(x => x).Must(x => (x.QuietHoursStartHourUtc is null) == (x.QuietHoursEndHourUtc is null))
            .WithMessage("حدّد بداية ونهاية ساعات الهدوء معاً، أو اتركهما فارغتين.");
    }
}

public sealed class UpdatePrivacyPreferencesCommandHandler(IIdentityService identity, AccessContext access) : IRequestHandler<UpdatePrivacyPreferencesCommand, Unit>
{
    public async Task<Unit> Handle(UpdatePrivacyPreferencesCommand request, CancellationToken cancellationToken)
    {
        await identity.UpdatePrivacyPreferencesAsync(access.UserId, request.QuietHoursStartHourUtc, request.QuietHoursEndHourUtc, cancellationToken);
        return Unit.Value;
    }
}

// ── إدارة الأدوار: SystemAdmin فقط، بجلسة 2FA ───────────────────────────────────
[RequireRoles(SanadRoles.SystemAdmin, RequireMfa = true)]
public sealed record AssignRoleCommand(Guid UserId, SanadRole Role) : ICommand<Unit>;

public sealed class AssignRoleCommandValidator : AbstractValidator<AssignRoleCommand>
{
    public AssignRoleCommandValidator()
    {
        RuleFor(x => x.UserId).NotEmpty();
        RuleFor(x => x.Role).IsInEnum()
            .Must(r => SanadRoles.AssignableByAdmin.Contains(r))
            .WithMessage("هذا الدور لا يُمنح من واجهة الإدارة (SystemAdmin عبر Bootstrap فقط).");
    }
}

public sealed class AssignRoleCommandHandler(IIdentityService identity, AccessContext access) : IRequestHandler<AssignRoleCommand, Unit>
{
    public async Task<Unit> Handle(AssignRoleCommand request, CancellationToken cancellationToken)
    {
        if (request.UserId == access.UserId) throw new ForbiddenAccessException("لا يمكن منح دور لنفسك.");
        await identity.AssignRoleAsync(request.UserId, request.Role, access.UserId, cancellationToken);
        return Unit.Value;
    }
}

[RequireRoles(SanadRoles.SystemAdmin, RequireMfa = true)]
public sealed record RemoveRoleCommand(Guid UserId, SanadRole Role) : ICommand<Unit>;

public sealed class RemoveRoleCommandValidator : AbstractValidator<RemoveRoleCommand>
{
    public RemoveRoleCommandValidator()
    {
        RuleFor(x => x.UserId).NotEmpty();
        RuleFor(x => x.Role).IsInEnum().Must(r => SanadRoles.AssignableByAdmin.Contains(r))
            .WithMessage("هذا الدور لا يُسحب من واجهة الإدارة.");
    }
}

public sealed class RemoveRoleCommandHandler(IIdentityService identity, AccessContext access) : IRequestHandler<RemoveRoleCommand, Unit>
{
    public async Task<Unit> Handle(RemoveRoleCommand request, CancellationToken cancellationToken)
    {
        if (request.UserId == access.UserId) throw new ForbiddenAccessException("لا يمكن سحب دور من نفسك.");
        await identity.RemoveRoleAsync(request.UserId, request.Role, access.UserId, cancellationToken);
        return Unit.Value;
    }
}

[RequireRoles(SanadRoles.SystemAdmin, RequireMfa = true)]
public sealed record SearchUsersQuery(string? Search, int? Page, int? PageSize) : IQuery<UserPage>;

public sealed class SearchUsersQueryHandler(IIdentityService identity) : IRequestHandler<SearchUsersQuery, UserPage>
{
    public Task<UserPage> Handle(SearchUsersQuery request, CancellationToken cancellationToken)
    {
        var (page, size) = Common.Models.Paging.Normalize(request.Page, request.PageSize);
        return identity.SearchUsersAsync(request.Search?.Trim(), page, size, cancellationToken);
    }
}

// ── حذف الحساب: تجريد لا حذف للسجلات المرتبطة (ADR-0005) ─────────────────────────
public sealed record DeleteMyAccountCommand(string Confirmation) : ICommand<Unit>;

public sealed class DeleteMyAccountCommandValidator : AbstractValidator<DeleteMyAccountCommand>
{
    public const string ConfirmationPhrase = "احذف حسابي";

    public DeleteMyAccountCommandValidator() =>
        RuleFor(x => x.Confirmation).Equal(ConfirmationPhrase).WithMessage($"اكتب «{ConfirmationPhrase}» للتأكيد.");
}

public sealed class DeleteMyAccountCommandHandler(IApplicationDbContext db, IIdentityService identity, AccessContext access, IDateTime clock)
    : IRequestHandler<DeleteMyAccountCommand, Unit>
{
    public async Task<Unit> Handle(DeleteMyAccountCommand request, CancellationToken cancellationToken)
    {
        var userId = access.UserId;
        var anon = AuditLogEntry.AnonymizedActorId;

        if (access.IsInRole(SanadRoles.SystemAdmin))
            throw new ForbiddenAccessException("لا يُحذف حساب مدير النظام من التطبيق — يلزم إجراء إداري موثَّق.");

        foreach (var consent in await db.ConsentRecords.Where(c => c.UserId == userId).ToListAsync(cancellationToken))
            consent.AnonymizeUser(anon);
        foreach (var link in await db.SharedContentLinks.Where(l => l.CreatedByUserId == userId).ToListAsync(cancellationToken))
            link.DetachCreator();
        foreach (var entry in await db.AuditLogEntries.Where(a => a.ActorUserId == userId).ToListAsync(cancellationToken))
            entry.AnonymizeActor();
        db.UserFavoriteTracks.RemoveRange(await db.UserFavoriteTracks.Where(f => f.UserId == userId).ToListAsync(cancellationToken));
        db.DailyWirdProgress.RemoveRange(await db.DailyWirdProgress.Where(p => p.UserId == userId).ToListAsync(cancellationToken));
        db.DhikrTallies.RemoveRange(await db.DhikrTallies.Where(t => t.UserId == userId).ToListAsync(cancellationToken));
        db.ReminderDevices.RemoveRange(await db.ReminderDevices.Where(d => d.UserId == userId).ToListAsync(cancellationToken));
        db.PlanEnrollments.RemoveRange(await db.PlanEnrollments.Where(e => e.UserId == userId).ToListAsync(cancellationToken));
        // الختمات: يغادر المستخدم ما هو عضو فيه، وما يملكه ينتقل لأقدم عضو أو يُحذف إن لم يبق أحد
        foreach (var k in await db.Khatmas.Where(k => k.Members.Any(m => m.UserId == userId)).ToListAsync(cancellationToken))
            if (!k.HandOverFrom(userId, clock.UtcNow)) db.Khatmas.Remove(k);

        await db.SaveChangesAsync(cancellationToken);
        await identity.DeletePersonalDataAsync(userId, cancellationToken);
        return Unit.Value;
    }
}

// ── تصدير بياناتي ──────────────────────────────────────────────────────────────
public sealed record MyDataExportDto(object Account, IReadOnlyList<object> Consents, IReadOnlyList<object> Favorites,
    IReadOnlyList<object> WirdProgress,
    IReadOnlyList<object> ReminderDevices, IReadOnlyList<object> PlanEnrollments, IReadOnlyList<object> Khatmas,
    IReadOnlyList<object> DhikrTallies, DateTimeOffset GeneratedAtUtc);

public sealed record ExportMyDataQuery : IQuery<MyDataExportDto>, ISensitiveRequest;

public sealed class ExportMyDataQueryHandler(IApplicationDbContext db, IIdentityService identity, AccessContext access,
    IFieldEncryptor encryptor, IDateTime clock, IAuditLogger audit)
    : IRequestHandler<ExportMyDataQuery, MyDataExportDto>
{
    public async Task<MyDataExportDto> Handle(ExportMyDataQuery request, CancellationToken cancellationToken)
    {
        var userId = access.UserId;
        var user = await identity.GetUserAsync(userId, cancellationToken) ?? throw new UnauthenticatedException();

        var consents = await db.ConsentRecords.AsNoTracking().Where(c => c.UserId == userId).ToListAsync(cancellationToken);
        var favorites = await db.UserFavoriteTracks.AsNoTracking().Where(f => f.UserId == userId).ToListAsync(cancellationToken);
        var wird = await db.DailyWirdProgress.AsNoTracking().Where(p => p.UserId == userId).ToListAsync(cancellationToken);
        var dhikr = await db.DhikrTallies.AsNoTracking().Where(t => t.UserId == userId).ToListAsync(cancellationToken);
        var reminders = await db.ReminderDevices.AsNoTracking().Where(d => d.UserId == userId).ToListAsync(cancellationToken);
        var enrollments = await db.PlanEnrollments.AsNoTracking().Where(e => e.UserId == userId).ToListAsync(cancellationToken);
        var khatmas = await db.Khatmas.AsNoTracking().Where(k => k.Members.Any(m => m.UserId == userId)).ToListAsync(cancellationToken);

        await audit.LogAsync("Accounts.DataExported", "Account", userId, ct: cancellationToken);

        return new MyDataExportDto(
            new { user.Id, user.Email, user.PhoneNumber, user.DisplayName, user.Roles, user.CreatedAtUtc },
            consents.Select(c => (object)new { Type = c.Type.ToString(), c.PolicyVersion, c.AcceptedAtUtc, c.RevokedAtUtc }).ToList(),
            favorites.Select(f => (object)new { f.AudioTrackId, f.AddedAtUtc }).ToList(),
            wird.OrderBy(p => p.Day).Select(p => (object)new { p.Day, p.CollectionId, p.Counts, p.CompletedItems, p.TotalItems }).ToList(),
            reminders.OrderBy(d => d.CreatedAtUtc).Select(d => (object)new { d.Endpoint, d.TimeZone, d.MorningAt, d.EveningAt, d.SleepAt, d.CreatedAtUtc }).ToList(),
            enrollments.OrderBy(e => e.StartedAtUtc).Select(e => (object)new
            {
                e.PlanKey,
                e.PlanVersion,
                e.StartedAtUtc,
                e.CompletedDays,
                e.LastCompletedOn,
                Reminder = e.Reminder?.ToString(),
                e.IsActive,
                e.EndedAtUtc,
            }).ToList(),
            // ما يخص المستخدم من كل ختمة: اسمه فيها وأجزاؤه، والنيّة إن كان منشئها — لا بيانات بقية الأعضاء
            khatmas.OrderBy(k => k.CreatedAtUtc).Select(k => (object)new
            {
                k.Title,
                Mode = k.Mode.ToString(),
                IsOwner = k.OwnerUserId == userId,
                Intention = k.OwnerUserId == userId && k.IntentionEncrypted is not null ? encryptor.Decrypt(k.IntentionEncrypted) : null,
                MyName = k.Members.First(m => m.UserId == userId).DisplayName,
                MyJuz = k.Juz.Where(j => j.AssigneeUserId == userId).Select(j => new { j.Index, j.DoneAtUtc }).ToList(),
                k.CreatedAtUtc,
            }).ToList(),
            dhikr.OrderBy(t => t.DhikrKey).Select(t => (object)new { t.DhikrKey, t.Total, t.ResetAtUtc, t.UpdatedAtUtc }).ToList(),
            clock.UtcNow);
    }
}

public sealed record UploadedFileDto(Guid Id, string ContentType, long SizeBytes);
