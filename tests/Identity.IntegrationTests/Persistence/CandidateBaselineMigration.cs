using System.Text;
using System.Text.RegularExpressions;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.EntityFrameworkCore.Migrations;

namespace Identity.IntegrationTests.Persistence;

internal sealed class CandidateBaselineContext(DbContextOptions<CandidateBaselineContext> options) : DbContext(options);

[DbContext(typeof(CandidateBaselineContext))]
[Migration(CandidateBaselineMigration.MigrationId)]
internal sealed class CandidateBaselineMigration : Migration
{
    internal const string MigrationId = "20261228000000_CandidateBaseline";

    protected override void Up(MigrationBuilder migrationBuilder) => Apply(migrationBuilder);

    internal static void Apply(MigrationBuilder migrationBuilder)
    {
        using var resource = typeof(CandidateBaselineMigration).Assembly.GetManifestResourceStream(
            "Identity.IntegrationTests.Persistence.SchemaBaseline.sql")
            ?? throw new InvalidOperationException("The schema baseline resource is missing.");
        using var reader = new StreamReader(resource);
        var batchNumber = 0;
        foreach (var batch in Regex.Split(reader.ReadToEnd(), @"(?im)\r?\n[ \t]*GO[ \t]*\r?\n"))
        {
            if (string.IsNullOrWhiteSpace(batch))
                continue;
            if (Regex.IsMatch(batch, @"^\s*SET\s+(ANSI_NULLS|QUOTED_IDENTIFIER)\s+(ON|OFF)\s*;?\s*$", RegexOptions.IgnoreCase))
                migrationBuilder.Sql(batch);
            else
            {
                // Preserve the exact batch text through EF's idempotent script formatting.
                var variable = $"@baselineSql{batchNumber++}";
                migrationBuilder.Sql($"DECLARE {variable} nvarchar(max) = CONVERT(nvarchar(max), 0x{Convert.ToHexString(Encoding.Unicode.GetBytes(batch))}); EXEC({variable});");
            }
        }
    }

    protected override void Down(MigrationBuilder migrationBuilder) =>
        throw new NotSupportedException("The candidate baseline has no rollback implementation.");
}

internal sealed class CandidateFollowupContext(DbContextOptions<CandidateFollowupContext> options) : DbContext(options);

[DbContext(typeof(CandidateFollowupContext))]
[Migration(CandidateBaselineMigration.MigrationId)]
internal sealed class CandidateFollowupBaselineMigration : Migration
{
    protected override void Up(MigrationBuilder migrationBuilder) => CandidateBaselineMigration.Apply(migrationBuilder);

    protected override void Down(MigrationBuilder migrationBuilder) =>
        throw new NotSupportedException("The candidate baseline has no rollback implementation.");
}

[DbContext(typeof(CandidateFollowupContext))]
[Migration(CandidateFollowupMigration.MigrationId)]
internal sealed class CandidateFollowupMigration : Migration
{
    internal const string MigrationId = "20261228000001_CandidateFollowup";

    protected override void Up(MigrationBuilder migrationBuilder) =>
        migrationBuilder.CreateTable("BaselineFollowup", table => new
        {
            Id = table.Column<int>(nullable: false)
        }, constraints: table => table.PrimaryKey("PK_BaselineFollowup", x => x.Id));

    protected override void Down(MigrationBuilder migrationBuilder) =>
        migrationBuilder.DropTable("BaselineFollowup");
}
