using Microsoft.EntityFrameworkCore;
using Sanad.Domain.Audit;
using Sanad.Domain.Common;
using Sanad.Domain.Companion;
using Sanad.Domain.Consent;
using Sanad.Domain.Directory;
using Sanad.Domain.Messaging;
using Sanad.Domain.PatientCare;
using Sanad.Domain.Ruqyah;
using Sanad.Domain.RuqyahLibrary;
using Sanad.Domain.Safety;
using Sanad.Domain.Scheduling;
using Sanad.Domain.Verification;

namespace Sanad.Application.Common.Interfaces;

public interface IApplicationDbContext
{
    DbSet<Organization> Organizations { get; }
    DbSet<ProviderProfile> ProviderProfiles { get; }
    DbSet<ServiceOffering> ServiceOfferings { get; }
    DbSet<VerificationRecord> VerificationRecords { get; }
    DbSet<ProviderInvitation> ProviderInvitations { get; }
    DbSet<DirectoryCity> DirectoryCities { get; }
    DbSet<AvailabilitySlot> AvailabilitySlots { get; }
    DbSet<BookingRequest> BookingRequests { get; }
    DbSet<Conversation> Conversations { get; }
    DbSet<Message> Messages { get; }
    DbSet<ProviderCaseNote> ProviderCaseNotes { get; }
    DbSet<ProviderRecommendation> ProviderRecommendations { get; }
    DbSet<AudioTrack> AudioTracks { get; }
    DbSet<UserFavoriteTrack> UserFavoriteTracks { get; }
    DbSet<DailyWirdProgress> DailyWirdProgress { get; }
    DbSet<DhikrTally> DhikrTallies { get; }
    DbSet<WrittenDua> WrittenDuas { get; }
    DbSet<ReminderDevice> ReminderDevices { get; }
    DbSet<SharedContentLink> SharedContentLinks { get; }
    DbSet<ConsentRecord> ConsentRecords { get; }
    DbSet<Report> Reports { get; }
    DbSet<EscalationCase> EscalationCases { get; }
    DbSet<AuditLogEntry> AuditLogEntries { get; }
    DbSet<StoredFile> StoredFiles { get; }
    DbSet<PlanAuthor> PlanAuthors { get; }
    DbSet<RuqyahPlan> RuqyahPlans { get; }
    DbSet<PlanEnrollment> PlanEnrollments { get; }
    DbSet<Khatma> Khatmas { get; }
    DbSet<CompanionEventCounter> CompanionEventCounters { get; }

    Task<int> SaveChangesAsync(CancellationToken cancellationToken);
}
