using FluentAssertions;
using Sanad.Api.IntegrationTests.Infrastructure;
using static Sanad.Api.IntegrationTests.Infrastructure.TestApi;

namespace Sanad.Api.IntegrationTests;

/// <summary>قائمة المدن الثابتة (ADR-0025): قائمة بداية بإحداثيات تقريبية، يحرّرها المنسق، ويختار المختص منها فقط.</summary>
[Collection("api")]
public sealed class CityListTests(ApiFixture fixture)
{
    private readonly TestApi _api = fixture.Api;

    [Fact]
    public async Task Starter_cities_are_public_with_approximate_coordinates()
    {
        var cities = await Ok(await _api.Client().GetAsync("/api/v1/cities"));
        var riyadh = cities.AsArray().Single(c => c!["name"]!.GetValue<string>() == "الرياض")!;
        riyadh["latitude"]!.GetValue<double>().Should().BeApproximately(24.7, 0.1);
        cities.AsArray().Count.Should().BeGreaterThanOrEqualTo(20);
    }

    [Fact]
    public async Task Coordinator_curates_the_list_and_practitioners_must_pick_from_it()
    {
        var coordinator = _api.Client(await _api.CoordinatorAsync());
        var name = $"بلدة-{Guid.NewGuid():N}"[..16];
        var created = await Ok(await coordinator.PostAsync("/api/v1/admin/cities", Body(new { name, latitude = 22.5, longitude = 41.1 })));
        var id = created["id"]!.GetValue<string>();
        ((int)(await coordinator.PostAsync("/api/v1/admin/cities", Body(new { name }))).StatusCode).Should().BeInRange(400, 422);

        var p = await _api.PublishedPractitionerAsync(slots: 0);
        var sheikh = _api.Client(p.Session);
        object Profile(string city) => new
        {
            displayName = "الشيخ مختص تجريبي",
            declaredTitle = "راقٍ شرعي مجاز",
            practiceScope = "رقية شرعية وإرشاد ديني ضمن نطاق محدد",
            languages = new[] { "ar" },
            deliveryMode = "Remote",
            city,
            professionalBoundariesNote = "الرقية دعاء وسبب، والشفاء بيد الله وحده",
        };

        var unknown = await sheikh.PutAsync("/api/v1/me/provider-profile", Body(Profile("مدينة لا توجد")));
        ((int)unknown.StatusCode).Should().BeInRange(400, 422);
        (await unknown.Content.ReadAsStringAsync()).Should().Contain("unknown_city");
        await EnsureSuccess(await sheikh.PutAsync("/api/v1/me/provider-profile", Body(Profile(name))));

        // المدينة المعطّلة تختفي من القائمة العامة ولا تُختار من جديد
        await Ok(await coordinator.PutAsync($"/api/v1/admin/cities/{id}", Body(new { name, latitude = 22.5, longitude = 41.1, isActive = false })));
        var publicList = await Ok(await _api.Client().GetAsync("/api/v1/cities"));
        publicList.AsArray().Select(c => c!["name"]!.GetValue<string>()).Should().NotContain(name);
    }
}
