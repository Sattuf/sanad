using FluentAssertions;
using Sanad.Api.IntegrationTests.Infrastructure;
using static Sanad.Api.IntegrationTests.Infrastructure.TestApi;

namespace Sanad.Api.IntegrationTests;

/// <summary>مرشّحات الدليل التي تبني الثقة: المدينة من قائمة فعلية، و«راقية» لمن تطلبها، وفئة المستند المعتمد في شارة التوثيق.</summary>
[Collection("api")]
public sealed class DirectoryTrustTests(ApiFixture fixture)
{
    private readonly TestApi _api = fixture.Api;

    [Fact]
    public async Task Gender_and_city_filter_the_directory_and_the_badge_names_the_document_kind()
    {
        var p = await _api.PublishedPractitionerAsync(slots: 0);
        // المدينة من القائمة الثابتة: يضيفها المنسق أولاً (ADR-0025)
        var city = $"مدينة-{Guid.NewGuid():N}"[..20];
        await Ok(await _api.Client(await _api.CoordinatorAsync()).PostAsync("/api/v1/admin/cities", Body(new { name = city })));
        await EnsureSuccess(await _api.Client(p.Session).PutAsync("/api/v1/me/provider-profile", Body(new
        {
            displayName = "الراقية تجريبية",
            declaredTitle = "راقية شرعية مجازة",
            practiceScope = "رقية شرعية للنساء بالقرآن والأدعية المأثورة",
            languages = new[] { "ar" },
            deliveryMode = "InPerson",
            city,
            professionalBoundariesNote = "الرقية دعاء وسبب، والشفاء بيد الله وحده",
            gender = "Female",
        })));

        var cities = await Ok(await _api.Client().GetAsync("/api/v1/directory/cities"));
        cities.AsArray().Select(c => c!.GetValue<string>()).Should().Contain(city);

        var women = await Ok(await _api.Client().GetAsync($"/api/v1/directory?gender=Female&city={Uri.EscapeDataString(city)}"));
        var item = women["items"]!.AsArray().Should().ContainSingle().Subject!;
        item["id"]!.GetValue<string>().Should().Be(p.ProviderProfileId.ToString());
        item["gender"]!.GetValue<string>().Should().Be("Female");
        item["verification"]!["documentType"]!.GetValue<string>().Should().Be("ShariaIjazah");

        var men = await Ok(await _api.Client().GetAsync($"/api/v1/directory?gender=Male&city={Uri.EscapeDataString(city)}"));
        men["items"]!.AsArray().Should().BeEmpty();

        var page = await Ok(await _api.Client().GetAsync($"/api/v1/providers/{p.ProviderProfileId}"));
        page["gender"]!.GetValue<string>().Should().Be("Female");
        page["verification"]!["documentType"]!.GetValue<string>().Should().Be("ShariaIjazah");
        // جهة الإصدار والملف لا يظهران للعموم
        page["verification"]!.AsObject().Should().NotContainKey("issuingAuthority");
    }

    [Fact]
    public async Task Unknown_gender_value_is_rejected()
    {
        var res = await _api.Client().GetAsync("/api/v1/directory?gender=Other");
        ((int)res.StatusCode).Should().Be(400);
    }
}
