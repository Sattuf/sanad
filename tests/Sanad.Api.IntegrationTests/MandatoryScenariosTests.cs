using System.Net;
using System.Text.RegularExpressions;
using FluentAssertions;
using MediatR;
using Microsoft.AspNetCore.Identity;
using Microsoft.Data.Sqlite;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Sanad.Api.IntegrationTests.Infrastructure;
using Sanad.Application.Common.Interfaces;
using Sanad.Application.Modules.Accounts;
using Sanad.Domain.Identity;
using Sanad.Infrastructure.Identity;
using Sanad.Infrastructure.Persistence;
using Sanad.Infrastructure.Persistence.Outbox;
using static Sanad.Api.IntegrationTests.Infrastructure.TestApi;

namespace Sanad.Api.IntegrationTests;

public sealed class ApiFixture : IDisposable
{
    public ApiFixture()
    {
        Factory = new SanadApiFactory();
        Api = new TestApi(Factory);
    }

    public SanadApiFactory Factory { get; }
    public TestApi Api { get; }

    public void Dispose() => Factory.Dispose();
}

[CollectionDefinition("api")]
public sealed class ApiCollection : ICollectionFixture<ApiFixture>;

/// <summary>
/// حالات الاختبار الإلزامية — references/08-testing-deployment-roadmap.md §8.1 (1–17)، على الـ API الحقيقي كاملاً.
/// </summary>
[Collection("api")]
public sealed class MandatoryScenariosTests(ApiFixture fixture)
{
    private readonly TestApi _api = fixture.Api;

    // 8 ──────────────────────────────────────────────────────────────────────
    [Fact]
    public async Task T08_email_registration_grants_beneficiary_immediately_without_documents()
    {
        var session = await _api.RegisterBeneficiaryAsync();
        var me = await Ok(await _api.Client(session).GetAsync("/api/v1/me"));
        me["roles"]!.AsArray().Select(r => r!.GetValue<string>()).Should().Equal("Beneficiary");
    }

    [Fact]
    public async Task T08_phone_otp_registration_grants_beneficiary_immediately()
    {
        var phone = "+9665" + Random.Shared.Next(10000000, 99999999);
        (await _api.Client().PostAsync("/api/v1/auth/phone/request-otp", Body(new { phoneNumber = phone }))).StatusCode.Should().Be(HttpStatusCode.Accepted);

        var wrong = await _api.Client().PostAsync("/api/v1/auth/phone/verify-otp", Body(new { phoneNumber = phone, code = "000000" }));
        wrong.StatusCode.Should().Be(HttpStatusCode.Unauthorized);

        var code = _api.Factory.Sms.LastCodeFor(phone);
        var session = ToSession(await Ok(await _api.Client().PostAsync("/api/v1/auth/phone/verify-otp", Body(new { phoneNumber = phone, code }))));
        var me = await Ok(await _api.Client(session).GetAsync("/api/v1/me"));
        me["roles"]!.AsArray().Select(r => r!.GetValue<string>()).Should().Equal("Beneficiary");

        // الرمز لمرة واحدة فقط
        var reuse = await _api.Client().PostAsync("/api/v1/auth/phone/verify-otp", Body(new { phoneNumber = phone, code }));
        reuse.StatusCode.Should().Be(HttpStatusCode.Unauthorized);
    }

    [Fact]
    public async Task T08_google_login_grants_beneficiary_immediately()
    {
        await using var scope = _api.Factory.Services.CreateAsyncScope();
        var sender = scope.ServiceProvider.GetRequiredService<ISender>();
        var result = await sender.Send(new CompleteGoogleLoginCommand($"google-{Guid.NewGuid():N}", $"{Guid.NewGuid():N}@gmail.test", "مستخدم جوجل"));
        result.Stage.Should().Be("Succeeded");
        result.IsNewUser.Should().BeTrue();
        var user = await scope.ServiceProvider.GetRequiredService<IIdentityService>().GetUserAsync(result.UserId, CancellationToken.None);
        user!.Roles.Should().Equal(SanadRoles.Beneficiary);
    }

    // 10 ─────────────────────────────────────────────────────────────────────
    [Fact]
    public async Task T10_admin_bootstrap_seeder_runs_only_once()
    {
        await _api.AdminAsync();
        await using var scope = _api.Factory.Services.CreateAsyncScope();
        var seeder = scope.ServiceProvider.GetRequiredService<AdminBootstrapSeeder>();
        (await seeder.RunAsync(CancellationToken.None)).Should().BeFalse();
        (await seeder.RunAsync(CancellationToken.None)).Should().BeFalse();
        var admins = await scope.ServiceProvider.GetRequiredService<UserManager<ApplicationUser>>().GetUsersInRoleAsync(SanadRoles.SystemAdmin);
        admins.Should().ContainSingle();
    }

    [Fact]
    public async Task T10b_system_admin_cannot_be_granted_from_the_application()
    {
        var target = await _api.RegisterBeneficiaryAsync();
        var res = await _api.Client(await _api.AdminAsync()).PostAsync($"/api/v1/admin/users/{target.UserId}/roles", Body(new { role = "SystemAdmin" }));
        res.StatusCode.Should().Be(HttpStatusCode.BadRequest);
    }

    // 12 ─────────────────────────────────────────────────────────────────────
    [Fact]
    public void T12_no_payment_or_subscription_code_anywhere_in_src()
    {
        var root = new DirectoryInfo(AppContext.BaseDirectory);
        while (root is not null && !File.Exists(Path.Combine(root.FullName, "Sanad.sln"))) root = root.Parent;
        root.Should().NotBeNull();

        var pattern = new Regex("payment|subscription|FinanceOfficer", RegexOptions.IgnoreCase);
        var offenders = Directory.EnumerateFiles(Path.Combine(root!.FullName, "src"), "*.cs", SearchOption.AllDirectories)
            .Where(f => !f.Contains($"{Path.DirectorySeparatorChar}obj{Path.DirectorySeparatorChar}", StringComparison.Ordinal))
            .Where(f => pattern.IsMatch(File.ReadAllText(f)))
            .ToList();
        offenders.Should().BeEmpty();
    }

    [Fact]
    public async Task Library_listing_is_public_and_shows_published_tracks_only()
    {
        var published = await _api.TrackAsync();
        var draft = await _api.TrackAsync(publish: false);
        var res = await _api.Client().GetAsync("/api/v1/library");
        res.StatusCode.Should().Be(HttpStatusCode.OK);
        var ids = (await Ok(res)).AsArray().Select(t => t!["id"]!.GetValue<Guid>()).ToList();
        ids.Should().Contain(published);
        ids.Should().NotContain(draft);
        // المفضلة تبقى للمسجّلين
        (await _api.Client().GetAsync("/api/v1/me/favorites")).StatusCode.Should().Be(HttpStatusCode.Unauthorized);
    }

    // 16 ─────────────────────────────────────────────────────────────────────
    [Fact]
    public async Task T16_public_share_page_needs_no_auth_but_creating_link_does()
    {
        var track = await _api.TrackAsync();
        (await _api.Client().PostAsync($"/api/v1/library/tracks/{track}/share-link", null)).StatusCode.Should().Be(HttpStatusCode.Unauthorized);

        var user = await _api.RegisterBeneficiaryAsync();
        var link = await Ok(await _api.Client(user).PostAsync($"/api/v1/library/tracks/{track}/share-link", null));
        var code = link["shortCode"]!.GetValue<string>();

        var anonymous = _api.Client();
        var page = await Ok(await anonymous.GetAsync($"/api/v1/public/shared/{code}"));
        page["track"]!["title"]!.GetValue<string>().Should().Be("آية الكرسي");
        page.ToJsonString().Should().NotContain(user.UserId.ToString(), "زائر الرابط لا يرى أي بيانات مستخدم");

        var audio = await anonymous.GetAsync(page["track"]!["audioUrl"]!.GetValue<string>());
        audio.StatusCode.Should().Be(HttpStatusCode.OK);
        audio.Content.Headers.ContentType!.MediaType.Should().Be("audio/mpeg");

        // مقطع غير منشور: لا رابط ولا وسائط
        var draft = await _api.TrackAsync(publish: false);
        (await _api.Client(user).PostAsync($"/api/v1/library/tracks/{draft}/share-link", null)).StatusCode.Should().Be(HttpStatusCode.BadRequest);
        (await anonymous.GetAsync($"/api/v1/media/tracks/{draft}")).StatusCode.Should().Be(HttpStatusCode.NotFound);
    }
}
