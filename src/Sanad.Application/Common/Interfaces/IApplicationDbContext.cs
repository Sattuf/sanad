using Microsoft.EntityFrameworkCore;
using Sanad.Domain.Audit;
using Sanad.Domain.Common;
using Sanad.Domain.Companion;
using Sanad.Domain.Consent;
using Sanad.Domain.Ruqyah;
using Sanad.Domain.RuqyahLibrary;

namespace Sanad.Application.Common.Interfaces;

public interface IApplicationDbContext
{
    DbSet<AudioTrack> AudioTracks { get; }
    DbSet<UserFavoriteTrack> UserFavoriteTracks { get; }
    DbSet<DailyWirdProgress> DailyWirdProgress { get; }
    DbSet<DhikrTally> DhikrTallies { get; }
    DbSet<WrittenDua> WrittenDuas { get; }
    DbSet<ReminderDevice> ReminderDevices { get; }
    DbSet<SharedContentLink> SharedContentLinks { get; }
    DbSet<ConsentRecord> ConsentRecords { get; }
    DbSet<AuditLogEntry> AuditLogEntries { get; }
    DbSet<StoredFile> StoredFiles { get; }
    DbSet<PlanAuthor> PlanAuthors { get; }
    DbSet<RuqyahPlan> RuqyahPlans { get; }
    DbSet<PlanEnrollment> PlanEnrollments { get; }
    DbSet<Khatma> Khatmas { get; }
    DbSet<CompanionEventCounter> CompanionEventCounters { get; }

    Task<int> SaveChangesAsync(CancellationToken cancellationToken);
}
