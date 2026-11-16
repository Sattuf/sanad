using Microsoft.AspNetCore.Authorization;
using Sanad.Domain.Identity;
using Sanad.Infrastructure.Identity;

namespace Sanad.Api.Authorization;

/// <summary>
/// RBAC + Policy-Based AuthZ. الأدوار الإدارية تتطلب جلسة 2FA. لا رقاة ولا حجوزات في سند (ADR-0027)، فلا سياسات لهم.
/// </summary>
public static class Policies
{
    public const string ManageContentLibrary = nameof(ManageContentLibrary);
    public const string AssignSystemRoles = nameof(AssignSystemRoles);
    public const string ViewCompanionInsights = nameof(ViewCompanionInsights);
    public const string ManageOwnAccountOnly = nameof(ManageOwnAccountOnly);

    public static void Register(AuthorizationOptions options)
    {
        // آمن افتراضياً: أي Endpoint بلا تعليم صريح يتطلب مستخدماً مصادَقاً
        options.FallbackPolicy = new AuthorizationPolicyBuilder().RequireAuthenticatedUser().Build();

        options.AddPolicy(ManageContentLibrary, p => p.RequireRole(SanadRoles.ContentManager).RequireClaim(SanadClaims.AuthMethod, SanadClaims.MethodMfa));
        options.AddPolicy(AssignSystemRoles, p => p.RequireRole(SanadRoles.SystemAdmin).RequireClaim(SanadClaims.AuthMethod, SanadClaims.MethodMfa));
        options.AddPolicy(ViewCompanionInsights, p => p.RequireRole(SanadRoles.ContentManager, SanadRoles.Coordinator).RequireClaim(SanadClaims.AuthMethod, SanadClaims.MethodMfa));
        options.AddPolicy(ManageOwnAccountOnly, p => p.RequireAuthenticatedUser());
    }
}
