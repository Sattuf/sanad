using System.Net;
using FluentAssertions;
using Sanad.Api.IntegrationTests.Infrastructure;
using static Sanad.Api.IntegrationTests.Infrastructure.TestApi;

namespace Sanad.Api.IntegrationTests;

/// <summary>انضمام الشيوخ بدعوة إدارية بلا مستند (ADR-0025)، وحماية حساباتهم: تحقق ثنائي وميثاق قبل النشر.</summary>
[Collection("api")]
public sealed class ProviderInvitationTests(ApiFixture fixture)
{
    private readonly TestApi _api = fixture.Api;

    private async Task<(string Id, string Code)> InviteAsync(Session coordinator, string name = "الشيخ سالم")
    {
        var created = await Ok(await _api.Client(coordinator).PostAsync("/api/v1/admin/provider-invitations", Body(new
        {
            displayName = name,
            declaredTitle = "راقٍ شرعي",
            method = "InPersonInterview",
            verificationNote = "قابلته في المسجد بتزكية إمامه",
        })));
        return (created["invitation"]!["id"]!.GetValue<string>(), created["code"]!.GetValue<string>());
    }

    [Fact]
    public async Task Invited_sheikh_joins_without_a_document_and_publishes_only_after_2fa_and_the_charter()
    {
        var coordinator = await _api.CoordinatorAsync();
        var (id, code) = await InviteAsync(coordinator);

        // الرمز لا يُعاد في القائمة — يُعرض مرة واحدة فقط
        var list = await Ok(await _api.Client(coordinator).GetAsync("/api/v1/admin/provider-invitations"));
        var row = list.AsArray().Single(i => i!["id"]!.GetValue<string>() == id)!;
        row["status"]!.GetValue<string>().Should().Be("Pending");
        row.AsObject().Should().NotContainKey("code");

        // الشيخ ينشئ حسابه بنفسه ثم يقبل — بأحرف صغيرة وشرطة كما قد يكتبه
        var email = $"sheikh_{Guid.NewGuid():N}@sanad.test";
        var user = await _api.RegisterBeneficiaryAsync(email);
        var typed = code[..6].ToLowerInvariant() + "-" + code[6..];
        var accepted = await Ok(await _api.Client(user).PostAsync("/api/v1/me/provider-invitation/accept", Body(new { code = typed })));
        var profileId = accepted["providerProfileId"]!.GetValue<string>();

        // منح الدور يبطل الجلسة، والدخول التالي يطلب إعداد التحقق الثنائي
        (await _api.Client(user).GetAsync("/api/v1/me")).StatusCode.Should().Be(HttpStatusCode.Unauthorized);
        var login = await Ok(await _api.Client().PostAsync("/api/v1/auth/login/email", Body(new { email, password = "Strong-Pass-123" })));
        login["stage"]!.GetValue<string>().Should().Be("RequiresTwoFactorSetup");
        var sheikh = _api.Client(await _api.CompleteMfaSetupAsync(login));

        var profile = await Ok(await sheikh.GetAsync("/api/v1/me/provider-profile"));
        profile["displayName"]!.GetValue<string>().Should().Be("الشيخ سالم");
        profile["verification"]!["documentType"]!.GetValue<string>().Should().Be("AdministrativeCheck");
        profile["charterAcceptedVersion"].Should().BeNull();

        await EnsureSuccess(await sheikh.PutAsync("/api/v1/me/provider-profile", Body(new
        {
            displayName = "الشيخ سالم",
            declaredTitle = "راقٍ شرعي",
            practiceScope = "رقية شرعية بالقرآن والأدعية المأثورة",
            languages = new[] { "ar" },
            deliveryMode = "InPerson",
            city = "الرياض",
            professionalBoundariesNote = "الرقية دعاء وسبب، والشفاء بيد الله وحده",
        })));
        var blocked = await sheikh.PostAsync("/api/v1/me/provider-profile/publish", null);
        ((int)blocked.StatusCode).Should().BeInRange(400, 422);
        (await blocked.Content.ReadAsStringAsync()).Should().Contain("charter_required");

        await EnsureSuccess(await sheikh.PostAsync("/api/v1/me/provider-profile/charter", Body(new { version = 1 })));
        await EnsureSuccess(await sheikh.PostAsync("/api/v1/me/provider-profile/publish", null));
        var pub = await Ok(await _api.Client().GetAsync($"/api/v1/providers/{profileId}"));
        pub["displayName"]!.GetValue<string>().Should().Be("الشيخ سالم");

        // الدعوة لا تُستعمل مرتين
        var other = await _api.RegisterBeneficiaryAsync($"{Guid.NewGuid():N}@sanad.test");
        ((int)(await _api.Client(other).PostAsync("/api/v1/me/provider-invitation/accept", Body(new { code }))).StatusCode).Should().BeInRange(400, 422);
    }

    [Fact]
    public async Task Wrong_revoked_or_self_invitations_are_refused_with_one_message()
    {
        var coordinator = await _api.CoordinatorAsync();
        var user = await _api.RegisterBeneficiaryAsync($"{Guid.NewGuid():N}@sanad.test");

        var wrong = await _api.Client(user).PostAsync("/api/v1/me/provider-invitation/accept", Body(new { code = "AAAAAAAAAAAA" }));
        ((int)wrong.StatusCode).Should().BeInRange(400, 422);
        var message = await wrong.Content.ReadAsStringAsync();
        message.Should().Contain("رمز الدعوة غير صالح أو منتهٍ");

        var (id, code) = await InviteAsync(coordinator, "الشيخ ملغى");
        await Ok(await _api.Client(coordinator).PostAsync($"/api/v1/admin/provider-invitations/{id}/revoke", null));
        var revoked = await _api.Client(user).PostAsync("/api/v1/me/provider-invitation/accept", Body(new { code }));
        (await revoked.Content.ReadAsStringAsync()).Should().Contain("رمز الدعوة غير صالح أو منتهٍ");

        // المنسق لا يقبل دعوته بنفسه
        var (_, own) = await InviteAsync(coordinator, "الشيخ ذاتي");
        ((int)(await _api.Client(coordinator).PostAsync("/api/v1/me/provider-invitation/accept", Body(new { code = own }))).StatusCode).Should().BeInRange(400, 422);
    }

    [Fact]
    public async Task Beneficiaries_cannot_create_invitations()
    {
        var user = await _api.RegisterBeneficiaryAsync($"{Guid.NewGuid():N}@sanad.test");
        (await _api.Client(user).PostAsync("/api/v1/admin/provider-invitations", Body(new
        {
            displayName = "س",
            declaredTitle = "ر",
            method = "PhoneInterview",
            verificationNote = "ن",
        }))).StatusCode.Should().Be(HttpStatusCode.Forbidden);
    }
}
