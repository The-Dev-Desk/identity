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

    protected override void Up(MigrationBuilder migrationBuilder)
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
