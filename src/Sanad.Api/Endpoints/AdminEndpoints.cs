using MediatR;
using Microsoft.AspNetCore.Mvc;
using Sanad.Api.Authorization;
using Sanad.Application.Modules.Accounts;
using Sanad.Application.Modules.Ruqyah;
using Sanad.Application.Modules.RuqyahLibrary;
using Sanad.Domain.Identity;

namespace Sanad.Api.Endpoints;

/// <summary>بوابات الإدارة — كل مجموعة بسياسة دورها، وكل الأدوار الإدارية تتطلب جلسة تحقق ثنائي (amr=mfa).</summary>
public static class AdminEndpoints
{
    public sealed record RecheckRequest(bool StillValid, DateTimeOffset? NewExpiresAtUtc);
    public sealed record ReasonRequest(string ReasonCode);
    public sealed record AttachOrganizationRequest(Guid? OrganizationId);
    public sealed record ReviewReportRequest(bool Substantiated, bool InvolvesPossibleCrimeOrMinorRisk);
    public sealed record RecomputeRequest(Guid SubjectAccountId);
    public sealed record RoleRequest(SanadRole Role);

    public static IEndpointRouteBuilder MapAdminEndpoints(this IEndpointRouteBuilder app)
    {
        // ── مكتبة الرقية (ContentManager) ──
        var lib = app.MapGroup("/api/v1/admin/library").WithTags("Admin.Library").RequireAuthorization(Policies.ManageContentLibrary);
        lib.MapGet("/tracks", async (ISender s) => Results.Ok(await s.Send(new GetAdminLibraryQuery())));
        lib.MapPost("/uploads", async (IFormFile file, ISender s) =>
        {
            await using var stream = file.OpenReadStream();
            return Results.Ok(await s.Send(new UploadLibraryAudioCommand(stream, file.Length)));
        }).DisableAntiforgery().WithMetadata(new RequestSizeLimitAttribute(64 * 1024 * 1024));
        lib.MapPost("/tracks", async (CreateAudioTrackCommand cmd, ISender s) => Results.Ok(await s.Send(cmd)));
        lib.MapPut("/tracks/{id:guid}", async (Guid id, UpdateAudioTrackCommand cmd, ISender s) => Results.Ok(await s.Send(cmd with { Id = id })));
        lib.MapPost("/tracks/{id:guid}/publish", async (Guid id, ISender s) => Results.Ok(await s.Send(new PublishTrackCommand(id))));
        lib.MapPost("/tracks/{id:guid}/unpublish", async (Guid id, ISender s) => Results.Ok(await s.Send(new UnpublishTrackCommand(id))));
        lib.MapGet("/catalog", async (ISender s) => Results.Ok(await s.Send(new GetLibraryCatalogQuery())));
        lib.MapPost("/catalog/import", async (ImportCatalogTrackCommand cmd, ISender s) => Results.Ok(await s.Send(cmd)));
        lib.MapPost("/youtube", async (AddYouTubeTrackCommand cmd, ISender s) => Results.Ok(await s.Send(cmd)));
        // حزمة الرقية الأساسية: تُستورد في الخلفية، والحالة تُتابَع بالـ GET
        lib.MapPost("/starter-pack", async (ISender s) => Results.Ok(await s.Send(new StartStarterAudioPackCommand())));
        lib.MapGet("/starter-pack", async (ISender s) => Results.Ok(await s.Send(new GetStarterAudioPackStatusQuery())));

        // ── الأدعية المكتوبة (ContentManager): مسودة ← مراجعة ← نشر بيد مدير محتوى آخر ──
        var duas = app.MapGroup("/api/v1/admin/ruqyah/duas").WithTags("Admin.Ruqyah").RequireAuthorization(Policies.ManageContentLibrary);
        duas.MapGet("", async (ISender s) => Results.Ok(await s.Send(new GetAdminDuasQuery())));
        duas.MapPost("", async (CreateWrittenDuaCommand cmd, ISender s) => Results.Ok(await s.Send(cmd)));
        duas.MapPut("/{id:guid}", async (Guid id, UpdateWrittenDuaCommand cmd, ISender s) => Results.Ok(await s.Send(cmd with { Id = id })));
        duas.MapPost("/{id:guid}/review", async (Guid id, ReviewWrittenDuaCommand cmd, ISender s) => Results.Ok(await s.Send(cmd with { Id = id })));
        duas.MapDelete("/{id:guid}", async (Guid id, ISender s) => { await s.Send(new DeleteWrittenDuaCommand(id)); return Results.NoContent(); });

        // ── إدارة الأدوار (SystemAdmin فقط) — لا منح SystemAdmin من التطبيق إطلاقاً ──
        var users = app.MapGroup("/api/v1/admin/users").WithTags("Admin.Users").RequireAuthorization(Policies.AssignSystemRoles);
        users.MapGet("", async (string? search, int? page, int? pageSize, ISender s) => Results.Ok(await s.Send(new SearchUsersQuery(search, page, pageSize))));
        users.MapPost("/{id:guid}/roles", async (Guid id, RoleRequest req, ISender s) =>
        {
            await s.Send(new AssignRoleCommand(id, req.Role));
            return Results.NoContent();
        });
        users.MapDelete("/{id:guid}/roles/{role}", async (Guid id, SanadRole role, ISender s) =>
        {
            await s.Send(new RemoveRoleCommand(id, role));
            return Results.NoContent();
        });

        return app;
    }
}
