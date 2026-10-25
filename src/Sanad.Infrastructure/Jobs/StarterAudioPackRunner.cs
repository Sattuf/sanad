using System.Threading.Channels;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;
using Sanad.Application.Common.Interfaces;
using Sanad.Application.Modules.RuqyahLibrary;

namespace Sanad.Infrastructure.Jobs;

/// <summary>
/// يشغّل «حزمة الرقية الأساسية» في الخلفية: طلب المدير يعود فوراً، والمقاطع تظهر في المكتبة واحداً تلو الآخر.
/// تشغيل واحد في كل مرة؛ فشل عنصر يُسجَّل ولا يوقف البقية.
/// </summary>
public sealed class StarterAudioPackRunner(IServiceScopeFactory scopes, IDateTime clock, ILogger<StarterAudioPackRunner> logger)
    : BackgroundService, IStarterAudioPackRunner
{
    private readonly Channel<Guid> _requests = Channel.CreateBounded<Guid>(1);
    private readonly Lock _gate = new();
    private StarterPackStatusDto _status = new(false, 0, 0, 0, 0, [], null, null);

    public StarterPackStatusDto Status
    {
        get { lock (_gate) return _status; }
    }

    public bool TryStart(Guid requestedByUserId)
    {
        lock (_gate)
        {
            if (_status.Running) return false;
            _status = new StarterPackStatusDto(true, 0, 0, 0, 0, [], clock.UtcNow, null);
        }
        if (_requests.Writer.TryWrite(requestedByUserId)) return true;
        lock (_gate) _status = _status with { Running = false };
        return false;
    }

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        await foreach (var userId in _requests.Reader.ReadAllAsync(stoppingToken))
        {
            var failures = new List<string>();
            int imported = 0, skipped = 0, done = 0;
            try
            {
                await using var scope = scopes.CreateAsyncScope();
                var importer = scope.ServiceProvider.GetRequiredService<StarterAudioPackImporter>();
                var plan = await importer.PlanAsync(stoppingToken);
                Update(plan.Count, done, imported, skipped, failures);
                foreach (var item in plan)
                {
                    try
                    {
                        if (await importer.ImportAsync(item, userId, stoppingToken)) imported++;
                        else skipped++;
                    }
                    catch (Exception ex) when (ex is not OperationCanceledException)
                    {
                        logger.LogWarning(ex, "Starter audio pack item failed: {Item}", item.Label);
                        failures.Add($"{item.Label}: {ex.Message}");
                    }
                    done++;
                    Update(plan.Count, done, imported, skipped, failures);
                }
            }
            catch (Exception ex) when (ex is not OperationCanceledException)
            {
                logger.LogError(ex, "Starter audio pack failed");
                failures.Add(ex.Message);
            }
            lock (_gate) _status = _status with { Running = false, Failures = failures.ToList(), FinishedAtUtc = clock.UtcNow };
        }
    }

    private void Update(int total, int done, int imported, int skipped, List<string> failures)
    {
        lock (_gate) _status = _status with { Total = total, Done = done, Imported = imported, Skipped = skipped, Failures = failures.ToList() };
    }
}
