using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

#pragma warning disable CA1814 // Prefer jagged arrays over multidimensional

namespace Sanad.Infrastructure.Persistence.Migrations
{
    /// <inheritdoc />
    public partial class AddDirectoryCities : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.CreateTable(
                name: "DirectoryCities",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uuid", nullable: false),
                    Name = table.Column<string>(type: "character varying(100)", maxLength: 100, nullable: false),
                    Latitude = table.Column<double>(type: "double precision", nullable: true),
                    Longitude = table.Column<double>(type: "double precision", nullable: true),
                    IsActive = table.Column<bool>(type: "boolean", nullable: false),
                    SortOrder = table.Column<int>(type: "integer", nullable: false),
                    CreatedAtUtc = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    UpdatedAtUtc = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_DirectoryCities", x => x.Id);
                });

            migrationBuilder.InsertData(
                table: "DirectoryCities",
                columns: new[] { "Id", "CreatedAtUtc", "IsActive", "Latitude", "Longitude", "Name", "SortOrder", "UpdatedAtUtc" },
                values: new object[,]
                {
                    { new Guid("198e6507-5458-fe6e-0d59-af6ba30718a9"), new DateTimeOffset(new DateTime(2026, 10, 25, 0, 0, 0, 0, DateTimeKind.Unspecified), new TimeSpan(0, 0, 0, 0, 0)), true, 21.389099999999999, 39.857900000000001, "مكة المكرمة", 30, null },
                    { new Guid("2f498390-6e2e-6c9e-8f8a-236c23f9ae8a"), new DateTimeOffset(new DateTime(2026, 10, 25, 0, 0, 0, 0, DateTimeKind.Unspecified), new TimeSpan(0, 0, 0, 0, 0)), true, 21.270299999999999, 40.415799999999997, "الطائف", 100, null },
                    { new Guid("3c7bf551-ed9e-996c-1d43-19674e766a98"), new DateTimeOffset(new DateTime(2026, 10, 25, 0, 0, 0, 0, DateTimeKind.Unspecified), new TimeSpan(0, 0, 0, 0, 0)), true, 17.4924, 44.127699999999997, "نجران", 180, null },
                    { new Guid("4dd721fc-9131-9ae7-d1de-efd7ee663238"), new DateTimeOffset(new DateTime(2026, 10, 25, 0, 0, 0, 0, DateTimeKind.Unspecified), new TimeSpan(0, 0, 0, 0, 0)), true, 26.565000000000001, 50.012999999999998, "القطيف", 80, null },
                    { new Guid("5191bfe8-9893-bf85-5829-b3dbe2119dda"), new DateTimeOffset(new DateTime(2026, 10, 25, 0, 0, 0, 0, DateTimeKind.Unspecified), new TimeSpan(0, 0, 0, 0, 0)), true, 24.7136, 46.6753, "الرياض", 10, null },
                    { new Guid("6134555a-e7d8-a97f-5bc8-781f32a273bc"), new DateTimeOffset(new DateTime(2026, 10, 25, 0, 0, 0, 0, DateTimeKind.Unspecified), new TimeSpan(0, 0, 0, 0, 0)), true, 27.511399999999998, 41.720799999999997, "حائل", 140, null },
                    { new Guid("763c6e59-09b8-4922-ce80-cea66d1d6aab"), new DateTimeOffset(new DateTime(2026, 10, 25, 0, 0, 0, 0, DateTimeKind.Unspecified), new TimeSpan(0, 0, 0, 0, 0)), true, 18.2164, 42.505299999999998, "أبها", 150, null },
                    { new Guid("83e359f0-336a-5f39-3e05-c3b659eb07e7"), new DateTimeOffset(new DateTime(2026, 10, 25, 0, 0, 0, 0, DateTimeKind.Unspecified), new TimeSpan(0, 0, 0, 0, 0)), true, 18.300000000000001, 42.7333, "خميس مشيط", 160, null },
                    { new Guid("8f0abce6-172d-8826-e7fc-ad243a0c305b"), new DateTimeOffset(new DateTime(2026, 10, 25, 0, 0, 0, 0, DateTimeKind.Unspecified), new TimeSpan(0, 0, 0, 0, 0)), true, 16.889199999999999, 42.551099999999998, "جازان", 170, null },
                    { new Guid("915855d3-b73e-9531-fb91-5ac75ae17bff"), new DateTimeOffset(new DateTime(2026, 10, 25, 0, 0, 0, 0, DateTimeKind.Unspecified), new TimeSpan(0, 0, 0, 0, 0)), true, 26.4207, 50.088799999999999, "الدمام", 50, null },
                    { new Guid("91865328-1fe3-9fdc-8bd4-db7545c18b7d"), new DateTimeOffset(new DateTime(2026, 10, 25, 0, 0, 0, 0, DateTimeKind.Unspecified), new TimeSpan(0, 0, 0, 0, 0)), true, 26.326000000000001, 43.975000000000001, "بريدة", 130, null },
                    { new Guid("95632308-fa53-124f-3074-4d960338a924"), new DateTimeOffset(new DateTime(2026, 10, 25, 0, 0, 0, 0, DateTimeKind.Unspecified), new TimeSpan(0, 0, 0, 0, 0)), true, 28.383500000000002, 36.566200000000002, "تبوك", 120, null },
                    { new Guid("9bc74347-a8c5-81c6-e0b1-0b8a09ec4908"), new DateTimeOffset(new DateTime(2026, 10, 25, 0, 0, 0, 0, DateTimeKind.Unspecified), new TimeSpan(0, 0, 0, 0, 0)), true, 24.089500000000001, 38.061799999999998, "ينبع", 110, null },
                    { new Guid("a390cb00-d559-df36-186a-b6d2fd5edfee"), new DateTimeOffset(new DateTime(2026, 10, 25, 0, 0, 0, 0, DateTimeKind.Unspecified), new TimeSpan(0, 0, 0, 0, 0)), true, 24.524699999999999, 39.569200000000002, "المدينة المنورة", 40, null },
                    { new Guid("b480ada8-b81a-36af-58b6-1b8b50a61828"), new DateTimeOffset(new DateTime(2026, 10, 25, 0, 0, 0, 0, DateTimeKind.Unspecified), new TimeSpan(0, 0, 0, 0, 0)), true, 20.012899999999998, 41.467700000000001, "الباحة", 190, null },
                    { new Guid("c22dfa85-eb7f-9821-79ef-290840ed9a20"), new DateTimeOffset(new DateTime(2026, 10, 25, 0, 0, 0, 0, DateTimeKind.Unspecified), new TimeSpan(0, 0, 0, 0, 0)), true, 29.9697, 40.206400000000002, "سكاكا", 210, null },
                    { new Guid("c54e9839-29fb-a389-8115-1c33b0a29d94"), new DateTimeOffset(new DateTime(2026, 10, 25, 0, 0, 0, 0, DateTimeKind.Unspecified), new TimeSpan(0, 0, 0, 0, 0)), true, 21.485800000000001, 39.192500000000003, "جدة", 20, null },
                    { new Guid("d077cc0a-40c6-a7a1-0401-7cdf84a0eee8"), new DateTimeOffset(new DateTime(2026, 10, 25, 0, 0, 0, 0, DateTimeKind.Unspecified), new TimeSpan(0, 0, 0, 0, 0)), true, 26.217199999999998, 50.197099999999999, "الخبر", 60, null },
                    { new Guid("d5e41fde-eadf-fc11-7fba-0f4dd2dcb418"), new DateTimeOffset(new DateTime(2026, 10, 25, 0, 0, 0, 0, DateTimeKind.Unspecified), new TimeSpan(0, 0, 0, 0, 0)), true, 27.017399999999999, 49.622500000000002, "الجبيل", 90, null },
                    { new Guid("dc91ecd9-cd0a-cdcf-93d6-0cdfe523f5fc"), new DateTimeOffset(new DateTime(2026, 10, 25, 0, 0, 0, 0, DateTimeKind.Unspecified), new TimeSpan(0, 0, 0, 0, 0)), true, 25.382999999999999, 49.585999999999999, "الأحساء", 70, null },
                    { new Guid("ee0509b1-d976-1e34-1951-a0c010c24282"), new DateTimeOffset(new DateTime(2026, 10, 25, 0, 0, 0, 0, DateTimeKind.Unspecified), new TimeSpan(0, 0, 0, 0, 0)), true, 30.975300000000001, 41.0381, "عرعر", 200, null }
                });

            migrationBuilder.CreateIndex(
                name: "IX_DirectoryCities_Name",
                table: "DirectoryCities",
                column: "Name",
                unique: true);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "DirectoryCities");
        }
    }
}
