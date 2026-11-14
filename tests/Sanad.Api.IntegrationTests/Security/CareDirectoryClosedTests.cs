using System.Net;
using System.Text.RegularExpressions;
using FluentAssertions;
using Microsoft.AspNetCore.Routing;
using Microsoft.Extensions.DependencyInjection;
using Sanad.Api.IntegrationTests.Infrastructure;
using static Sanad.Api.IntegrationTests.Infrastructure.TestApi;

namespace Sanad.Api.IntegrationTests.Security;

/// <summary>
/// «شيخ موثوق» (دليل الرقاة، الحجز، المحادثة، التوثيق، البلاغات، التصعيد) مغلق افتراضياً (ADR-0027): النقاط لا تُسجَّل أصلاً،
/// فلا مساحة هجوم ولا عدد غامض من المسارات. ما يبقى هو سند نفسه: الحساب، المكتبة، الرفيق، الختمة، الإدارة المحتوائية.
/// </summary>
public sealed class CareDirectoryClosedFixture : IDisposable
{
    public CareDirectoryClosedFixture()
    {
        Factory = new SanadApiFactory(null, new Dictionary<string, string> { ["Features:CareDirectory"] = "false" });
        Api = new TestApi(Factory);
    }

    public SanadApiFactory Factory { get; }
    public TestApi Api { get; }

    public void Dispose() => Factory.Dispose();
}

public sealed class CareDirectoryClosedTests(CareDirectoryClosedFixture fx) : IClassFixture<CareDirectoryClosedFixture>
{
    private static readonly Regex Care = new(
        @"^/api/v1/(directory|cities|providers|organizations|bookings|conversations|reports|admin/(verifications|cities|provider-invitations|providers|profiles|organizations|reports|escalations)|"
        + @"me/(bookings|conversations|reports|recommendations|documents|provider-upgrade-request|provider-upgrade-requests|provider-invitation|provider-profile))(/|$)",
        RegexOptions.CultureInvariant);

    [Fact]
    public void No_care_route_is_registered_when_the_directory_is_closed()
    {
        var routes = fx.Factory.Services.GetRequiredService<EndpointDataSource>().Endpoints.OfType<RouteEndpoint>()
            .Select(e => ("/" + (e.RoutePattern.RawText ?? "").TrimStart('/')).TrimEnd('/')).ToList();
        routes.Where(r => Care.IsMatch(r)).Should().BeEmpty();
        // وسند نفسه حاضر: لا نغلق أكثر مما يلزم
        routes.Should().Contain(["/api/v1/me", "/api/v1/library", "/api/v1/me/companion/khatmas", "/api/v1/public/app/min-version", "/api/v1/admin/library/tracks"]);
    }

    [Fact]
    public async Task Closed_routes_answer_404_to_everyone_and_the_rest_of_the_app_works()
    {
        var api = fx.Api;
        var b = api.Client(await api.RegisterBeneficiaryAsync());
        var coordinator = api.Client(await api.CoordinatorAsync());
        var id = Guid.NewGuid();

        foreach (var (client, who) in new[] { (api.Client(), "anon"), (b, "beneficiary"), (coordinator, "coordinator") })
        {
            foreach (var path in new[] { "/api/v1/directory", $"/api/v1/providers/{id}", $"/api/v1/bookings/{id}", "/api/v1/me/bookings", "/api/v1/me/recommendations", "/api/v1/admin/verifications", "/api/v1/admin/escalations" })
            {
                var res = await client.GetAsync(path);
                // مجهول: يرفض التفويض الافتراضي قبل التوجيه (401) أو لا مسار (404)؛ ولا يكون 2xx لأحد
                res.IsSuccessStatusCode.Should().BeFalse($"{who} {path}");
                if (who != "anon") res.StatusCode.Should().Be(HttpStatusCode.NotFound, $"{who} {path}");
            }
            (await client.PostAsync("/api/v1/me/provider-upgrade-request", Body(new { }))).IsSuccessStatusCode.Should().BeFalse(who);
        }

        (await Ok(await b.GetAsync("/api/v1/me")))["roles"].Should().NotBeNull();
        await Ok(await b.GetAsync("/api/v1/me/companion/khatmas"));
        await Ok(await api.Client().GetAsync("/api/v1/public/app/min-version"));
        (await api.Client().GetAsync("/api/v1/library")).StatusCode.Should().Be(HttpStatusCode.OK);
    }
}
