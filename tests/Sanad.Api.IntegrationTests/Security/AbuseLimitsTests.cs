using System.Net;
using FluentAssertions;
using Sanad.Api.IntegrationTests.Infrastructure;
using static Sanad.Api.IntegrationTests.Infrastructure.TestApi;

namespace Sanad.Api.IntegrationTests.Security;

/// <summary>
/// حدود وجدتها مراجعة ما قبل الإطلاق: حساب واحد لا يملأ الجداول بمفاتيح عشوائية، والعضو المُزال من ختمة لا يعود
/// برمزها القديم، وتخمين رمز التحقق الثنائي يقفل الحساب لا التذكرة وحدها.
/// </summary>
[Collection("api")]
public sealed class AbuseLimitsTests(ApiFixture fixture)
{
    private readonly TestApi _api = fixture.Api;

    private static string Today => DateOnly.FromDateTime(DateTime.UtcNow).ToString("yyyy-MM-dd");

    [Fact]
    public async Task One_account_cannot_grow_the_dhikr_table_with_random_keys()
    {
        var me = _api.Client(await _api.RegisterBeneficiaryAsync());

        Dictionary<string, int> Keys(int from, int count) => Enumerable.Range(from, count).ToDictionary(i => $"k{i}", _ => 1);
        await Ok(await me.PostAsync("/api/v1/me/dhikr", Body(new { increments = Keys(0, 50) })));
        await Ok(await me.PostAsync("/api/v1/me/dhikr", Body(new { increments = Keys(50, 50) })));

        // المفتاح 101 مرفوض، بزيادة أو بتصفير، ولا يُحفظ معه شيء من الطلب
        (await me.PostAsync("/api/v1/me/dhikr", Body(new { increments = new Dictionary<string, int> { ["k0"] = 5, ["extra"] = 1 } })))
            .StatusCode.Should().Be(HttpStatusCode.Conflict);
        (await me.DeleteAsync("/api/v1/me/dhikr/another")).StatusCode.Should().Be(HttpStatusCode.Conflict);

        // الأذكار القائمة تواصل العدّ والتصفير
        var after = await Ok(await me.PostAsync("/api/v1/me/dhikr", Body(new { increments = new Dictionary<string, int> { ["k0"] = 5 } })));
        after["totals"]!.AsObject().Should().HaveCount(100);
        after["totals"]!["k0"]!.GetValue<long>().Should().Be(6);
        (await Ok(await me.DeleteAsync("/api/v1/me/dhikr/k0")))["totals"]!["k0"]!.GetValue<long>().Should().Be(0);
    }

    [Fact]
    public async Task One_account_cannot_grow_the_wird_table_with_random_collections()
    {
        var me = _api.Client(await _api.RegisterBeneficiaryAsync());

        object Wird(string collection, int done) => new { collectionId = collection, day = Today, counts = new { s0 = done }, completedItems = 1, totalItems = 2 };
        for (var i = 0; i < 60; i++)
            (await me.PutAsync("/api/v1/me/wird", Body(Wird($"c{i}", 1)))).StatusCode.Should().Be(HttpStatusCode.NoContent);

        (await me.PutAsync("/api/v1/me/wird", Body(Wird("c60", 1)))).StatusCode.Should().Be(HttpStatusCode.Conflict);
        // تحديث مجموعة مسجّلة ما زال يعمل
        (await me.PutAsync("/api/v1/me/wird", Body(Wird("c0", 2)))).StatusCode.Should().Be(HttpStatusCode.NoContent);
        (await Ok(await me.GetAsync($"/api/v1/me/wird?day={Today}")))["collections"]!.AsArray().Should().HaveCount(60);
    }

    [Fact]
    public async Task A_member_removed_from_a_khatma_cannot_rejoin_with_the_code_they_joined_with()
    {
        var owner = _api.Client(await _api.RegisterBeneficiaryAsync());
        var k = await Ok(await owner.PostAsync("/api/v1/me/companion/khatmas", Body(new { mode = "Group", title = "ختمة الحي", displayName = "أبو خالد" })));
        var id = k["id"]!.GetValue<string>();
        var code = k["inviteCode"]!.GetValue<string>();

        var member = _api.Client(await _api.RegisterBeneficiaryAsync());
        await Ok(await member.PostAsync($"/api/v1/me/companion/invites/{code}/join", Body(new { displayName = "ضيف" })));
        var memberKey = (await Ok(await owner.GetAsync($"/api/v1/me/companion/khatmas/{id}")))["members"]!.AsArray()
            .Single(m => !m!["isOwner"]!.GetValue<bool>())!["memberKey"]!.GetValue<string>();

        var removed = await Ok(await owner.PostAsync($"/api/v1/me/companion/khatmas/{id}/actions", Body(new { action = "RemoveMember", memberKey })));
        removed["members"]!.AsArray().Should().ContainSingle();
        var fresh = removed["inviteCode"]!.GetValue<string>();
        fresh.Should().NotBe(code, "الإزالة تجدّد رمز الدعوة");

        (await member.GetAsync($"/api/v1/me/companion/invites/{code}")).StatusCode.Should().Be(HttpStatusCode.NotFound);
        (await member.PostAsync($"/api/v1/me/companion/invites/{code}/join", Body(new { displayName = "ضيف" }))).StatusCode.Should().Be(HttpStatusCode.NotFound);
        (await member.GetAsync($"/api/v1/me/companion/khatmas/{id}")).StatusCode.Should().Be(HttpStatusCode.NotFound);

        // الرمز الجديد يعمل لمن يعطيه المنشئ إياه
        var invited = _api.Client(await _api.RegisterBeneficiaryAsync());
        await Ok(await invited.PostAsync($"/api/v1/me/companion/invites/{fresh}/join", Body(new { displayName = "مدعوّ" })));
    }

    [Fact]
    public async Task Wrong_two_factor_codes_lock_the_account_even_across_fresh_sign_in_tickets()
    {
        var email = $"mfa_{Guid.NewGuid():N}@sanad.test";
        var user = await _api.RegisterBeneficiaryAsync(email);
        var admin = await _api.AdminAsync();
        (await _api.Client(admin).PostAsync($"/api/v1/admin/users/{user.UserId}/roles", Body(new { role = "ContentManager" })))
            .StatusCode.Should().Be(HttpStatusCode.NoContent);

        var anon = _api.Client();
        object Credentials() => new { email, password = "Strong-Pass-123" };
        var setupTicket = (await Ok(await anon.PostAsync("/api/v1/auth/login/email", Body(Credentials()))))["ticket"]!.GetValue<string>();
        var sharedKey = (await Ok(await anon.PostAsync("/api/v1/auth/login/2fa/setup", Body(new { ticket = setupTicket }))))["sharedKey"]!.GetValue<string>();
        await Ok(await anon.PostAsync("/api/v1/auth/login/2fa/enable", Body(new { ticket = setupTicket, code = Totp.Compute(sharedKey) })));

        async Task<string> TicketAsync()
        {
            var login = await Ok(await anon.PostAsync("/api/v1/auth/login/email", Body(Credentials())));
            login["stage"]!.GetValue<string>().Should().Be("RequiresTwoFactorCode");
            return login["ticket"]!.GetValue<string>();
        }
        async Task<HttpStatusCode> VerifyAsync(string ticket, string code) =>
            (await anon.PostAsync("/api/v1/auth/login/2fa/verify", Body(new { ticket, code }))).StatusCode;

        // من يعرف كلمة المرور يطلب تذكرة جديدة كلما شاء: خمس محاولات خاطئة موزّعة على تذكرتين
        var first = await TicketAsync();
        for (var i = 0; i < 3; i++) (await VerifyAsync(first, "000000")).Should().Be(HttpStatusCode.Unauthorized);
        var second = await TicketAsync();
        for (var i = 0; i < 2; i++) (await VerifyAsync(second, "000000")).Should().Be(HttpStatusCode.Unauthorized);

        // الحساب مقفل: الرمز الصحيح مرفوض الآن، وكذلك كلمة المرور الصحيحة
        (await VerifyAsync(second, Totp.Compute(sharedKey))).Should().Be(HttpStatusCode.Unauthorized);
        (await anon.PostAsync("/api/v1/auth/login/email", Body(Credentials()))).StatusCode.Should().Be(HttpStatusCode.Unauthorized);
    }
}
