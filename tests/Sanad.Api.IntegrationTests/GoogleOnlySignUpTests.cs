using System.Net;
using FluentAssertions;
using Sanad.Api.IntegrationTests.Infrastructure;
using static Sanad.Api.IntegrationTests.Infrastructure.TestApi;

namespace Sanad.Api.IntegrationTests;

/// <summary>إعداد الإنتاج: التسجيل بالبريد والدخول بالهاتف مقفلان، فلا يُنشأ حساب إلا بجوجل (أو أبل على iOS).</summary>
public sealed class GoogleOnlyFixture : IDisposable
{
    public SanadApiFactory Factory { get; } = new(extraSettings: new Dictionary<string, string>
    {
        ["Auth:EmailSignUp:Enabled"] = "false",
        ["Auth:PhoneSignIn:Enabled"] = "false",
    });
    public void Dispose() => Factory.Dispose();
}

public sealed class GoogleOnlySignUpTests(GoogleOnlyFixture fixture) : IClassFixture<GoogleOnlyFixture>
{
    private readonly TestApi _api = new(fixture.Factory);

    [Fact]
    public async Task Email_sign_up_and_phone_sign_in_are_closed_and_the_providers_endpoint_says_so()
    {
        var anon = _api.Client();
        (await anon.PostAsync("/api/v1/auth/register/email", Body(new
        {
            email = $"{Guid.NewGuid():N}@sanad.test",
            password = "Strong-Pass-123",
            displayName = "x",
            acceptTerms = true,
            acceptPrivacyPolicy = true,
        }))).StatusCode.Should().Be(HttpStatusCode.NotFound);
        (await anon.PostAsync("/api/v1/auth/phone/request-otp", Body(new { phoneNumber = "+966500000000" }))).StatusCode.Should().Be(HttpStatusCode.NotFound);
        (await anon.PostAsync("/api/v1/auth/phone/verify-otp", Body(new { phoneNumber = "+966500000000", code = "123456" }))).StatusCode.Should().Be(HttpStatusCode.NotFound);

        var providers = await Ok(await anon.GetAsync("/api/v1/auth/providers"));
        providers["emailSignUp"]!.GetValue<bool>().Should().BeFalse();
        providers["phoneSignIn"]!.GetValue<bool>().Should().BeFalse();
    }

    [Fact]
    public async Task Staff_still_sign_in_with_email_and_password()
    {
        var admin = await _api.AdminAsync(); // دخول المدير الأول بالبريد وكلمة المرور ما زال يعمل
        admin.AccessToken.Should().NotBeNullOrEmpty();
    }
}
