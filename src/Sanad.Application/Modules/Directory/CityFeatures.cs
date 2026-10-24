using FluentValidation;
using MediatR;
using Microsoft.EntityFrameworkCore;
using Sanad.Application.Common.Exceptions;
using Sanad.Application.Common.Interfaces;
using Sanad.Application.Common.Messaging;
using Sanad.Domain.Directory;
using Sanad.Domain.Exceptions;
using Sanad.Domain.Identity;

namespace Sanad.Application.Modules.Directory;

/*
  قائمة المدن الثابتة (ADR-0025): يختار المختص مدينته منها، ويختار المستخدم «مدينتي» ويقترحها جهازه محلياً
  من الإحداثيات التقريبية هنا — لا يُرسل موقع المستخدم للخادم أبداً.
*/

public sealed record CityDto(Guid Id, string Name, double? Latitude, double? Longitude);

public sealed record CityAdminDto(Guid Id, string Name, double? Latitude, double? Longitude, bool IsActive, int SortOrder)
{
    public static CityAdminDto From(DirectoryCity c) => new(c.Id, c.Name, c.Latitude, c.Longitude, c.IsActive, c.SortOrder);
}

[AllowAnonymousRequest]
public sealed record GetCitiesQuery : IQuery<IReadOnlyList<CityDto>>;

public sealed class GetCitiesQueryHandler(IApplicationDbContext db) : IRequestHandler<GetCitiesQuery, IReadOnlyList<CityDto>>
{
    public async Task<IReadOnlyList<CityDto>> Handle(GetCitiesQuery request, CancellationToken cancellationToken) =>
        await db.DirectoryCities.AsNoTracking().Where(c => c.IsActive).OrderBy(c => c.SortOrder).ThenBy(c => c.Name)
            .Select(c => new CityDto(c.Id, c.Name, c.Latitude, c.Longitude)).ToListAsync(cancellationToken);
}

[RequireRoles(SanadRoles.Coordinator, RequireMfa = true)]
public sealed record GetCitiesForAdminQuery : IQuery<IReadOnlyList<CityAdminDto>>;

public sealed class GetCitiesForAdminQueryHandler(IApplicationDbContext db) : IRequestHandler<GetCitiesForAdminQuery, IReadOnlyList<CityAdminDto>>
{
    public async Task<IReadOnlyList<CityAdminDto>> Handle(GetCitiesForAdminQuery request, CancellationToken cancellationToken) =>
        (await db.DirectoryCities.AsNoTracking().OrderBy(c => c.SortOrder).ThenBy(c => c.Name).ToListAsync(cancellationToken))
            .Select(CityAdminDto.From).ToList();
}

public abstract record CityInput(string Name, double? Latitude, double? Longitude, int? SortOrder);

public sealed class CityInputValidator : AbstractValidator<CityInput>
{
    public CityInputValidator()
    {
        RuleFor(x => x.Name).NotEmpty().MaximumLength(100);
        RuleFor(x => x.Latitude).InclusiveBetween(-90, 90);
        RuleFor(x => x.Longitude).InclusiveBetween(-180, 180);
    }
}

[RequireRoles(SanadRoles.Coordinator, RequireMfa = true)]
public sealed record CreateCityCommand(string Name, double? Latitude, double? Longitude, int? SortOrder)
    : CityInput(Name, Latitude, Longitude, SortOrder), ICommand<CityAdminDto>;

public sealed class CreateCityCommandValidator : AbstractValidator<CreateCityCommand>
{
    public CreateCityCommandValidator() => Include(new CityInputValidator());
}

public sealed class CreateCityCommandHandler(IApplicationDbContext db, IDirectorySearchCache cache) : IRequestHandler<CreateCityCommand, CityAdminDto>
{
    public async Task<CityAdminDto> Handle(CreateCityCommand request, CancellationToken cancellationToken)
    {
        var name = request.Name.Trim();
        if (await db.DirectoryCities.AnyAsync(c => c.Name == name, cancellationToken))
            throw new DomainException("هذه المدينة في القائمة بالفعل.", "duplicate_city");
        var order = request.SortOrder ?? ((await db.DirectoryCities.MaxAsync(c => (int?)c.SortOrder, cancellationToken) ?? 0) + 10);
        var city = DirectoryCity.Create(name, request.Latitude, request.Longitude, order);
        db.DirectoryCities.Add(city);
        await db.SaveChangesAsync(cancellationToken);
        await cache.InvalidateAsync(CacheKeys.DirectoryPrefix, cancellationToken);
        return CityAdminDto.From(city);
    }
}

[RequireRoles(SanadRoles.Coordinator, RequireMfa = true)]
public sealed record UpdateCityCommand(Guid Id, string Name, double? Latitude, double? Longitude, int? SortOrder, bool IsActive)
    : CityInput(Name, Latitude, Longitude, SortOrder), ICommand<CityAdminDto>;

public sealed class UpdateCityCommandValidator : AbstractValidator<UpdateCityCommand>
{
    public UpdateCityCommandValidator() => Include(new CityInputValidator());
}

public sealed class UpdateCityCommandHandler(IApplicationDbContext db, IDirectorySearchCache cache) : IRequestHandler<UpdateCityCommand, CityAdminDto>
{
    public async Task<CityAdminDto> Handle(UpdateCityCommand request, CancellationToken cancellationToken)
    {
        var city = await db.DirectoryCities.FirstOrDefaultAsync(c => c.Id == request.Id, cancellationToken)
            ?? throw new NotFoundException("المدينة", request.Id);
        var name = request.Name.Trim();
        if (await db.DirectoryCities.AnyAsync(c => c.Id != city.Id && c.Name == name, cancellationToken))
            throw new DomainException("هذه المدينة في القائمة بالفعل.", "duplicate_city");
        city.Update(name, request.Latitude, request.Longitude, request.IsActive, request.SortOrder ?? city.SortOrder);
        await db.SaveChangesAsync(cancellationToken);
        await cache.InvalidateAsync(CacheKeys.DirectoryPrefix, cancellationToken);
        return CityAdminDto.From(city);
    }
}
