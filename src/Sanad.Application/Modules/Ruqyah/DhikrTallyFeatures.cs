using FluentValidation;
using MediatR;
using Microsoft.EntityFrameworkCore;
using Sanad.Application.Common.Access;
using Sanad.Application.Common.Exceptions;
using Sanad.Application.Common.Interfaces;
using Sanad.Application.Common.Messaging;
using Sanad.Domain.Ruqyah;

namespace Sanad.Application.Modules.Ruqyah;

// ── عدّاد الذكر في الحساب ────────────────────────────────────────────────────
// كم مرة ذكر المستخدم كل ذكر عبر حياة التطبيق (الاستغفار، التهليل… من «سكينة» وقارئ الورد)،
// يتابعه من أي جهاز ويصفّره متى شاء. الأجهزة ترسل زيادات تراكمت عندها، فيُجمع عدّ أكثر من جهاز دون أن يطغى أحدها على الآخر.

/// <param name="Totals">المجموع لكل ذكر بمفتاحه.</param>
/// <param name="ResetAt">آخر تصفير لكل ذكر صُفّر مرة على الأقل.</param>
public sealed record MyDhikrTalliesDto(IReadOnlyDictionary<string, long> Totals, IReadOnlyDictionary<string, DateTimeOffset> ResetAt);

internal static class DhikrTallies
{
    public const int MaxKeysPerRequest = 50;

    /// <summary>
    /// سقف الأذكار المختلفة للحساب الواحد. التطبيق يعدّ بضعة أذكار ثابتة؛ بلا سقف يملأ حساب واحد الجدول بمفاتيح
    /// عشوائية (كل طلب ينشئ حتى 50 صفاً جديداً).
    /// </summary>
    public const int MaxKeysPerUser = 100;

    public static async Task EnsureRoomAsync(IApplicationDbContext db, Guid userId, int newKeys, CancellationToken ct)
    {
        if (newKeys == 0) return;
        if (await db.DhikrTallies.CountAsync(t => t.UserId == userId, ct) + newKeys > MaxKeysPerUser)
            throw new ConflictException("بلغت الحد الأقصى لعدد الأذكار المعدودة في الحساب.");
    }

    public static async Task<MyDhikrTalliesDto> LoadAsync(IApplicationDbContext db, Guid userId, CancellationToken ct)
    {
        var rows = await db.DhikrTallies.AsNoTracking().Where(t => t.UserId == userId).ToListAsync(ct);
        return new MyDhikrTalliesDto(
            rows.ToDictionary(t => t.DhikrKey, t => t.Total),
            rows.Where(t => t.ResetAtUtc is not null).ToDictionary(t => t.DhikrKey, t => t.ResetAtUtc!.Value));
    }
}

public sealed record GetMyDhikrTalliesQuery : IQuery<MyDhikrTalliesDto>;

public sealed class GetMyDhikrTalliesQueryHandler(IApplicationDbContext db, AccessContext access) : IRequestHandler<GetMyDhikrTalliesQuery, MyDhikrTalliesDto>
{
    public Task<MyDhikrTalliesDto> Handle(GetMyDhikrTalliesQuery request, CancellationToken cancellationToken) =>
        DhikrTallies.LoadAsync(db, access.UserId, cancellationToken);
}

/// <summary>زيادات تراكمت على الجهاز منذ آخر مزامنة: مفتاح الذكر ← عدد المرات الجديدة.</summary>
public sealed record AddMyDhikrCommand(Dictionary<string, int> Increments) : ICommand<MyDhikrTalliesDto>;

public sealed class AddMyDhikrCommandValidator : AbstractValidator<AddMyDhikrCommand>
{
    public AddMyDhikrCommandValidator()
    {
        RuleFor(x => x.Increments).NotNull()
            .Must(i => i.Count is > 0 and <= DhikrTallies.MaxKeysPerRequest).WithMessage("قائمة الأذكار غير صالحة.");
        RuleForEach(x => x.Increments).Must(kv => DhikrTally.IsValidKey(kv.Key) && kv.Value is >= 1 and <= DhikrTally.MaxIncrement)
            .WithMessage("عدد الذكر غير صالح.");
    }
}

public sealed class AddMyDhikrCommandHandler(IApplicationDbContext db, AccessContext access, IDateTime clock)
    : IRequestHandler<AddMyDhikrCommand, MyDhikrTalliesDto>
{
    public async Task<MyDhikrTalliesDto> Handle(AddMyDhikrCommand request, CancellationToken cancellationToken)
    {
        var userId = access.UserId;
        var keys = request.Increments.Keys.ToList();
        var rows = await db.DhikrTallies.Where(t => t.UserId == userId && keys.Contains(t.DhikrKey)).ToListAsync(cancellationToken);
        await DhikrTallies.EnsureRoomAsync(db, userId, keys.Count(k => rows.All(r => r.DhikrKey != k)), cancellationToken);
        foreach (var (key, count) in request.Increments)
        {
            var row = rows.FirstOrDefault(r => r.DhikrKey == key);
            if (row is null)
            {
                row = DhikrTally.Start(userId, key, clock.UtcNow);
                db.DhikrTallies.Add(row);
                rows.Add(row);
            }
            row.Add(count, clock.UtcNow);
        }
        await db.SaveChangesAsync(cancellationToken);
        return await DhikrTallies.LoadAsync(db, userId, cancellationToken);
    }
}

/// <summary>تصفير ذكر واحد بمفتاحه.</summary>
public sealed record ResetMyDhikrCommand(string DhikrKey) : ICommand<MyDhikrTalliesDto>;

public sealed class ResetMyDhikrCommandValidator : AbstractValidator<ResetMyDhikrCommand>
{
    public ResetMyDhikrCommandValidator() =>
        RuleFor(x => x.DhikrKey).Must(DhikrTally.IsValidKey).WithMessage("معرّف الذكر غير صالح.");
}

public sealed class ResetMyDhikrCommandHandler(IApplicationDbContext db, AccessContext access, IDateTime clock)
    : IRequestHandler<ResetMyDhikrCommand, MyDhikrTalliesDto>
{
    public async Task<MyDhikrTalliesDto> Handle(ResetMyDhikrCommand request, CancellationToken cancellationToken)
    {
        var userId = access.UserId;
        var row = await db.DhikrTallies.FirstOrDefaultAsync(t => t.UserId == userId && t.DhikrKey == request.DhikrKey, cancellationToken);
        if (row is null)
        {
            await DhikrTallies.EnsureRoomAsync(db, userId, 1, cancellationToken);
            row = DhikrTally.Start(userId, request.DhikrKey, clock.UtcNow);
            db.DhikrTallies.Add(row);
        }
        row.Reset(clock.UtcNow);
        await db.SaveChangesAsync(cancellationToken);
        return await DhikrTallies.LoadAsync(db, userId, cancellationToken);
    }
}
