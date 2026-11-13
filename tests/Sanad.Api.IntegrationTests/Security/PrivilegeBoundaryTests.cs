using System.Net;
using FluentAssertions;
using Sanad.Api.IntegrationTests.Infrastructure;
using static Sanad.Api.IntegrationTests.Infrastructure.TestApi;

namespace Sanad.Api.IntegrationTests.Security;

/// <summary>
/// حدود الصلاحية داخل الدور نفسه — ما لا تكشفه مصفوفة الأدوار ولا اختبار الوصول بين المستخدمين:
/// منسق لا يمنح نفسه إشرافاً على حساب بلا بلاغ موثَّق، ومختص معلَّق لا يبقى متصرفاً في حجوزاته القائمة.
/// </summary>
public sealed class PrivilegeBoundaryTests(MatrixFixture fx) : IClassFixture<MatrixFixture>
{
    private const string SecretNote = "ملاحظة خاصة لا يقرؤها إلا المختص المُسنَد";

    private async Task<Guid> ConversationAsync(Session beneficiary, Guid booking)
    {
        var conv = await Ok(await fx.Api.Client(beneficiary).PostAsync($"/api/v1/bookings/{booking}/conversation", null));
        return Guid.Parse(conv["id"]!.GetValue<string>());
    }

    [Fact]
    public async Task Coordinator_cannot_open_an_escalation_without_a_substantiated_report()
    {
        var api = fx.Api;
        var p = await api.PublishedPractitionerAsync();
        var a = await api.RegisterBeneficiaryAsync();
        var booking = await api.AcceptedBookingAsync(a, p, 0, SecretNote);
        var coordinator = api.Client(await api.CoordinatorAsync());

        // بلا تصعيد: الملاحظة غير موجودة بالنسبة للمنسق
        (await coordinator.GetAsync($"/api/v1/bookings/{booking}/note")).StatusCode.Should().Be(HttpStatusCode.NotFound);

        // «إعادة الحساب» على حساب بلا أي بلاغ موثَّق لا تفتح ملفاً — على المستفيد ولا على المختص
        foreach (var subject in new[] { a.UserId, p.Session.UserId })
        {
            var recompute = await coordinator.PostAsync("/api/v1/admin/escalations/recompute", Body(new { subjectAccountId = subject }));
            recompute.StatusCode.Should().Be(HttpStatusCode.NotFound);
        }
        var cases = (await Ok(await coordinator.GetAsync("/api/v1/admin/escalations?openOnly=false"))).AsArray();
        cases.Select(c => c!["subjectAccountId"]!.GetValue<string>()).Should().NotContain([a.UserId.ToString(), p.Session.UserId.ToString()]);

        foreach (var path in new[] { "note", "provider-note" })
        {
            var res = await coordinator.GetAsync($"/api/v1/bookings/{booking}/{path}");
            res.StatusCode.Should().Be(HttpStatusCode.NotFound);
            (await res.Content.ReadAsStringAsync()).Should().NotContain(SecretNote);
        }

        // المسار المشروع ما زال يعمل: بلاغ من طرف آخر يوثّقه المنسق ⇐ ملف مفتوح ⇐ إشراف، وإعادة الحساب عليه مسموحة
        var reporter = await api.RegisterBeneficiaryAsync();
        var report = await Ok(await api.Client(reporter, Guid.NewGuid().ToString()).PostAsync("/api/v1/reports", Body(new
        {
            targetType = "UserAccount",
            targetId = a.UserId,
            category = "Harassment",
            severity = "Medium",
            description = "رسائل مزعجة",
        })));
        await Ok(await coordinator.PostAsync($"/api/v1/admin/reports/{report["id"]}/review", Body(new { substantiated = true, involvesPossibleCrimeOrMinorRisk = false })));
        (await Ok(await coordinator.GetAsync($"/api/v1/bookings/{booking}/note")))["note"]!.GetValue<string>().Should().Be(SecretNote);
        await Ok(await coordinator.PostAsync("/api/v1/admin/escalations/recompute", Body(new { subjectAccountId = a.UserId })));
    }

    [Fact]
    public async Task Suspended_provider_cannot_keep_acting_on_beneficiaries()
    {
        var api = fx.Api;
        var p = await api.PublishedPractitionerAsync();
        var a = await api.RegisterBeneficiaryAsync();
        var b = await api.RegisterBeneficiaryAsync();
        var c = await api.RegisterBeneficiaryAsync();
        var accepted = await api.AcceptedBookingAsync(a, p, 0, SecretNote);
        var conversation = await ConversationAsync(a, accepted);
        var pending = await api.CreateBookingAsync(b, p, 1, SecretNote);
        var silent = await api.AcceptedBookingAsync(c, p, 2); // مقبول بلا محادثة بعد
        var provider = api.Client(p.Session);
        var coordinator = api.Client(await api.CoordinatorAsync());

        await EnsureSuccess(await coordinator.PostAsync($"/api/v1/admin/profiles/{p.ProviderProfileId}/suspend", Body(new { reasonCode = "manual_review" })));

        async Task Forbidden(Task<HttpResponseMessage> call, string what)
        {
            using var res = await call;
            var body = await res.Content.ReadAsStringAsync();
            res.StatusCode.Should().Be(HttpStatusCode.Forbidden, $"{what} ({body})");
            body.Should().NotContain(SecretNote);
        }

        await Forbidden(provider.PostAsync($"/api/v1/bookings/{pending}/accept", null), "accept a pending booking");
        await Forbidden(provider.PostAsync($"/api/v1/bookings/{pending}/propose-alternative", Body(new { alternativeSlotId = p.SlotIds[0] })), "propose an alternative");
        await Forbidden(provider.GetAsync($"/api/v1/bookings/{pending}/note"), "read the note of a pending booking");
        await Forbidden(provider.GetAsync($"/api/v1/bookings/{accepted}/note"), "read the note of an accepted booking");
        await Forbidden(provider.PostAsync($"/api/v1/bookings/{accepted}/recommendations", Body(new { guidanceText = "المحافظة على أذكار الصباح والمساء." })), "send a recommendation");
        await Forbidden(provider.PostAsync($"/api/v1/conversations/{conversation}/messages", Body(new { body = "رسالة بعد التعليق" })), "message a beneficiary");
        await Forbidden(provider.PostAsync($"/api/v1/bookings/{silent}/conversation", null), "open a new conversation");

        // لم يتغيّر شيء عند المستفيدين
        (await Ok(await api.Client(b).GetAsync($"/api/v1/bookings/{pending}")))["status"]!.GetValue<string>().Should().Be("UnderReview");
        (await Ok(await api.Client(a).GetAsync("/api/v1/me/recommendations"))).AsArray().Should().BeEmpty();
        (await Ok(await api.Client(a).GetAsync($"/api/v1/conversations/{conversation}/messages"))).AsArray().Should().BeEmpty();
        (await Ok(await api.Client(c).GetAsync($"/api/v1/bookings/{silent}")))["conversationId"].Should().BeNull();

        // ما يبقى له: يرى حجوزاته ومحادثته القائمة، ويرفض ويلغي؛ والمستفيد يقرأ ملاحظته
        await Ok(await provider.GetAsync($"/api/v1/bookings/{accepted}"));
        await Ok(await provider.GetAsync($"/api/v1/conversations/{conversation}/messages"));
        await EnsureSuccess(await provider.PostAsync($"/api/v1/bookings/{pending}/reject", Body(new { administrativeReason = "تعذّر الموعد" })));
        await EnsureSuccess(await provider.PostAsync($"/api/v1/bookings/{silent}/cancel", null));
        (await Ok(await api.Client(a).GetAsync($"/api/v1/bookings/{accepted}/note")))["note"]!.GetValue<string>().Should().Be(SecretNote);

        // والمنع مربوط بالتعليق نفسه: برفعه تعود صلاحيته على حجزه
        await EnsureSuccess(await coordinator.PostAsync($"/api/v1/admin/profiles/{p.ProviderProfileId}/lift-suspension", null));
        (await Ok(await provider.GetAsync($"/api/v1/bookings/{accepted}/note")))["note"]!.GetValue<string>().Should().Be(SecretNote);
        await Ok(await provider.PostAsync($"/api/v1/conversations/{conversation}/messages", Body(new { body = "عدنا بعد رفع التعليق" })));
    }
}
