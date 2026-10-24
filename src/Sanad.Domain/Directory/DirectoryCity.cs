using Sanad.Domain.Common;
using Sanad.Domain.Exceptions;

namespace Sanad.Domain.Directory;

/// <summary>
/// مدينة في قائمة الدليل الثابتة (ADR-0025): يختار المختص منها بدل الكتابة الحرة، ويختار المستخدم «مدينتي».
/// الإحداثيات مركز تقريبي للمدينة، يقترح به الجهاز أقرب مدينة محلياً — لا تُرسل إحداثيات المستخدم أبداً.
/// </summary>
public sealed class DirectoryCity : BaseEntity, IAggregateRoot
{
    private DirectoryCity() { }

    public string Name { get; private set; } = null!;
    public double? Latitude { get; private set; }
    public double? Longitude { get; private set; }
    public bool IsActive { get; private set; } = true;
    public int SortOrder { get; private set; }

    public static DirectoryCity Create(string name, double? latitude, double? longitude, int sortOrder)
    {
        var city = new DirectoryCity();
        city.Update(name, latitude, longitude, true, sortOrder);
        return city;
    }

    public void Update(string name, double? latitude, double? longitude, bool isActive, int sortOrder)
    {
        if (latitude is { } lat && (lat < -90 || lat > 90)) throw new DomainException("خط العرض بين -90 و90.");
        if (longitude is { } lng && (lng < -180 || lng > 180)) throw new DomainException("خط الطول بين -180 و180.");
        if ((latitude is null) != (longitude is null)) throw new DomainException("الإحداثيات تُدخل معاً أو تُترك معاً.");
        Name = Guard.Required(name, "اسم المدينة", 100);
        Latitude = latitude;
        Longitude = longitude;
        IsActive = isActive;
        SortOrder = sortOrder;
    }
}
