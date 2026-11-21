using FluentAssertions;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.FileProviders;
using Microsoft.Extensions.Hosting;

namespace Sanad.Api.IntegrationTests;

/// <summary>الإقلاع في الإنتاج يُرفض بإعدادات لا تتحمل التوسّع الأفقي (ADR-0020).</summary>
public sealed class StartupGuardsTests
{
    private sealed class Env(string name) : IHostEnvironment
    {
        public string EnvironmentName { get; set; } = name;
        public string ApplicationName { get; set; } = "Sanad.Api";
        public string ContentRootPath { get; set; } = "/";
        public IFileProvider ContentRootFileProvider { get; set; } = new NullFileProvider();
    }

    private static readonly Dictionary<string, string?> SecureBase = new()
    {
        ["Encryption:FieldKeyBase64"] = "field-key",
        ["Auth:Jwt:SigningKeyBase64"] = "jwt-key",
        ["Captcha:SecretKey"] = "captcha",
        ["Database:Provider"] = "Postgres",
        ["Otp:HmacKeyBase64"] = "otp",
        ["Storage:UrlSigningKeyBase64"] = "sign",
    };

    private static Action Validate(Dictionary<string, string?> extra, string env = "Production")
    {
        var config = new ConfigurationBuilder().AddInMemoryCollection(SecureBase.Concat(extra)).Build();
        return () => StartupGuards.Validate(config, new Env(env));
    }

    [Fact]
    public void Production_requires_redis_and_object_storage()
    {
        Validate([]).Should().Throw<InvalidOperationException>().Which.Message.Should().Contain("ConnectionStrings:Redis").And.Contain("Storage:Provider=S3");
    }

    [Fact]
    public void Production_with_redis_and_s3_starts()
    {
        Validate(new()
        {
            ["ConnectionStrings:Redis"] = "redis:6379",
            ["Storage:Provider"] = "S3",
            ["Storage:S3:Bucket"] = "sanad-media",
            ["Storage:S3:PublicBaseUrl"] = "https://media.sanad.app",
        }).Should().NotThrow();
    }

    [Fact]
    public void Single_instance_is_an_explicit_opt_out()
    {
        Validate(new() { ["Deployment:SingleInstance"] = "true" }).Should().NotThrow();
    }

    [Fact]
    public void S3_settings_are_checked()
    {
        Validate(new()
        {
            ["ConnectionStrings:Redis"] = "redis:6379",
            ["Storage:Provider"] = "S3",
            ["Storage:S3:AccessKey"] = "only-access",
            ["Storage:S3:PublicBaseUrl"] = "http://insecure",
        }).Should().Throw<InvalidOperationException>().Which.Message.Should().Contain("Bucket").And.Contain("SecretKey").And.Contain("https");
    }

    [Fact]
    public void Captcha_is_not_needed_once_email_and_phone_sign_up_are_closed_but_is_while_either_is_open()
    {
        var closed = new Dictionary<string, string?>
        {
            ["Deployment:SingleInstance"] = "true",
            ["Captcha:Enabled"] = "false",
            ["Auth:EmailSignUp:Enabled"] = "false",
            ["Auth:PhoneSignIn:Enabled"] = "false",
        };
        Validate(closed).Should().NotThrow();
        Validate(new(closed) { ["Auth:PhoneSignIn:Enabled"] = "true" }).Should().Throw<InvalidOperationException>().Which.Message.Should().Contain("CAPTCHA");
    }

    [Fact]
    public void Development_needs_neither()
    {
        Validate([], "Development").Should().NotThrow();
    }

    // ── الوسيط العكسي: X-Forwarded-For من وسيط معلوم فقط ──
    private static readonly Dictionary<string, string?> SingleInstance = new() { ["Deployment:SingleInstance"] = "true" };

    private static Action ValidateProxy(Dictionary<string, string?> proxy, string env = "Production") =>
        Validate(new Dictionary<string, string?>(SingleInstance.Concat(proxy)), env);

    [Fact]
    public void Production_refuses_forwarded_headers_from_an_unknown_proxy()
    {
        ValidateProxy(new() { ["ReverseProxy:Enabled"] = "true" })
            .Should().Throw<InvalidOperationException>().Which.Message.Should().Contain("ReverseProxy:KnownProxies").And.Contain("TrustAllProxies");
        // في التطوير يُقبل: الوسيط على الجهاز نفسه فقط
        ValidateProxy(new() { ["ReverseProxy:Enabled"] = "true" }, "Development").Should().NotThrow();
        // وبلا تفعيل لا شرط
        ValidateProxy([]).Should().NotThrow();
    }

    [Theory]
    [InlineData("ReverseProxy:KnownProxies:0", "10.0.0.5")]
    [InlineData("ReverseProxy:KnownProxies", "10.0.0.5, 10.0.0.6")]
    [InlineData("ReverseProxy:KnownNetworks:0", "10.0.0.0/8")]
    [InlineData("ReverseProxy:KnownNetworks", "10.0.0.0/8,2001:db8::/32")]
    [InlineData("ReverseProxy:TrustAllProxies", "true")]
    public void Production_accepts_a_declared_proxy(string key, string value)
    {
        ValidateProxy(new() { ["ReverseProxy:Enabled"] = "true", [key] = value }).Should().NotThrow();
    }

    [Theory]
    [InlineData("ReverseProxy:KnownProxies:0", "proxy.internal", "KnownProxies")]
    [InlineData("ReverseProxy:KnownNetworks:0", "10.0.0.0", "KnownNetworks")]
    [InlineData("ReverseProxy:KnownNetworks:0", "10.0.0.0/40", "KnownNetworks")]
    [InlineData("ReverseProxy:ForwardLimit", "0", "ForwardLimit")]
    public void Malformed_proxy_settings_are_refused_in_every_environment(string key, string value, string mentions)
    {
        foreach (var env in new[] { "Production", "Development" })
            ValidateProxy(new() { ["ReverseProxy:Enabled"] = "true", ["ReverseProxy:TrustAllProxies"] = "true", [key] = value }, env)
                .Should().Throw<InvalidOperationException>().Which.Message.Should().Contain(mentions);
    }
}
