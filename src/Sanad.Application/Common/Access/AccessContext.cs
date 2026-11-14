using Sanad.Application.Common.Exceptions;
using Sanad.Application.Common.Interfaces;

namespace Sanad.Application.Common.Access;

/// <summary>هوية المستدعي في المعالجات: المستخدم الحالي ودوره. لا رقاة ولا حجوزات في سند (ADR-0027).</summary>
public sealed class AccessContext(ICurrentUser currentUser)
{
    public Guid UserId => currentUser.UserId ?? throw new UnauthenticatedException();

    public bool IsInRole(string role) => currentUser.IsInRole(role);

    /// <summary>دور إداري حساس مع جلسة تحقق ثنائي.</summary>
    public bool IsStaff(string role) => currentUser.IsInRole(role) && currentUser.IsMfaAuthenticated;
}
