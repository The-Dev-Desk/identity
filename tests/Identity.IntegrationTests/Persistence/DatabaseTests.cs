extern alias historical;

using System.Data;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using Identity.Application.Identity;
using Identity.Domain;
using Identity.Infrastructure.Persistence.Configurations;
using Identity.Infrastructure.Persistence.Database;
using Identity.Infrastructure.Persistence.Entities;
using Identity.Infrastructure.Persistence.Onboarding;
using Identity.Infrastructure.Persistence.Operations;
using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.EntityFrameworkCore.Migrations;
using Microsoft.EntityFrameworkCore.Storage;
using Xunit;
using HistoricalMigrationsAssembly = historical::Identity.HistoricalMigrations.HistoricalMigrationsAssembly;

namespace Identity.IntegrationTests.Persistence;

/// <summary>Integration tests for database migrations, schema constraints, and seeded authorization data.</summary>
/// <param name="fixture">The shared database fixture used by the tests.</param>
[Collection(DatabaseCollection.Name)]
public sealed class DatabaseTests(DatabaseFixture fixture)
{
    private static readonly string[] ExpectedTables =
    [
        "AccountDeletionIdentityLinks", "AccountDeletionRequests", "AuditLegalHolds", "AuditOrganizations", "AuditRecords", "AuditRetentionPolicy", "DeletionRecoveryState", "ExternalIdentities", "IdempotencyRecords", "Invitations", "Memberships",
        "OrganizationDeletionMarkers", "OrganizationImagePurgeIntents", "OrganizationImageSlots", "OrganizationSsoConnections", "OrganizationSsoTickets", "Organizations", "OutboxSecrets", "Permissions", "ProviderEventReceipts", "ProviderIngestionCheckpoints",
        "RolePermissions", "Roles", "SharedRateLimitBuckets", "SsoConnections", "UserImageSlots", "Users", "__EFMigrationsHistory"
    ];
    private static readonly int[] DuplicateKeyErrorNumbers = [2601, 2627];

    /// <summary>Checks the proposed baseline against the current clean migration chain.</summary>
    /// <param name="caseSensitive">Whether the databases use case-sensitive identifiers.</param>
    /// <param name="idempotent">Whether to apply an idempotent migration script twice.</param>
    [Theory]
    [InlineData(false, false)]
    [InlineData(true, false)]
    [InlineData(false, true)]
    [InlineData(true, true)]
    public async Task SchemaBaselineMatchesCurrentMigrations(bool caseSensitive, bool idempotent)
    {
        var sourceConnection = new SqlConnectionStringBuilder(fixture.ConnectionString)
        {
            InitialCatalog = $"IdentityBaselineSource_{Guid.NewGuid():N}"
        };
        var baselineConnection = new SqlConnectionStringBuilder(fixture.ConnectionString)
        {
            InitialCatalog = $"IdentityBaselineReplay_{Guid.NewGuid():N}"
        };
        var sourceOptions = new DbContextOptionsBuilder<IdentityDbContext>()
            .UseSqlServer(sourceConnection.ConnectionString)
            .Options;
        var baselineOptions = new DbContextOptionsBuilder<IdentityDbContext>()
            .UseSqlServer(baselineConnection.ConnectionString)
            .Options;
        await using var source = new IdentityDbContext(sourceOptions);
        await using var baseline = new IdentityDbContext(baselineOptions);
        try
        {
            var masterConnection = new SqlConnectionStringBuilder(fixture.ConnectionString) { InitialCatalog = "master" };
            await using (var master = new SqlConnection(masterConnection.ConnectionString))
            {
                await master.OpenAsync();
                var collation = caseSensitive ? " COLLATE Latin1_General_100_CS_AS_SC" : "";
                foreach (var name in new[] { sourceConnection.InitialCatalog, baselineConnection.InitialCatalog })
                {
                    await using var create = new SqlCommand($"CREATE DATABASE [{name}]{collation}", master);
                    await create.ExecuteNonQueryAsync();
                }
            }
            await source.Database.MigrateAsync();

            var candidateOptions = new DbContextOptionsBuilder<CandidateBaselineContext>()
                .UseSqlServer(baselineConnection.ConnectionString,
                    sql => sql.MigrationsAssembly(typeof(CandidateBaselineContext).Assembly.FullName))
                .Options;
            await using (var candidate = new CandidateBaselineContext(candidateOptions))
            {
                if (idempotent)
                    await ApplyCandidateScriptTwice(candidate, baselineConnection.ConnectionString);
                await candidate.Database.MigrateAsync();
            }

            var expected = await ReadSchemaInventory(sourceConnection.ConnectionString);
            var actual = await ReadSchemaInventory(baselineConnection.ConnectionString);
            var missing = expected.Except(actual, StringComparer.Ordinal).ToArray();
            var unexpected = actual.Except(expected, StringComparer.Ordinal).ToArray();
            Assert.True(expected.SequenceEqual(actual, StringComparer.Ordinal),
                $"Counts: {expected.Length} expected, {actual.Length} actual\nMissing: {string.Join("; ", missing.Take(10))}\nUnexpected: {string.Join("; ", unexpected.Take(10))}");
            var auditHealth = await new AuditHealthMonitorStore(baseline).ReadAsync(CancellationToken.None);
            Assert.True(auditHealth.AppendOnlyTriggerActive);
            Assert.True(auditHealth.AppendOnlyFunctionIntact);
        }
        finally
        {
            await baseline.Database.EnsureDeletedAsync();
            await source.Database.EnsureDeletedAsync();
        }
    }

    /// <summary>Checks that the isolated historical assembly reproduces the deployed migration chain.</summary>
    [Fact]
    public async Task HistoricalMigrationAssemblyMatchesCurrentMigrations()
    {
        var sourceConnection = new SqlConnectionStringBuilder(fixture.ConnectionString)
        {
            InitialCatalog = $"IdentityHistorySource_{Guid.NewGuid():N}"
        };
        var archiveConnection = new SqlConnectionStringBuilder(fixture.ConnectionString)
        {
            InitialCatalog = $"IdentityHistoryArchive_{Guid.NewGuid():N}"
        };
        var sourceOptions = new DbContextOptionsBuilder<IdentityDbContext>()
            .UseSqlServer(sourceConnection.ConnectionString)
            .Options;
        var archiveOptions = new DbContextOptionsBuilder<IdentityDbContext>()
            .UseSqlServer(archiveConnection.ConnectionString,
                sql => sql.MigrationsAssembly(typeof(HistoricalMigrationsAssembly).Assembly.FullName))
            .Options;
        await using var source = new IdentityDbContext(sourceOptions);
        await using var archive = new IdentityDbContext(archiveOptions);
        try
        {
            Assert.Equal(source.Database.GetMigrations(), archive.Database.GetMigrations());
            await source.Database.MigrateAsync();
            await archive.Database.MigrateAsync();

            Assert.Equal(await source.Database.GetAppliedMigrationsAsync(), await archive.Database.GetAppliedMigrationsAsync());
            Assert.Equal(await ReadSchemaInventory(sourceConnection.ConnectionString, normalizeModules: true),
                await ReadSchemaInventory(archiveConnection.ConnectionString, normalizeModules: true));
        }
        finally
        {
            await archive.Database.EnsureDeletedAsync();
            await source.Database.EnsureDeletedAsync();
        }
    }

    /// <summary>Applies the baseline to an empty database using the actual Identity model.</summary>
    [Fact]
    public async Task CandidateBaselineCreatesDatabaseWithIdentityModel()
    {
        var sourceConnection = new SqlConnectionStringBuilder(fixture.ConnectionString)
        {
            InitialCatalog = $"IdentityModelSource_{Guid.NewGuid():N}"
        };
        var candidateConnection = new SqlConnectionStringBuilder(fixture.ConnectionString)
        {
            InitialCatalog = $"IdentityModelBaseline_{Guid.NewGuid():N}"
        };
        var sourceOptions = new DbContextOptionsBuilder<IdentityDbContext>()
            .UseSqlServer(sourceConnection.ConnectionString)
            .Options;
        var candidateOptions = new DbContextOptionsBuilder<IdentityDbContext>()
            .UseSqlServer(candidateConnection.ConnectionString,
                sql => sql.MigrationsAssembly(typeof(CandidateIdentityBaselineMigration).Assembly.FullName))
            .Options;
        await using var source = new IdentityDbContext(sourceOptions);
        await using var candidate = new IdentityDbContext(candidateOptions);
        try
        {
            await source.Database.MigrateAsync();
            Assert.False(candidate.Database.HasPendingModelChanges());
            await candidate.GetService<IMigrator>().MigrateAsync(CandidateBaselineMigration.MigrationId);

            Assert.Equal(await ReadSchemaInventory(sourceConnection.ConnectionString),
                await ReadSchemaInventory(candidateConnection.ConnectionString));
            Assert.Equal([CandidateFollowupMigration.MigrationId], await candidate.Database.GetPendingMigrationsAsync());
            var user = Guid.NewGuid();
            await candidate.Database.ExecuteSqlInterpolatedAsync($"""
                EXEC dbo.usp_CreateStandaloneUser @UserId={user}, @Email={"baseline@example.invalid"},
                    @NormalizedEmail={"BASELINE@EXAMPLE.INVALID"};
                """);
            Assert.Equal("baseline@example.invalid",
                await candidate.Users.Where(x => x.Id == user).Select(x => x.Email).SingleAsync());
        }
        finally
        {
            await candidate.Database.EnsureDeletedAsync();
            await source.Database.EnsureDeletedAsync();
        }
    }

    /// <summary>Checks baseline history replacement against existing data and runtime permissions.</summary>
    [Fact]
    public async Task CandidateBaselineReplacesHistoricalMigrationHistory()
    {
        var connection = new SqlConnectionStringBuilder(fixture.ConnectionString)
        {
            InitialCatalog = $"IdentityBaselineAdoption_{Guid.NewGuid():N}"
        };
        var options = new DbContextOptionsBuilder<IdentityDbContext>()
            .UseSqlServer(connection.ConnectionString)
            .Options;
        var candidateOptions = new DbContextOptionsBuilder<CandidateBaselineContext>()
            .UseSqlServer(connection.ConnectionString,
                sql => sql.MigrationsAssembly(typeof(CandidateBaselineContext).Assembly.FullName))
            .Options;
        await using var db = new IdentityDbContext(options);
        await using var candidate = new CandidateBaselineContext(candidateOptions);
        try
        {
            var expectedInventory = await CreateCandidateSchemaInventory();
            await db.Database.MigrateAsync();
            var user = Guid.NewGuid();
            await db.Database.ExecuteSqlInterpolatedAsync($"""
                EXEC dbo.usp_CreateStandaloneUser @UserId={user}, @Email={"adoption@example.invalid"},
                    @NormalizedEmail={"ADOPTION@EXAMPLE.INVALID"};
                CREATE USER baseline_adoption_test WITHOUT LOGIN;
                ALTER ROLE ApiRuntime ADD MEMBER baseline_adoption_test;
                """);
            await db.Database.ExecuteSqlRawAsync(
                "EXEC dbo.usp_SetAuditRetentionPolicy @Unit=N'days', @Amount=500, @Reason=N'Baseline adoption test';");
            var historyBefore = (await db.Database.GetAppliedMigrationsAsync()).ToArray();
            var inventoryBefore = await ReadSchemaInventory(connection.ConnectionString);

            string[] approvedPermissions =
            [
                Assert.Single(inventoryBefore, entry => entry.StartsWith("principal|baseline_adoption_test|", StringComparison.Ordinal)),
                "membership|ApiRuntime|baseline_adoption_test",
                "permission|DATABASE|||baseline_adoption_test|dbo|CONNECT|GRANT"
            ];
            await AdoptCandidateBaselineForTest(db, candidate, expectedInventory, approvedPermissions);
            await AdoptCandidateBaselineForTest(db, candidate, expectedInventory, approvedPermissions);
            await ApplyCandidateScriptTwice(candidate, connection.ConnectionString);
            await candidate.Database.MigrateAsync();

            Assert.Empty(await candidate.Database.GetPendingMigrationsAsync());
            Assert.Equal(41, historyBefore.Length);
            Assert.Equal([CandidateBaselineMigration.MigrationId], await candidate.Database.GetAppliedMigrationsAsync());
            Assert.Equal(inventoryBefore, await ReadSchemaInventory(connection.ConnectionString));
            Assert.Equal("adoption@example.invalid",
                await db.Users.Where(x => x.Id == user).Select(x => x.Email).SingleAsync());
            Assert.Equal(500, await db.Database.SqlQueryRaw<int>(
                "SELECT Amount AS [Value] FROM dbo.AuditRetentionPolicy WHERE Id = 1").SingleAsync());
            var oldMigratorError = await Assert.ThrowsAsync<SqlException>(() => db.Database.MigrateAsync());
            Assert.Equal(2714, oldMigratorError.Number);
            Assert.Equal([CandidateBaselineMigration.MigrationId], await candidate.Database.GetAppliedMigrationsAsync());
            Assert.Equal(inventoryBefore, await ReadSchemaInventory(connection.ConnectionString));
            Assert.True(await db.Users.AnyAsync(x => x.Id == user));
            var followupOptions = new DbContextOptionsBuilder<IdentityDbContext>()
                .UseSqlServer(connection.ConnectionString,
                    sql => sql.MigrationsAssembly(typeof(CandidateIdentityBaselineMigration).Assembly.FullName))
                .Options;
            await using (var followup = new IdentityDbContext(followupOptions))
            {
                Assert.False(followup.Database.HasPendingModelChanges());
                await followup.Database.MigrateAsync();
                Assert.Equal([CandidateBaselineMigration.MigrationId, CandidateFollowupMigration.MigrationId],
                    await followup.Database.GetAppliedMigrationsAsync());
                Assert.True(await db.Users.AnyAsync(x => x.Id == user));
                await followup.GetService<IMigrator>().MigrateAsync(CandidateBaselineMigration.MigrationId);
                Assert.Equal([CandidateBaselineMigration.MigrationId], await followup.Database.GetAppliedMigrationsAsync());
            }
            Assert.Equal(inventoryBefore, await ReadSchemaInventory(connection.ConnectionString));
            await Assert.ThrowsAsync<NotSupportedException>(() =>
                candidate.GetService<IMigrator>().MigrateAsync("0"));
            Assert.Equal([CandidateBaselineMigration.MigrationId], await candidate.Database.GetAppliedMigrationsAsync());
            Assert.Equal(inventoryBefore, await ReadSchemaInventory(connection.ConnectionString));
            Assert.True(await db.Users.AnyAsync(x => x.Id == user));
            var health = await new AuditHealthMonitorStore(db).ReadAsync(CancellationToken.None);
            Assert.True(health.AppendOnlyTriggerActive);
            Assert.True(health.AppendOnlyFunctionIntact);
        }
        finally
        {
            await candidate.Database.CloseConnectionAsync();
            await db.Database.EnsureDeletedAsync();
        }
    }

    /// <summary>Rolls back deleted history if inserting the replacement baseline marker fails.</summary>
    [Fact]
    public async Task CandidateBaselineAdoptionRollsBackOnInsertFailure()
    {
        var connection = new SqlConnectionStringBuilder(fixture.ConnectionString)
        {
            InitialCatalog = $"IdentityBaselineAtomicity_{Guid.NewGuid():N}"
        };
        var options = new DbContextOptionsBuilder<IdentityDbContext>()
            .UseSqlServer(connection.ConnectionString)
            .Options;
        var candidateOptions = new DbContextOptionsBuilder<CandidateBaselineContext>()
            .UseSqlServer(connection.ConnectionString,
                sql => sql.MigrationsAssembly(typeof(CandidateBaselineContext).Assembly.FullName))
            .Options;
        await using var db = new IdentityDbContext(options);
        await using var candidate = new CandidateBaselineContext(candidateOptions);
        try
        {
            var expectedInventory = await CreateCandidateSchemaInventory();
            await db.Database.MigrateAsync();
            await db.Database.ExecuteSqlRawAsync("""
                ALTER TABLE dbo.__EFMigrationsHistory ADD CONSTRAINT CK_RejectCandidateBaseline
                    CHECK (MigrationId <> N'20261228000000_CandidateBaseline');
                """);
            var historyBefore = (await db.Database.GetAppliedMigrationsAsync()).ToArray();

            var error = await Assert.ThrowsAsync<SqlException>(() => AdoptCandidateBaselineForTest(db, candidate, expectedInventory, []));

            Assert.Equal(547, error.Number);
            Assert.Equal(historyBefore, await db.Database.GetAppliedMigrationsAsync());
            Assert.Equal(41, historyBefore.Length);
        }
        finally
        {
            await db.Database.EnsureDeletedAsync();
        }
    }

    /// <summary>Rejects an unadopted existing database without retaining partial baseline changes.</summary>
    /// <param name="idempotent">Whether to use the generated idempotent script.</param>
    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task CandidateBaselineRejectsUnadoptedDatabaseWithoutChanges(bool idempotent)
    {
        var connection = new SqlConnectionStringBuilder(fixture.ConnectionString)
        {
            InitialCatalog = $"IdentityBaselineUnadopted_{Guid.NewGuid():N}"
        };
        var options = new DbContextOptionsBuilder<IdentityDbContext>()
            .UseSqlServer(connection.ConnectionString)
            .Options;
        var candidateOptions = new DbContextOptionsBuilder<CandidateBaselineContext>()
            .UseSqlServer(connection.ConnectionString,
                sql => sql.MigrationsAssembly(typeof(CandidateBaselineContext).Assembly.FullName))
            .Options;
        await using var db = new IdentityDbContext(options);
        await using var candidate = new CandidateBaselineContext(candidateOptions);
        try
        {
            await db.Database.MigrateAsync();
            var user = Guid.NewGuid();
            await db.Database.ExecuteSqlInterpolatedAsync($"""
                EXEC dbo.usp_CreateStandaloneUser @UserId={user}, @Email={"unadopted@example.invalid"},
                    @NormalizedEmail={"UNADOPTED@EXAMPLE.INVALID"};
                DROP ROLE AccountDeletionRecoveryRuntime;
                """);
            var inventoryBefore = await ReadSchemaInventory(connection.ConnectionString);
            var historyBefore = (await db.Database.GetAppliedMigrationsAsync()).ToArray();

            var error = await Assert.ThrowsAsync<SqlException>(() => idempotent
                ? ApplyCandidateScriptTwice(candidate, connection.ConnectionString)
                : candidate.Database.MigrateAsync());

            Assert.Equal(15023, error.Number);
            Assert.Equal(inventoryBefore, await ReadSchemaInventory(connection.ConnectionString));
            Assert.Equal(historyBefore, await db.Database.GetAppliedMigrationsAsync());
            Assert.DoesNotContain(CandidateBaselineMigration.MigrationId, historyBefore);
            Assert.Equal("unadopted@example.invalid",
                await db.Users.Where(x => x.Id == user).Select(x => x.Email).SingleAsync());
        }
        finally
        {
            await db.Database.EnsureDeletedAsync();
        }
    }

    /// <summary>Rejects incomplete or unexpected history without inserting a baseline marker.</summary>
    /// <param name="unexpected">Whether to add an unknown migration rather than leave history incomplete.</param>
    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task CandidateBaselineAdoptionRejectsUnrecognizedHistory(bool unexpected)
    {
        var connection = new SqlConnectionStringBuilder(fixture.ConnectionString)
        {
            InitialCatalog = $"IdentityBaselineRejection_{Guid.NewGuid():N}"
        };
        var options = new DbContextOptionsBuilder<IdentityDbContext>()
            .UseSqlServer(connection.ConnectionString)
            .Options;
        var candidateOptions = new DbContextOptionsBuilder<CandidateBaselineContext>()
            .UseSqlServer(connection.ConnectionString,
                sql => sql.MigrationsAssembly(typeof(CandidateBaselineContext).Assembly.FullName))
            .Options;
        await using var db = new IdentityDbContext(options);
        await using var candidate = new CandidateBaselineContext(candidateOptions);
        try
        {
            await db.GetService<IMigrator>().MigrateAsync(unexpected ? null : "20261220130000_CoordinatedAuditCleanup");
            if (unexpected)
                await db.Database.ExecuteSqlRawAsync("""
                    INSERT dbo.__EFMigrationsHistory (MigrationId, ProductVersion)
                    VALUES (N'20990101000000_Unexpected', N'10.0.0');
                    """);
            var historyBefore = (await db.Database.GetAppliedMigrationsAsync()).ToArray();

            await Assert.ThrowsAsync<InvalidOperationException>(() => AdoptCandidateBaselineForTest(db, candidate, [], []));

            Assert.Equal(historyBefore, await db.Database.GetAppliedMigrationsAsync());
            Assert.DoesNotContain(CandidateBaselineMigration.MigrationId, historyBefore);
        }
        finally
        {
            await db.Database.EnsureDeletedAsync();
        }
    }

    /// <summary>Rejects schema or permission drift before replacing migration history.</summary>
    /// <param name="drift">The kind of unreviewed drift to introduce.</param>
    [Theory]
    [InlineData("column")]
    [InlineData("trigger")]
    [InlineData("audit-definition")]
    [InlineData("procedure")]
    [InlineData("grant")]
    [InlineData("public-grant")]
    [InlineData("guest-grant")]
    [InlineData("revoked-grant")]
    [InlineData("missing-policy")]
    [InlineData("missing-recovery")]
    public async Task CandidateBaselineAdoptionRejectsSchemaDrift(string drift)
    {
        var connection = new SqlConnectionStringBuilder(fixture.ConnectionString)
        {
            InitialCatalog = $"IdentityBaselineDrift_{Guid.NewGuid():N}"
        };
        var options = new DbContextOptionsBuilder<IdentityDbContext>()
            .UseSqlServer(connection.ConnectionString)
            .Options;
        var candidateOptions = new DbContextOptionsBuilder<CandidateBaselineContext>()
            .UseSqlServer(connection.ConnectionString,
                sql => sql.MigrationsAssembly(typeof(CandidateBaselineContext).Assembly.FullName))
            .Options;
        await using var db = new IdentityDbContext(options);
        await using var candidate = new CandidateBaselineContext(candidateOptions);
        try
        {
            var expectedInventory = await CreateCandidateSchemaInventory();
            await db.Database.MigrateAsync();
            string[] approvedPermissions = [];
            switch (drift)
            {
                case "column":
                    await db.Database.ExecuteSqlRawAsync("ALTER TABLE dbo.Users ADD BaselineUnexpected bit NULL;");
                    break;
                case "trigger":
                    await db.Database.ExecuteSqlRawAsync("DISABLE TRIGGER dbo.TR_AuditRecords_AppendOnly ON dbo.AuditRecords;");
                    break;
                case "audit-definition":
                    await db.Database.ExecuteSqlRawAsync("""
                        ALTER TRIGGER dbo.TR_AuditRecords_AppendOnly ON dbo.AuditRecords INSTEAD OF UPDATE, DELETE AS
                        BEGIN SET NOCOUNT ON; THROW 51009, 'Audit records are append-only.', 1; END
                        """);
                    break;
                case "procedure":
                    await db.Database.ExecuteSqlRawAsync("ALTER PROCEDURE dbo.usp_GetAuditHealth AS SELECT 1 AS Unexpected;");
                    break;
                case "grant":
                    await db.Database.ExecuteSqlRawAsync("""
                        CREATE USER baseline_unexpected_test WITHOUT LOGIN;
                        GRANT SELECT ON dbo.Users TO baseline_unexpected_test;
                        """);
                    var grantInventory = await ReadSchemaInventory(connection.ConnectionString);
                    approvedPermissions =
                    [
                        Assert.Single(grantInventory, entry => entry.StartsWith("principal|baseline_unexpected_test|", StringComparison.Ordinal)),
                        "permission|DATABASE|||baseline_unexpected_test|dbo|CONNECT|GRANT"
                    ];
                    break;
                case "public-grant":
                    await db.Database.ExecuteSqlRawAsync("GRANT SELECT ON dbo.Users TO public;");
                    break;
                case "guest-grant":
                    await db.Database.ExecuteSqlRawAsync("GRANT SELECT ON dbo.Users TO guest;");
                    break;
                case "missing-policy":
                    await db.Database.ExecuteSqlRawAsync("DELETE FROM dbo.AuditRetentionPolicy;");
                    break;
                case "missing-recovery":
                    await db.Database.ExecuteSqlRawAsync("DELETE FROM dbo.DeletionRecoveryState;");
                    break;
                case "revoked-grant":
                    await db.Database.ExecuteSqlRawAsync("REVOKE EXECUTE ON dbo.usp_CreateStandaloneUser FROM ApiRuntime;");
                    break;
                default:
                    throw new InvalidOperationException("Unknown test drift.");
            }
            var historyBefore = (await db.Database.GetAppliedMigrationsAsync()).ToArray();
            var inventoryBefore = await ReadSchemaInventory(connection.ConnectionString);

            var error = await Assert.ThrowsAsync<InvalidOperationException>(() =>
                AdoptCandidateBaselineForTest(db, candidate, expectedInventory, approvedPermissions));

            Assert.Contains("differs from the reviewed baseline", error.Message);
            Assert.Equal(historyBefore, await db.Database.GetAppliedMigrationsAsync());
            Assert.Equal(inventoryBefore, await ReadSchemaInventory(connection.ConnectionString));
        }
        finally
        {
            await db.Database.EnsureDeletedAsync();
        }
    }

    /// <summary>Rejects replacement of an approved user by a different principal with the same name.</summary>
    [Fact]
    public async Task CandidateBaselineAdoptionRejectsReplacedPrincipal()
    {
        var connection = new SqlConnectionStringBuilder(fixture.ConnectionString)
        {
            InitialCatalog = $"IdentityBaselinePrincipal_{Guid.NewGuid():N}"
        };
        var options = new DbContextOptionsBuilder<IdentityDbContext>()
            .UseSqlServer(connection.ConnectionString)
            .Options;
        var candidateOptions = new DbContextOptionsBuilder<CandidateBaselineContext>()
            .UseSqlServer(connection.ConnectionString,
                sql => sql.MigrationsAssembly(typeof(CandidateBaselineContext).Assembly.FullName))
            .Options;
        await using var db = new IdentityDbContext(options);
        await using var candidate = new CandidateBaselineContext(candidateOptions);
        try
        {
            var expectedInventory = await CreateCandidateSchemaInventory();
            await db.Database.MigrateAsync();
            await db.Database.ExecuteSqlRawAsync("""
                CREATE USER baseline_principal_test WITHOUT LOGIN;
                ALTER ROLE ApiRuntime ADD MEMBER baseline_principal_test;
                """);
            var before = await ReadSchemaInventory(connection.ConnectionString);
            var principal = Assert.Single(before, x => x.StartsWith("principal|baseline_principal_test|", StringComparison.Ordinal));
            string[] approvedPermissions =
            [
                principal,
                "membership|ApiRuntime|baseline_principal_test",
                "permission|DATABASE|||baseline_principal_test|dbo|CONNECT|GRANT"
            ];
            await db.Database.ExecuteSqlRawAsync("""
                ALTER ROLE ApiRuntime DROP MEMBER baseline_principal_test;
                DROP USER baseline_principal_test;
                CREATE USER baseline_principal_test WITHOUT LOGIN;
                ALTER ROLE ApiRuntime ADD MEMBER baseline_principal_test;
                """);
            var replaced = await ReadSchemaInventory(connection.ConnectionString);
            Assert.DoesNotContain(principal, replaced);
            var historyBefore = (await db.Database.GetAppliedMigrationsAsync()).ToArray();

            var error = await Assert.ThrowsAsync<InvalidOperationException>(() =>
                AdoptCandidateBaselineForTest(db, candidate, expectedInventory, approvedPermissions));

            Assert.Contains("differs from the reviewed baseline", error.Message);
            Assert.Equal(historyBefore, await db.Database.GetAppliedMigrationsAsync());
            Assert.Equal(replaced, await ReadSchemaInventory(connection.ConnectionString));
        }
        finally
        {
            await db.Database.EnsureDeletedAsync();
        }
    }

    /// <summary>Rejects a grant on another schema even when an equivalent grant was approved.</summary>
    [Fact]
    public async Task CandidateBaselineAdoptionRejectsGrantOnDifferentSchema()
    {
        var connection = new SqlConnectionStringBuilder(fixture.ConnectionString)
        {
            InitialCatalog = $"IdentityBaselineSchemaGrant_{Guid.NewGuid():N}"
        };
        var options = new DbContextOptionsBuilder<IdentityDbContext>()
            .UseSqlServer(connection.ConnectionString)
            .Options;
        var candidateOptions = new DbContextOptionsBuilder<CandidateBaselineContext>()
            .UseSqlServer(connection.ConnectionString,
                sql => sql.MigrationsAssembly(typeof(CandidateBaselineContext).Assembly.FullName))
            .Options;
        await using var db = new IdentityDbContext(options);
        await using var candidate = new CandidateBaselineContext(candidateOptions);
        try
        {
            var expectedInventory = await CreateCandidateSchemaInventory();
            await db.Database.MigrateAsync();
            await db.Database.ExecuteSqlRawAsync("""
                EXEC(N'CREATE SCHEMA baseline_schema_a AUTHORIZATION dbo;');
                EXEC(N'CREATE SCHEMA baseline_schema_b AUTHORIZATION dbo;');
                GRANT SELECT ON SCHEMA::baseline_schema_a TO public;
                """);
            var approvedPermissions = (await ReadSchemaInventory(connection.ConnectionString, normalizeModules: true))
                .Except(expectedInventory, StringComparer.Ordinal).ToArray();
            Assert.Equal(3, approvedPermissions.Length);
            Assert.Contains("permission|SCHEMA|baseline_schema_a||public|dbo|SELECT|GRANT", approvedPermissions);
            await db.Database.ExecuteSqlRawAsync("GRANT SELECT ON SCHEMA::baseline_schema_b TO public;");
            var inventoryBefore = await ReadSchemaInventory(connection.ConnectionString);
            var historyBefore = (await db.Database.GetAppliedMigrationsAsync()).ToArray();

            var error = await Assert.ThrowsAsync<InvalidOperationException>(() =>
                AdoptCandidateBaselineForTest(db, candidate, expectedInventory, approvedPermissions));

            Assert.Contains("differs from the reviewed baseline", error.Message);
            Assert.Contains("permission|SCHEMA|baseline_schema_b||public|dbo|SELECT|GRANT", error.Message);
            Assert.Equal(historyBefore, await db.Database.GetAppliedMigrationsAsync());
            Assert.Equal(inventoryBefore, await ReadSchemaInventory(connection.ConnectionString));
        }
        finally
        {
            await db.Database.EnsureDeletedAsync();
        }
    }

    /// <summary>Normalizes only SQL code and comment newlines, preserving quoted contents.</summary>
    [Fact]
    public void CandidateBaselineNormalizesOnlyUnquotedSqlNewlines()
    {
        const string input = "SELECT N'a''\r\nb', [x]]\r\ny], \"q\"\"\r\nr\";\r\n-- '\r\n/* [ /* nested */\r\n */\r\nSELECT 1;";
        const string expected = "SELECT N'a''\r\nb', [x]]\r\ny], \"q\"\"\r\nr\";\n-- '\n/* [ /* nested */\n */\nSELECT 1;";

        Assert.Equal(expected, NormalizeSqlCodeNewlines(input));
        Assert.Equal(input, NormalizeSqlCodeNewlines(expected, useCrLf: true));
        Assert.NotEqual(expected, NormalizeSqlCodeNewlines(input.Replace("a''\r\nb", "a''\nb", StringComparison.Ordinal)));
        Assert.NotEqual(expected, NormalizeSqlCodeNewlines(input.Replace("x]]\r\ny", "x]]\ny", StringComparison.Ordinal)));
        Assert.NotEqual(expected, NormalizeSqlCodeNewlines(input.Replace("q\"\"\r\nr", "q\"\"\nr", StringComparison.Ordinal)));
    }

    /// <summary>Rejects SQL fragments that cannot be safely normalized.</summary>
    /// <param name="sql">A SQL fragment with an unsafe token or newline.</param>
    [Theory]
    [InlineData("SELECT 'unterminated")]
    [InlineData("SELECT [unterminated")]
    [InlineData("SELECT \"unterminated")]
    [InlineData("/* outer /* nested */")]
    [InlineData("-- comment\rSELECT N'x\r\ny'")]
    public void CandidateBaselineRejectsUnsafeSqlNormalization(string sql) =>
        Assert.Throws<InvalidOperationException>(() => NormalizeSqlCodeNewlines(sql));

    /// <summary>Compares equivalent SQL Server module definitions across line-ending conventions.</summary>
    [Fact]
    public async Task CandidateBaselineRecognizesEquivalentModuleLineEndings()
    {
        var connection = new SqlConnectionStringBuilder(fixture.ConnectionString)
        {
            InitialCatalog = $"IdentityBaselineNewlines_{Guid.NewGuid():N}"
        };
        var options = new DbContextOptionsBuilder<CandidateBaselineContext>()
            .UseSqlServer(connection.ConnectionString,
                sql => sql.MigrationsAssembly(typeof(CandidateBaselineContext).Assembly.FullName))
            .Options;
        await using var candidate = new CandidateBaselineContext(options);
        try
        {
            await candidate.Database.MigrateAsync();
            const string prefix = "module|dbo.usp_CreateStandaloneUser|";
            var exactBefore = (await ReadSchemaInventory(connection.ConnectionString))
                .Single(entry => entry.StartsWith(prefix, StringComparison.Ordinal));
            var normalizedBefore = (await ReadSchemaInventory(connection.ConnectionString, normalizeModules: true))
                .Single(entry => entry.StartsWith(prefix, StringComparison.Ordinal));

            await using (var sql = new SqlConnection(connection.ConnectionString))
            {
                await sql.OpenAsync();
                await using var command = sql.CreateCommand();
                command.CommandText = "SELECT OBJECT_DEFINITION(OBJECT_ID(N'dbo.usp_CreateStandaloneUser'))";
                var definition = Assert.IsType<string>(await command.ExecuteScalarAsync());
                var lfDefinition = NormalizeSqlCodeNewlines(definition);
                var alternate = definition == lfDefinition
                    ? NormalizeSqlCodeNewlines(definition, useCrLf: true)
                    : lfDefinition;
                Assert.NotEqual(definition, alternate);
                command.CommandText = "DROP PROCEDURE dbo.usp_CreateStandaloneUser";
                await command.ExecuteNonQueryAsync();
                command.CommandText = alternate;
                await command.ExecuteNonQueryAsync();
                command.CommandText = "GRANT EXECUTE ON dbo.usp_CreateStandaloneUser TO ApiRuntime";
                await command.ExecuteNonQueryAsync();
            }

            var exactAfter = (await ReadSchemaInventory(connection.ConnectionString))
                .Single(entry => entry.StartsWith(prefix, StringComparison.Ordinal));
            var normalizedAfter = (await ReadSchemaInventory(connection.ConnectionString, normalizeModules: true))
                .Single(entry => entry.StartsWith(prefix, StringComparison.Ordinal));
            Assert.NotEqual(exactBefore, exactAfter);
            Assert.Equal(normalizedBefore, normalizedAfter);
            var expectedInventory = await CreateCandidateSchemaInventory();
            var identityOptions = new DbContextOptionsBuilder<IdentityDbContext>()
                .UseSqlServer(connection.ConnectionString)
                .Options;
            await using var identity = new IdentityDbContext(identityOptions);
            await AdoptCandidateBaselineForTest(identity, candidate, expectedInventory, []);
        }
        finally
        {
            await candidate.Database.EnsureDeletedAsync();
        }
    }

    /// <summary>Waits for an active EF migration lock before adopting the baseline.</summary>
    [Fact]
    public async Task CandidateBaselineAdoptionWaitsForMigrationLock()
    {
        var connection = new SqlConnectionStringBuilder(fixture.ConnectionString)
        {
            InitialCatalog = $"IdentityBaselineLock_{Guid.NewGuid():N}"
        };
        var options = new DbContextOptionsBuilder<IdentityDbContext>()
            .UseSqlServer(connection.ConnectionString)
            .Options;
        var candidateOptions = new DbContextOptionsBuilder<CandidateBaselineContext>()
            .UseSqlServer(connection.ConnectionString,
                sql => sql.MigrationsAssembly(typeof(CandidateBaselineContext).Assembly.FullName))
            .Options;
        await using var db = new IdentityDbContext(options);
        await using var holder = new IdentityDbContext(options);
        await using var candidate = new CandidateBaselineContext(candidateOptions);
        try
        {
            var expectedInventory = await CreateCandidateSchemaInventory();
            await db.Database.MigrateAsync();
            await holder.Database.OpenConnectionAsync();
            await using (await holder.GetService<IHistoryRepository>().AcquireDatabaseLockAsync())
            {
                using var cancellation = new CancellationTokenSource(TimeSpan.FromSeconds(2));
                var error = await Record.ExceptionAsync(() =>
                    AdoptCandidateBaselineForTest(db, candidate, expectedInventory, [], cancellation.Token));
                Assert.True(cancellation.IsCancellationRequested);
                Assert.True(error is OperationCanceledException or SqlException, $"Unexpected error: {error}");
                Assert.DoesNotContain(CandidateBaselineMigration.MigrationId, await db.Database.GetAppliedMigrationsAsync());
            }
            await holder.Database.CloseConnectionAsync();
            await AdoptCandidateBaselineForTest(db, candidate, expectedInventory, []);
            Assert.Contains(CandidateBaselineMigration.MigrationId, await db.Database.GetAppliedMigrationsAsync());
        }
        finally
        {
            await holder.Database.CloseConnectionAsync();
            await db.Database.EnsureDeletedAsync();
        }
    }

    private static async Task AdoptCandidateBaselineForTest(
        IdentityDbContext db, CandidateBaselineContext candidate, string[] expectedInventory,
        string[] approvedExtraPermissions, CancellationToken cancellationToken = default)
    {
        var expected = db.Database.GetMigrations().ToHashSet(StringComparer.Ordinal);
        await db.Database.OpenConnectionAsync(cancellationToken);
        try
        {
            await using var migrationLock = await db.GetService<IHistoryRepository>().AcquireDatabaseLockAsync(cancellationToken);
            await using var transaction = await db.Database.BeginTransactionAsync(IsolationLevel.Serializable, cancellationToken);
            var applied = await db.Database.SqlQueryRaw<string>("""
                SELECT MigrationId AS [Value] FROM dbo.__EFMigrationsHistory WITH (UPDLOCK, HOLDLOCK)
                """).ToArrayAsync(cancellationToken);
            var alreadyAdopted = applied.Length == 1 &&
                applied[0] == CandidateBaselineMigration.MigrationId;
            if (!alreadyAdopted && !expected.SetEquals(applied))
                throw new InvalidOperationException("The historical migration history does not match the candidate baseline.");
            var connection = (SqlConnection)db.Database.GetDbConnection();
            var sqlTransaction = (SqlTransaction)transaction.GetDbTransaction();
            var actualInventory = await ReadSchemaInventory(connection, sqlTransaction, normalizeModules: true);
            static IEnumerable<string> ImmutableInventory(IEnumerable<string> inventory) =>
                inventory.Where(entry => !entry.StartsWith("seed|AuditRetentionPolicy|", StringComparison.Ordinal)
                    && !entry.StartsWith("seed|DeletionRecoveryState|", StringComparison.Ordinal));
            var approvedInventory = ImmutableInventory(expectedInventory).Concat(approvedExtraPermissions).ToHashSet(StringComparer.Ordinal);
            var actual = ImmutableInventory(actualInventory).ToHashSet(StringComparer.Ordinal);
            if (!approvedInventory.SetEquals(actual))
                throw new InvalidOperationException(
                    $"The database differs from the reviewed baseline. Missing: {string.Join("; ", approvedInventory.Except(actual).Take(10))}. " +
                    $"Unexpected: {string.Join("; ", actual.Except(approvedInventory).Take(10))}.");
            if (!alreadyAdopted)
            {
                await db.Database.ExecuteSqlRawAsync("DELETE FROM dbo.__EFMigrationsHistory", cancellationToken);
                var script = candidate.GetService<IHistoryRepository>().GetInsertScript(
                    new HistoryRow(CandidateBaselineMigration.MigrationId, ProductInfo.GetVersion()));
                await db.Database.ExecuteSqlRawAsync(script, cancellationToken);
            }
            await transaction.CommitAsync(cancellationToken);
        }
        finally
        {
            await db.Database.CloseConnectionAsync();
        }
    }

    private async Task<string[]> CreateCandidateSchemaInventory()
    {
        var connection = new SqlConnectionStringBuilder(fixture.ConnectionString)
        {
            InitialCatalog = $"IdentityBaselineReference_{Guid.NewGuid():N}"
        };
        var options = new DbContextOptionsBuilder<CandidateBaselineContext>()
            .UseSqlServer(connection.ConnectionString,
                sql => sql.MigrationsAssembly(typeof(CandidateBaselineContext).Assembly.FullName))
            .Options;
        await using var candidate = new CandidateBaselineContext(options);
        try
        {
            await candidate.Database.MigrateAsync();
            return await ReadSchemaInventory(connection.ConnectionString, normalizeModules: true);
        }
        finally
        {
            await candidate.Database.EnsureDeletedAsync();
        }
    }

    private static async Task ApplyCandidateScriptTwice(CandidateBaselineContext candidate, string connectionString)
    {
        var script = candidate.GetService<IMigrator>().GenerateScript(options: MigrationsSqlGenerationOptions.Idempotent);
        await using var connection = new SqlConnection(connectionString);
        await connection.OpenAsync();
        for (var pass = 0; pass < 2; pass++)
        {
            foreach (var batch in Regex.Split(script, @"(?im)^[ \t]*GO[ \t]*\r?$"))
            {
                if (string.IsNullOrWhiteSpace(batch))
                    continue;
                await using var command = new SqlCommand(batch, connection) { CommandTimeout = 120 };
                await command.ExecuteNonQueryAsync();
            }
        }
    }

    private static async Task<string[]> ReadSchemaInventory(string connectionString, bool normalizeModules = false)
    {
        await using var connection = new SqlConnection(connectionString);
        await connection.OpenAsync();
        return await ReadSchemaInventory(connection, null, normalizeModules);
    }

    private static async Task<string[]> ReadSchemaInventory(
        SqlConnection connection, SqlTransaction? transaction, bool normalizeModules = false)
    {
        const string query = """
            SELECT N'object|' + SCHEMA_NAME(schema_id) COLLATE DATABASE_DEFAULT + N'.' + name COLLATE DATABASE_DEFAULT + N'|' + type COLLATE DATABASE_DEFAULT
            FROM sys.objects WHERE is_ms_shipped = 0 AND type IN ('U', 'P', 'FN', 'IF', 'TF', 'TR', 'V', 'C', 'D', 'F', 'PK', 'UQ')
              AND name <> N'__EFMigrationsHistory' AND (parent_object_id = 0 OR OBJECT_NAME(parent_object_id) <> N'__EFMigrationsHistory')
            UNION ALL
            SELECT N'column|' + OBJECT_SCHEMA_NAME(c.object_id) COLLATE DATABASE_DEFAULT + N'.' + OBJECT_NAME(c.object_id) COLLATE DATABASE_DEFAULT
              + N'.' + c.name COLLATE DATABASE_DEFAULT + N'|' + TYPE_NAME(c.user_type_id) COLLATE DATABASE_DEFAULT
              + N'|' + CONVERT(nvarchar(10), c.max_length) + N'|' + CONVERT(nvarchar(10), c.precision) + N'|' + CONVERT(nvarchar(10), c.scale)
              + N'|' + CONVERT(nvarchar(1), c.is_nullable) + N'|' + CONVERT(nvarchar(1), c.is_identity)
              + N'|' + CONVERT(nvarchar(1), c.is_computed) + N'|' + COALESCE(c.collation_name COLLATE DATABASE_DEFAULT, N'')
              + N'|' + c.generated_always_type_desc COLLATE DATABASE_DEFAULT
              + N'|' + CONVERT(nvarchar(1), c.is_rowguidcol) + N'|' + CONVERT(nvarchar(1), c.is_filestream)
              + N'|' + CONVERT(nvarchar(1), c.is_sparse) + N'|' + CONVERT(nvarchar(1), c.is_column_set)
              + N'|' + CONVERT(nvarchar(1), c.is_hidden) + N'|' + CONVERT(nvarchar(1), c.is_masked)
              + N'|' + CONVERT(nvarchar(1), c.is_ansi_padded)
            FROM sys.columns c JOIN sys.tables t ON t.object_id = c.object_id
            WHERE t.is_ms_shipped = 0 AND t.name <> N'__EFMigrationsHistory'
            UNION ALL
            SELECT N'identity-column|' + OBJECT_SCHEMA_NAME(c.object_id) COLLATE DATABASE_DEFAULT + N'.' + OBJECT_NAME(c.object_id) COLLATE DATABASE_DEFAULT
              + N'.' + c.name COLLATE DATABASE_DEFAULT + N'|' + CONVERT(nvarchar(100), c.seed_value)
              + N'|' + CONVERT(nvarchar(100), c.increment_value) + N'|' + CONVERT(nvarchar(1), c.is_not_for_replication)
            FROM sys.identity_columns c JOIN sys.tables t ON t.object_id = c.object_id
            WHERE t.is_ms_shipped = 0 AND t.name <> N'__EFMigrationsHistory'
            UNION ALL
            SELECT N'schema|' + name COLLATE DATABASE_DEFAULT + N'|' + USER_NAME(principal_id) COLLATE DATABASE_DEFAULT
            FROM sys.schemas
            UNION ALL
            SELECT N'module|' + OBJECT_SCHEMA_NAME(m.object_id) COLLATE DATABASE_DEFAULT + N'.' + OBJECT_NAME(m.object_id) COLLATE DATABASE_DEFAULT
              + N'|' + COALESCE(CONVERT(nvarchar(64), HASHBYTES('SHA2_256', m.definition), 2), N'<null>')
              + N'|' + CONVERT(nvarchar(1), m.uses_ansi_nulls) + N'|' + CONVERT(nvarchar(1), m.uses_quoted_identifier)
              + N'|' + COALESCE(CONVERT(nvarchar(12), m.execute_as_principal_id), N'')
            FROM sys.sql_modules m JOIN sys.objects o ON o.object_id = m.object_id
            WHERE o.is_ms_shipped = 0 AND o.type IN ('P', 'FN', 'IF', 'TF', 'TR', 'V')
            UNION ALL
            SELECT N'trigger|' + OBJECT_SCHEMA_NAME(t.parent_id) COLLATE DATABASE_DEFAULT + N'.' + t.name COLLATE DATABASE_DEFAULT
              + N'|' + CONVERT(nvarchar(1), t.is_disabled) + N'|' + CONVERT(nvarchar(1), t.is_instead_of_trigger)
            FROM sys.triggers t WHERE t.is_ms_shipped = 0
            UNION ALL
            SELECT N'role|' + name COLLATE DATABASE_DEFAULT + N'|' + USER_NAME(owning_principal_id) COLLATE DATABASE_DEFAULT
            FROM sys.database_principals WHERE type = 'R' AND is_fixed_role = 0 AND name <> N'public'
            UNION ALL
            SELECT N'principal|' + name COLLATE DATABASE_DEFAULT + N'|' + type COLLATE DATABASE_DEFAULT
              + N'|' + authentication_type_desc COLLATE DATABASE_DEFAULT
              + N'|' + COALESCE(CONVERT(nvarchar(170), sid, 2), N'')
              + N'|' + COALESCE(default_schema_name COLLATE DATABASE_DEFAULT, N'')
            FROM sys.database_principals WHERE principal_id > 4 AND type IN ('S', 'U', 'G', 'E', 'X', 'C', 'K')
            UNION ALL
            SELECT N'membership|' + USER_NAME(role_principal_id) COLLATE DATABASE_DEFAULT + N'|' + USER_NAME(member_principal_id) COLLATE DATABASE_DEFAULT
            FROM sys.database_role_members
            UNION ALL
            SELECT N'permission|' + p.class_desc COLLATE DATABASE_DEFAULT + N'|'
              + CASE p.class
                  WHEN 0 THEN N''
                  WHEN 1 THEN COALESCE(OBJECT_SCHEMA_NAME(p.major_id) COLLATE DATABASE_DEFAULT + N'.' + OBJECT_NAME(p.major_id) COLLATE DATABASE_DEFAULT, N'#' + CONVERT(nvarchar(12), p.major_id))
                  WHEN 3 THEN COALESCE(SCHEMA_NAME(p.major_id) COLLATE DATABASE_DEFAULT, N'#' + CONVERT(nvarchar(12), p.major_id))
                  ELSE N'#' + CONVERT(nvarchar(12), p.major_id)
                END
              + N'|' + CASE WHEN p.minor_id = 0 THEN N''
                  WHEN p.class = 1 THEN COALESCE(COL_NAME(p.major_id, p.minor_id) COLLATE DATABASE_DEFAULT, N'#' + CONVERT(nvarchar(12), p.minor_id))
                  ELSE N'#' + CONVERT(nvarchar(12), p.minor_id) END
              + N'|' + USER_NAME(p.grantee_principal_id) COLLATE DATABASE_DEFAULT + N'|' + USER_NAME(p.grantor_principal_id) COLLATE DATABASE_DEFAULT
              + N'|' + p.permission_name COLLATE DATABASE_DEFAULT + N'|' + p.state_desc COLLATE DATABASE_DEFAULT
            FROM sys.database_permissions p
            UNION ALL
            SELECT N'index|' + OBJECT_SCHEMA_NAME(i.object_id) COLLATE DATABASE_DEFAULT + N'.' + OBJECT_NAME(i.object_id) COLLATE DATABASE_DEFAULT
              + N'.' + i.name COLLATE DATABASE_DEFAULT + N'|' + i.type_desc COLLATE DATABASE_DEFAULT + N'|' + CONVERT(nvarchar(1), i.is_unique)
              + N'|' + CONVERT(nvarchar(1), i.is_primary_key) + N'|' + CONVERT(nvarchar(1), i.is_unique_constraint)
              + N'|' + CONVERT(nvarchar(1), i.is_disabled)
              + N'|' + COALESCE(CONVERT(nvarchar(64), HASHBYTES('SHA2_256', i.filter_definition), 2), N'')
            FROM sys.indexes i JOIN sys.tables t ON t.object_id = i.object_id
            WHERE t.is_ms_shipped = 0 AND t.name <> N'__EFMigrationsHistory' AND i.name IS NOT NULL
            UNION ALL
            SELECT N'index-column|' + OBJECT_SCHEMA_NAME(i.object_id) COLLATE DATABASE_DEFAULT + N'.' + OBJECT_NAME(i.object_id) COLLATE DATABASE_DEFAULT
              + N'.' + i.name COLLATE DATABASE_DEFAULT + N'|' + CONVERT(nvarchar(10), ic.index_column_id)
              + N'|' + COL_NAME(ic.object_id, ic.column_id) COLLATE DATABASE_DEFAULT + N'|' + CONVERT(nvarchar(10), ic.key_ordinal)
              + N'|' + CONVERT(nvarchar(1), ic.is_included_column) + N'|' + CONVERT(nvarchar(1), ic.is_descending_key)
            FROM sys.indexes i JOIN sys.index_columns ic ON ic.object_id = i.object_id AND ic.index_id = i.index_id
              JOIN sys.tables t ON t.object_id = i.object_id
            WHERE t.is_ms_shipped = 0 AND t.name <> N'__EFMigrationsHistory' AND i.name IS NOT NULL
            UNION ALL
            SELECT N'constraint|' + name COLLATE DATABASE_DEFAULT + N'|' + CONVERT(nvarchar(64), HASHBYTES('SHA2_256', definition), 2)
              + N'|' + CONVERT(nvarchar(1), is_disabled) + N'|' + CONVERT(nvarchar(1), is_not_trusted)
            FROM sys.check_constraints WHERE OBJECT_NAME(parent_object_id) <> N'__EFMigrationsHistory'
            UNION ALL
            SELECT N'default|' + name COLLATE DATABASE_DEFAULT + N'|' + CONVERT(nvarchar(64), HASHBYTES('SHA2_256', definition), 2)
            FROM sys.default_constraints WHERE OBJECT_NAME(parent_object_id) <> N'__EFMigrationsHistory'
            UNION ALL
            SELECT N'computed-column|' + OBJECT_SCHEMA_NAME(c.object_id) COLLATE DATABASE_DEFAULT + N'.' + OBJECT_NAME(c.object_id) COLLATE DATABASE_DEFAULT
              + N'.' + c.name COLLATE DATABASE_DEFAULT + N'|' + CONVERT(nvarchar(64), HASHBYTES('SHA2_256', c.definition), 2)
              + N'|' + CONVERT(nvarchar(1), c.is_persisted)
            FROM sys.computed_columns c JOIN sys.tables t ON t.object_id = c.object_id
            WHERE t.is_ms_shipped = 0 AND t.name <> N'__EFMigrationsHistory'
            UNION ALL
            SELECT N'foreign-key|' + OBJECT_SCHEMA_NAME(f.parent_object_id) COLLATE DATABASE_DEFAULT + N'.' + f.name COLLATE DATABASE_DEFAULT
              + N'|' + OBJECT_SCHEMA_NAME(f.referenced_object_id) COLLATE DATABASE_DEFAULT + N'.' + OBJECT_NAME(f.referenced_object_id) COLLATE DATABASE_DEFAULT
              + N'|' + CONVERT(nvarchar(10), fc.constraint_column_id)
              + N'|' + COL_NAME(fc.parent_object_id, fc.parent_column_id) COLLATE DATABASE_DEFAULT
              + N'|' + COL_NAME(fc.referenced_object_id, fc.referenced_column_id) COLLATE DATABASE_DEFAULT
              + N'|' + f.delete_referential_action_desc COLLATE DATABASE_DEFAULT + N'|' + f.update_referential_action_desc COLLATE DATABASE_DEFAULT
              + N'|' + CONVERT(nvarchar(1), f.is_disabled) + N'|' + CONVERT(nvarchar(1), f.is_not_trusted)
            FROM sys.foreign_keys f JOIN sys.foreign_key_columns fc ON fc.constraint_object_id = f.object_id
            UNION ALL
            SELECT N'table-type-column|' + SCHEMA_NAME(t.schema_id) COLLATE DATABASE_DEFAULT + N'.' + t.name COLLATE DATABASE_DEFAULT
              + N'.' + c.name COLLATE DATABASE_DEFAULT + N'|' + TYPE_NAME(c.user_type_id) COLLATE DATABASE_DEFAULT
              + N'|' + CONVERT(nvarchar(10), c.column_id) + N'|' + CONVERT(nvarchar(10), c.max_length)
              + N'|' + CONVERT(nvarchar(10), c.precision) + N'|' + CONVERT(nvarchar(10), c.scale)
              + N'|' + CONVERT(nvarchar(1), c.is_nullable)
              + N'|' + COALESCE(c.collation_name COLLATE DATABASE_DEFAULT, N'')
            FROM sys.table_types t JOIN sys.columns c ON c.object_id = t.type_table_object_id
            WHERE t.is_user_defined = 1
            UNION ALL
            SELECT N'seed|Permissions|' + COALESCE(CONVERT(nvarchar(64), HASHBYTES('SHA2_256', (SELECT * FROM dbo.Permissions ORDER BY Id FOR JSON PATH, INCLUDE_NULL_VALUES)), 2), N'<null>')
            UNION ALL
            SELECT N'seed|Roles|' + COALESCE(CONVERT(nvarchar(64), HASHBYTES('SHA2_256', (SELECT * FROM dbo.Roles ORDER BY Id FOR JSON PATH, INCLUDE_NULL_VALUES)), 2), N'<null>')
            UNION ALL
            SELECT N'seed|RolePermissions|' + COALESCE(CONVERT(nvarchar(64), HASHBYTES('SHA2_256', (SELECT * FROM dbo.RolePermissions ORDER BY RoleId, PermissionId FOR JSON PATH, INCLUDE_NULL_VALUES)), 2), N'<null>')
            UNION ALL
            SELECT N'seed-invariant|AuditRetentionPolicy|' + CONVERT(nvarchar(20), COUNT_BIG(*)) FROM dbo.AuditRetentionPolicy WHERE Id = 1
            UNION ALL
            SELECT N'seed-invariant|DeletionRecoveryState|' + CONVERT(nvarchar(20), COUNT_BIG(*)) FROM dbo.DeletionRecoveryState WHERE Id = 1
            UNION ALL
            SELECT N'seed|AuditRetentionPolicy|' + COALESCE(CONVERT(nvarchar(64), HASHBYTES('SHA2_256', (SELECT * FROM dbo.AuditRetentionPolicy ORDER BY Id FOR JSON PATH, INCLUDE_NULL_VALUES)), 2), N'<null>')
            UNION ALL
            SELECT N'seed|DeletionRecoveryState|' + COALESCE(CONVERT(nvarchar(64), HASHBYTES('SHA2_256', (SELECT * FROM dbo.DeletionRecoveryState ORDER BY Id FOR JSON PATH, INCLUDE_NULL_VALUES)), 2), N'<null>');
            """;
        await using var command = new SqlCommand(query, connection, transaction) { CommandTimeout = 120 };
        var entries = new List<string>();
        await using (var reader = await command.ExecuteReaderAsync())
        {
            while (await reader.ReadAsync())
                entries.Add(reader.GetString(0));
        }
        if (normalizeModules)
        {
            entries.RemoveAll(entry => entry.StartsWith("module|", StringComparison.Ordinal)
                && !entry.StartsWith("module|dbo.TR_AuditRecords_AppendOnly|", StringComparison.Ordinal));
            await using var modules = new SqlCommand("""
                SELECT OBJECT_SCHEMA_NAME(m.object_id), OBJECT_NAME(m.object_id), m.definition,
                    m.uses_ansi_nulls, m.uses_quoted_identifier, m.execute_as_principal_id
                FROM sys.sql_modules m JOIN sys.objects o ON o.object_id = m.object_id
                WHERE o.is_ms_shipped = 0 AND o.type IN ('P', 'FN', 'IF', 'TF', 'TR', 'V')
                  AND NOT (OBJECT_SCHEMA_NAME(m.object_id) = N'dbo' AND OBJECT_NAME(m.object_id) = N'TR_AuditRecords_AppendOnly');
                """, connection, transaction) { CommandTimeout = 120 };
            var encoding = new UnicodeEncoding(false, false, true);
            await using var reader = await modules.ExecuteReaderAsync();
            while (await reader.ReadAsync())
            {
                var definitionHash = reader.IsDBNull(2) ? "<null>" :
                    Convert.ToHexString(SHA256.HashData(encoding.GetBytes(NormalizeSqlCodeNewlines(reader.GetString(2)))));
                var executeAs = reader.IsDBNull(5) ? "" : reader.GetInt32(5).ToString(System.Globalization.CultureInfo.InvariantCulture);
                entries.Add($"module|{reader.GetString(0)}.{reader.GetString(1)}|{definitionHash}|{(reader.GetBoolean(3) ? 1 : 0)}|{(reader.GetBoolean(4) ? 1 : 0)}|{executeAs}");
            }
        }
        return entries.Order(StringComparer.Ordinal).ToArray();
    }

    private static string NormalizeSqlCodeNewlines(string text, bool useCrLf = false)
    {
        var result = new StringBuilder(text.Length);
        var state = SqlTokenState.Code;
        var blockDepth = 0;
        for (var i = 0; i < text.Length; i++)
        {
            var current = text[i];
            var next = i + 1 < text.Length ? text[i + 1] : '\0';
            if (current == '\r' && state is (SqlTokenState.Code or SqlTokenState.LineComment or SqlTokenState.BlockComment))
            {
                if (next != '\n')
                    throw new InvalidOperationException("The SQL module contains an unsupported bare carriage return.");
                continue;
            }
            if (current == '\n' && useCrLf &&
                state is (SqlTokenState.Code or SqlTokenState.LineComment or SqlTokenState.BlockComment))
                result.Append('\r');
            result.Append(current);
            switch (state)
            {
                case SqlTokenState.LineComment:
                    if (current == '\n')
                        state = SqlTokenState.Code;
                    break;
                case SqlTokenState.BlockComment:
                    if (current == '/' && next == '*')
                    {
                        result.Append(next);
                        i++;
                        blockDepth++;
                    }
                    else if (current == '*' && next == '/')
                    {
                        result.Append(next);
                        i++;
                        if (--blockDepth == 0)
                            state = SqlTokenState.Code;
                    }
                    break;
                case SqlTokenState.String:
                case SqlTokenState.QuotedIdentifier:
                case SqlTokenState.BracketedIdentifier:
                    var terminator = state switch
                    {
                        SqlTokenState.String => '\'',
                        SqlTokenState.QuotedIdentifier => '"',
                        _ => ']'
                    };
                    if (current == terminator)
                    {
                        if (next == terminator)
                        {
                            result.Append(next);
                            i++;
                        }
                        else
                        {
                            state = SqlTokenState.Code;
                        }
                    }
                    break;
                case SqlTokenState.Code:
                    if (current == '\'')
                        state = SqlTokenState.String;
                    else if (current == '"')
                        state = SqlTokenState.QuotedIdentifier;
                    else if (current == '[')
                        state = SqlTokenState.BracketedIdentifier;
                    else if (current == '-' && next == '-')
                    {
                        result.Append(next);
                        i++;
                        state = SqlTokenState.LineComment;
                    }
                    else if (current == '/' && next == '*')
                    {
                        result.Append(next);
                        i++;
                        blockDepth = 1;
                        state = SqlTokenState.BlockComment;
                    }
                    break;
            }
        }
        if (state is not (SqlTokenState.Code or SqlTokenState.LineComment))
            throw new InvalidOperationException("The SQL module contains an unterminated token.");
        return result.ToString();
    }

    private enum SqlTokenState
    {
        Code,
        String,
        QuotedIdentifier,
        BracketedIdentifier,
        LineComment,
        BlockComment
    }

    /// <summary>Initializes existing active accounts from email without restoring deleted profile data.</summary>
    /// <returns>A task representing the asynchronous operation.</returns>
    [Fact]
    public async Task DisplayNameMigrationBackfillsActiveAccounts()
    {
        var connection = new SqlConnectionStringBuilder(fixture.ConnectionString)
        {
            InitialCatalog = $"IdentityDisplayNames_{Guid.NewGuid():N}"
        };
        var options = new DbContextOptionsBuilder<IdentityDbContext>()
            .UseSqlServer(connection.ConnectionString, sql => sql.MigrationsHistoryTable(IdentityDbContext.MigrationsHistoryTable))
            .Options;
        await using var db = new IdentityDbContext(options);
        try
        {
            var migrator = db.GetService<IMigrator>();
            await migrator.MigrateAsync("20261218093640_AddOrganizationDescriptions");
            var active = Guid.NewGuid();
            var disabled = Guid.NewGuid();
            const string email = "active@example.invalid";
            await db.Database.ExecuteSqlInterpolatedAsync($"""
                EXEC dbo.usp_CreateStandaloneUser @UserId={active}, @Email={email}, @NormalizedEmail={"ACTIVE@EXAMPLE.INVALID"};
                INSERT dbo.Users (Id, Status, Email, NormalizedEmail) VALUES ({disabled}, N'disabled', N'', N'');
                """);
            await migrator.MigrateAsync();
            Assert.Equal(email, await db.Users.Where(user => user.Id == active).Select(user => user.DisplayName).SingleAsync());
            Assert.Null(await db.Users.Where(user => user.Id == disabled).Select(user => user.DisplayName).SingleAsync());
        }
        finally { await db.Database.EnsureDeletedAsync(); }
    }

    /// <summary>Restores and reapplies Member grants when the directory restriction is rolled back.</summary>
    /// <returns>A task representing the asynchronous operation.</returns>
    [Fact]
    public async Task MemberDirectoryMigrationCanBeReversed()
    {
        var connection = new SqlConnectionStringBuilder(fixture.ConnectionString)
        {
            InitialCatalog = $"IdentityDirectoryRollback_{Guid.NewGuid():N}"
        };
        var options = new DbContextOptionsBuilder<IdentityDbContext>()
            .UseSqlServer(connection.ConnectionString, sql => sql.MigrationsHistoryTable(IdentityDbContext.MigrationsHistoryTable))
            .Options;
        await using var db = new IdentityDbContext(options);
        try
        {
            var migrator = db.GetService<IMigrator>();
            await migrator.MigrateAsync();
            async Task<int> DirectoryGrants() => await (from role in db.Roles
                join grant in db.RolePermissions on role.Id equals grant.RoleId
                join permission in db.Permissions on grant.PermissionId equals permission.Id
                where role.Code == RoleCodes.Member &&
                    (permission.Code == PermissionCodes.Tenant.UserRead || permission.Code == PermissionCodes.Tenant.MembershipRead)
                select grant).CountAsync();
            Assert.Equal(0, await DirectoryGrants());
            await migrator.MigrateAsync("20261218114500_ReadRateLimitPolicy");
            Assert.Equal(2, await DirectoryGrants());
            await migrator.MigrateAsync();
            Assert.Equal(0, await DirectoryGrants());
        }
        finally { await db.Database.EnsureDeletedAsync(); }
    }

    /// <summary>Verifies that the migrated baseline contains exactly the expected application tables.</summary>
    /// <returns>A task representing the asynchronous operation.</returns>
    [Fact]
    public async Task BaselineContainsOnlyExpectedApplicationTables()
    {
        await using var db = fixture.CreateContext();
        var names = await db.Database.SqlQueryRaw<string>("""
            SELECT name AS [Value] FROM sys.tables
            WHERE schema_id = SCHEMA_ID(N'dbo')
            ORDER BY name COLLATE Latin1_General_100_BIN2
            """).ToArrayAsync();
        Assert.Equal(ExpectedTables, names);
    }

    /// <summary>Checks that the API runtime can persist and recover encrypted SSO tickets.</summary>
    /// <returns>A task representing the asynchronous operation.</returns>
    [Fact]
    public async Task ApiRuntimeHasSsoTicketRecoveryPermissions()
    {
        await using var db = fixture.CreateContext();
        await db.Database.ExecuteSqlRawAsync("""
            EXECUTE AS USER = 'identity_api_test';
            IF HAS_PERMS_BY_NAME('dbo.OrganizationSsoTickets', 'OBJECT', 'SELECT') <> 1
                OR HAS_PERMS_BY_NAME('dbo.OrganizationSsoTickets', 'OBJECT', 'INSERT') <> 1
                OR HAS_PERMS_BY_NAME('dbo.OrganizationSsoTickets', 'OBJECT', 'UPDATE', 'RevocationRequiredAt', 'COLUMN') <> 1
                OR HAS_PERMS_BY_NAME('dbo.OrganizationSsoTickets', 'OBJECT', 'UPDATE', 'RevocationRequestedAt', 'COLUMN') <> 1
                OR HAS_PERMS_BY_NAME('dbo.OrganizationSsoTickets', 'OBJECT', 'UPDATE', 'LastRevocationAttemptAt', 'COLUMN') <> 1
                OR HAS_PERMS_BY_NAME('dbo.OrganizationSsoTickets', 'OBJECT', 'UPDATE', 'CreatedAt', 'COLUMN') = 1
                OR HAS_PERMS_BY_NAME('dbo.usp_DeleteExpiredSsoTickets', 'OBJECT', 'EXECUTE') <> 1
                OR HAS_PERMS_BY_NAME('dbo.OrganizationSsoTickets', 'OBJECT', 'DELETE') = 1
                THROW 51000, 'Missing SSO ticket recovery permission.', 1;
            EXEC dbo.usp_DeleteExpiredSsoTickets @MaximumCount=1;
            DECLARE @rejected bit = 0;
            BEGIN TRY
                EXEC dbo.usp_DeleteExpiredSsoTickets @MaximumCount=1001;
            END TRY
            BEGIN CATCH
                IF ERROR_NUMBER() <> 51000 THROW;
                SET @rejected = 1;
            END CATCH;
            IF @rejected = 0 THROW 51001, 'SSO cleanup accepted an oversized batch.', 1;
            REVERT;
            """);
    }

    /// <summary>Applies the generated SSO upgrade script as SQL Server batches.</summary>
    /// <returns>A task representing the asynchronous operation.</returns>
    [Fact]
    public async Task SsoMigrationScriptAppliesToExistingDatabase()
    {
        var connection = new SqlConnectionStringBuilder(fixture.ConnectionString)
        {
            InitialCatalog = $"IdentitySsoScript_{Guid.NewGuid():N}"
        };
        var options = new DbContextOptionsBuilder<IdentityDbContext>()
            .UseSqlServer(connection.ConnectionString, sql => sql.MigrationsHistoryTable(IdentityDbContext.MigrationsHistoryTable))
            .Options;
        await using var db = new IdentityDbContext(options);
        try
        {
            const string baseline = "20261215101903_UniqueNormalizedEmails";
            var migrator = db.GetService<IMigrator>();
            await migrator.MigrateAsync(baseline);
            const string ssoTarget = "20261217022815_SsoIssuanceFence";
            var script = migrator.GenerateScript(baseline, ssoTarget);
            await db.Database.OpenConnectionAsync();
            foreach (var batch in Regex.Split(script, @"(?im)^[ \t]*GO[ \t]*\r?$"))
            {
                if (!string.IsNullOrWhiteSpace(batch))
                    await db.Database.ExecuteSqlRawAsync(batch);
            }

            Assert.Contains(ssoTarget, await db.Database.GetAppliedMigrationsAsync());
            await migrator.MigrateAsync();
            Assert.Empty(await db.Database.GetPendingMigrationsAsync());
        }
        finally
        {
            await db.Database.CloseConnectionAsync();
            await db.Database.EnsureDeletedAsync();
        }
    }

    /// <summary>Preserves existing bindings and fences and refuses a lossy shared-connection rollback.</summary>
    /// <param name="historicalAssembly">Whether to use the isolated historical migration assembly.</param>
    /// <returns>A task representing the asynchronous operation.</returns>
    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task SharedSsoMigrationPreservesBindingsAndRejectsLossyRollback(bool historicalAssembly)
    {
        var connection = new SqlConnectionStringBuilder(fixture.ConnectionString)
        {
            InitialCatalog = $"IdentitySharedSso_{Guid.NewGuid():N}"
        };
        var options = new DbContextOptionsBuilder<IdentityDbContext>()
            .UseSqlServer(connection.ConnectionString, sql =>
            {
                sql.MigrationsHistoryTable(IdentityDbContext.MigrationsHistoryTable);
                if (historicalAssembly)
                    sql.MigrationsAssembly(typeof(HistoricalMigrationsAssembly).Assembly.FullName);
            })
            .Options;
        await using var db = new IdentityDbContext(options);
        try
        {
            const string baseline = "20261220130000_CoordinatedAuditCleanup";
            var migrator = db.GetService<IMigrator>();
            await migrator.MigrateAsync(baseline);
            var ownerId = Guid.NewGuid();
            var sourceId = Guid.NewGuid();
            var targetId = Guid.NewGuid();
            var fence = Guid.NewGuid();
            await db.Database.ExecuteSqlInterpolatedAsync($"""
                EXEC dbo.usp_CreateUserAndOrganization @UserId={ownerId}, @Email={"share@example.invalid"},
                    @NormalizedEmail={"SHARE@EXAMPLE.INVALID"}, @OrganizationId={sourceId},
                    @OrganizationName={"Shared source"}, @MembershipId={Guid.NewGuid()};
                INSERT dbo.Organizations (Id, Name, Status, OwnerUserId) VALUES ({targetId}, N'Shared target', N'active', {ownerId});
                INSERT dbo.OrganizationSsoConnections (OrganizationId, ConnectionName, ConnectionId, Status, IssuanceOperationId)
                    VALUES ({sourceId}, N'identity-migration-test', N'con_migration', N'active', {fence});
                """);
            await migrator.MigrateAsync();
            var shared = await db.Set<SsoConnection>().AsNoTracking().SingleAsync();
            var binding = await db.Set<OrganizationSsoConnection>().AsNoTracking().SingleAsync();
            Assert.Equal(sourceId, shared.Id);
            Assert.Equal(fence, shared.IssuanceOperationId);
            Assert.Equal("con_migration", shared.ConnectionId);
            Assert.True(binding.CanManageConnection);
            await db.Database.ExecuteSqlInterpolatedAsync($"""
                INSERT dbo.OrganizationSsoConnections (OrganizationId, SsoConnectionId, CanManageConnection, Status)
                VALUES ({targetId}, {sourceId}, 0, N'active');
                """);
            var failure = await Assert.ThrowsAsync<SqlException>(() => migrator.MigrateAsync(baseline));
            Assert.Equal(51213, failure.Number);
            await db.Database.ExecuteSqlInterpolatedAsync($"""
                UPDATE dbo.SsoConnections SET IssuanceOperationId = NULL WHERE Id = {sourceId};
                DELETE dbo.OrganizationSsoConnections WHERE OrganizationId = {targetId};
                UPDATE dbo.SsoConnections SET IssuanceOperationId = {fence} WHERE Id = {sourceId};
                """);
            await migrator.MigrateAsync(baseline);
            var restored = await db.Database.SqlQueryRaw<Guid>(
                "SELECT IssuanceOperationId AS [Value] FROM dbo.OrganizationSsoConnections").SingleAsync();
            Assert.Equal(fence, restored);
        }
        finally
        {
            await db.Database.EnsureDeletedAsync();
        }
    }

    /// <summary>Rollback cannot erase an unresolved provider issuance fence.</summary>
    /// <returns>A task representing the asynchronous operation.</returns>
    [Fact]
    public async Task SsoIssuanceFenceBlocksRollbackWhileUnresolved()
    {
        var connection = new SqlConnectionStringBuilder(fixture.ConnectionString)
        {
            InitialCatalog = $"IdentitySsoFence_{Guid.NewGuid():N}"
        };
        var options = new DbContextOptionsBuilder<IdentityDbContext>()
            .UseSqlServer(connection.ConnectionString, sql => sql.MigrationsHistoryTable(IdentityDbContext.MigrationsHistoryTable))
            .Options;
        await using var db = new IdentityDbContext(options);
        try
        {
            await db.GetService<IMigrator>().MigrateAsync("20261217022815_SsoIssuanceFence");
            var ownerId = Guid.NewGuid();
            var organizationId = Guid.NewGuid();
            await db.Database.ExecuteSqlInterpolatedAsync($"""
                EXEC dbo.usp_CreateUserAndOrganization @UserId={ownerId}, @Email={"fence@example.invalid"},
                    @NormalizedEmail={"FENCE@EXAMPLE.INVALID"}, @OrganizationId={organizationId},
                    @OrganizationName={"Fence org"}, @MembershipId={Guid.NewGuid()};
                """);
            await db.Database.ExecuteSqlInterpolatedAsync($"""
                INSERT dbo.OrganizationSsoConnections (OrganizationId, ConnectionName, Status, IssuanceOperationId)
                VALUES ({organizationId}, N'identity-fence-test', N'pending', {Guid.NewGuid()});
                """);
            var deletion = await Assert.ThrowsAsync<SqlException>(() =>
                db.Database.ExecuteSqlInterpolatedAsync($"DELETE FROM dbo.OrganizationSsoConnections WHERE OrganizationId = {organizationId}"));
            Assert.Equal(51211, deletion.Number);
            var cascadeId = Guid.NewGuid();
            await db.Database.ExecuteSqlInterpolatedAsync($"""
                INSERT dbo.Organizations (Id, Name, Status, OwnerUserId) VALUES ({cascadeId}, N'Cascade', N'active', {ownerId});
                """);
            await db.Database.ExecuteSqlInterpolatedAsync($"""
                INSERT dbo.OrganizationSsoConnections (OrganizationId, ConnectionName, Status, IssuanceOperationId)
                VALUES ({cascadeId}, N'identity-cascade-test', N'pending', {Guid.NewGuid()});
                """);
            var cascade = await Assert.ThrowsAsync<SqlException>(() =>
                db.Database.ExecuteSqlInterpolatedAsync($"DELETE FROM dbo.Organizations WHERE Id = {cascadeId}"));
            Assert.Equal(51211, cascade.Number);
            var migrator = db.GetService<IMigrator>();
            var failure = await Assert.ThrowsAsync<SqlException>(() =>
                migrator.MigrateAsync("20261216225215_OrganizationSsoTicketRevocationQueue"));
            Assert.Equal(51210, failure.Number);
            Assert.Equal(2, await db.Database.SqlQueryRaw<int>(
                "SELECT COUNT(*) AS [Value] FROM dbo.OrganizationSsoConnections WHERE IssuanceOperationId IS NOT NULL").SingleAsync());
        }
        finally
        {
            await db.Database.CloseConnectionAsync();
            await db.Database.EnsureDeletedAsync();
        }
    }

    /// <summary>Applies the initial migration and executes a core procedure under a case-sensitive collation.</summary>
    /// <returns>A task representing the asynchronous operation.</returns>
    [Fact]
    public async Task InitialMigrationAndCoreProcedureWorkWithCaseSensitiveIdentifiers()
    {
        var databaseName = $"IdentityCaseSensitive_{Guid.NewGuid():N}";
        var connection = new SqlConnectionStringBuilder(fixture.ConnectionString) { InitialCatalog = "master" };
        await using var master = new SqlConnection(connection.ConnectionString);
        await master.OpenAsync();
        await using (var create = new SqlCommand($"CREATE DATABASE [{databaseName}] COLLATE Latin1_General_100_CS_AS_SC", master))
        {
            await create.ExecuteNonQueryAsync();
        }

        connection.InitialCatalog = databaseName;
        var options = new DbContextOptionsBuilder<IdentityDbContext>()
            .UseSqlServer(connection.ConnectionString, sql => sql.MigrationsHistoryTable(IdentityDbContext.MigrationsHistoryTable))
            .Options;
        await using var context = new IdentityDbContext(options);
        try
        {
            await context.Database.MigrateAsync();
            var names = await context.Database.SqlQueryRaw<string>("""
                SELECT name AS [Value] FROM sys.tables
                WHERE schema_id = SCHEMA_ID(N'dbo')
                ORDER BY name COLLATE Latin1_General_100_BIN2
                """).ToArrayAsync();
            Assert.Equal(ExpectedTables, names);
            await AssertSchemaObjectNames(context);

            var userId = Guid.NewGuid();
            var organizationId = Guid.NewGuid();
            var membershipId = Guid.NewGuid();
            await context.Database.ExecuteSqlInterpolatedAsync($"""
                EXEC dbo.usp_CreateUserAndOrganization
                    @UserId={userId}, @Email={"owner@example.invalid"},
                    @NormalizedEmail={"OWNER@EXAMPLE.INVALID"}, @OrganizationId={organizationId},
                    @OrganizationName={"Organization"}, @MembershipId={membershipId};
                """);
            Assert.True(await context.Users.AnyAsync(user => user.Id == userId));
            Assert.True(await context.Memberships.AnyAsync(membership => membership.Id == membershipId));
        }
        finally
        {
            await context.Database.EnsureDeletedAsync();
        }
    }

    /// <summary>Verifies the expected procedure, trigger, role, constraint, and naming inventories.</summary>
    /// <param name="context">The migrated database context to inspect.</param>
    /// <returns>A task that completes after all schema object names are verified.</returns>
    private static async Task AssertSchemaObjectNames(IdentityDbContext context)
    {
        (string Sql, string[] Expected)[] inventories =
        [
            ("SELECT name AS [Value] FROM sys.procedures WHERE schema_id = SCHEMA_ID(N'dbo')",
            [
                "usp_AcquireAuditHoldBarrier", "usp_AcquireDeletionRecoveryBarrier", "usp_AcquireDevelopmentDeletionHoldGuard", "usp_AddMembership", "usp_AssertDeletionRecoveryGeneration", "usp_AssertProviderDeletionResolutionAccess", "usp_ChangeMembershipRole", "usp_CheckImageAccess", "usp_CheckOrganizationImagePurge", "usp_CheckUserImagePurge", "usp_CleanupAudit", "usp_CompleteAccountDeletion", "usp_CompleteAccountDeletionChecked", "usp_CompleteImage", "usp_CompleteOrganizationImagePurge", "usp_CompleteUserImagePurge", "usp_CreateOrganization", "usp_CreateStandaloneUser", "usp_CreateUserAndMembership",
                "usp_CreateUserAndOrganization", "usp_DeleteArchivedOrganization", "usp_DeleteExpiredSsoTickets", "usp_GetAuditHealth", "usp_GetProviderCheckpointHealth", "usp_HasSlotUserImagePurge", "usp_ImageRecoverySlotExists", "usp_ListAccountDeletionRequests", "usp_ListImageRecoveryEvidence", "usp_ListOrganizationDeletionCandidates", "usp_ListOrganizationDeletionMarkers", "usp_ListOrganizationImagePurgeIntents", "usp_ListPendingImages", "usp_LockCore",
                "usp_PlaceAuditLegalHold", "usp_PlaceAuditLegalHoldCoordinated", "usp_PrepareAccountDeletion", "usp_PrepareAccountDeletionForUser", "usp_ReadPendingImage", "usp_ReconcileProviderReceipts", "usp_RecordProviderDeletionResolution", "usp_ReleaseAuditLegalHold", "usp_ReleaseAuditLegalHoldCoordinated", "usp_RemoveMembership", "usp_ReplayFailedInvitationDelivery",
                "usp_ReplayProviderLogs", "usp_ReserveOrganizationImagePurge", "usp_ReserveSharedRateLimit", "usp_RestoreOrganization", "usp_SetAuditRetentionPolicy", "usp_SetDeletionRecoveryGeneration", "usp_StageOrganizationImage", "usp_StageUserImage", "usp_TransferOwnership", "usp_UpdateCurrentUserDisplayName", "usp_UpdateOrganization",
                "usp_ValidateMemberRole", "usp_VerifyAccountDeletion", "usp_VerifyOrganizationDeletion"
            ]),
            ("SELECT name AS [Value] FROM sys.objects WHERE type = 'TR' AND schema_id = SCHEMA_ID(N'dbo')",
            ["TR_AccountDeletionRequests_IdentityLinks", "TR_AuditRecords_AppendOnly", "TR_OrganizationSsoConnections_ActiveId", "TR_OrganizationSsoConnections_ProtectIssuance", "TR_Organizations_AuditKey", "TR_Organizations_SharedSsoManagement", "TR_Permissions_Protect", "TR_RolePermissions_Protect", "TR_Roles_Protect", "TR_SsoConnections_ActiveId"]),
            ("SELECT name AS [Value] FROM sys.database_principals WHERE type = 'R' AND is_fixed_role = 0 AND principal_id > 4",
            ["AccountDeletionRecoveryRuntime", "AccountDeletionRuntime", "ApiRuntime", "AuditCleanupOperator", "AuditHoldOperator", "CoreRuntime", "DeletionRecoveryOperator", "ImageRecoveryEvidenceReader", "OrganizationDeletionRecoveryRuntime", "OrganizationDeletionRuntime", "ProviderLogRuntime", "WorkerRuntime"]),
            ("SELECT name AS [Value] FROM sys.table_types WHERE schema_id = SCHEMA_ID(N'dbo')",
            ["ProviderEventIds"]),
            ("SELECT name AS [Value] FROM sys.check_constraints WHERE schema_id = SCHEMA_ID(N'dbo')",
            [
                "CK_AuditLegalHolds_Release", "CK_AuditLegalHolds_Scope", "CK_AuditRecords_AfterJson", "CK_AuditRecords_BeforeJson", "CK_AuditRetentionPolicy_Range", "CK_AuditRetentionPolicy_Singleton", "CK_DeletionRecoveryState_Generation", "CK_DeletionRecoveryState_Singleton", "CK_ExternalIdentities_Issuer",
                "CK_ExternalIdentities_Subject", "CK_IdempotencyRecords_Key", "CK_IdempotencyRecords_Operation",
                "CK_IdempotencyRecords_PrincipalHash", "CK_IdempotencyRecords_RequestHash", "CK_IdempotencyRecords_ResponseJson",
                "CK_Invitations_Acceptance", "CK_Invitations_NormalizedEmail", "CK_Invitations_Role", "CK_Invitations_Status",
                "CK_Invitations_TokenHash", "CK_Memberships_RoleCode",
                "CK_OrganizationImageSlots_BlobContentSha256", "CK_OrganizationImageSlots_Pending", "CK_OrganizationSsoConnections_Status",
                "CK_OrganizationSsoTickets_Ciphertext", "CK_OrganizationSsoTickets_KeyVersion", "CK_OrganizationSsoTickets_Nonce", "CK_OrganizationSsoTickets_Tag",
                "CK_Organizations_Status", "CK_OutboxSecrets_Ciphertext", "CK_OutboxSecrets_DeliveryLease",
                "CK_OutboxSecrets_DeliveryStatus", "CK_OutboxSecrets_KeyVersion", "CK_OutboxSecrets_Nonce", "CK_OutboxSecrets_Tag",
                "CK_Permissions_Code", "CK_ProviderEventReceipts_EventId", "CK_ProviderEventReceipts_Issuer",
                "CK_ProviderIngestionCheckpoints_Issuer", "CK_ProviderIngestionCheckpoints_Url", "CK_Roles_Code", "CK_UserImageSlots_BlobContentSha256", "CK_UserImageSlots_Pending", "CK_Users_Status"
            ]),
            ("SELECT name AS [Value] FROM sys.default_constraints WHERE schema_id = SCHEMA_ID(N'dbo')",
            [
                "DF_AccountDeletionRequests_Completed", "DF_AuditRetentionPolicy_PolicyEverChanged", "DF_Invitations_Version", "DF_Memberships_Version", "DF_OrganizationDeletionMarkers_CompletedAt", "DF_OrganizationImageSlots_HasImage", "DF_OrganizationSsoConnections_Version", "DF_Organizations_InvariantRevision", "DF_Organizations_Version",
                "DF_OutboxSecrets_DeliveryAttempts", "DF_OutboxSecrets_DeliveryAvailableAt", "DF_OutboxSecrets_DeliveryStatus",
                "DF_ProviderIngestionCheckpoints_Version", "DF_SsoConnections_Version", "DF_UserImageSlots_HasImage", "DF_Users_InvariantRevision"
            ])
        ];

        foreach (var (sql, expected) in inventories)
        {
            var actual = await context.Database.SqlQueryRaw<string>(sql).ToArrayAsync();
            Assert.Equal(expected.Order(StringComparer.Ordinal), actual.Order(StringComparer.Ordinal));
        }

        var columns = await context.Database.SqlQueryRaw<string>("""
            SELECT t.name + N'.' + c.name AS [Value] FROM sys.columns c
            JOIN sys.tables t ON c.object_id = t.object_id
            WHERE t.schema_id = SCHEMA_ID(N'dbo') AND t.name <> N'__EFMigrationsHistory'
            """).ToArrayAsync();
        Assert.NotEmpty(columns);
        Assert.All(columns, name => Assert.Matches("^[A-Z][A-Za-z0-9]*\\.[A-Z][A-Za-z0-9]*$", name));

        var primaryKeys = await context.Database.SqlQueryRaw<string>("""
            SELECT k.name AS [Value] FROM sys.key_constraints k
            JOIN sys.tables t ON k.parent_object_id = t.object_id
            WHERE k.type = 'PK' AND t.schema_id = SCHEMA_ID(N'dbo') AND t.name <> N'__EFMigrationsHistory'
            """).ToArrayAsync();
        Assert.Equal(ExpectedTables.Where(name => name != "__EFMigrationsHistory").Select(name => $"PK_{name}").Order(StringComparer.Ordinal),
            primaryKeys.Order(StringComparer.Ordinal));

        var invalidNames = await context.Database.SqlQueryRaw<string>("""
            SELECT ObjectName AS [Value]
            FROM (
                SELECT k.name AS ObjectName, N'AK_' + t.name + N'_' AS ExpectedPrefix
                FROM sys.key_constraints k JOIN sys.tables t ON k.parent_object_id = t.object_id
                WHERE k.type = 'UQ' AND t.schema_id = SCHEMA_ID(N'dbo')
                UNION ALL
                SELECT f.name, N'FK_' + t.name + N'_' FROM sys.foreign_keys f
                JOIN sys.tables t ON f.parent_object_id = t.object_id WHERE t.schema_id = SCHEMA_ID(N'dbo')
                UNION ALL
                SELECT i.name, N'IX_' + t.name + N'_' FROM sys.indexes i
                JOIN sys.tables t ON i.object_id = t.object_id
                WHERE t.schema_id = SCHEMA_ID(N'dbo') AND i.name IS NOT NULL
                    AND i.is_primary_key = 0 AND i.is_unique_constraint = 0
                    AND t.name <> N'__EFMigrationsHistory'
            ) AS objects
            WHERE LEFT(ObjectName, LEN(ExpectedPrefix)) COLLATE Latin1_General_100_BIN2
                <> ExpectedPrefix COLLATE Latin1_General_100_BIN2
            """).ToArrayAsync();
        Assert.Empty(invalidNames);
    }

    /// <summary>Verifies that the initial migration can be reversed to the empty migration state.</summary>
    /// <returns>A task representing the asynchronous operation.</returns>
    [Fact]
    public async Task InitialMigrationCanBeReversed()
    {
        var connection = new SqlConnectionStringBuilder(fixture.ConnectionString)
        {
            InitialCatalog = $"IdentityMigrationRollback_{Guid.NewGuid():N}"
        };
        var options = new DbContextOptionsBuilder<IdentityDbContext>()
            .UseSqlServer(connection.ConnectionString, sql => sql.MigrationsHistoryTable(IdentityDbContext.MigrationsHistoryTable))
            .Options;
        await using var context = new IdentityDbContext(options);
        try
        {
            await context.GetService<IMigrator>().MigrateAsync("20261212075526_Initial");
            await context.GetService<IMigrator>().MigrateAsync("0");
            Assert.Empty(await context.Database.GetAppliedMigrationsAsync());
        }
        finally
        {
            await context.Database.EnsureDeletedAsync();
        }
    }

    /// <summary>Removes names from an existing database while preserving users and memberships.</summary>
    /// <returns>A task representing the asynchronous operation.</returns>
    [Fact]
    public async Task UserNameRemovalUpgradesExistingData()
    {
        var connection = new SqlConnectionStringBuilder(fixture.ConnectionString)
        {
            InitialCatalog = $"IdentityRemoveNames_{Guid.NewGuid():N}"
        };
        var options = new DbContextOptionsBuilder<IdentityDbContext>()
            .UseSqlServer(connection.ConnectionString, sql => sql.MigrationsHistoryTable(IdentityDbContext.MigrationsHistoryTable))
            .Options;
        await using var context = new IdentityDbContext(options);
        try
        {
            var migrator = context.GetService<IMigrator>();
            await migrator.MigrateAsync("20261215040000_OrganizationDeletionCandidates");
            var user = Guid.NewGuid();
            var organization = Guid.NewGuid();
            var membership = Guid.NewGuid();
            await context.Database.ExecuteSqlInterpolatedAsync($"""
                EXEC dbo.usp_CreateUserAndOrganization @UserId={user}, @DisplayName={"Personal name"}, @Email={"person@example.invalid"},
                    @NormalizedEmail={"PERSON@EXAMPLE.INVALID"}, @OrganizationId={organization},
                    @OrganizationName={"Organization"}, @MembershipId={membership};
                UPDATE dbo.Memberships SET TenantDisplayName = N'Alias' WHERE Id = {membership};
                """);

            await migrator.MigrateAsync("20261215101213_RemoveUserNames");
            Assert.Equal("person@example.invalid", await context.Users.Where(x => x.Id == user).Select(x => x.Email).SingleAsync());
            Assert.True(await context.Memberships.AnyAsync(x => x.Id == membership && x.UserId == user));
            Assert.Equal(0, await context.Database.SqlQueryRaw<int>("""
                SELECT COUNT(*) AS Value FROM sys.columns
                WHERE (object_id = OBJECT_ID(N'dbo.Users') AND name = N'DisplayName')
                   OR (object_id = OBJECT_ID(N'dbo.Memberships') AND name = N'TenantDisplayName')
                """).SingleAsync());
            await Assert.ThrowsAsync<NotSupportedException>(() => migrator.MigrateAsync("20261215040000_OrganizationDeletionCandidates"));
        }
        finally
        {
            await context.Database.EnsureDeletedAsync();
        }
    }

    /// <summary>Refuses duplicate email migration without merging accounts and allows redacted tombstones.</summary>
    /// <returns>A task representing the asynchronous operation.</returns>
    [Fact]
    public async Task EmailUniquenessMigrationRejectsDuplicatesAndExcludesRedactedUsers()
    {
        var connection = new SqlConnectionStringBuilder(fixture.ConnectionString)
        {
            InitialCatalog = $"IdentityUniqueEmails_{Guid.NewGuid():N}"
        };
        var options = new DbContextOptionsBuilder<IdentityDbContext>()
            .UseSqlServer(connection.ConnectionString, sql => sql.MigrationsHistoryTable(IdentityDbContext.MigrationsHistoryTable))
            .Options;
        await using var context = new IdentityDbContext(options);
        try
        {
            var migrator = context.GetService<IMigrator>();
            await migrator.MigrateAsync("20261215101213_RemoveUserNames");
            var first = Guid.NewGuid();
            var second = Guid.NewGuid();
            await context.Database.ExecuteSqlInterpolatedAsync($"""
                INSERT dbo.Users (Id, Status, Email, NormalizedEmail) VALUES
                    ({first}, N'active', N'person@example.invalid', N'PERSON@EXAMPLE.INVALID'),
                    ({second}, N'disabled', N'person@example.invalid', N'PERSON@EXAMPLE.INVALID');
                """);
            var duplicate = await Assert.ThrowsAsync<SqlException>(() => migrator.MigrateAsync());
            Assert.Equal(51111, duplicate.Number);
            Assert.Equal(2, await context.Users.CountAsync());

            await context.Database.ExecuteSqlInterpolatedAsync($"""
                UPDATE dbo.Users SET Email = N'', NormalizedEmail = N'' WHERE Id = {second};
                INSERT dbo.Users (Id, Status, Email, NormalizedEmail)
                    VALUES ({Guid.NewGuid()}, N'disabled', N'', N'');
                """);
            await migrator.MigrateAsync();
            var error = await Assert.ThrowsAsync<SqlException>(() => context.Database.ExecuteSqlInterpolatedAsync($"""
                INSERT dbo.Users (Id, Status, Email, NormalizedEmail)
                    VALUES ({Guid.NewGuid()}, N'active', N'person@example.invalid', N'PERSON@EXAMPLE.INVALID');
                """));
            Assert.Contains(error.Number, DuplicateKeyErrorNumbers);
            Assert.Equal(3, await context.Users.CountAsync());
        }
        finally
        {
            await context.Database.EnsureDeletedAsync();
        }
    }

    /// <summary>Verifies upgrade preserves existing data and downgrade refuses users without memberships.</summary>
    /// <returns>A task representing the asynchronous operation.</returns>
    [Fact]
    public async Task MembershipRemovalMigrationUpgradesAndSafelyDowngrades()
    {
        const string initialMigration = "20261212075526_Initial";
        var connection = new SqlConnectionStringBuilder(fixture.ConnectionString)
        {
            InitialCatalog = $"IdentityMembershipMigration_{Guid.NewGuid():N}"
        };
        var options = new DbContextOptionsBuilder<IdentityDbContext>()
            .UseSqlServer(connection.ConnectionString, sql => sql.MigrationsHistoryTable(IdentityDbContext.MigrationsHistoryTable))
            .Options;
        await using var context = new IdentityDbContext(options);
        try
        {
            var migrator = context.GetService<IMigrator>();
            await migrator.MigrateAsync(initialMigration);
            var ownerId = Guid.NewGuid();
            var userId = Guid.NewGuid();
            var organizationId = Guid.NewGuid();
            var membershipId = Guid.NewGuid();
            await context.Database.ExecuteSqlInterpolatedAsync($"""
                EXEC dbo.usp_CreateUserAndOrganization
                    @UserId={ownerId}, @DisplayName={"Owner"}, @Email={"owner@example.invalid"},
                    @NormalizedEmail={"OWNER@EXAMPLE.INVALID"}, @OrganizationId={organizationId},
                    @OrganizationName={"Organization"}, @MembershipId={Guid.NewGuid()};
                """);
            await context.Database.ExecuteSqlInterpolatedAsync($"""
                EXEC dbo.usp_CreateUserAndMembership
                    @UserId={userId}, @DisplayName={"Member"}, @Email={"member@example.invalid"},
                    @NormalizedEmail={"MEMBER@EXAMPLE.INVALID"}, @OrganizationId={organizationId},
                    @MembershipId={membershipId}, @RoleCode={"User"};
                """);

            var original = await Assert.ThrowsAsync<SqlException>(() => context.Database.ExecuteSqlInterpolatedAsync($"""
                EXEC dbo.usp_RemoveMembership @OrganizationId={organizationId}, @MembershipId={membershipId}, @ExpectedVersion={0L};
                """));
            Assert.Equal(51004, original.Number);

            await migrator.MigrateAsync("20261215040000_OrganizationDeletionCandidates");
            await context.Database.ExecuteSqlInterpolatedAsync($"""
                EXEC dbo.usp_RemoveMembership @OrganizationId={organizationId}, @MembershipId={membershipId}, @ExpectedVersion={0L};
                """);
            Assert.True(await context.Users.AnyAsync(user => user.Id == userId));
            Assert.False(await context.Memberships.AnyAsync(membership => membership.UserId == userId));

            var downgrade = await Assert.ThrowsAsync<SqlException>(() => migrator.MigrateAsync(initialMigration));
            Assert.Equal(51008, downgrade.Number);
            Assert.Equal(2, (await context.Database.GetAppliedMigrationsAsync()).Count());
            Assert.True(await context.Users.AnyAsync(user => user.Id == userId));

            var restoredMembershipId = Guid.NewGuid();
            await context.Database.ExecuteSqlInterpolatedAsync($"""
                EXEC dbo.usp_AddMembership @UserId={userId}, @OrganizationId={organizationId},
                    @MembershipId={restoredMembershipId}, @RoleCode={"User"};
                """);
            await migrator.MigrateAsync(initialMigration);
            var restored = await Assert.ThrowsAsync<SqlException>(() => context.Database.ExecuteSqlInterpolatedAsync($"""
                EXEC dbo.usp_RemoveMembership @OrganizationId={organizationId}, @MembershipId={restoredMembershipId}, @ExpectedVersion={0L};
                """));
            Assert.Equal(51004, restored.Number);
        }
        finally
        {
            await context.Database.EnsureDeletedAsync();
        }
    }

    /// <summary>Preserves unknown historical archive times across upgrade and restores the earlier procedures on downgrade.</summary>
    /// <returns>A task representing the asynchronous operation.</returns>
    [Fact]
    public async Task ArchiveTimeMigrationPreservesLegacyOrganizationsAndCanBeReversed()
    {
        const string previousMigration = "20261215022012_RestoreArchivedOrganizations";
        var connection = new SqlConnectionStringBuilder(fixture.ConnectionString)
        {
            InitialCatalog = $"IdentityArchiveTimeMigration_{Guid.NewGuid():N}"
        };
        var options = new DbContextOptionsBuilder<IdentityDbContext>()
            .UseSqlServer(connection.ConnectionString, sql => sql.MigrationsHistoryTable(IdentityDbContext.MigrationsHistoryTable))
            .Options;
        await using var context = new IdentityDbContext(options);
        try
        {
            var migrator = context.GetService<IMigrator>();
            await migrator.MigrateAsync(previousMigration);
            var ownerId = Guid.NewGuid();
            var organizationId = Guid.NewGuid();
            await context.Database.ExecuteSqlInterpolatedAsync($"""
                EXEC dbo.usp_CreateUserAndOrganization
                    @UserId={ownerId}, @DisplayName={"Owner"}, @Email={"owner@example.invalid"},
                    @NormalizedEmail={"OWNER@EXAMPLE.INVALID"}, @OrganizationId={organizationId},
                    @OrganizationName={"Organization"}, @MembershipId={Guid.NewGuid()};
                EXEC dbo.usp_UpdateOrganization @OrganizationId={organizationId}, @ExpectedVersion={0L}, @Name={null}, @Archive={true};
                """);
            await migrator.MigrateAsync("20261215040000_OrganizationDeletionCandidates");
            Assert.Null(await context.Organizations.Where(x => x.Id == organizationId).Select(x => x.ArchivedAt).SingleAsync());
            await context.Database.ExecuteSqlInterpolatedAsync($"""
                EXEC dbo.usp_RestoreOrganization @OrganizationId={organizationId}, @OwnerUserId={ownerId}, @ExpectedVersion={1L};
                EXEC dbo.usp_UpdateOrganization @OrganizationId={organizationId}, @ExpectedVersion={2L}, @Name={null}, @Archive={true};
                """);
            Assert.NotNull(await context.Organizations.Where(x => x.Id == organizationId).Select(x => x.ArchivedAt).SingleAsync());
            await migrator.MigrateAsync(previousMigration);
            await context.Database.ExecuteSqlInterpolatedAsync($"""
                EXEC dbo.usp_RestoreOrganization @OrganizationId={organizationId}, @OwnerUserId={ownerId}, @ExpectedVersion={3L};
                EXEC dbo.usp_UpdateOrganization @OrganizationId={organizationId}, @ExpectedVersion={4L}, @Name={null}, @Archive={true};
                """);
        }
        finally
        {
            await context.Database.EnsureDeletedAsync();
        }
    }

    /// <summary>Refuses to remove role codes referenced by memberships or invitations.</summary>
    /// <param name="membership">Whether to seed a legacy membership instead of an invitation.</param>
    /// <param name="status">The invitation status when testing an invitation reference.</param>
    /// <returns>A task representing the asynchronous operation.</returns>
    [Theory]
    [InlineData(true, "pending")]
    [InlineData(false, "pending")]
    [InlineData(false, "revoked")]
    public async Task RoleMigrationRejectsUnreviewedLegacyAssignments(bool membership, string status)
    {
        var connection = new SqlConnectionStringBuilder(fixture.ConnectionString)
        {
            InitialCatalog = $"IdentityRoleMigration_{Guid.NewGuid():N}"
        };
        var options = new DbContextOptionsBuilder<IdentityDbContext>()
            .UseSqlServer(connection.ConnectionString, sql => sql.MigrationsHistoryTable(IdentityDbContext.MigrationsHistoryTable))
            .Options;
        await using var db = new IdentityDbContext(options);
        try
        {
            var migrator = db.GetService<IMigrator>();
            await migrator.MigrateAsync("20261218010000_StandaloneAccountCreation");
            var owner = Guid.NewGuid();
            var organization = Guid.NewGuid();
            var ownerEmail = $"{owner:N}@example.invalid";
            await db.Database.ExecuteSqlInterpolatedAsync($"""
                EXEC dbo.usp_CreateUserAndOrganization @UserId={owner}, @Email={ownerEmail},
                    @NormalizedEmail={ownerEmail.ToUpperInvariant()}, @OrganizationId={organization},
                    @OrganizationName={"Test"}, @MembershipId={Guid.NewGuid()};
                """);
            if (membership)
            {
                var user = Guid.NewGuid();
                var email = $"{user:N}@example.invalid";
                await db.Database.ExecuteSqlInterpolatedAsync($"""
                    EXEC dbo.usp_CreateUserAndMembership @UserId={user}, @Email={email},
                        @NormalizedEmail={email.ToUpperInvariant()}, @OrganizationId={organization},
                        @MembershipId={Guid.NewGuid()}, @RoleCode={"User"};
                    """);
            }
            else
            {
                db.Invitations.Add(new Invitation
                {
                    Id = Guid.NewGuid(),
                    OrganizationId = organization,
                    Email = "invite@example.invalid",
                    NormalizedEmail = "INVITE@EXAMPLE.INVALID",
                    RoleCode = "User",
                    CreatedByUserId = owner,
                    Status = status,
                    ExpiresAt = DateTimeOffset.UtcNow.AddDays(1),
                    TokenHash = new byte[32]
                });
                await db.SaveChangesAsync();
            }

            var error = await Assert.ThrowsAsync<SqlException>(() => migrator.MigrateAsync());
            Assert.Equal(51220, error.Number);
            Assert.DoesNotContain("20261218022118_OrganizationRolesV2", await db.Database.GetAppliedMigrationsAsync());
            Assert.True(await db.RolePermissions.AnyAsync());
            Assert.Equal(0, await db.Database.SqlQueryRaw<int>("""
                SELECT CAST(is_disabled AS int) AS [Value] FROM sys.triggers WHERE name = N'TR_RolePermissions_Protect'
                """).SingleAsync());
        }
        finally
        {
            await db.Database.EnsureDeletedAsync();
        }
    }

    /// <summary>Restores the previous role catalog only when no Member references exist.</summary>
    /// <returns>A task representing the asynchronous operation.</returns>
    [Fact]
    public async Task RoleMigrationRollbackProtectsAssignmentsAndRestoresCatalog()
    {
        var connection = new SqlConnectionStringBuilder(fixture.ConnectionString)
        {
            InitialCatalog = $"IdentityRoleRollback_{Guid.NewGuid():N}"
        };
        var options = new DbContextOptionsBuilder<IdentityDbContext>()
            .UseSqlServer(connection.ConnectionString, sql => sql.MigrationsHistoryTable(IdentityDbContext.MigrationsHistoryTable))
            .Options;
        await using var db = new IdentityDbContext(options);
        try
        {
            var migrator = db.GetService<IMigrator>();
            await migrator.MigrateAsync("20261218093640_AddOrganizationDescriptions");
            var owner = Guid.NewGuid();
            var member = Guid.NewGuid();
            var organization = Guid.NewGuid();
            var membership = Guid.NewGuid();
            var ownerEmail = $"{owner:N}@example.invalid";
            var memberEmail = $"{member:N}@example.invalid";
            await db.Database.ExecuteSqlInterpolatedAsync($"""
                EXEC dbo.usp_CreateUserAndOrganization @UserId={owner}, @Email={ownerEmail},
                    @NormalizedEmail={ownerEmail.ToUpperInvariant()}, @OrganizationId={organization},
                    @OrganizationName={"Test"}, @MembershipId={Guid.NewGuid()}, @Description={"Protected description"};
                EXEC dbo.usp_CreateUserAndMembership @UserId={member}, @Email={memberEmail},
                    @NormalizedEmail={memberEmail.ToUpperInvariant()}, @OrganizationId={organization},
                    @MembershipId={membership}, @RoleCode={RoleCodes.Member};
                """);
            var descriptionError = await Assert.ThrowsAsync<SqlException>(() => migrator.MigrateAsync("20261218022118_OrganizationRolesV2"));
            Assert.Equal(51222, descriptionError.Number);
            await db.Database.ExecuteSqlInterpolatedAsync($"""
                EXEC dbo.usp_UpdateOrganization @OrganizationId={organization}, @ExpectedVersion={0L},
                    @Name={"Test"}, @Archive={false}, @Description={null}, @UpdateDescription={true};
                """);
            var error = await Assert.ThrowsAsync<SqlException>(() => migrator.MigrateAsync("20261218010000_StandaloneAccountCreation"));
            Assert.Equal(51221, error.Number);
            Assert.True(await db.Memberships.AnyAsync(x => x.Id == membership && x.RoleCode == RoleCodes.Member));
            await db.Database.ExecuteSqlInterpolatedAsync($"""
                EXEC dbo.usp_RemoveMembership @OrganizationId={organization}, @MembershipId={membership}, @ExpectedVersion={0L};
                """);
            await migrator.MigrateAsync("20261218010000_StandaloneAccountCreation");
            Assert.False(await db.Roles.AnyAsync(x => x.Code == RoleCodes.Member));
            Assert.True(await db.Roles.Where(x => x.Code == "User")
                .Join(db.RolePermissions, role => role.Id, grant => grant.RoleId, (_, grant) => grant).AnyAsync());
            Assert.Equal(0, await db.Database.SqlQueryRaw<int>("""
                SELECT COUNT(*) AS [Value] FROM sys.triggers
                WHERE name IN (N'TR_Roles_Protect', N'TR_RolePermissions_Protect') AND is_disabled = 1
                """).SingleAsync());
            await db.Database.ExecuteSqlInterpolatedAsync($"""
                EXEC dbo.usp_AddMembership @UserId={member}, @OrganizationId={organization},
                    @MembershipId={Guid.NewGuid()}, @RoleCode={"User"};
                """);
        }
        finally
        {
            await db.Database.EnsureDeletedAsync();
        }
    }

    /// <summary>Preserves Member invitation history by refusing an unsafe role-catalog rollback.</summary>
    /// <param name="status">The invitation's lifecycle status.</param>
    /// <returns>A task representing the asynchronous operation.</returns>
    [Theory]
    [InlineData("pending")]
    [InlineData("revoked")]
    public async Task RoleMigrationRollbackPreservesInvitationReferences(string status)
    {
        var connection = new SqlConnectionStringBuilder(fixture.ConnectionString)
        {
            InitialCatalog = $"IdentityRoleInvitationRollback_{Guid.NewGuid():N}"
        };
        var options = new DbContextOptionsBuilder<IdentityDbContext>()
            .UseSqlServer(connection.ConnectionString, sql => sql.MigrationsHistoryTable(IdentityDbContext.MigrationsHistoryTable))
            .Options;
        await using var db = new IdentityDbContext(options);
        try
        {
            var migrator = db.GetService<IMigrator>();
            await migrator.MigrateAsync("20261218093640_AddOrganizationDescriptions");
            var owner = Guid.NewGuid();
            var organization = Guid.NewGuid();
            var email = $"{owner:N}@example.invalid";
            await db.Database.ExecuteSqlInterpolatedAsync($"""
                EXEC dbo.usp_CreateUserAndOrganization @UserId={owner}, @Email={email},
                    @NormalizedEmail={email.ToUpperInvariant()}, @OrganizationId={organization},
                    @OrganizationName={"Test"}, @MembershipId={Guid.NewGuid()};
                """);
            var invitation = new Invitation
            {
                Id = Guid.NewGuid(),
                OrganizationId = organization,
                Email = "invite@example.invalid",
                NormalizedEmail = "INVITE@EXAMPLE.INVALID",
                RoleCode = RoleCodes.Member,
                CreatedByUserId = owner,
                Status = status,
                ExpiresAt = DateTimeOffset.UtcNow.AddDays(1),
                TokenHash = new byte[32]
            };
            db.Invitations.Add(invitation);
            await db.SaveChangesAsync();
            var error = await Assert.ThrowsAsync<SqlException>(() => migrator.MigrateAsync("20261218010000_StandaloneAccountCreation"));
            Assert.Equal(51221, error.Number);
            Assert.True(await db.Invitations.AnyAsync(x => x.Id == invitation.Id && x.RoleCode == RoleCodes.Member));
        }
        finally
        {
            await db.Database.EnsureDeletedAsync();
        }
    }

    /// <summary>Verifies migrated columns, fixed role seeds, permission seeds, and absence of model drift.</summary>
    /// <returns>A task representing the asynchronous operation.</returns>
    [Fact]
    public async Task MigrationCreatesExpectedColumnsAndSeedsFixedRoles()
    {
        await using var context = fixture.CreateContext();
        Assert.Empty(await context.Database.GetPendingMigrationsAsync());
        Assert.Equal(41, (await context.Database.GetAppliedMigrationsAsync()).Count());
        Assert.False(context.Database.HasPendingModelChanges());

        var expected = new Dictionary<string, string[]>(StringComparer.Ordinal)
        {
            ["Users"] = ["Id", "Status", "Email", "NormalizedEmail", "DisplayName", "InvariantRevision"],
            ["Organizations"] = ["Id", "Name", "Description", "Status", "ArchivedAt", "OwnerUserId", "Version", "InvariantRevision"],
            ["Memberships"] = ["Id", "OrganizationId", "UserId", "RoleCode", "IsActive", "Version"],
            ["Roles"] = ["Id", "Code"]
        };
        var actual = new Dictionary<string, List<string>>(StringComparer.Ordinal);
        var connection = context.Database.GetDbConnection();
        await connection.OpenAsync();
        await using var command = connection.CreateCommand();
        command.CommandText = "SELECT TABLE_NAME, COLUMN_NAME FROM INFORMATION_SCHEMA.COLUMNS WHERE TABLE_SCHEMA = 'dbo' AND TABLE_NAME IN ('Users', 'Organizations', 'Memberships', 'Roles')";
        await using (var reader = await command.ExecuteReaderAsync())
        {
            while (await reader.ReadAsync())
            {
                var table = reader.GetString(0);
                if (!actual.TryGetValue(table, out var columns))
                {
                    columns = [];
                    actual.Add(table, columns);
                }

                columns.Add(reader.GetString(1));
            }
        }

        Assert.Equal(expected.Keys.Order(StringComparer.Ordinal), actual.Keys.Order(StringComparer.Ordinal));
        foreach (var (table, columns) in expected)
        {
            Assert.Equal(columns.Order(StringComparer.Ordinal), actual[table].Order(StringComparer.Ordinal));
        }

        await connection.CloseAsync();
        var roles = await context.Set<Role>().AsNoTracking().ToListAsync();
        Assert.Equal(DefaultRolePermissions.Catalog.Keys.Order(StringComparer.Ordinal),
            roles.Select(role => role.Code).Order(StringComparer.Ordinal));
        foreach (var role in roles)
        {
            Assert.Equal(CatalogSeedId.Create("role", role.Code), role.Id);
        }
        var grants = await (from role in context.Roles
                            join grant in context.RolePermissions on role.Id equals grant.RoleId
                            join permission in context.Permissions on grant.PermissionId equals permission.Id
                            select new { Role = role.Code, Permission = permission.Code }).ToListAsync();
        Assert.Equal(DefaultRolePermissions.Catalog.Values.SelectMany(x => x).Distinct().Count(), await context.Permissions.CountAsync());
        foreach (var role in DefaultRolePermissions.Catalog)
            Assert.True(role.Value.SetEquals(grants.Where(x => x.Role == role.Key).Select(x => x.Permission)));
    }

    /// <summary>Rejects user status values that are not in canonical form.</summary>
    /// <param name="status">The noncanonical status value to insert.</param>
    /// <returns>A task representing the asynchronous operation.</returns>
    [Theory]
    [InlineData("active ")]
    [InlineData("ACTIVE")]
    [InlineData("unknown")]
    public async Task UserStatusConstraintRejectsNoncanonicalValues(string status)
    {
        await using var context = fixture.CreateContext();
        context.Add(new User
        {
            Id = Guid.NewGuid(),
            Status = status,
            Email = "test@example.invalid",
            NormalizedEmail = "TEST@EXAMPLE.INVALID"
        });

        var exception = await Assert.ThrowsAsync<DbUpdateException>(() => context.SaveChangesAsync());
        Assert.Equal(547, Assert.IsType<SqlException>(exception.InnerException).Number);
    }

    /// <summary>Rejects a role code containing a trailing space.</summary>
    /// <returns>A task representing the asynchronous operation.</returns>
    [Fact]
    public async Task RoleCodeConstraintRejectsTrailingSpace()
    {
        await using var context = fixture.CreateContext();
        context.Add(new Role { Id = Guid.NewGuid(), Code = "Unseeded " });
        var exception = await Assert.ThrowsAsync<DbUpdateException>(() => context.SaveChangesAsync());
        Assert.Equal(547, Assert.IsType<SqlException>(exception.InnerException).Number);
    }

    /// <summary>Rejects an organization whose owner user does not exist.</summary>
    /// <returns>A task representing the asynchronous operation.</returns>
    [Fact]
    public async Task OrganizationRequiresAnExistingOwnerUser()
    {
        await using var context = fixture.CreateContext();
        context.Add(new Organization { Id = Guid.NewGuid(), Name = "Example", Status = "active", OwnerUserId = Guid.NewGuid() });
        var exception = await Assert.ThrowsAsync<DbUpdateException>(() => context.SaveChangesAsync());
        Assert.Equal(547, Assert.IsType<SqlException>(exception.InnerException).Number);
    }

    /// <summary>Enforces known membership roles, unique organization-user pairs, and valid foreign keys.</summary>
    /// <returns>A task representing the asynchronous operation.</returns>
    [Fact]
    public async Task MembershipSchemaRequiresKnownRoleAndUniqueOrganizationUserPair()
    {
        var userId = Guid.NewGuid();
        var organizationId = Guid.NewGuid();
        await using (var context = fixture.CreateContext())
        {
            context.Add(new User
            {
                Id = userId,
                Status = "active",
                Email = "test@example.invalid",
                NormalizedEmail = "TEST@EXAMPLE.INVALID"
            });
            context.Add(new Organization { Id = organizationId, Name = "Example", Status = "active", OwnerUserId = userId });
            context.Add(new Membership { Id = Guid.NewGuid(), OrganizationId = organizationId, UserId = userId, RoleCode = RoleCodes.Owner, IsActive = true });
            await context.SaveChangesAsync();
        }

        await using (var context = fixture.CreateContext())
        {
            context.Add(new Membership { Id = Guid.NewGuid(), OrganizationId = organizationId, UserId = userId, RoleCode = RoleCodes.Member, IsActive = true });
            var exception = await Assert.ThrowsAsync<DbUpdateException>(() => context.SaveChangesAsync());
            Assert.Contains(Assert.IsType<SqlException>(exception.InnerException).Number, DuplicateKeyErrorNumbers);
        }

        var otherUserId = Guid.NewGuid();
        await using (var context = fixture.CreateContext())
        {
            context.Add(new User { Id = otherUserId, Status = "active", Email = "other@example.invalid", NormalizedEmail = "OTHER@EXAMPLE.INVALID" });
            await context.SaveChangesAsync();
        }

        foreach (var roleCode in new[] { "owner", "Owner " })
        {
            await using var context = fixture.CreateContext();
            context.Add(new Membership { Id = Guid.NewGuid(), OrganizationId = organizationId, UserId = otherUserId, RoleCode = roleCode, IsActive = true });
            var exception = await Assert.ThrowsAsync<DbUpdateException>(() => context.SaveChangesAsync());
            Assert.Equal(547, Assert.IsType<SqlException>(exception.InnerException).Number);
        }

        await using (var context = fixture.CreateContext())
        {
            context.Add(new Membership { Id = Guid.NewGuid(), OrganizationId = Guid.NewGuid(), UserId = otherUserId, RoleCode = RoleCodes.Member, IsActive = true });
            var exception = await Assert.ThrowsAsync<DbUpdateException>(() => context.SaveChangesAsync());
            Assert.Equal(547, Assert.IsType<SqlException>(exception.InnerException).Number);
        }
    }
}
