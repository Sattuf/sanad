using System.Net;
using FluentAssertions;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.Extensions.DependencyInjection;
using Sanad.Api.IntegrationTests.Infrastructure;
using static Sanad.Api.IntegrationTests.Infrastructure.TestApi;

namespace Sanad.Api.IntegrationTests.Security;

/// <summary>
/// خادم خلف وسيط معلوم واحد (10.0.0.5) بحد دخول 3 في الدقيقة لكل عنوان. خادم الاختبار بلا مقبس حقيقي،
/// فترويسة X-Test-Peer تحدد عنوان المتصل المباشر قبل أن يعمل وسيط X-Forwarded-For — كما يراه Kestrel في الإنتاج.
/// </summary>
public sealed class ReverseProxyFixture : IDisposable
{
    public const string Proxy = "10.0.0.5";
    public const int AuthLimit = 3;

    public ReverseProxyFixture()
    {
        Factory = new SanadApiFactory(
            services => services.AddTransient<IStartupFilter, PeerAddressFilter>(),
            new Dictionary<string, string>
            {
                ["ReverseProxy:Enabled"] = "true",
                ["ReverseProxy:KnownProxies:0"] = Proxy,
                ["RateLimiting:AuthPerMinute"] = AuthLimit.ToString(System.Globalization.CultureInfo.InvariantCulture),
            });
    }

    public SanadApiFactory Factory { get; }

    public void Dispose() => Factory.Dispose();

    private sealed class PeerAddressFilter : IStartupFilter
    {
        public Action<IApplicationBuilder> Configure(Action<IApplicationBuilder> next) => app =>
        {
            app.Use((ctx, nextMiddleware) =>
            {
                if (IPAddress.TryParse(ctx.Request.Headers["X-Test-Peer"].ToString(), out var peer)) ctx.Connection.RemoteIpAddress = peer;
                return nextMiddleware(ctx);
            });
            next(app);
        };
    }
}

/// <summary>
/// عنوان العميل (مفتاح حدود المعدل على الدخول وOTP) يؤخذ من X-Forwarded-For حين يأتي من الوسيط المعلوم فقط.
/// من يصل إلى الخادم مباشرة لا يبدّل عنوانه بترويسة يكتبها، فلا يتجاوز حد محاولات الدخول.
/// </summary>
public sealed class ReverseProxyTrustTests(ReverseProxyFixture fx) : IClassFixture<ReverseProxyFixture>
{
    private async Task<HttpStatusCode> LoginAttempt(string peer, string? forwardedFor)
    {
        using var client = fx.Factory.CreateClient();
        using var req = new HttpRequestMessage(HttpMethod.Post, "/api/v1/auth/login/email")
        {
            Content = Body(new { email = $"{Guid.NewGuid():N}@nobody.test", password = "Wrong-Pass-000" }),
        };
        req.Headers.Add("X-Test-Peer", peer);
        if (forwardedFor is not null) req.Headers.Add("X-Forwarded-For", forwardedFor);
        using var res = await client.SendAsync(req);
        return res.StatusCode;
    }

    [Fact]
    public async Task A_direct_caller_cannot_spoof_its_address_to_escape_the_login_limit()
    {
        const string attacker = "198.51.100.7";
        var statuses = new List<HttpStatusCode>();
        for (var i = 0; i < ReverseProxyFixture.AuthLimit + 2; i++)
            statuses.Add(await LoginAttempt(attacker, $"203.0.113.{10 + i}")); // عنوان مزوَّر جديد في كل محاولة

        statuses.Take(ReverseProxyFixture.AuthLimit).Should().AllBeEquivalentTo(HttpStatusCode.Unauthorized);
        statuses.Skip(ReverseProxyFixture.AuthLimit).Should().AllBeEquivalentTo(HttpStatusCode.TooManyRequests);
    }

    [Fact]
    public async Task Clients_behind_the_known_proxy_are_limited_each_by_their_own_address()
    {
        // عملاء مختلفون عبر الوسيط نفسه: لكلٍّ حدّه، فلا يحجب أحدهم الآخر
        for (var i = 0; i < ReverseProxyFixture.AuthLimit * 2; i++)
            (await LoginAttempt(ReverseProxyFixture.Proxy, $"203.0.113.{100 + i}")).Should().Be(HttpStatusCode.Unauthorized);

        // والعميل الواحد يبلغ حدّه
        for (var i = 0; i < ReverseProxyFixture.AuthLimit; i++)
            (await LoginAttempt(ReverseProxyFixture.Proxy, "203.0.113.200")).Should().Be(HttpStatusCode.Unauthorized);
        (await LoginAttempt(ReverseProxyFixture.Proxy, "203.0.113.200")).Should().Be(HttpStatusCode.TooManyRequests);
    }

    [Fact]
    public async Task A_client_behind_the_proxy_cannot_escape_by_prepending_fake_hops()
    {
        // الوسيط يُلحق عنوان المتصل به في آخر الترويسة؛ ما قبله كتبه العميل ولا يُعتدّ به
        for (var i = 0; i < ReverseProxyFixture.AuthLimit; i++)
            (await LoginAttempt(ReverseProxyFixture.Proxy, $"192.0.2.{i}, 203.0.113.250")).Should().Be(HttpStatusCode.Unauthorized);
        (await LoginAttempt(ReverseProxyFixture.Proxy, "192.0.2.99, 203.0.113.250")).Should().Be(HttpStatusCode.TooManyRequests);
    }
}
