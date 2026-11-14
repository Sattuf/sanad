using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using Sanad.Domain.Audit;
using Sanad.Domain.Common;
using Sanad.Domain.Consent;
using Sanad.Domain.Ruqyah;
using Sanad.Domain.RuqyahLibrary;
using Sanad.Infrastructure.Identity;

namespace Sanad.Infrastructure.Persistence.Configurations;

// ملاحظة عامة: الأعمدة المشفّرة (…Encrypted) نص خام مشفّر — لا فهرس نصي عليها أبداً، ولا ValueConverter يفك التشفير تلقائياً.

public sealed class AudioTrackConfiguration : IEntityTypeConfiguration<AudioTrack>
{
    public void Configure(EntityTypeBuilder<AudioTrack> b)
    {
        b.ToTable("AudioTracks");
        b.HasKey(x => x.Id);
        b.Property(x => x.Title).HasMaxLength(200).IsRequired();
        b.Property(x => x.SourceLabel).HasMaxLength(200).IsRequired();
        b.Property(x => x.Description).HasMaxLength(1500);
        b.Property(x => x.Category).HasConversion<string>().HasMaxLength(40);
        b.Property(x => x.MediaKind).HasConversion<string>().HasMaxLength(20);
        b.Property(x => x.AudioStorageKey).HasMaxLength(300);
        b.Property(x => x.AudioContentType).HasMaxLength(50);
        b.Property(x => x.YouTubeVideoId).HasMaxLength(11);
        b.Property(x => x.SourceUrl).HasMaxLength(500);
        b.HasIndex(x => new { x.Category, x.IsPublished });
        // القيم الفارغة (NULL) لا تتعارض في الفهرس الفريد على PostgreSQL ولا SQLite
        b.HasIndex(x => x.AudioStorageKey).IsUnique();
        b.HasIndex(x => x.YouTubeVideoId).IsUnique();
        b.HasIndex(x => x.SourceUrl);
    }
}

public sealed class UserFavoriteTrackConfiguration : IEntityTypeConfiguration<UserFavoriteTrack>
{
    public void Configure(EntityTypeBuilder<UserFavoriteTrack> b)
    {
        b.ToTable("UserFavoriteTracks");
        b.HasKey(x => x.Id);
        b.HasIndex(x => new { x.UserId, x.AudioTrackId }).IsUnique();
    }
}

public sealed class DailyWirdProgressConfiguration : IEntityTypeConfiguration<DailyWirdProgress>
{
    private static readonly System.Text.Json.JsonSerializerOptions Json = new();

    public void Configure(EntityTypeBuilder<DailyWirdProgress> b)
    {
        b.ToTable("DailyWirdProgress");
        b.HasKey(x => x.Id);
        b.Property(x => x.CollectionId).HasMaxLength(60).IsRequired();
        b.Property(x => x.Counts).HasMaxLength(8000).HasConversion(
                v => System.Text.Json.JsonSerializer.Serialize(v, Json),
                v => System.Text.Json.JsonSerializer.Deserialize<Dictionary<string, int>>(v, Json) ?? new Dictionary<string, int>(),
                new Microsoft.EntityFrameworkCore.ChangeTracking.ValueComparer<Dictionary<string, int>>(
                    (a, c) => a!.Count == c!.Count && !a.Except(c).Any(),
                    v => v.Aggregate(0, (h, kv) => HashCode.Combine(h, kv.Key, kv.Value)),
                    v => new Dictionary<string, int>(v)));
        b.Ignore(x => x.IsComplete);
        b.HasIndex(x => new { x.UserId, x.CollectionId, x.Day }).IsUnique();
        b.HasIndex(x => new { x.UserId, x.Day });
    }
}

public sealed class DhikrTallyConfiguration : IEntityTypeConfiguration<DhikrTally>
{
    public void Configure(EntityTypeBuilder<DhikrTally> b)
    {
        b.ToTable("DhikrTallies");
        b.HasKey(x => x.Id);
        b.Property(x => x.DhikrKey).HasMaxLength(40).IsRequired();
        b.HasIndex(x => new { x.UserId, x.DhikrKey }).IsUnique();
    }
}

public sealed class ReminderDeviceConfiguration : IEntityTypeConfiguration<ReminderDevice>
{
    public void Configure(EntityTypeBuilder<ReminderDevice> b)
    {
        b.ToTable("ReminderDevices");
        b.HasKey(x => x.Id);
        b.Property(x => x.Endpoint).HasMaxLength(1000).IsRequired();
        b.Property(x => x.P256dh).HasMaxLength(200).IsRequired();
        b.Property(x => x.Auth).HasMaxLength(100).IsRequired();
        b.Property(x => x.TimeZone).HasMaxLength(64).IsRequired();
        b.Property(x => x.Client).HasConversion<string>().HasMaxLength(20);
        b.HasIndex(x => x.Endpoint).IsUnique();
        b.HasIndex(x => x.UserId);
        b.HasIndex(x => x.NextDueAtUtc);
    }
}

public sealed class WrittenDuaConfiguration : IEntityTypeConfiguration<WrittenDua>
{
    public void Configure(EntityTypeBuilder<WrittenDua> b)
    {
        b.ToTable("WrittenDuas");
        b.HasKey(x => x.Id);
        b.Property(x => x.CollectionId).HasMaxLength(50).IsRequired();
        b.Property(x => x.Title).HasMaxLength(150).IsRequired();
        b.Property(x => x.Text).HasMaxLength(3000).IsRequired();
        b.Property(x => x.Source).HasMaxLength(300).IsRequired();
        b.Property(x => x.Note).HasMaxLength(1000);
        b.Property(x => x.ReviewNote).HasMaxLength(500);
        b.Property(x => x.Status).HasConversion<string>().HasMaxLength(20);
        b.HasIndex(x => new { x.Status, x.CollectionId, x.SortOrder });
    }
}

public sealed class SharedContentLinkConfiguration : IEntityTypeConfiguration<SharedContentLink>
{
    public void Configure(EntityTypeBuilder<SharedContentLink> b)
    {
        b.ToTable("SharedContentLinks");
        b.HasKey(x => x.Id);
        b.Property(x => x.ShortCode).HasMaxLength(SharedContentLink.ShortCodeLength).IsRequired();
        b.HasIndex(x => x.ShortCode).IsUnique();
        b.HasIndex(x => new { x.AudioTrackId, x.CreatedByUserId });
    }
}

public sealed class ConsentRecordConfiguration : IEntityTypeConfiguration<ConsentRecord>
{
    public void Configure(EntityTypeBuilder<ConsentRecord> b)
    {
        b.ToTable("ConsentRecords");
        b.HasKey(x => x.Id);
        b.Property(x => x.Type).HasConversion<string>().HasMaxLength(40);
        b.Property(x => x.PolicyVersion).HasMaxLength(20).IsRequired();
        b.Ignore(x => x.IsActive);
        b.HasIndex(x => new { x.UserId, x.Type });
    }
}

public sealed class AuditLogEntryConfiguration : IEntityTypeConfiguration<AuditLogEntry>
{
    public void Configure(EntityTypeBuilder<AuditLogEntry> b)
    {
        b.ToTable("AuditLogEntries");
        b.HasKey(x => x.Id);
        b.Property(x => x.Action).HasMaxLength(150).IsRequired();
        b.Property(x => x.EntityType).HasMaxLength(100).IsRequired();
        b.Property(x => x.MetadataJson).HasMaxLength(4000);
        b.Property(x => x.CorrelationId).HasMaxLength(100);
        b.HasIndex(x => new { x.Action, x.OccurredAtUtc });
        b.HasIndex(x => x.ActorUserId);
    }
}

public sealed class StoredFileConfiguration : IEntityTypeConfiguration<StoredFile>
{
    public void Configure(EntityTypeBuilder<StoredFile> b)
    {
        b.ToTable("StoredFiles");
        b.HasKey(x => x.Id);
        b.Property(x => x.Purpose).HasConversion<string>().HasMaxLength(40);
        b.Property(x => x.StorageKey).HasMaxLength(300).IsRequired();
        b.Property(x => x.ContentType).HasMaxLength(100).IsRequired();
        b.Property(x => x.Sha256).HasMaxLength(64).IsRequired();
        b.HasIndex(x => x.StorageKey).IsUnique();
        b.HasIndex(x => x.OwnerUserId);
    }
}

// ── بنية تحتية ────────────────────────────────────────────────────────────────
public sealed class OutboxMessageConfiguration : IEntityTypeConfiguration<OutboxMessage>
{
    public void Configure(EntityTypeBuilder<OutboxMessage> b)
    {
        b.ToTable("OutboxMessages");
        b.HasKey(x => x.Id);
        b.Property(x => x.Type).HasMaxLength(300).IsRequired();
        b.Property(x => x.PayloadJson).IsRequired();
        b.Property(x => x.LastError).HasMaxLength(1000);
        b.HasIndex(x => new { x.ProcessedAtUtc, x.OccurredAtUtc });
    }
}

public sealed class IdempotencyRecordConfiguration : IEntityTypeConfiguration<IdempotencyRecord>
{
    public void Configure(EntityTypeBuilder<IdempotencyRecord> b)
    {
        b.ToTable("IdempotencyRecords");
        b.HasKey(x => x.Id);
        b.Property(x => x.Key).HasMaxLength(100).IsRequired();
        b.Property(x => x.RequestName).HasMaxLength(150).IsRequired();
        b.HasIndex(x => new { x.Key, x.UserId, x.RequestName }).IsUnique();
    }
}

public sealed class RefreshTokenConfiguration : IEntityTypeConfiguration<RefreshToken>
{
    public void Configure(EntityTypeBuilder<RefreshToken> b)
    {
        b.ToTable("RefreshTokens");
        b.HasKey(x => x.Id);
        b.Property(x => x.TokenHash).HasMaxLength(64).IsRequired();
        b.Property(x => x.ReplacedByTokenHash).HasMaxLength(64);
        b.Property(x => x.AuthMethod).HasMaxLength(20).IsRequired();
        b.HasIndex(x => x.TokenHash).IsUnique();
        b.HasIndex(x => x.UserId);
    }
}

public sealed class OtpChallengeConfiguration : IEntityTypeConfiguration<OtpChallenge>
{
    public void Configure(EntityTypeBuilder<OtpChallenge> b)
    {
        b.ToTable("OtpChallenges");
        b.HasKey(x => x.Id);
        b.Property(x => x.PhoneNumberE164).HasMaxLength(20).IsRequired();
        b.Property(x => x.CodeHash).HasMaxLength(64).IsRequired();
        b.HasIndex(x => new { x.PhoneNumberE164, x.CreatedAtUtc });
    }
}

public sealed class UserNotificationConfiguration : IEntityTypeConfiguration<UserNotification>
{
    public void Configure(EntityTypeBuilder<UserNotification> b)
    {
        b.ToTable("UserNotifications");
        b.HasKey(x => x.Id);
        b.Property(x => x.Kind).HasMaxLength(50).IsRequired();
        b.Property(x => x.Title).HasMaxLength(150).IsRequired();
        b.Property(x => x.Body).HasMaxLength(500).IsRequired();
        b.Property(x => x.Link).HasMaxLength(300);
        b.HasIndex(x => new { x.UserId, x.CreatedAtUtc });
    }
}

public sealed class ApplicationUserConfiguration : IEntityTypeConfiguration<ApplicationUser>
{
    public void Configure(EntityTypeBuilder<ApplicationUser> b)
    {
        b.Property(x => x.DisplayName).HasMaxLength(100).IsRequired();
        b.HasIndex(x => x.PhoneNumber);
    }
}

public sealed class PushDeviceConfiguration : IEntityTypeConfiguration<PushDevice>
{
    public void Configure(EntityTypeBuilder<PushDevice> b)
    {
        b.ToTable("PushDevices");
        b.HasKey(x => x.Id);
        b.Property(x => x.Token).HasMaxLength(512).IsRequired();
        b.Property(x => x.Platform).HasMaxLength(16).IsRequired();
        b.HasIndex(x => x.Token).IsUnique();
        b.HasIndex(x => x.UserId);
    }
}
