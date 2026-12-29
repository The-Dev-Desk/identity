CREATE ROLE [AccountDeletionRecoveryRuntime]
GO
CREATE ROLE [AccountDeletionRuntime]
GO
CREATE ROLE [ApiRuntime]
GO
CREATE ROLE [AuditCleanupOperator]
GO
CREATE ROLE [AuditHoldOperator]
GO
CREATE ROLE [CoreRuntime]
GO
CREATE ROLE [DeletionRecoveryOperator]
GO
CREATE ROLE [ImageRecoveryEvidenceReader]
GO
CREATE ROLE [OrganizationDeletionRecoveryRuntime]
GO
CREATE ROLE [OrganizationDeletionRuntime]
GO
CREATE ROLE [ProviderLogRuntime]
GO
CREATE ROLE [WorkerRuntime]
GO
CREATE TYPE [dbo].[ProviderEventIds] AS TABLE(
	[EventId] [nvarchar](256) COLLATE DATABASE_DEFAULT NOT NULL
)
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE FUNCTION dbo.ufn_IsAuditRetentionExpired
    (@OccurredAt datetimeoffset, @Unit nvarchar(6), @Amount int, @Now datetimeoffset)
RETURNS bit
AS
BEGIN
    IF @OccurredAt IS NULL OR @Now IS NULL OR @Unit IS NULL OR @Amount IS NULL
        OR NOT ((@Unit COLLATE Latin1_General_100_BIN2 = N'days' AND DATALENGTH(@Unit) = 8 AND @Amount BETWEEN 90 AND 2555)
            OR (@Unit COLLATE Latin1_General_100_BIN2 = N'months' AND DATALENGTH(@Unit) = 12 AND @Amount BETWEEN 4 AND 84))
        RETURN 0;
    DECLARE @utc datetimeoffset = SWITCHOFFSET(@OccurredAt, '+00:00');
    RETURN CASE WHEN CASE WHEN @Unit = N'days' THEN DATEADD(day, @Amount, @utc)
        ELSE DATEADD(month, @Amount, @utc) END <= @Now THEN 1 ELSE 0 END;
END
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE TABLE [dbo].[OrganizationImageSlots](
	[OrganizationId] [uniqueidentifier] NOT NULL,
	[HasImage] [bit] NOT NULL,
	[PendingOperationId] [uniqueidentifier] NULL,
	[PendingContent] [varbinary](max) NULL,
	[BlobVersionId] [nvarchar](256) COLLATE DATABASE_DEFAULT NULL,
	[BlobContentSha256] [varbinary](32) NULL,
 CONSTRAINT [PK_OrganizationImageSlots] PRIMARY KEY CLUSTERED 
(
	[OrganizationId] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY] TEXTIMAGE_ON [PRIMARY]

GO
DENY ALTER ON [dbo].[OrganizationImageSlots] TO [ImageRecoveryEvidenceReader] AS [dbo]
GO
DENY DELETE ON [dbo].[OrganizationImageSlots] TO [ImageRecoveryEvidenceReader] AS [dbo]
GO
DENY INSERT ON [dbo].[OrganizationImageSlots] TO [ImageRecoveryEvidenceReader] AS [dbo]
GO
DENY SELECT ON [dbo].[OrganizationImageSlots] TO [ImageRecoveryEvidenceReader] AS [dbo]
GO
DENY TAKE OWNERSHIP ON [dbo].[OrganizationImageSlots] TO [ImageRecoveryEvidenceReader] AS [dbo]
GO
DENY UPDATE ON [dbo].[OrganizationImageSlots] TO [ImageRecoveryEvidenceReader] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE TABLE [dbo].[OrganizationImagePurgeIntents](
	[OrganizationId] [uniqueidentifier] NOT NULL,
	[OperationId] [uniqueidentifier] NOT NULL,
 CONSTRAINT [PK_OrganizationImagePurgeIntents] PRIMARY KEY CLUSTERED 
(
	[OrganizationId] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY],
 CONSTRAINT [AK_OrganizationImagePurgeIntents_OperationId] UNIQUE NONCLUSTERED 
(
	[OperationId] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]

GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE TABLE [dbo].[AccountDeletionIdentityLinks](
	[OperationId] [uniqueidentifier] NOT NULL,
	[ExternalIdentityId] [uniqueidentifier] NOT NULL,
	[Issuer] [varbinary](513) NOT NULL,
	[Subject] [varbinary](513) NOT NULL,
 CONSTRAINT [PK_AccountDeletionIdentityLinks] PRIMARY KEY CLUSTERED 
(
	[OperationId] ASC,
	[ExternalIdentityId] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]

GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE TABLE [dbo].[OutboxSecrets](
	[MessageId] [uniqueidentifier] NOT NULL,
	[OrganizationId] [uniqueidentifier] NOT NULL,
	[InvitationId] [uniqueidentifier] NOT NULL,
	[KeyVersion] [nvarchar](64) COLLATE DATABASE_DEFAULT NOT NULL,
	[Nonce] [varbinary](12) NOT NULL,
	[Ciphertext] [varbinary](32) NOT NULL,
	[Tag] [varbinary](16) NOT NULL,
	[ExpiresAt] [datetimeoffset](7) NOT NULL,
	[DeliveryStatus] [nvarchar](16) COLLATE Latin1_General_100_BIN2 NOT NULL,
	[DeliveryAttempts] [int] NOT NULL,
	[DeliveryAvailableAt] [datetimeoffset](7) NOT NULL,
	[DeliveryLeaseOwner] [nvarchar](128) COLLATE Latin1_General_100_BIN2 NULL,
	[DeliveryLeaseUntil] [datetimeoffset](7) NULL,
	[DeliveryLastError] [nvarchar](64) COLLATE DATABASE_DEFAULT NULL,
 CONSTRAINT [PK_OutboxSecrets] PRIMARY KEY CLUSTERED 
(
	[MessageId] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]

GO
GRANT DELETE ON [dbo].[OutboxSecrets] TO [ApiRuntime] AS [dbo]
GO
GRANT INSERT ON [dbo].[OutboxSecrets] TO [ApiRuntime] AS [dbo]
GO
GRANT SELECT ON [dbo].[OutboxSecrets] TO [ApiRuntime] AS [dbo]
GO
GRANT DELETE ON [dbo].[OutboxSecrets] TO [WorkerRuntime] AS [dbo]
GO
GRANT SELECT ON [dbo].[OutboxSecrets] TO [WorkerRuntime] AS [dbo]
GO
GRANT UPDATE ON [dbo].[OutboxSecrets] ([DeliveryStatus]) TO [WorkerRuntime] AS [dbo]
GO
GRANT UPDATE ON [dbo].[OutboxSecrets] ([DeliveryAttempts]) TO [WorkerRuntime] AS [dbo]
GO
GRANT UPDATE ON [dbo].[OutboxSecrets] ([DeliveryAvailableAt]) TO [WorkerRuntime] AS [dbo]
GO
GRANT UPDATE ON [dbo].[OutboxSecrets] ([DeliveryLeaseOwner]) TO [WorkerRuntime] AS [dbo]
GO
GRANT UPDATE ON [dbo].[OutboxSecrets] ([DeliveryLeaseUntil]) TO [WorkerRuntime] AS [dbo]
GO
GRANT UPDATE ON [dbo].[OutboxSecrets] ([DeliveryLastError]) TO [WorkerRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE TABLE [dbo].[ProviderIngestionCheckpoints](
	[Issuer] [varbinary](513) NOT NULL,
	[NextUrl] [nvarchar](2048) COLLATE DATABASE_DEFAULT NOT NULL,
	[UpdatedAt] [datetimeoffset](7) NOT NULL,
	[Version] [bigint] NOT NULL,
 CONSTRAINT [PK_ProviderIngestionCheckpoints] PRIMARY KEY CLUSTERED 
(
	[Issuer] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]

GO
GRANT INSERT ON [dbo].[ProviderIngestionCheckpoints] TO [ProviderLogRuntime] AS [dbo]
GO
GRANT SELECT ON [dbo].[ProviderIngestionCheckpoints] TO [ProviderLogRuntime] AS [dbo]
GO
GRANT UPDATE ON [dbo].[ProviderIngestionCheckpoints] TO [ProviderLogRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE TABLE [dbo].[ProviderEventReceipts](
	[Issuer] [varbinary](513) NOT NULL,
	[EventId] [varbinary](257) NOT NULL,
	[ReceivedAt] [datetimeoffset](7) NOT NULL,
 CONSTRAINT [PK_ProviderEventReceipts] PRIMARY KEY CLUSTERED 
(
	[Issuer] ASC,
	[EventId] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]

GO
GRANT INSERT ON [dbo].[ProviderEventReceipts] TO [ProviderLogRuntime] AS [dbo]
GO
GRANT SELECT ON [dbo].[ProviderEventReceipts] TO [ProviderLogRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE TABLE [dbo].[Permissions](
	[Id] [uniqueidentifier] NOT NULL,
	[Code] [nvarchar](128) COLLATE Latin1_General_100_BIN2 NOT NULL,
 CONSTRAINT [PK_Permissions] PRIMARY KEY CLUSTERED 
(
	[Id] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]

GO
GRANT SELECT ON [dbo].[Permissions] TO [ApiRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE TABLE [dbo].[AuditOrganizations](
	[Id] [uniqueidentifier] NOT NULL,
 CONSTRAINT [PK_AuditOrganizations] PRIMARY KEY CLUSTERED 
(
	[Id] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]

GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE TABLE [dbo].[AuditLegalHolds](
	[Id] [uniqueidentifier] NOT NULL,
	[Scope] [nvarchar](12) COLLATE DATABASE_DEFAULT NOT NULL,
	[SubjectId] [uniqueidentifier] NULL,
	[PlacedAt] [datetimeoffset](7) NOT NULL,
	[ReleasedAt] [datetimeoffset](7) NULL,
 CONSTRAINT [PK_AuditLegalHolds] PRIMARY KEY CLUSTERED 
(
	[Id] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]

GO
DENY ALTER ON [dbo].[AuditLegalHolds] TO [AccountDeletionRecoveryRuntime] AS [dbo]
GO
DENY DELETE ON [dbo].[AuditLegalHolds] TO [AccountDeletionRecoveryRuntime] AS [dbo]
GO
DENY INSERT ON [dbo].[AuditLegalHolds] TO [AccountDeletionRecoveryRuntime] AS [dbo]
GO
DENY SELECT ON [dbo].[AuditLegalHolds] TO [AccountDeletionRecoveryRuntime] AS [dbo]
GO
DENY TAKE OWNERSHIP ON [dbo].[AuditLegalHolds] TO [AccountDeletionRecoveryRuntime] AS [dbo]
GO
DENY UPDATE ON [dbo].[AuditLegalHolds] TO [AccountDeletionRecoveryRuntime] AS [dbo]
GO
DENY ALTER ON [dbo].[AuditLegalHolds] TO [AccountDeletionRuntime] AS [dbo]
GO
DENY DELETE ON [dbo].[AuditLegalHolds] TO [AccountDeletionRuntime] AS [dbo]
GO
DENY INSERT ON [dbo].[AuditLegalHolds] TO [AccountDeletionRuntime] AS [dbo]
GO
DENY SELECT ON [dbo].[AuditLegalHolds] TO [AccountDeletionRuntime] AS [dbo]
GO
DENY TAKE OWNERSHIP ON [dbo].[AuditLegalHolds] TO [AccountDeletionRuntime] AS [dbo]
GO
DENY UPDATE ON [dbo].[AuditLegalHolds] TO [AccountDeletionRuntime] AS [dbo]
GO
DENY ALTER ON [dbo].[AuditLegalHolds] TO [AuditHoldOperator] AS [dbo]
GO
DENY DELETE ON [dbo].[AuditLegalHolds] TO [AuditHoldOperator] AS [dbo]
GO
DENY INSERT ON [dbo].[AuditLegalHolds] TO [AuditHoldOperator] AS [dbo]
GO
DENY SELECT ON [dbo].[AuditLegalHolds] TO [AuditHoldOperator] AS [dbo]
GO
DENY TAKE OWNERSHIP ON [dbo].[AuditLegalHolds] TO [AuditHoldOperator] AS [dbo]
GO
DENY UPDATE ON [dbo].[AuditLegalHolds] TO [AuditHoldOperator] AS [dbo]
GO
DENY ALTER ON [dbo].[AuditLegalHolds] TO [CoreRuntime] AS [dbo]
GO
DENY DELETE ON [dbo].[AuditLegalHolds] TO [CoreRuntime] AS [dbo]
GO
DENY INSERT ON [dbo].[AuditLegalHolds] TO [CoreRuntime] AS [dbo]
GO
DENY SELECT ON [dbo].[AuditLegalHolds] TO [CoreRuntime] AS [dbo]
GO
DENY TAKE OWNERSHIP ON [dbo].[AuditLegalHolds] TO [CoreRuntime] AS [dbo]
GO
DENY UPDATE ON [dbo].[AuditLegalHolds] TO [CoreRuntime] AS [dbo]
GO
DENY ALTER ON [dbo].[AuditLegalHolds] TO [OrganizationDeletionRecoveryRuntime] AS [dbo]
GO
DENY DELETE ON [dbo].[AuditLegalHolds] TO [OrganizationDeletionRecoveryRuntime] AS [dbo]
GO
DENY INSERT ON [dbo].[AuditLegalHolds] TO [OrganizationDeletionRecoveryRuntime] AS [dbo]
GO
DENY SELECT ON [dbo].[AuditLegalHolds] TO [OrganizationDeletionRecoveryRuntime] AS [dbo]
GO
DENY TAKE OWNERSHIP ON [dbo].[AuditLegalHolds] TO [OrganizationDeletionRecoveryRuntime] AS [dbo]
GO
DENY UPDATE ON [dbo].[AuditLegalHolds] TO [OrganizationDeletionRecoveryRuntime] AS [dbo]
GO
DENY ALTER ON [dbo].[AuditLegalHolds] TO [OrganizationDeletionRuntime] AS [dbo]
GO
DENY DELETE ON [dbo].[AuditLegalHolds] TO [OrganizationDeletionRuntime] AS [dbo]
GO
DENY INSERT ON [dbo].[AuditLegalHolds] TO [OrganizationDeletionRuntime] AS [dbo]
GO
DENY SELECT ON [dbo].[AuditLegalHolds] TO [OrganizationDeletionRuntime] AS [dbo]
GO
DENY TAKE OWNERSHIP ON [dbo].[AuditLegalHolds] TO [OrganizationDeletionRuntime] AS [dbo]
GO
DENY UPDATE ON [dbo].[AuditLegalHolds] TO [OrganizationDeletionRuntime] AS [dbo]
GO
DENY ALTER ON [dbo].[AuditLegalHolds] TO [ProviderLogRuntime] AS [dbo]
GO
DENY DELETE ON [dbo].[AuditLegalHolds] TO [ProviderLogRuntime] AS [dbo]
GO
DENY INSERT ON [dbo].[AuditLegalHolds] TO [ProviderLogRuntime] AS [dbo]
GO
DENY SELECT ON [dbo].[AuditLegalHolds] TO [ProviderLogRuntime] AS [dbo]
GO
DENY TAKE OWNERSHIP ON [dbo].[AuditLegalHolds] TO [ProviderLogRuntime] AS [dbo]
GO
DENY UPDATE ON [dbo].[AuditLegalHolds] TO [ProviderLogRuntime] AS [dbo]
GO
DENY ALTER ON [dbo].[AuditLegalHolds] TO [WorkerRuntime] AS [dbo]
GO
DENY DELETE ON [dbo].[AuditLegalHolds] TO [WorkerRuntime] AS [dbo]
GO
DENY INSERT ON [dbo].[AuditLegalHolds] TO [WorkerRuntime] AS [dbo]
GO
DENY SELECT ON [dbo].[AuditLegalHolds] TO [WorkerRuntime] AS [dbo]
GO
DENY TAKE OWNERSHIP ON [dbo].[AuditLegalHolds] TO [WorkerRuntime] AS [dbo]
GO
DENY UPDATE ON [dbo].[AuditLegalHolds] TO [WorkerRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE TABLE [dbo].[SharedRateLimitBuckets](
	[Policy] [tinyint] NOT NULL,
	[WindowId] [bigint] NOT NULL,
	[Kind] [tinyint] NOT NULL,
	[BucketHash] [binary](32) NOT NULL,
	[Hits] [int] NOT NULL,
	[KeyFingerprint] [binary](32) NULL,
	[AnonymousLimit] [int] NULL,
	[AuthenticatedLimit] [int] NULL,
	[GlobalLimit] [int] NULL,
 CONSTRAINT [PK_SharedRateLimitBuckets] PRIMARY KEY CLUSTERED 
(
	[Policy] ASC,
	[WindowId] ASC,
	[Kind] ASC,
	[BucketHash] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]

GO
DENY ALTER ON [dbo].[SharedRateLimitBuckets] TO [ApiRuntime] AS [dbo]
GO
DENY DELETE ON [dbo].[SharedRateLimitBuckets] TO [ApiRuntime] AS [dbo]
GO
DENY INSERT ON [dbo].[SharedRateLimitBuckets] TO [ApiRuntime] AS [dbo]
GO
DENY SELECT ON [dbo].[SharedRateLimitBuckets] TO [ApiRuntime] AS [dbo]
GO
DENY UPDATE ON [dbo].[SharedRateLimitBuckets] TO [ApiRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE TABLE [dbo].[Roles](
	[Id] [uniqueidentifier] NOT NULL,
	[Code] [nvarchar](64) COLLATE Latin1_General_100_BIN2 NOT NULL,
 CONSTRAINT [PK_Roles] PRIMARY KEY CLUSTERED 
(
	[Id] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY],
 CONSTRAINT [AK_Roles_Code] UNIQUE NONCLUSTERED 
(
	[Code] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]

GO
DENY ALTER ON [dbo].[Roles] TO [CoreRuntime] AS [dbo]
GO
DENY DELETE ON [dbo].[Roles] TO [CoreRuntime] AS [dbo]
GO
DENY INSERT ON [dbo].[Roles] TO [CoreRuntime] AS [dbo]
GO
DENY TAKE OWNERSHIP ON [dbo].[Roles] TO [CoreRuntime] AS [dbo]
GO
DENY UPDATE ON [dbo].[Roles] TO [CoreRuntime] AS [dbo]
GO
GRANT SELECT ON [dbo].[Roles] TO [CoreRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE TABLE [dbo].[OrganizationSsoTickets](
	[Id] [uniqueidentifier] NOT NULL,
	[OrganizationId] [uniqueidentifier] NOT NULL,
	[ActorUserId] [uniqueidentifier] NOT NULL,
	[ProfileId] [nvarchar](128) COLLATE Latin1_General_100_BIN2 NOT NULL,
	[KeyVersion] [nvarchar](64) COLLATE DATABASE_DEFAULT NOT NULL,
	[Nonce] [varbinary](12) NOT NULL,
	[Ciphertext] [varbinary](2048) NOT NULL,
	[Tag] [varbinary](16) NOT NULL,
	[CreatedAt] [datetimeoffset](7) NOT NULL,
	[RevocationRequestedAt] [datetimeoffset](7) NULL,
	[LastRevocationAttemptAt] [datetimeoffset](7) NULL,
	[RevocationRequiredAt] [datetimeoffset](7) NULL,
 CONSTRAINT [PK_OrganizationSsoTickets] PRIMARY KEY CLUSTERED 
(
	[Id] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]

GO
GRANT INSERT ON [dbo].[OrganizationSsoTickets] TO [ApiRuntime] AS [dbo]
GO
GRANT SELECT ON [dbo].[OrganizationSsoTickets] TO [ApiRuntime] AS [dbo]
GO
GRANT UPDATE ON [dbo].[OrganizationSsoTickets] ([RevocationRequestedAt]) TO [ApiRuntime] AS [dbo]
GO
GRANT UPDATE ON [dbo].[OrganizationSsoTickets] ([LastRevocationAttemptAt]) TO [ApiRuntime] AS [dbo]
GO
GRANT UPDATE ON [dbo].[OrganizationSsoTickets] ([RevocationRequiredAt]) TO [ApiRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE TABLE [dbo].[DeletionRecoveryState](
	[Id] [tinyint] NOT NULL,
	[Generation] [bigint] NOT NULL,
 CONSTRAINT [PK_DeletionRecoveryState] PRIMARY KEY CLUSTERED 
(
	[Id] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]

GO
DENY ALTER ON [dbo].[DeletionRecoveryState] TO [AccountDeletionRecoveryRuntime] AS [dbo]
GO
DENY DELETE ON [dbo].[DeletionRecoveryState] TO [AccountDeletionRecoveryRuntime] AS [dbo]
GO
DENY INSERT ON [dbo].[DeletionRecoveryState] TO [AccountDeletionRecoveryRuntime] AS [dbo]
GO
DENY SELECT ON [dbo].[DeletionRecoveryState] TO [AccountDeletionRecoveryRuntime] AS [dbo]
GO
DENY TAKE OWNERSHIP ON [dbo].[DeletionRecoveryState] TO [AccountDeletionRecoveryRuntime] AS [dbo]
GO
DENY UPDATE ON [dbo].[DeletionRecoveryState] TO [AccountDeletionRecoveryRuntime] AS [dbo]
GO
DENY ALTER ON [dbo].[DeletionRecoveryState] TO [AccountDeletionRuntime] AS [dbo]
GO
DENY DELETE ON [dbo].[DeletionRecoveryState] TO [AccountDeletionRuntime] AS [dbo]
GO
DENY INSERT ON [dbo].[DeletionRecoveryState] TO [AccountDeletionRuntime] AS [dbo]
GO
DENY SELECT ON [dbo].[DeletionRecoveryState] TO [AccountDeletionRuntime] AS [dbo]
GO
DENY TAKE OWNERSHIP ON [dbo].[DeletionRecoveryState] TO [AccountDeletionRuntime] AS [dbo]
GO
DENY UPDATE ON [dbo].[DeletionRecoveryState] TO [AccountDeletionRuntime] AS [dbo]
GO
DENY ALTER ON [dbo].[DeletionRecoveryState] TO [CoreRuntime] AS [dbo]
GO
DENY DELETE ON [dbo].[DeletionRecoveryState] TO [CoreRuntime] AS [dbo]
GO
DENY INSERT ON [dbo].[DeletionRecoveryState] TO [CoreRuntime] AS [dbo]
GO
DENY SELECT ON [dbo].[DeletionRecoveryState] TO [CoreRuntime] AS [dbo]
GO
DENY TAKE OWNERSHIP ON [dbo].[DeletionRecoveryState] TO [CoreRuntime] AS [dbo]
GO
DENY UPDATE ON [dbo].[DeletionRecoveryState] TO [CoreRuntime] AS [dbo]
GO
DENY ALTER ON [dbo].[DeletionRecoveryState] TO [DeletionRecoveryOperator] AS [dbo]
GO
DENY DELETE ON [dbo].[DeletionRecoveryState] TO [DeletionRecoveryOperator] AS [dbo]
GO
DENY INSERT ON [dbo].[DeletionRecoveryState] TO [DeletionRecoveryOperator] AS [dbo]
GO
DENY SELECT ON [dbo].[DeletionRecoveryState] TO [DeletionRecoveryOperator] AS [dbo]
GO
DENY TAKE OWNERSHIP ON [dbo].[DeletionRecoveryState] TO [DeletionRecoveryOperator] AS [dbo]
GO
DENY UPDATE ON [dbo].[DeletionRecoveryState] TO [DeletionRecoveryOperator] AS [dbo]
GO
DENY ALTER ON [dbo].[DeletionRecoveryState] TO [OrganizationDeletionRecoveryRuntime] AS [dbo]
GO
DENY DELETE ON [dbo].[DeletionRecoveryState] TO [OrganizationDeletionRecoveryRuntime] AS [dbo]
GO
DENY INSERT ON [dbo].[DeletionRecoveryState] TO [OrganizationDeletionRecoveryRuntime] AS [dbo]
GO
DENY SELECT ON [dbo].[DeletionRecoveryState] TO [OrganizationDeletionRecoveryRuntime] AS [dbo]
GO
DENY TAKE OWNERSHIP ON [dbo].[DeletionRecoveryState] TO [OrganizationDeletionRecoveryRuntime] AS [dbo]
GO
DENY UPDATE ON [dbo].[DeletionRecoveryState] TO [OrganizationDeletionRecoveryRuntime] AS [dbo]
GO
DENY ALTER ON [dbo].[DeletionRecoveryState] TO [OrganizationDeletionRuntime] AS [dbo]
GO
DENY DELETE ON [dbo].[DeletionRecoveryState] TO [OrganizationDeletionRuntime] AS [dbo]
GO
DENY INSERT ON [dbo].[DeletionRecoveryState] TO [OrganizationDeletionRuntime] AS [dbo]
GO
DENY SELECT ON [dbo].[DeletionRecoveryState] TO [OrganizationDeletionRuntime] AS [dbo]
GO
DENY TAKE OWNERSHIP ON [dbo].[DeletionRecoveryState] TO [OrganizationDeletionRuntime] AS [dbo]
GO
DENY UPDATE ON [dbo].[DeletionRecoveryState] TO [OrganizationDeletionRuntime] AS [dbo]
GO
DENY ALTER ON [dbo].[DeletionRecoveryState] TO [ProviderLogRuntime] AS [dbo]
GO
DENY DELETE ON [dbo].[DeletionRecoveryState] TO [ProviderLogRuntime] AS [dbo]
GO
DENY INSERT ON [dbo].[DeletionRecoveryState] TO [ProviderLogRuntime] AS [dbo]
GO
DENY SELECT ON [dbo].[DeletionRecoveryState] TO [ProviderLogRuntime] AS [dbo]
GO
DENY TAKE OWNERSHIP ON [dbo].[DeletionRecoveryState] TO [ProviderLogRuntime] AS [dbo]
GO
DENY UPDATE ON [dbo].[DeletionRecoveryState] TO [ProviderLogRuntime] AS [dbo]
GO
DENY ALTER ON [dbo].[DeletionRecoveryState] TO [WorkerRuntime] AS [dbo]
GO
DENY DELETE ON [dbo].[DeletionRecoveryState] TO [WorkerRuntime] AS [dbo]
GO
DENY INSERT ON [dbo].[DeletionRecoveryState] TO [WorkerRuntime] AS [dbo]
GO
DENY SELECT ON [dbo].[DeletionRecoveryState] TO [WorkerRuntime] AS [dbo]
GO
DENY TAKE OWNERSHIP ON [dbo].[DeletionRecoveryState] TO [WorkerRuntime] AS [dbo]
GO
DENY UPDATE ON [dbo].[DeletionRecoveryState] TO [WorkerRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE TABLE [dbo].[AuditRetentionPolicy](
	[Id] [int] NOT NULL,
	[Unit] [nvarchar](6) COLLATE DATABASE_DEFAULT NOT NULL,
	[Amount] [int] NOT NULL,
	[PolicyEverChanged] [bit] NOT NULL,
 CONSTRAINT [PK_AuditRetentionPolicy] PRIMARY KEY CLUSTERED 
(
	[Id] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]

GO
DENY ALTER ON [dbo].[AuditRetentionPolicy] TO [AccountDeletionRecoveryRuntime] AS [dbo]
GO
DENY DELETE ON [dbo].[AuditRetentionPolicy] TO [AccountDeletionRecoveryRuntime] AS [dbo]
GO
DENY INSERT ON [dbo].[AuditRetentionPolicy] TO [AccountDeletionRecoveryRuntime] AS [dbo]
GO
DENY SELECT ON [dbo].[AuditRetentionPolicy] TO [AccountDeletionRecoveryRuntime] AS [dbo]
GO
DENY TAKE OWNERSHIP ON [dbo].[AuditRetentionPolicy] TO [AccountDeletionRecoveryRuntime] AS [dbo]
GO
DENY UPDATE ON [dbo].[AuditRetentionPolicy] TO [AccountDeletionRecoveryRuntime] AS [dbo]
GO
DENY ALTER ON [dbo].[AuditRetentionPolicy] TO [AccountDeletionRuntime] AS [dbo]
GO
DENY DELETE ON [dbo].[AuditRetentionPolicy] TO [AccountDeletionRuntime] AS [dbo]
GO
DENY INSERT ON [dbo].[AuditRetentionPolicy] TO [AccountDeletionRuntime] AS [dbo]
GO
DENY SELECT ON [dbo].[AuditRetentionPolicy] TO [AccountDeletionRuntime] AS [dbo]
GO
DENY TAKE OWNERSHIP ON [dbo].[AuditRetentionPolicy] TO [AccountDeletionRuntime] AS [dbo]
GO
DENY UPDATE ON [dbo].[AuditRetentionPolicy] TO [AccountDeletionRuntime] AS [dbo]
GO
DENY ALTER ON [dbo].[AuditRetentionPolicy] TO [CoreRuntime] AS [dbo]
GO
DENY DELETE ON [dbo].[AuditRetentionPolicy] TO [CoreRuntime] AS [dbo]
GO
DENY INSERT ON [dbo].[AuditRetentionPolicy] TO [CoreRuntime] AS [dbo]
GO
DENY SELECT ON [dbo].[AuditRetentionPolicy] TO [CoreRuntime] AS [dbo]
GO
DENY TAKE OWNERSHIP ON [dbo].[AuditRetentionPolicy] TO [CoreRuntime] AS [dbo]
GO
DENY UPDATE ON [dbo].[AuditRetentionPolicy] TO [CoreRuntime] AS [dbo]
GO
DENY ALTER ON [dbo].[AuditRetentionPolicy] TO [OrganizationDeletionRecoveryRuntime] AS [dbo]
GO
DENY DELETE ON [dbo].[AuditRetentionPolicy] TO [OrganizationDeletionRecoveryRuntime] AS [dbo]
GO
DENY INSERT ON [dbo].[AuditRetentionPolicy] TO [OrganizationDeletionRecoveryRuntime] AS [dbo]
GO
DENY SELECT ON [dbo].[AuditRetentionPolicy] TO [OrganizationDeletionRecoveryRuntime] AS [dbo]
GO
DENY TAKE OWNERSHIP ON [dbo].[AuditRetentionPolicy] TO [OrganizationDeletionRecoveryRuntime] AS [dbo]
GO
DENY UPDATE ON [dbo].[AuditRetentionPolicy] TO [OrganizationDeletionRecoveryRuntime] AS [dbo]
GO
DENY ALTER ON [dbo].[AuditRetentionPolicy] TO [OrganizationDeletionRuntime] AS [dbo]
GO
DENY DELETE ON [dbo].[AuditRetentionPolicy] TO [OrganizationDeletionRuntime] AS [dbo]
GO
DENY INSERT ON [dbo].[AuditRetentionPolicy] TO [OrganizationDeletionRuntime] AS [dbo]
GO
DENY SELECT ON [dbo].[AuditRetentionPolicy] TO [OrganizationDeletionRuntime] AS [dbo]
GO
DENY TAKE OWNERSHIP ON [dbo].[AuditRetentionPolicy] TO [OrganizationDeletionRuntime] AS [dbo]
GO
DENY UPDATE ON [dbo].[AuditRetentionPolicy] TO [OrganizationDeletionRuntime] AS [dbo]
GO
DENY ALTER ON [dbo].[AuditRetentionPolicy] TO [ProviderLogRuntime] AS [dbo]
GO
DENY DELETE ON [dbo].[AuditRetentionPolicy] TO [ProviderLogRuntime] AS [dbo]
GO
DENY INSERT ON [dbo].[AuditRetentionPolicy] TO [ProviderLogRuntime] AS [dbo]
GO
DENY SELECT ON [dbo].[AuditRetentionPolicy] TO [ProviderLogRuntime] AS [dbo]
GO
DENY TAKE OWNERSHIP ON [dbo].[AuditRetentionPolicy] TO [ProviderLogRuntime] AS [dbo]
GO
DENY UPDATE ON [dbo].[AuditRetentionPolicy] TO [ProviderLogRuntime] AS [dbo]
GO
DENY ALTER ON [dbo].[AuditRetentionPolicy] TO [WorkerRuntime] AS [dbo]
GO
DENY DELETE ON [dbo].[AuditRetentionPolicy] TO [WorkerRuntime] AS [dbo]
GO
DENY INSERT ON [dbo].[AuditRetentionPolicy] TO [WorkerRuntime] AS [dbo]
GO
DENY SELECT ON [dbo].[AuditRetentionPolicy] TO [WorkerRuntime] AS [dbo]
GO
DENY TAKE OWNERSHIP ON [dbo].[AuditRetentionPolicy] TO [WorkerRuntime] AS [dbo]
GO
DENY UPDATE ON [dbo].[AuditRetentionPolicy] TO [WorkerRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE TABLE [dbo].[SsoConnections](
	[Id] [uniqueidentifier] NOT NULL,
	[ConnectionName] [nvarchar](128) COLLATE Latin1_General_100_BIN2 NOT NULL,
	[ConnectionId] [nvarchar](128) COLLATE Latin1_General_100_BIN2 NULL,
	[Version] [bigint] NOT NULL,
	[IssuanceOperationId] [uniqueidentifier] NULL,
 CONSTRAINT [PK_SsoConnections] PRIMARY KEY CLUSTERED 
(
	[Id] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]

GO
GRANT INSERT ON [dbo].[SsoConnections] TO [ApiRuntime] AS [dbo]
GO
GRANT SELECT ON [dbo].[SsoConnections] TO [ApiRuntime] AS [dbo]
GO
GRANT UPDATE ON [dbo].[SsoConnections] TO [ApiRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE TABLE [dbo].[OrganizationSsoConnections](
	[OrganizationId] [uniqueidentifier] NOT NULL,
	[Status] [nvarchar](16) COLLATE Latin1_General_100_BIN2 NOT NULL,
	[Version] [bigint] NOT NULL,
	[SsoConnectionId] [uniqueidentifier] NOT NULL,
	[CanManageConnection] [bit] NOT NULL,
 CONSTRAINT [PK_OrganizationSsoConnections] PRIMARY KEY CLUSTERED 
(
	[OrganizationId] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]

GO
GRANT INSERT ON [dbo].[OrganizationSsoConnections] TO [ApiRuntime] AS [dbo]
GO
GRANT SELECT ON [dbo].[OrganizationSsoConnections] TO [ApiRuntime] AS [dbo]
GO
GRANT UPDATE ON [dbo].[OrganizationSsoConnections] TO [ApiRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE TABLE [dbo].[IdempotencyRecords](
	[Id] [uniqueidentifier] NOT NULL,
	[PrincipalHash] [varbinary](32) NOT NULL,
	[Operation] [varbinary](129) NOT NULL,
	[Key] [varbinary](129) NOT NULL,
	[RequestHash] [varbinary](32) NOT NULL,
	[ResponseJson] [nvarchar](max) COLLATE DATABASE_DEFAULT NOT NULL,
	[ExpiresAt] [datetimeoffset](7) NOT NULL,
 CONSTRAINT [PK_IdempotencyRecords] PRIMARY KEY CLUSTERED 
(
	[Id] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY] TEXTIMAGE_ON [PRIMARY]

GO
GRANT INSERT ON [dbo].[IdempotencyRecords] TO [ApiRuntime] AS [dbo]
GO
GRANT SELECT ON [dbo].[IdempotencyRecords] TO [ApiRuntime] AS [dbo]
GO
GRANT DELETE ON [dbo].[IdempotencyRecords] TO [WorkerRuntime] AS [dbo]
GO
GRANT SELECT ON [dbo].[IdempotencyRecords] TO [WorkerRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE TABLE [dbo].[Organizations](
	[Id] [uniqueidentifier] NOT NULL,
	[Name] [nvarchar](200) COLLATE DATABASE_DEFAULT NOT NULL,
	[Status] [nvarchar](16) COLLATE Latin1_General_100_BIN2 NOT NULL,
	[OwnerUserId] [uniqueidentifier] NOT NULL,
	[Version] [bigint] NOT NULL,
	[InvariantRevision] [bigint] NOT NULL,
	[ArchivedAt] [datetimeoffset](7) NULL,
	[Description] [nvarchar](1000) COLLATE DATABASE_DEFAULT NULL,
 CONSTRAINT [PK_Organizations] PRIMARY KEY CLUSTERED 
(
	[Id] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]

GO
DENY ALTER ON [dbo].[Organizations] TO [CoreRuntime] AS [dbo]
GO
DENY DELETE ON [dbo].[Organizations] TO [CoreRuntime] AS [dbo]
GO
DENY INSERT ON [dbo].[Organizations] TO [CoreRuntime] AS [dbo]
GO
DENY TAKE OWNERSHIP ON [dbo].[Organizations] TO [CoreRuntime] AS [dbo]
GO
DENY UPDATE ON [dbo].[Organizations] TO [CoreRuntime] AS [dbo]
GO
GRANT SELECT ON [dbo].[Organizations] TO [CoreRuntime] AS [dbo]
GO
GRANT SELECT ON [dbo].[Organizations] TO [WorkerRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE TABLE [dbo].[Memberships](
	[Id] [uniqueidentifier] NOT NULL,
	[OrganizationId] [uniqueidentifier] NOT NULL,
	[UserId] [uniqueidentifier] NOT NULL,
	[RoleCode] [nvarchar](64) COLLATE Latin1_General_100_BIN2 NOT NULL,
	[IsActive] [bit] NOT NULL,
	[Version] [bigint] NOT NULL,
 CONSTRAINT [PK_Memberships] PRIMARY KEY CLUSTERED 
(
	[Id] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]

GO
DENY ALTER ON [dbo].[Memberships] TO [CoreRuntime] AS [dbo]
GO
DENY DELETE ON [dbo].[Memberships] TO [CoreRuntime] AS [dbo]
GO
DENY INSERT ON [dbo].[Memberships] TO [CoreRuntime] AS [dbo]
GO
DENY TAKE OWNERSHIP ON [dbo].[Memberships] TO [CoreRuntime] AS [dbo]
GO
DENY UPDATE ON [dbo].[Memberships] TO [CoreRuntime] AS [dbo]
GO
GRANT SELECT ON [dbo].[Memberships] TO [CoreRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE TABLE [dbo].[Invitations](
	[Id] [uniqueidentifier] NOT NULL,
	[OrganizationId] [uniqueidentifier] NOT NULL,
	[Email] [nvarchar](320) COLLATE DATABASE_DEFAULT NOT NULL,
	[NormalizedEmail] [varbinary](1281) NOT NULL,
	[RoleCode] [nvarchar](64) COLLATE Latin1_General_100_BIN2 NOT NULL,
	[CreatedByUserId] [uniqueidentifier] NOT NULL,
	[TokenHash] [varbinary](32) NOT NULL,
	[Status] [nvarchar](16) COLLATE Latin1_General_100_BIN2 NOT NULL,
	[ExpiresAt] [datetimeoffset](7) NOT NULL,
	[AcceptedByUserId] [uniqueidentifier] NULL,
	[Version] [bigint] NOT NULL,
 CONSTRAINT [PK_Invitations] PRIMARY KEY CLUSTERED 
(
	[Id] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY],
 CONSTRAINT [AK_Invitations_OrganizationId_Id] UNIQUE NONCLUSTERED 
(
	[OrganizationId] ASC,
	[Id] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]

GO
GRANT INSERT ON [dbo].[Invitations] TO [ApiRuntime] AS [dbo]
GO
GRANT SELECT ON [dbo].[Invitations] TO [ApiRuntime] AS [dbo]
GO
GRANT UPDATE ON [dbo].[Invitations] TO [ApiRuntime] AS [dbo]
GO
GRANT SELECT ON [dbo].[Invitations] TO [WorkerRuntime] AS [dbo]
GO
GRANT UPDATE ON [dbo].[Invitations] ([Status]) TO [WorkerRuntime] AS [dbo]
GO
GRANT UPDATE ON [dbo].[Invitations] ([Version]) TO [WorkerRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE TABLE [dbo].[Users](
	[Id] [uniqueidentifier] NOT NULL,
	[Status] [nvarchar](16) COLLATE Latin1_General_100_BIN2 NOT NULL,
	[Email] [nvarchar](320) COLLATE DATABASE_DEFAULT NOT NULL,
	[NormalizedEmail] [nvarchar](320) COLLATE Latin1_General_100_BIN2 NOT NULL,
	[InvariantRevision] [bigint] NOT NULL,
	[DisplayName] [nvarchar](320) COLLATE DATABASE_DEFAULT NULL,
 CONSTRAINT [PK_Users] PRIMARY KEY CLUSTERED 
(
	[Id] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]

GO
DENY ALTER ON [dbo].[Users] TO [CoreRuntime] AS [dbo]
GO
DENY DELETE ON [dbo].[Users] TO [CoreRuntime] AS [dbo]
GO
DENY INSERT ON [dbo].[Users] TO [CoreRuntime] AS [dbo]
GO
DENY TAKE OWNERSHIP ON [dbo].[Users] TO [CoreRuntime] AS [dbo]
GO
DENY UPDATE ON [dbo].[Users] TO [CoreRuntime] AS [dbo]
GO
GRANT SELECT ON [dbo].[Users] TO [CoreRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE TABLE [dbo].[UserImageSlots](
	[UserId] [uniqueidentifier] NOT NULL,
	[HasImage] [bit] NOT NULL,
	[PendingOperationId] [uniqueidentifier] NULL,
	[PendingContent] [varbinary](max) NULL,
	[BlobVersionId] [nvarchar](256) COLLATE DATABASE_DEFAULT NULL,
	[BlobContentSha256] [varbinary](32) NULL,
 CONSTRAINT [PK_UserImageSlots] PRIMARY KEY CLUSTERED 
(
	[UserId] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY] TEXTIMAGE_ON [PRIMARY]

GO
DENY ALTER ON [dbo].[UserImageSlots] TO [ImageRecoveryEvidenceReader] AS [dbo]
GO
DENY DELETE ON [dbo].[UserImageSlots] TO [ImageRecoveryEvidenceReader] AS [dbo]
GO
DENY INSERT ON [dbo].[UserImageSlots] TO [ImageRecoveryEvidenceReader] AS [dbo]
GO
DENY SELECT ON [dbo].[UserImageSlots] TO [ImageRecoveryEvidenceReader] AS [dbo]
GO
DENY TAKE OWNERSHIP ON [dbo].[UserImageSlots] TO [ImageRecoveryEvidenceReader] AS [dbo]
GO
DENY UPDATE ON [dbo].[UserImageSlots] TO [ImageRecoveryEvidenceReader] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE TABLE [dbo].[OrganizationDeletionMarkers](
	[OperationId] [uniqueidentifier] NOT NULL,
	[OrganizationId] [uniqueidentifier] NOT NULL,
	[CompletedAt] [datetimeoffset](7) NULL,
 CONSTRAINT [PK_OrganizationDeletionMarkers] PRIMARY KEY CLUSTERED 
(
	[OperationId] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]

GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE TABLE [dbo].[AccountDeletionRequests](
	[OperationId] [uniqueidentifier] NOT NULL,
	[UserId] [uniqueidentifier] NOT NULL,
	[Completed] [bit] NOT NULL,
 CONSTRAINT [PK_AccountDeletionRequests] PRIMARY KEY CLUSTERED 
(
	[OperationId] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY],
 CONSTRAINT [AK_AccountDeletionRequests_UserId] UNIQUE NONCLUSTERED 
(
	[UserId] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]

GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE TABLE [dbo].[ExternalIdentities](
	[Id] [uniqueidentifier] NOT NULL,
	[UserId] [uniqueidentifier] NOT NULL,
	[Issuer] [varbinary](513) NOT NULL,
	[Subject] [varbinary](513) NOT NULL,
 CONSTRAINT [PK_ExternalIdentities] PRIMARY KEY CLUSTERED 
(
	[Id] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]

GO
GRANT INSERT ON [dbo].[ExternalIdentities] TO [ApiRuntime] AS [dbo]
GO
GRANT SELECT ON [dbo].[ExternalIdentities] TO [ApiRuntime] AS [dbo]
GO
GRANT SELECT ON [dbo].[ExternalIdentities] ([UserId]) TO [ProviderLogRuntime] AS [dbo]
GO
GRANT SELECT ON [dbo].[ExternalIdentities] ([Issuer]) TO [ProviderLogRuntime] AS [dbo]
GO
GRANT SELECT ON [dbo].[ExternalIdentities] ([Subject]) TO [ProviderLogRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE TABLE [dbo].[AuditRecords](
	[Id] [uniqueidentifier] NOT NULL,
	[OrganizationId] [uniqueidentifier] NULL,
	[ActorType] [nvarchar](32) COLLATE DATABASE_DEFAULT NOT NULL,
	[ActorId] [nvarchar](512) COLLATE DATABASE_DEFAULT NOT NULL,
	[SubjectUserId] [uniqueidentifier] NULL,
	[Action] [nvarchar](128) COLLATE DATABASE_DEFAULT NOT NULL,
	[TargetType] [nvarchar](64) COLLATE DATABASE_DEFAULT NOT NULL,
	[TargetId] [nvarchar](128) COLLATE DATABASE_DEFAULT NOT NULL,
	[OccurredAt] [datetimeoffset](7) NOT NULL,
	[Reason] [nvarchar](1000) COLLATE DATABASE_DEFAULT NULL,
	[BeforeJson] [nvarchar](max) COLLATE DATABASE_DEFAULT NULL,
	[AfterJson] [nvarchar](max) COLLATE DATABASE_DEFAULT NULL,
	[CorrelationId] [nvarchar](64) COLLATE DATABASE_DEFAULT NOT NULL,
 CONSTRAINT [PK_AuditRecords] PRIMARY KEY CLUSTERED 
(
	[Id] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY] TEXTIMAGE_ON [PRIMARY]

GO
DENY ALTER ON [dbo].[AuditRecords] TO [CoreRuntime] AS [dbo]
GO
DENY DELETE ON [dbo].[AuditRecords] TO [CoreRuntime] AS [dbo]
GO
DENY TAKE OWNERSHIP ON [dbo].[AuditRecords] TO [CoreRuntime] AS [dbo]
GO
DENY UPDATE ON [dbo].[AuditRecords] TO [CoreRuntime] AS [dbo]
GO
GRANT INSERT ON [dbo].[AuditRecords] TO [CoreRuntime] AS [dbo]
GO
GRANT SELECT ON [dbo].[AuditRecords] TO [CoreRuntime] AS [dbo]
GO
DENY ALTER ON [dbo].[AuditRecords] TO [ProviderLogRuntime] AS [dbo]
GO
DENY DELETE ON [dbo].[AuditRecords] TO [ProviderLogRuntime] AS [dbo]
GO
DENY TAKE OWNERSHIP ON [dbo].[AuditRecords] TO [ProviderLogRuntime] AS [dbo]
GO
DENY UPDATE ON [dbo].[AuditRecords] TO [ProviderLogRuntime] AS [dbo]
GO
GRANT INSERT ON [dbo].[AuditRecords] TO [ProviderLogRuntime] AS [dbo]
GO
DENY ALTER ON [dbo].[AuditRecords] TO [WorkerRuntime] AS [dbo]
GO
DENY DELETE ON [dbo].[AuditRecords] TO [WorkerRuntime] AS [dbo]
GO
DENY TAKE OWNERSHIP ON [dbo].[AuditRecords] TO [WorkerRuntime] AS [dbo]
GO
DENY UPDATE ON [dbo].[AuditRecords] TO [WorkerRuntime] AS [dbo]
GO
GRANT INSERT ON [dbo].[AuditRecords] TO [WorkerRuntime] AS [dbo]
GO
GRANT SELECT ON [dbo].[AuditRecords] ([Id]) TO [ProviderLogRuntime] AS [dbo]
GO
GRANT SELECT ON [dbo].[AuditRecords] ([Id]) TO [WorkerRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE TABLE [dbo].[RolePermissions](
	[RoleId] [uniqueidentifier] NOT NULL,
	[PermissionId] [uniqueidentifier] NOT NULL,
 CONSTRAINT [PK_RolePermissions] PRIMARY KEY CLUSTERED 
(
	[RoleId] ASC,
	[PermissionId] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]

GO
GRANT SELECT ON [dbo].[RolePermissions] TO [ApiRuntime] AS [dbo]
GO
CREATE UNIQUE NONCLUSTERED INDEX [IX_OrganizationImageSlots_PendingOperationId] ON [dbo].[OrganizationImageSlots]
(
	[PendingOperationId] ASC
)
WHERE ([PendingOperationId] IS NOT NULL)
WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, IGNORE_DUP_KEY = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO
SET ANSI_PADDING ON

GO
CREATE NONCLUSTERED INDEX [IX_OutboxSecrets_DeliveryStatus_DeliveryAvailableAt] ON [dbo].[OutboxSecrets]
(
	[DeliveryStatus] ASC,
	[DeliveryAvailableAt] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO
CREATE NONCLUSTERED INDEX [IX_OutboxSecrets_ExpiresAt] ON [dbo].[OutboxSecrets]
(
	[ExpiresAt] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO
CREATE NONCLUSTERED INDEX [IX_OutboxSecrets_OrganizationId_InvitationId] ON [dbo].[OutboxSecrets]
(
	[OrganizationId] ASC,
	[InvitationId] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO
SET ANSI_PADDING ON

GO
CREATE UNIQUE NONCLUSTERED INDEX [IX_Permissions_Code] ON [dbo].[Permissions]
(
	[Code] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, IGNORE_DUP_KEY = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO
CREATE NONCLUSTERED INDEX [IX_OrganizationSsoTickets_OrganizationId_ActorUserId] ON [dbo].[OrganizationSsoTickets]
(
	[OrganizationId] ASC,
	[ActorUserId] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO
SET ANSI_PADDING ON

GO
CREATE UNIQUE NONCLUSTERED INDEX [IX_SsoConnections_ConnectionId] ON [dbo].[SsoConnections]
(
	[ConnectionId] ASC
)
WHERE ([ConnectionId] IS NOT NULL)
WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, IGNORE_DUP_KEY = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO
SET ANSI_PADDING ON

GO
CREATE UNIQUE NONCLUSTERED INDEX [IX_SsoConnections_ConnectionName] ON [dbo].[SsoConnections]
(
	[ConnectionName] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, IGNORE_DUP_KEY = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO
CREATE UNIQUE NONCLUSTERED INDEX [IX_OrganizationSsoConnections_Manager] ON [dbo].[OrganizationSsoConnections]
(
	[SsoConnectionId] ASC
)
WHERE ([CanManageConnection]=(1))
WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, IGNORE_DUP_KEY = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO
CREATE NONCLUSTERED INDEX [IX_IdempotencyRecords_ExpiresAt] ON [dbo].[IdempotencyRecords]
(
	[ExpiresAt] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO
SET ANSI_PADDING ON

GO
CREATE UNIQUE NONCLUSTERED INDEX [IX_IdempotencyRecords_PrincipalHash_Operation_Key] ON [dbo].[IdempotencyRecords]
(
	[PrincipalHash] ASC,
	[Operation] ASC,
	[Key] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, IGNORE_DUP_KEY = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO
CREATE NONCLUSTERED INDEX [IX_Organizations_OwnerUserId] ON [dbo].[Organizations]
(
	[OwnerUserId] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO
SET ANSI_PADDING ON

GO
CREATE NONCLUSTERED INDEX [IX_Memberships_OrganizationId_RoleCode] ON [dbo].[Memberships]
(
	[OrganizationId] ASC,
	[RoleCode] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO
CREATE UNIQUE NONCLUSTERED INDEX [IX_Memberships_OrganizationId_UserId] ON [dbo].[Memberships]
(
	[OrganizationId] ASC,
	[UserId] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, IGNORE_DUP_KEY = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO
SET ANSI_PADDING ON

GO
CREATE NONCLUSTERED INDEX [IX_Memberships_RoleCode] ON [dbo].[Memberships]
(
	[RoleCode] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO
CREATE NONCLUSTERED INDEX [IX_Memberships_UserId_OrganizationId] ON [dbo].[Memberships]
(
	[UserId] ASC,
	[OrganizationId] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO
CREATE NONCLUSTERED INDEX [IX_Invitations_AcceptedByUserId] ON [dbo].[Invitations]
(
	[AcceptedByUserId] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO
CREATE NONCLUSTERED INDEX [IX_Invitations_CreatedByUserId] ON [dbo].[Invitations]
(
	[CreatedByUserId] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO
CREATE NONCLUSTERED INDEX [IX_Invitations_ExpiresAt_OrganizationId] ON [dbo].[Invitations]
(
	[ExpiresAt] ASC,
	[OrganizationId] ASC
)
WHERE ([Status]=N'pending')
WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO
SET ANSI_PADDING ON

GO
CREATE UNIQUE NONCLUSTERED INDEX [IX_Invitations_OrganizationId_NormalizedEmail] ON [dbo].[Invitations]
(
	[OrganizationId] ASC,
	[NormalizedEmail] ASC
)
WHERE ([Status]=N'pending')
WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, IGNORE_DUP_KEY = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO
SET ANSI_PADDING ON

GO
CREATE NONCLUSTERED INDEX [IX_Invitations_RoleCode] ON [dbo].[Invitations]
(
	[RoleCode] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO
SET ANSI_PADDING ON

GO
CREATE UNIQUE NONCLUSTERED INDEX [IX_Users_NormalizedEmail] ON [dbo].[Users]
(
	[NormalizedEmail] ASC
)
WHERE ([NormalizedEmail]<>N'')
WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, IGNORE_DUP_KEY = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO
CREATE UNIQUE NONCLUSTERED INDEX [IX_UserImageSlots_PendingOperationId] ON [dbo].[UserImageSlots]
(
	[PendingOperationId] ASC
)
WHERE ([PendingOperationId] IS NOT NULL)
WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, IGNORE_DUP_KEY = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO
CREATE NONCLUSTERED INDEX [IX_OrganizationDeletionMarkers_CompletedAt] ON [dbo].[OrganizationDeletionMarkers]
(
	[CompletedAt] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO
CREATE UNIQUE NONCLUSTERED INDEX [IX_OrganizationDeletionMarkers_OrganizationId] ON [dbo].[OrganizationDeletionMarkers]
(
	[OrganizationId] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, IGNORE_DUP_KEY = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO
SET ANSI_PADDING ON

GO
CREATE UNIQUE NONCLUSTERED INDEX [IX_ExternalIdentities_Issuer_Subject] ON [dbo].[ExternalIdentities]
(
	[Issuer] ASC,
	[Subject] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, IGNORE_DUP_KEY = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO
CREATE NONCLUSTERED INDEX [IX_ExternalIdentities_UserId] ON [dbo].[ExternalIdentities]
(
	[UserId] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO
SET ANSI_PADDING ON

GO
CREATE NONCLUSTERED INDEX [IX_AuditRecords_ActorType_ActorId_OccurredAt] ON [dbo].[AuditRecords]
(
	[ActorType] ASC,
	[ActorId] ASC,
	[OccurredAt] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO
CREATE NONCLUSTERED INDEX [IX_AuditRecords_OrganizationId_OccurredAt] ON [dbo].[AuditRecords]
(
	[OrganizationId] ASC,
	[OccurredAt] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO
CREATE NONCLUSTERED INDEX [IX_RolePermissions_PermissionId] ON [dbo].[RolePermissions]
(
	[PermissionId] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO
ALTER TABLE [dbo].[OrganizationImageSlots] ADD  CONSTRAINT [DF_OrganizationImageSlots_HasImage]  DEFAULT ((0)) FOR [HasImage]
GO
ALTER TABLE [dbo].[OutboxSecrets] ADD  CONSTRAINT [DF_OutboxSecrets_DeliveryStatus]  DEFAULT (N'pending') FOR [DeliveryStatus]
GO
ALTER TABLE [dbo].[OutboxSecrets] ADD  CONSTRAINT [DF_OutboxSecrets_DeliveryAttempts]  DEFAULT ((0)) FOR [DeliveryAttempts]
GO
ALTER TABLE [dbo].[OutboxSecrets] ADD  CONSTRAINT [DF_OutboxSecrets_DeliveryAvailableAt]  DEFAULT (sysdatetimeoffset()) FOR [DeliveryAvailableAt]
GO
ALTER TABLE [dbo].[ProviderIngestionCheckpoints] ADD  CONSTRAINT [DF_ProviderIngestionCheckpoints_Version]  DEFAULT (CONVERT([bigint],(0))) FOR [Version]
GO
ALTER TABLE [dbo].[AuditRetentionPolicy] ADD  CONSTRAINT [DF_AuditRetentionPolicy_PolicyEverChanged]  DEFAULT ((0)) FOR [PolicyEverChanged]
GO
ALTER TABLE [dbo].[SsoConnections] ADD  CONSTRAINT [DF_SsoConnections_Version]  DEFAULT ((0)) FOR [Version]
GO
ALTER TABLE [dbo].[OrganizationSsoConnections] ADD  CONSTRAINT [DF_OrganizationSsoConnections_Version]  DEFAULT (CONVERT([bigint],(0))) FOR [Version]
GO
ALTER TABLE [dbo].[Organizations] ADD  CONSTRAINT [DF_Organizations_Version]  DEFAULT (CONVERT([bigint],(0))) FOR [Version]
GO
ALTER TABLE [dbo].[Organizations] ADD  CONSTRAINT [DF_Organizations_InvariantRevision]  DEFAULT (CONVERT([bigint],(0))) FOR [InvariantRevision]
GO
ALTER TABLE [dbo].[Memberships] ADD  CONSTRAINT [DF_Memberships_Version]  DEFAULT (CONVERT([bigint],(0))) FOR [Version]
GO
ALTER TABLE [dbo].[Invitations] ADD  CONSTRAINT [DF_Invitations_Version]  DEFAULT (CONVERT([bigint],(0))) FOR [Version]
GO
ALTER TABLE [dbo].[Users] ADD  CONSTRAINT [DF_Users_InvariantRevision]  DEFAULT (CONVERT([bigint],(0))) FOR [InvariantRevision]
GO
ALTER TABLE [dbo].[UserImageSlots] ADD  CONSTRAINT [DF_UserImageSlots_HasImage]  DEFAULT ((0)) FOR [HasImage]
GO
ALTER TABLE [dbo].[OrganizationDeletionMarkers] ADD  CONSTRAINT [DF_OrganizationDeletionMarkers_CompletedAt]  DEFAULT (todatetimeoffset(sysutcdatetime(),'+00:00')) FOR [CompletedAt]
GO
ALTER TABLE [dbo].[AccountDeletionRequests] ADD  CONSTRAINT [DF_AccountDeletionRequests_Completed]  DEFAULT ((0)) FOR [Completed]
GO
ALTER TABLE [dbo].[OrganizationImageSlots]  WITH CHECK ADD  CONSTRAINT [FK_OrganizationImageSlots_Organizations] FOREIGN KEY([OrganizationId])
REFERENCES [dbo].[Organizations] ([Id])
GO
ALTER TABLE [dbo].[OrganizationImageSlots] CHECK CONSTRAINT [FK_OrganizationImageSlots_Organizations]
GO
ALTER TABLE [dbo].[OrganizationImagePurgeIntents]  WITH CHECK ADD  CONSTRAINT [FK_OrganizationImagePurgeIntents_Organizations] FOREIGN KEY([OrganizationId])
REFERENCES [dbo].[Organizations] ([Id])
ON DELETE CASCADE
GO
ALTER TABLE [dbo].[OrganizationImagePurgeIntents] CHECK CONSTRAINT [FK_OrganizationImagePurgeIntents_Organizations]
GO
ALTER TABLE [dbo].[AccountDeletionIdentityLinks]  WITH CHECK ADD  CONSTRAINT [FK_AccountDeletionIdentityLinks_AccountDeletionRequests_OperationId] FOREIGN KEY([OperationId])
REFERENCES [dbo].[AccountDeletionRequests] ([OperationId])
GO
ALTER TABLE [dbo].[AccountDeletionIdentityLinks] CHECK CONSTRAINT [FK_AccountDeletionIdentityLinks_AccountDeletionRequests_OperationId]
GO
ALTER TABLE [dbo].[OutboxSecrets]  WITH CHECK ADD  CONSTRAINT [FK_OutboxSecrets_Invitations_OrganizationId_InvitationId] FOREIGN KEY([OrganizationId], [InvitationId])
REFERENCES [dbo].[Invitations] ([OrganizationId], [Id])
GO
ALTER TABLE [dbo].[OutboxSecrets] CHECK CONSTRAINT [FK_OutboxSecrets_Invitations_OrganizationId_InvitationId]
GO
ALTER TABLE [dbo].[OrganizationSsoConnections]  WITH CHECK ADD  CONSTRAINT [FK_OrganizationSsoConnections_Organizations_OrganizationId] FOREIGN KEY([OrganizationId])
REFERENCES [dbo].[Organizations] ([Id])
ON DELETE CASCADE
GO
ALTER TABLE [dbo].[OrganizationSsoConnections] CHECK CONSTRAINT [FK_OrganizationSsoConnections_Organizations_OrganizationId]
GO
ALTER TABLE [dbo].[OrganizationSsoConnections]  WITH CHECK ADD  CONSTRAINT [FK_OrganizationSsoConnections_SsoConnections_SsoConnectionId] FOREIGN KEY([SsoConnectionId])
REFERENCES [dbo].[SsoConnections] ([Id])
GO
ALTER TABLE [dbo].[OrganizationSsoConnections] CHECK CONSTRAINT [FK_OrganizationSsoConnections_SsoConnections_SsoConnectionId]
GO
ALTER TABLE [dbo].[Organizations]  WITH CHECK ADD  CONSTRAINT [FK_Organizations_Users_OwnerUserId] FOREIGN KEY([OwnerUserId])
REFERENCES [dbo].[Users] ([Id])
GO
ALTER TABLE [dbo].[Organizations] CHECK CONSTRAINT [FK_Organizations_Users_OwnerUserId]
GO
ALTER TABLE [dbo].[Memberships]  WITH CHECK ADD  CONSTRAINT [FK_Memberships_Organizations_OrganizationId] FOREIGN KEY([OrganizationId])
REFERENCES [dbo].[Organizations] ([Id])
GO
ALTER TABLE [dbo].[Memberships] CHECK CONSTRAINT [FK_Memberships_Organizations_OrganizationId]
GO
ALTER TABLE [dbo].[Memberships]  WITH CHECK ADD  CONSTRAINT [FK_Memberships_Roles_RoleCode] FOREIGN KEY([RoleCode])
REFERENCES [dbo].[Roles] ([Code])
GO
ALTER TABLE [dbo].[Memberships] CHECK CONSTRAINT [FK_Memberships_Roles_RoleCode]
GO
ALTER TABLE [dbo].[Memberships]  WITH CHECK ADD  CONSTRAINT [FK_Memberships_Users_UserId] FOREIGN KEY([UserId])
REFERENCES [dbo].[Users] ([Id])
GO
ALTER TABLE [dbo].[Memberships] CHECK CONSTRAINT [FK_Memberships_Users_UserId]
GO
ALTER TABLE [dbo].[Invitations]  WITH CHECK ADD  CONSTRAINT [FK_Invitations_Organizations_OrganizationId] FOREIGN KEY([OrganizationId])
REFERENCES [dbo].[Organizations] ([Id])
GO
ALTER TABLE [dbo].[Invitations] CHECK CONSTRAINT [FK_Invitations_Organizations_OrganizationId]
GO
ALTER TABLE [dbo].[Invitations]  WITH CHECK ADD  CONSTRAINT [FK_Invitations_Roles_RoleCode] FOREIGN KEY([RoleCode])
REFERENCES [dbo].[Roles] ([Code])
GO
ALTER TABLE [dbo].[Invitations] CHECK CONSTRAINT [FK_Invitations_Roles_RoleCode]
GO
ALTER TABLE [dbo].[Invitations]  WITH CHECK ADD  CONSTRAINT [FK_Invitations_Users_AcceptedByUserId] FOREIGN KEY([AcceptedByUserId])
REFERENCES [dbo].[Users] ([Id])
GO
ALTER TABLE [dbo].[Invitations] CHECK CONSTRAINT [FK_Invitations_Users_AcceptedByUserId]
GO
ALTER TABLE [dbo].[Invitations]  WITH CHECK ADD  CONSTRAINT [FK_Invitations_Users_CreatedByUserId] FOREIGN KEY([CreatedByUserId])
REFERENCES [dbo].[Users] ([Id])
GO
ALTER TABLE [dbo].[Invitations] CHECK CONSTRAINT [FK_Invitations_Users_CreatedByUserId]
GO
ALTER TABLE [dbo].[UserImageSlots]  WITH CHECK ADD  CONSTRAINT [FK_UserImageSlots_Users] FOREIGN KEY([UserId])
REFERENCES [dbo].[Users] ([Id])
GO
ALTER TABLE [dbo].[UserImageSlots] CHECK CONSTRAINT [FK_UserImageSlots_Users]
GO
ALTER TABLE [dbo].[OrganizationDeletionMarkers]  WITH CHECK ADD  CONSTRAINT [FK_OrganizationDeletionMarkers_AuditOrganizations_OrganizationId] FOREIGN KEY([OrganizationId])
REFERENCES [dbo].[AuditOrganizations] ([Id])
GO
ALTER TABLE [dbo].[OrganizationDeletionMarkers] CHECK CONSTRAINT [FK_OrganizationDeletionMarkers_AuditOrganizations_OrganizationId]
GO
ALTER TABLE [dbo].[AccountDeletionRequests]  WITH CHECK ADD  CONSTRAINT [FK_AccountDeletionRequests_Users_UserId] FOREIGN KEY([UserId])
REFERENCES [dbo].[Users] ([Id])
GO
ALTER TABLE [dbo].[AccountDeletionRequests] CHECK CONSTRAINT [FK_AccountDeletionRequests_Users_UserId]
GO
ALTER TABLE [dbo].[ExternalIdentities]  WITH CHECK ADD  CONSTRAINT [FK_ExternalIdentities_Users_UserId] FOREIGN KEY([UserId])
REFERENCES [dbo].[Users] ([Id])
GO
ALTER TABLE [dbo].[ExternalIdentities] CHECK CONSTRAINT [FK_ExternalIdentities_Users_UserId]
GO
ALTER TABLE [dbo].[AuditRecords]  WITH CHECK ADD  CONSTRAINT [FK_AuditRecords_AuditOrganizations_OrganizationId] FOREIGN KEY([OrganizationId])
REFERENCES [dbo].[AuditOrganizations] ([Id])
GO
ALTER TABLE [dbo].[AuditRecords] CHECK CONSTRAINT [FK_AuditRecords_AuditOrganizations_OrganizationId]
GO
ALTER TABLE [dbo].[RolePermissions]  WITH CHECK ADD  CONSTRAINT [FK_RolePermissions_Permissions_PermissionId] FOREIGN KEY([PermissionId])
REFERENCES [dbo].[Permissions] ([Id])
GO
ALTER TABLE [dbo].[RolePermissions] CHECK CONSTRAINT [FK_RolePermissions_Permissions_PermissionId]
GO
ALTER TABLE [dbo].[RolePermissions]  WITH CHECK ADD  CONSTRAINT [FK_RolePermissions_Roles_RoleId] FOREIGN KEY([RoleId])
REFERENCES [dbo].[Roles] ([Id])
GO
ALTER TABLE [dbo].[RolePermissions] CHECK CONSTRAINT [FK_RolePermissions_Roles_RoleId]
GO
ALTER TABLE [dbo].[OrganizationImageSlots]  WITH CHECK ADD  CONSTRAINT [CK_OrganizationImageSlots_BlobContentSha256] CHECK  (([BlobContentSha256] IS NULL OR datalength([BlobContentSha256])=(32)))
GO
ALTER TABLE [dbo].[OrganizationImageSlots] CHECK CONSTRAINT [CK_OrganizationImageSlots_BlobContentSha256]
GO
ALTER TABLE [dbo].[OrganizationImageSlots]  WITH CHECK ADD  CONSTRAINT [CK_OrganizationImageSlots_Pending] CHECK  (([PendingOperationId] IS NULL AND [PendingContent] IS NULL OR [PendingOperationId] IS NOT NULL AND [PendingOperationId]<>CONVERT([uniqueidentifier],0x00) AND [PendingContent] IS NOT NULL AND datalength([PendingContent])<=(5000000)))
GO
ALTER TABLE [dbo].[OrganizationImageSlots] CHECK CONSTRAINT [CK_OrganizationImageSlots_Pending]
GO
ALTER TABLE [dbo].[OutboxSecrets]  WITH CHECK ADD  CONSTRAINT [CK_OutboxSecrets_Ciphertext] CHECK  ((datalength([Ciphertext])=(32)))
GO
ALTER TABLE [dbo].[OutboxSecrets] CHECK CONSTRAINT [CK_OutboxSecrets_Ciphertext]
GO
ALTER TABLE [dbo].[OutboxSecrets]  WITH CHECK ADD  CONSTRAINT [CK_OutboxSecrets_DeliveryLease] CHECK  (([DeliveryStatus]=N'processing' AND [DeliveryLeaseOwner] IS NOT NULL AND [DeliveryLeaseOwner]<>N'' AND [DeliveryLeaseUntil] IS NOT NULL OR [DeliveryStatus]<>N'processing' AND [DeliveryLeaseOwner] IS NULL AND [DeliveryLeaseUntil] IS NULL))
GO
ALTER TABLE [dbo].[OutboxSecrets] CHECK CONSTRAINT [CK_OutboxSecrets_DeliveryLease]
GO
ALTER TABLE [dbo].[OutboxSecrets]  WITH CHECK ADD  CONSTRAINT [CK_OutboxSecrets_DeliveryStatus] CHECK  ((([DeliveryStatus]=N'failed' OR [DeliveryStatus]=N'processing' OR [DeliveryStatus]=N'pending') AND datalength([DeliveryStatus])=datalength(rtrim([DeliveryStatus])) AND [DeliveryAttempts]>=(0)))
GO
ALTER TABLE [dbo].[OutboxSecrets] CHECK CONSTRAINT [CK_OutboxSecrets_DeliveryStatus]
GO
ALTER TABLE [dbo].[OutboxSecrets]  WITH CHECK ADD  CONSTRAINT [CK_OutboxSecrets_KeyVersion] CHECK  ((ltrim(rtrim([KeyVersion]))<>N''))
GO
ALTER TABLE [dbo].[OutboxSecrets] CHECK CONSTRAINT [CK_OutboxSecrets_KeyVersion]
GO
ALTER TABLE [dbo].[OutboxSecrets]  WITH CHECK ADD  CONSTRAINT [CK_OutboxSecrets_Nonce] CHECK  ((datalength([Nonce])=(12)))
GO
ALTER TABLE [dbo].[OutboxSecrets] CHECK CONSTRAINT [CK_OutboxSecrets_Nonce]
GO
ALTER TABLE [dbo].[OutboxSecrets]  WITH CHECK ADD  CONSTRAINT [CK_OutboxSecrets_Tag] CHECK  ((datalength([Tag])=(16)))
GO
ALTER TABLE [dbo].[OutboxSecrets] CHECK CONSTRAINT [CK_OutboxSecrets_Tag]
GO
ALTER TABLE [dbo].[ProviderIngestionCheckpoints]  WITH CHECK ADD  CONSTRAINT [CK_ProviderIngestionCheckpoints_Issuer] CHECK  ((datalength([Issuer])>=(2) AND datalength([Issuer])<=(513) AND substring([Issuer],datalength([Issuer]),(1))=0x01))
GO
ALTER TABLE [dbo].[ProviderIngestionCheckpoints] CHECK CONSTRAINT [CK_ProviderIngestionCheckpoints_Issuer]
GO
ALTER TABLE [dbo].[ProviderIngestionCheckpoints]  WITH CHECK ADD  CONSTRAINT [CK_ProviderIngestionCheckpoints_Url] CHECK  ((ltrim(rtrim([NextUrl]))<>N''))
GO
ALTER TABLE [dbo].[ProviderIngestionCheckpoints] CHECK CONSTRAINT [CK_ProviderIngestionCheckpoints_Url]
GO
ALTER TABLE [dbo].[ProviderEventReceipts]  WITH CHECK ADD  CONSTRAINT [CK_ProviderEventReceipts_EventId] CHECK  ((datalength([EventId])>=(2) AND datalength([EventId])<=(257) AND substring([EventId],datalength([EventId]),(1))=0x01))
GO
ALTER TABLE [dbo].[ProviderEventReceipts] CHECK CONSTRAINT [CK_ProviderEventReceipts_EventId]
GO
ALTER TABLE [dbo].[ProviderEventReceipts]  WITH CHECK ADD  CONSTRAINT [CK_ProviderEventReceipts_Issuer] CHECK  ((datalength([Issuer])>=(2) AND datalength([Issuer])<=(513) AND substring([Issuer],datalength([Issuer]),(1))=0x01))
GO
ALTER TABLE [dbo].[ProviderEventReceipts] CHECK CONSTRAINT [CK_ProviderEventReceipts_Issuer]
GO
ALTER TABLE [dbo].[Permissions]  WITH CHECK ADD  CONSTRAINT [CK_Permissions_Code] CHECK  ((datalength([Code])=datalength(rtrim([Code]))))
GO
ALTER TABLE [dbo].[Permissions] CHECK CONSTRAINT [CK_Permissions_Code]
GO
ALTER TABLE [dbo].[AuditLegalHolds]  WITH CHECK ADD  CONSTRAINT [CK_AuditLegalHolds_Release] CHECK  (([ReleasedAt] IS NULL OR [ReleasedAt]>=[PlacedAt]))
GO
ALTER TABLE [dbo].[AuditLegalHolds] CHECK CONSTRAINT [CK_AuditLegalHolds_Release]
GO
ALTER TABLE [dbo].[AuditLegalHolds]  WITH CHECK ADD  CONSTRAINT [CK_AuditLegalHolds_Scope] CHECK  ((([Scope]) collate Latin1_General_100_BIN2=N'global' AND datalength([Scope])=(12) AND [SubjectId] IS NULL OR ([Scope]) collate Latin1_General_100_BIN2=N'organization' AND datalength([Scope])=(24) AND [SubjectId] IS NOT NULL AND [SubjectId]<>CONVERT([uniqueidentifier],0x00) OR ([Scope]) collate Latin1_General_100_BIN2=N'user' AND datalength([Scope])=(8) AND [SubjectId] IS NOT NULL AND [SubjectId]<>CONVERT([uniqueidentifier],0x00)))
GO
ALTER TABLE [dbo].[AuditLegalHolds] CHECK CONSTRAINT [CK_AuditLegalHolds_Scope]
GO
ALTER TABLE [dbo].[Roles]  WITH CHECK ADD  CONSTRAINT [CK_Roles_Code] CHECK  ((datalength([Code])=datalength(rtrim([Code]))))
GO
ALTER TABLE [dbo].[Roles] CHECK CONSTRAINT [CK_Roles_Code]
GO
ALTER TABLE [dbo].[OrganizationSsoTickets]  WITH CHECK ADD  CONSTRAINT [CK_OrganizationSsoTickets_Ciphertext] CHECK  ((datalength([Ciphertext])>=(1) AND datalength([Ciphertext])<=(2048)))
GO
ALTER TABLE [dbo].[OrganizationSsoTickets] CHECK CONSTRAINT [CK_OrganizationSsoTickets_Ciphertext]
GO
ALTER TABLE [dbo].[OrganizationSsoTickets]  WITH CHECK ADD  CONSTRAINT [CK_OrganizationSsoTickets_KeyVersion] CHECK  ((ltrim(rtrim([KeyVersion]))<>N''))
GO
ALTER TABLE [dbo].[OrganizationSsoTickets] CHECK CONSTRAINT [CK_OrganizationSsoTickets_KeyVersion]
GO
ALTER TABLE [dbo].[OrganizationSsoTickets]  WITH CHECK ADD  CONSTRAINT [CK_OrganizationSsoTickets_Nonce] CHECK  ((datalength([Nonce])=(12)))
GO
ALTER TABLE [dbo].[OrganizationSsoTickets] CHECK CONSTRAINT [CK_OrganizationSsoTickets_Nonce]
GO
ALTER TABLE [dbo].[OrganizationSsoTickets]  WITH CHECK ADD  CONSTRAINT [CK_OrganizationSsoTickets_Tag] CHECK  ((datalength([Tag])=(16)))
GO
ALTER TABLE [dbo].[OrganizationSsoTickets] CHECK CONSTRAINT [CK_OrganizationSsoTickets_Tag]
GO
ALTER TABLE [dbo].[DeletionRecoveryState]  WITH CHECK ADD  CONSTRAINT [CK_DeletionRecoveryState_Generation] CHECK  (([Generation]>=(0)))
GO
ALTER TABLE [dbo].[DeletionRecoveryState] CHECK CONSTRAINT [CK_DeletionRecoveryState_Generation]
GO
ALTER TABLE [dbo].[DeletionRecoveryState]  WITH CHECK ADD  CONSTRAINT [CK_DeletionRecoveryState_Singleton] CHECK  (([Id]=(1)))
GO
ALTER TABLE [dbo].[DeletionRecoveryState] CHECK CONSTRAINT [CK_DeletionRecoveryState_Singleton]
GO
ALTER TABLE [dbo].[AuditRetentionPolicy]  WITH CHECK ADD  CONSTRAINT [CK_AuditRetentionPolicy_Range] CHECK  ((([Unit]) collate Latin1_General_100_BIN2=N'days' AND datalength([Unit])=(8) AND ([Amount]>=(90) AND [Amount]<=(2555)) OR ([Unit]) collate Latin1_General_100_BIN2=N'months' AND datalength([Unit])=(12) AND ([Amount]>=(4) AND [Amount]<=(84))))
GO
ALTER TABLE [dbo].[AuditRetentionPolicy] CHECK CONSTRAINT [CK_AuditRetentionPolicy_Range]
GO
ALTER TABLE [dbo].[AuditRetentionPolicy]  WITH CHECK ADD  CONSTRAINT [CK_AuditRetentionPolicy_Singleton] CHECK  (([Id]=(1)))
GO
ALTER TABLE [dbo].[AuditRetentionPolicy] CHECK CONSTRAINT [CK_AuditRetentionPolicy_Singleton]
GO
ALTER TABLE [dbo].[OrganizationSsoConnections]  WITH CHECK ADD  CONSTRAINT [CK_OrganizationSsoConnections_Status] CHECK  ((([Status]=N'disabled' OR [Status]=N'active' OR [Status]=N'pending') AND datalength([Status])=datalength(rtrim([Status]))))
GO
ALTER TABLE [dbo].[OrganizationSsoConnections] CHECK CONSTRAINT [CK_OrganizationSsoConnections_Status]
GO
ALTER TABLE [dbo].[IdempotencyRecords]  WITH CHECK ADD  CONSTRAINT [CK_IdempotencyRecords_Key] CHECK  ((datalength([Key])>=(2) AND datalength([Key])<=(129) AND substring([Key],datalength([Key]),(1))=0x01))
GO
ALTER TABLE [dbo].[IdempotencyRecords] CHECK CONSTRAINT [CK_IdempotencyRecords_Key]
GO
ALTER TABLE [dbo].[IdempotencyRecords]  WITH CHECK ADD  CONSTRAINT [CK_IdempotencyRecords_Operation] CHECK  ((datalength([Operation])>=(2) AND datalength([Operation])<=(129) AND substring([Operation],datalength([Operation]),(1))=0x01))
GO
ALTER TABLE [dbo].[IdempotencyRecords] CHECK CONSTRAINT [CK_IdempotencyRecords_Operation]
GO
ALTER TABLE [dbo].[IdempotencyRecords]  WITH CHECK ADD  CONSTRAINT [CK_IdempotencyRecords_PrincipalHash] CHECK  ((datalength([PrincipalHash])=(32)))
GO
ALTER TABLE [dbo].[IdempotencyRecords] CHECK CONSTRAINT [CK_IdempotencyRecords_PrincipalHash]
GO
ALTER TABLE [dbo].[IdempotencyRecords]  WITH CHECK ADD  CONSTRAINT [CK_IdempotencyRecords_RequestHash] CHECK  ((datalength([RequestHash])=(32)))
GO
ALTER TABLE [dbo].[IdempotencyRecords] CHECK CONSTRAINT [CK_IdempotencyRecords_RequestHash]
GO
ALTER TABLE [dbo].[IdempotencyRecords]  WITH CHECK ADD  CONSTRAINT [CK_IdempotencyRecords_ResponseJson] CHECK  ((isjson([ResponseJson])=(1)))
GO
ALTER TABLE [dbo].[IdempotencyRecords] CHECK CONSTRAINT [CK_IdempotencyRecords_ResponseJson]
GO
ALTER TABLE [dbo].[Organizations]  WITH CHECK ADD  CONSTRAINT [CK_Organizations_Status] CHECK  ((([Status]=N'disabled' OR [Status]=N'archived' OR [Status]=N'active') AND datalength([Status])=datalength(rtrim([Status]))))
GO
ALTER TABLE [dbo].[Organizations] CHECK CONSTRAINT [CK_Organizations_Status]
GO
ALTER TABLE [dbo].[Memberships]  WITH CHECK ADD  CONSTRAINT [CK_Memberships_RoleCode] CHECK  ((datalength([RoleCode])=datalength(rtrim([RoleCode]))))
GO
ALTER TABLE [dbo].[Memberships] CHECK CONSTRAINT [CK_Memberships_RoleCode]
GO
ALTER TABLE [dbo].[Invitations]  WITH CHECK ADD  CONSTRAINT [CK_Invitations_Acceptance] CHECK  (([Status]=N'accepted' AND [AcceptedByUserId] IS NOT NULL OR [Status]<>N'accepted' AND [AcceptedByUserId] IS NULL))
GO
ALTER TABLE [dbo].[Invitations] CHECK CONSTRAINT [CK_Invitations_Acceptance]
GO
ALTER TABLE [dbo].[Invitations]  WITH CHECK ADD  CONSTRAINT [CK_Invitations_NormalizedEmail] CHECK  ((datalength([NormalizedEmail])>=(2) AND datalength([NormalizedEmail])<=(1281) AND substring([NormalizedEmail],datalength([NormalizedEmail]),(1))=0x01))
GO
ALTER TABLE [dbo].[Invitations] CHECK CONSTRAINT [CK_Invitations_NormalizedEmail]
GO
ALTER TABLE [dbo].[Invitations]  WITH CHECK ADD  CONSTRAINT [CK_Invitations_Role] CHECK  (([RoleCode]<>N'Owner' AND datalength([RoleCode])=datalength(rtrim([RoleCode]))))
GO
ALTER TABLE [dbo].[Invitations] CHECK CONSTRAINT [CK_Invitations_Role]
GO
ALTER TABLE [dbo].[Invitations]  WITH CHECK ADD  CONSTRAINT [CK_Invitations_Status] CHECK  ((([Status]=N'expired' OR [Status]=N'revoked' OR [Status]=N'accepted' OR [Status]=N'pending') AND datalength([Status])=datalength(rtrim([Status]))))
GO
ALTER TABLE [dbo].[Invitations] CHECK CONSTRAINT [CK_Invitations_Status]
GO
ALTER TABLE [dbo].[Invitations]  WITH CHECK ADD  CONSTRAINT [CK_Invitations_TokenHash] CHECK  ((datalength([TokenHash])=(32)))
GO
ALTER TABLE [dbo].[Invitations] CHECK CONSTRAINT [CK_Invitations_TokenHash]
GO
ALTER TABLE [dbo].[Users]  WITH CHECK ADD  CONSTRAINT [CK_Users_Status] CHECK  ((([Status]=N'disabled' OR [Status]=N'active') AND datalength([Status])=datalength(rtrim([Status]))))
GO
ALTER TABLE [dbo].[Users] CHECK CONSTRAINT [CK_Users_Status]
GO
ALTER TABLE [dbo].[UserImageSlots]  WITH CHECK ADD  CONSTRAINT [CK_UserImageSlots_BlobContentSha256] CHECK  (([BlobContentSha256] IS NULL OR datalength([BlobContentSha256])=(32)))
GO
ALTER TABLE [dbo].[UserImageSlots] CHECK CONSTRAINT [CK_UserImageSlots_BlobContentSha256]
GO
ALTER TABLE [dbo].[UserImageSlots]  WITH CHECK ADD  CONSTRAINT [CK_UserImageSlots_Pending] CHECK  (([PendingOperationId] IS NULL AND [PendingContent] IS NULL OR [PendingOperationId] IS NOT NULL AND [PendingOperationId]<>CONVERT([uniqueidentifier],0x00) AND [PendingContent] IS NOT NULL AND datalength([PendingContent])<=(5000000)))
GO
ALTER TABLE [dbo].[UserImageSlots] CHECK CONSTRAINT [CK_UserImageSlots_Pending]
GO
ALTER TABLE [dbo].[ExternalIdentities]  WITH CHECK ADD  CONSTRAINT [CK_ExternalIdentities_Issuer] CHECK  ((datalength([Issuer])>=(2) AND datalength([Issuer])<=(513) AND substring([Issuer],datalength([Issuer]),(1))=0x01))
GO
ALTER TABLE [dbo].[ExternalIdentities] CHECK CONSTRAINT [CK_ExternalIdentities_Issuer]
GO
ALTER TABLE [dbo].[ExternalIdentities]  WITH CHECK ADD  CONSTRAINT [CK_ExternalIdentities_Subject] CHECK  ((datalength([Subject])>=(2) AND datalength([Subject])<=(513) AND substring([Subject],datalength([Subject]),(1))=0x01))
GO
ALTER TABLE [dbo].[ExternalIdentities] CHECK CONSTRAINT [CK_ExternalIdentities_Subject]
GO
ALTER TABLE [dbo].[AuditRecords]  WITH CHECK ADD  CONSTRAINT [CK_AuditRecords_AfterJson] CHECK  (([AfterJson] IS NULL OR isjson([AfterJson])=(1)))
GO
ALTER TABLE [dbo].[AuditRecords] CHECK CONSTRAINT [CK_AuditRecords_AfterJson]
GO
ALTER TABLE [dbo].[AuditRecords]  WITH CHECK ADD  CONSTRAINT [CK_AuditRecords_BeforeJson] CHECK  (([BeforeJson] IS NULL OR isjson([BeforeJson])=(1)))
GO
ALTER TABLE [dbo].[AuditRecords] CHECK CONSTRAINT [CK_AuditRecords_BeforeJson]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_ListOrganizationImagePurgeIntents
AS
BEGIN
    SET NOCOUNT ON;
    SELECT i.OperationId, i.OrganizationId, o.Version
        FROM dbo.OrganizationImagePurgeIntents i JOIN dbo.Organizations o ON o.Id = i.OrganizationId;
END
GO
GRANT EXECUTE ON [dbo].[usp_ListOrganizationImagePurgeIntents] TO [OrganizationDeletionRecoveryRuntime] AS [dbo]
GO
GRANT EXECUTE ON [dbo].[usp_ListOrganizationImagePurgeIntents] TO [OrganizationDeletionRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_GetAuditHealth @definition nvarchar(max)
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    SELECT CONVERT(bit, CASE WHEN EXISTS (
        SELECT 1 FROM sys.triggers AS t WHERE t.object_id = OBJECT_ID(N'dbo.TR_AuditRecords_AppendOnly')
            AND t.parent_id = OBJECT_ID(N'dbo.AuditRecords') AND t.is_disabled = 0 AND t.is_instead_of_trigger = 1
            AND EXISTS (SELECT 1 FROM sys.trigger_events WHERE object_id = t.object_id AND type_desc = N'UPDATE')
            AND EXISTS (SELECT 1 FROM sys.trigger_events WHERE object_id = t.object_id AND type_desc = N'DELETE')
    ) THEN 1 ELSE 0 END),
    CONVERT(bit, CASE WHEN OBJECT_DEFINITION(OBJECT_ID(N'dbo.TR_AuditRecords_AppendOnly')) COLLATE Latin1_General_100_BIN2 = @definition
        AND DATALENGTH(OBJECT_DEFINITION(OBJECT_ID(N'dbo.TR_AuditRecords_AppendOnly'))) = DATALENGTH(@definition) THEN 1 ELSE 0 END),
    CASE WHEN OBJECT_ID(N'dbo.AuditRecords') IS NULL THEN NULL ELSE
        (SELECT COALESCE(SUM(CONVERT(bigint, used_page_count)) * 8192, 0) FROM sys.dm_db_partition_stats
         WHERE object_id = OBJECT_ID(N'dbo.AuditRecords')) END;
END
GO
GRANT EXECUTE ON [dbo].[usp_GetAuditHealth] TO [WorkerRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_AssertProviderDeletionResolutionAccess AS
BEGIN SET NOCOUNT ON; SELECT CAST(1 AS bit); END
GO
DENY EXECUTE ON [dbo].[usp_AssertProviderDeletionResolutionAccess] TO [AccountDeletionRecoveryRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_AssertProviderDeletionResolutionAccess] TO [AccountDeletionRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_AssertProviderDeletionResolutionAccess] TO [CoreRuntime] AS [dbo]
GO
GRANT EXECUTE ON [dbo].[usp_AssertProviderDeletionResolutionAccess] TO [DeletionRecoveryOperator] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_AssertProviderDeletionResolutionAccess] TO [OrganizationDeletionRecoveryRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_AssertProviderDeletionResolutionAccess] TO [OrganizationDeletionRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_AssertProviderDeletionResolutionAccess] TO [ProviderLogRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_AssertProviderDeletionResolutionAccess] TO [WorkerRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_UpdateOrganization
    @OrganizationId uniqueidentifier, @ExpectedVersion bigint, @Name nvarchar(max), @Archive bit,
    @Description nvarchar(max) = NULL, @UpdateDescription bit = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC dbo.usp_LockCore;
        IF @OrganizationId IS NULL OR @ExpectedVersion IS NULL OR @Archive IS NULL OR @UpdateDescription IS NULL
            OR (@Archive = 0 AND (@Name IS NULL OR DATALENGTH(@Name) > 400))
            OR DATALENGTH(@Description) > 2000
            THROW 51001, 'Invalid organization update parameters.', 1;
        UPDATE dbo.Organizations SET Name = CASE WHEN @Archive = 1 THEN Name ELSE @Name END,
            Description = CASE WHEN @Archive = 0 AND @UpdateDescription = 1 THEN @Description ELSE Description END,
            Status = CASE WHEN @Archive = 1 THEN N'archived' ELSE Status END, Version = Version + 1,
            ArchivedAt = CASE WHEN @Archive = 1 THEN TODATETIMEOFFSET(SYSUTCDATETIME(), '+00:00') ELSE ArchivedAt END
            WHERE Id = @OrganizationId AND Status = N'active' AND Version = @ExpectedVersion;
        IF @@ROWCOUNT <> 1 THROW 51002, 'Organization state changed.', 1;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
GRANT EXECUTE ON [dbo].[usp_UpdateOrganization] TO [CoreRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_ReserveOrganizationImagePurge
    @OrganizationId uniqueidentifier, @ExpectedVersion bigint, @OperationId uniqueidentifier,
    @Now datetimeoffset
AS
BEGIN
    SET NOCOUNT ON;
    IF @@TRANCOUNT <> 0 THROW 51300, 'Image purge requires an independent transaction.', 1;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC dbo.usp_LockCore;
        IF @OrganizationId IS NULL OR @OrganizationId = CONVERT(uniqueidentifier, 0x0)
            OR @OperationId IS NULL OR @OperationId = CONVERT(uniqueidentifier, 0x0)
            OR @ExpectedVersion IS NULL OR @Now IS NULL
            OR @Now < CONVERT(datetimeoffset, '0001-01-31T00:00:00+00:00')
            THROW 51301, 'Invalid image purge parameters.', 1;
        IF EXISTS (SELECT 1 FROM dbo.OrganizationImagePurgeIntents
            WHERE OrganizationId = @OrganizationId OR OperationId = @OperationId)
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM dbo.OrganizationImagePurgeIntents
                WHERE OrganizationId = @OrganizationId AND OperationId = @OperationId)
                THROW 51306, 'Image purge conflicts with an existing operation.', 1;
            IF NOT EXISTS (SELECT 1 FROM dbo.Organizations WHERE Id = @OrganizationId
                AND Status = N'archived' AND Version = @ExpectedVersion)
                THROW 51306, 'Image purge conflicts with organization state.', 1;
            COMMIT TRANSACTION;
            SELECT 1;
            RETURN;
        END;
        IF NOT EXISTS (SELECT 1 FROM dbo.Organizations
            WHERE Id = @OrganizationId AND Status = N'archived' AND Version = @ExpectedVersion
                AND ArchivedAt IS NOT NULL AND ArchivedAt <= DATEADD(day, -30, @Now)
                AND ArchivedAt <= DATEADD(day, -30, TODATETIMEOFFSET(SYSUTCDATETIME(), '+00:00')))
        BEGIN
            COMMIT TRANSACTION;
            SELECT 0;
            RETURN;
        END;
        INSERT dbo.OrganizationImagePurgeIntents (OrganizationId, OperationId)
            VALUES (@OrganizationId, @OperationId);
        COMMIT TRANSACTION;
        SELECT 1;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
GRANT EXECUTE ON [dbo].[usp_ReserveOrganizationImagePurge] TO [OrganizationDeletionRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_RemoveMembership
    @OrganizationId uniqueidentifier, @MembershipId uniqueidentifier, @ExpectedVersion bigint
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC dbo.usp_LockCore;
        DECLARE @UserId uniqueidentifier;
        IF @OrganizationId IS NULL OR @MembershipId IS NULL OR @ExpectedVersion IS NULL
            THROW 51001, 'Invalid foundation membership parameters.', 1;
        SELECT @UserId = UserId FROM dbo.Memberships
            WHERE Id = @MembershipId AND OrganizationId = @OrganizationId AND Version = @ExpectedVersion;
        IF @UserId IS NULL
            THROW 51002, 'Membership is unavailable or its version has changed.', 1;
        IF EXISTS (SELECT 1 FROM dbo.Organizations WHERE Id = @OrganizationId AND OwnerUserId = @UserId)
            THROW 51003, 'The designated owner membership cannot be removed.', 1;
        
        DELETE dbo.Memberships WHERE Id = @MembershipId;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
GRANT EXECUTE ON [dbo].[usp_RemoveMembership] TO [CoreRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_ListOrganizationDeletionCandidates
    @Now datetimeoffset, @Limit int
AS
BEGIN
    SET NOCOUNT ON;
    IF @@TRANCOUNT <> 0 THROW 51006, 'Candidate reads require an independent transaction.', 1;
    IF @Now IS NULL OR @Now < CONVERT(datetimeoffset, '0001-01-31T00:00:00+00:00')
        OR @Limit IS NULL OR @Limit < 1 OR @Limit > 100
        THROW 51001, 'Invalid organization deletion parameters.', 1;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC dbo.usp_LockCore;
        DECLARE @candidates TABLE (Id uniqueidentifier, Version bigint, ArchivedAt datetimeoffset);
        INSERT @candidates
            SELECT TOP (@Limit) Id, Version, ArchivedAt FROM dbo.Organizations
            WHERE Status = N'archived' AND ArchivedAt IS NOT NULL
                AND ArchivedAt <= DATEADD(day, -30, @Now)
                AND ArchivedAt <= DATEADD(day, -30, TODATETIMEOFFSET(SYSUTCDATETIME(), '+00:00'))
            ORDER BY ArchivedAt, Id;
        COMMIT TRANSACTION;
        SELECT Id, Version FROM @candidates ORDER BY ArchivedAt, Id;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
GRANT EXECUTE ON [dbo].[usp_ListOrganizationDeletionCandidates] TO [OrganizationDeletionRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_CompleteOrganizationImagePurge
    @OrganizationId uniqueidentifier, @OperationId uniqueidentifier
AS
BEGIN
    SET NOCOUNT ON;
    IF @@TRANCOUNT <> 0 THROW 51300, 'Image purge requires an independent transaction.', 1;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC dbo.usp_LockCore;
        IF @OrganizationId IS NULL OR @OperationId IS NULL
            OR @OrganizationId = CONVERT(uniqueidentifier, 0x0)
            OR @OperationId = CONVERT(uniqueidentifier, 0x0)
            THROW 51301, 'Invalid image purge parameters.', 1;
        IF NOT EXISTS (SELECT 1 FROM dbo.OrganizationImagePurgeIntents i
            JOIN dbo.Organizations o ON o.Id = i.OrganizationId
            WHERE i.OrganizationId = @OrganizationId AND i.OperationId = @OperationId AND o.Status = N'archived')
            THROW 51306, 'Image purge intent is unavailable.', 1;
        DELETE dbo.OrganizationImageSlots WHERE OrganizationId = @OrganizationId;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
GRANT EXECUTE ON [dbo].[usp_CompleteOrganizationImagePurge] TO [OrganizationDeletionRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_CheckOrganizationImagePurge
    @OrganizationId uniqueidentifier, @OperationId uniqueidentifier
AS
BEGIN
    SET NOCOUNT ON;
    IF @@TRANCOUNT <> 0 THROW 51300, 'Image purge requires an independent transaction.', 1;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC dbo.usp_LockCore;
        IF @OrganizationId IS NULL OR @OperationId IS NULL
            OR @OrganizationId = CONVERT(uniqueidentifier, 0x0)
            OR @OperationId = CONVERT(uniqueidentifier, 0x0)
            THROW 51301, 'Invalid image purge parameters.', 1;
        DECLARE @Reserved bit = CASE WHEN EXISTS (
            SELECT 1 FROM dbo.OrganizationImagePurgeIntents i
            JOIN dbo.Organizations o ON o.Id = i.OrganizationId
            WHERE i.OrganizationId = @OrganizationId AND i.OperationId = @OperationId AND o.Status = N'archived'
        ) THEN 1 ELSE 0 END;
        COMMIT TRANSACTION;
        SELECT @Reserved;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
GRANT EXECUTE ON [dbo].[usp_CheckOrganizationImagePurge] TO [OrganizationDeletionRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_ChangeMembershipRole
    @OrganizationId uniqueidentifier, @MembershipId uniqueidentifier,
    @ExpectedVersion bigint, @RoleCode nvarchar(max)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC dbo.usp_LockCore;
        IF @OrganizationId IS NULL OR @MembershipId IS NULL OR @ExpectedVersion IS NULL
    THROW 51001, 'Invalid foundation membership parameters.', 1;
EXEC dbo.usp_ValidateMemberRole @OrganizationId, @RoleCode;
IF NOT EXISTS (SELECT 1 FROM dbo.Memberships WHERE Id = @MembershipId
    AND OrganizationId = @OrganizationId AND Version = @ExpectedVersion AND RoleCode <> N'Owner')
    THROW 51002, 'Membership is unavailable, protected, or its version has changed.', 1;
UPDATE dbo.Memberships SET RoleCode = @RoleCode, Version = Version + 1
    WHERE Id = @MembershipId AND RoleCode <> @RoleCode COLLATE Latin1_General_100_BIN2;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
GRANT EXECUTE ON [dbo].[usp_ChangeMembershipRole] TO [CoreRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_LockCore
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM sys.dm_exec_sessions WHERE session_id = @@SPID AND transaction_isolation_level = 5)
        THROW 51007, 'Snapshot isolation is not supported for foundation mutations.', 1;
    DECLARE @result int;
    EXEC @result = sys.sp_getapplock @Resource = N'Identity.Database.Core', @LockMode = 'Exclusive',
        @LockOwner = 'Transaction', @LockTimeout = 30000, @DbPrincipal = 'public';
    IF @result < 0 THROW 51000, 'Could not acquire the foundation mutation lock.', 1;
END
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_ValidateMemberRole
    @OrganizationId uniqueidentifier, @RoleCode nvarchar(max)
AS
BEGIN
    SET NOCOUNT ON;
    IF @OrganizationId IS NULL OR @RoleCode IS NULL OR DATALENGTH(@RoleCode) > 128
        OR DATALENGTH(@RoleCode) <> DATALENGTH(RTRIM(@RoleCode))
        OR @RoleCode COLLATE Latin1_General_100_BIN2 NOT IN (N'Admin', N'Member')
        OR NOT EXISTS (SELECT 1 FROM dbo.Roles WHERE Code = @RoleCode COLLATE Latin1_General_100_BIN2)
        OR NOT EXISTS (SELECT 1 FROM dbo.Organizations WHERE Id = @OrganizationId AND Status = N'active')
        THROW 51001, 'Invalid foundation role or organization.', 1;
END
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_AcquireDeletionRecoveryBarrier
AS
BEGIN
    SET NOCOUNT ON;
    IF @@TRANCOUNT <> 0 OR (2 & @@OPTIONS) = 2
        THROW 51440, 'The deletion recovery barrier requires an independent session.', 1;
    DECLARE @lock int;
    EXEC @lock = sys.sp_getapplock @Resource = N'Identity.AuditRetention', @LockMode = 'Exclusive',
        @LockOwner = 'Session', @LockTimeout = 30000, @DbPrincipal = 'public';
    IF @lock < 0 THROW 51441, 'Could not acquire the deletion recovery barrier.', 1;
    SELECT CONVERT(bit, 1);
END

GO
GRANT EXECUTE ON [dbo].[usp_AcquireDeletionRecoveryBarrier] TO [AuditCleanupOperator] AS [dbo]
GO
GRANT EXECUTE ON [dbo].[usp_AcquireDeletionRecoveryBarrier] TO [DeletionRecoveryOperator] AS [dbo]
GO
GRANT EXECUTE ON [dbo].[usp_AcquireDeletionRecoveryBarrier] TO [OrganizationDeletionRecoveryRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_AcquireAuditHoldBarrier
AS
BEGIN
    SET NOCOUNT ON;
    IF @@TRANCOUNT <> 0 OR (2 & @@OPTIONS) = 2
        THROW 51430, 'The audit hold barrier requires an independent session.', 1;
    DECLARE @lock int;
    EXEC @lock = sys.sp_getapplock @Resource = N'Identity.AuditRetention', @LockMode = 'Exclusive',
        @LockOwner = 'Session', @LockTimeout = 30000, @DbPrincipal = 'public';
    IF @lock < 0 THROW 51431, 'Could not acquire the audit hold barrier.', 1;
    SELECT CONVERT(bit, 1);
END

GO
DENY EXECUTE ON [dbo].[usp_AcquireAuditHoldBarrier] TO [AccountDeletionRecoveryRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_AcquireAuditHoldBarrier] TO [AccountDeletionRuntime] AS [dbo]
GO
GRANT EXECUTE ON [dbo].[usp_AcquireAuditHoldBarrier] TO [AuditHoldOperator] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_AcquireAuditHoldBarrier] TO [CoreRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_AcquireAuditHoldBarrier] TO [OrganizationDeletionRecoveryRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_AcquireAuditHoldBarrier] TO [OrganizationDeletionRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_AcquireAuditHoldBarrier] TO [ProviderLogRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_AcquireAuditHoldBarrier] TO [WorkerRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_TransferOwnership
    @OrganizationId uniqueidentifier, @CurrentOwnerUserId uniqueidentifier,
    @TargetUserId uniqueidentifier, @ExpectedVersion bigint
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC dbo.usp_LockCore;
        IF @OrganizationId IS NULL OR @CurrentOwnerUserId IS NULL OR @TargetUserId IS NULL
    OR @ExpectedVersion IS NULL OR @CurrentOwnerUserId = @TargetUserId
    THROW 51001, 'Invalid foundation ownership parameters.', 1;
IF NOT EXISTS (
    SELECT 1 FROM dbo.Organizations o
    JOIN dbo.Users u ON u.Id = o.OwnerUserId AND u.Status = N'active'
    JOIN dbo.Memberships m ON m.OrganizationId = o.Id AND m.UserId = o.OwnerUserId
        AND m.RoleCode = N'Owner' AND m.IsActive = 1
    WHERE o.Id = @OrganizationId AND o.OwnerUserId = @CurrentOwnerUserId
        AND o.Status = N'active' AND o.Version = @ExpectedVersion)
    THROW 51005, 'The organization or current owner is unavailable, or its version has changed.', 1;
IF NOT EXISTS (
    SELECT 1 FROM dbo.Memberships m JOIN dbo.Users u ON u.Id = m.UserId
    WHERE m.OrganizationId = @OrganizationId AND m.UserId = @TargetUserId
        AND m.IsActive = 1 AND u.Status = N'active' AND m.RoleCode <> N'Owner')
    THROW 51006, 'The proposed owner is not an active member.', 1;
UPDATE dbo.Memberships SET RoleCode = N'Admin', Version = Version + 1
    WHERE OrganizationId = @OrganizationId AND UserId = @CurrentOwnerUserId;
UPDATE dbo.Memberships SET RoleCode = N'Owner', Version = Version + 1
    WHERE OrganizationId = @OrganizationId AND UserId = @TargetUserId;
UPDATE dbo.Organizations SET OwnerUserId = @TargetUserId, Version = Version + 1
    WHERE Id = @OrganizationId;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
GRANT EXECUTE ON [dbo].[usp_TransferOwnership] TO [CoreRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_RestoreOrganization
    @OrganizationId uniqueidentifier, @OwnerUserId uniqueidentifier, @ExpectedVersion bigint
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC dbo.usp_LockCore;
            IF EXISTS (SELECT 1 FROM dbo.OrganizationImagePurgeIntents WHERE OrganizationId = @OrganizationId)
                THROW 51306, 'Organization purge is in progress.', 1;
        IF @OrganizationId IS NULL OR @OwnerUserId IS NULL OR @ExpectedVersion IS NULL
            THROW 51001, 'Invalid organization restore parameters.', 1;
        IF NOT EXISTS (
            SELECT 1 FROM dbo.Organizations o
            JOIN dbo.Users u ON u.Id = o.OwnerUserId AND u.Status = N'active'
            JOIN dbo.Memberships m ON m.OrganizationId = o.Id AND m.UserId = o.OwnerUserId
                AND m.RoleCode = N'Owner' AND m.IsActive = 1
            WHERE o.Id = @OrganizationId AND o.OwnerUserId = @OwnerUserId
                AND o.Status = N'archived' AND o.Version = @ExpectedVersion)
            THROW 51002, 'Organization state changed.', 1;
        UPDATE dbo.Organizations SET Status = N'active', Version = Version + 1, ArchivedAt = NULL
            WHERE Id = @OrganizationId;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
GRANT EXECUTE ON [dbo].[usp_RestoreOrganization] TO [CoreRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_CreateUserAndOrganization
    @UserId uniqueidentifier, @Email nvarchar(max),
    @NormalizedEmail nvarchar(max), @OrganizationId uniqueidentifier,
    @OrganizationName nvarchar(max), @MembershipId uniqueidentifier, @Description nvarchar(max) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC dbo.usp_LockCore;
        IF @UserId IS NULL OR @OrganizationId IS NULL OR @MembershipId IS NULL
    
    OR @Email IS NULL OR DATALENGTH(@Email) > 640
    OR @NormalizedEmail IS NULL OR DATALENGTH(@NormalizedEmail) > 640
    OR @OrganizationName IS NULL OR DATALENGTH(@OrganizationName) > 400 OR DATALENGTH(@Description) > 2000
    THROW 51001, 'Invalid foundation creation parameters.', 1;
INSERT dbo.Users (Id, Status, Email, NormalizedEmail, DisplayName)
    VALUES (@UserId, N'active', @Email, @NormalizedEmail, @Email);
INSERT dbo.Organizations (Id, Name, Status, OwnerUserId, Description)
    VALUES (@OrganizationId, @OrganizationName, N'active', @UserId, @Description);
INSERT dbo.Memberships (Id, OrganizationId, UserId, RoleCode, IsActive)
    VALUES (@MembershipId, @OrganizationId, @UserId, N'Owner', 1);
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
GRANT EXECUTE ON [dbo].[usp_CreateUserAndOrganization] TO [CoreRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_CreateUserAndMembership
    @UserId uniqueidentifier, @Email nvarchar(max),
    @NormalizedEmail nvarchar(max), @OrganizationId uniqueidentifier,
    @MembershipId uniqueidentifier, @RoleCode nvarchar(max)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC dbo.usp_LockCore;
        IF @UserId IS NULL OR @OrganizationId IS NULL OR @MembershipId IS NULL
    
    OR @Email IS NULL OR DATALENGTH(@Email) > 640
    OR @NormalizedEmail IS NULL OR DATALENGTH(@NormalizedEmail) > 640
    THROW 51001, 'Invalid foundation creation parameters.', 1;
EXEC dbo.usp_ValidateMemberRole @OrganizationId, @RoleCode;
INSERT dbo.Users (Id, Status, Email, NormalizedEmail, DisplayName)
    VALUES (@UserId, N'active', @Email, @NormalizedEmail, @Email);
INSERT dbo.Memberships (Id, OrganizationId, UserId, RoleCode, IsActive)
    VALUES (@MembershipId, @OrganizationId, @UserId, @RoleCode, 1);
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
GRANT EXECUTE ON [dbo].[usp_CreateUserAndMembership] TO [CoreRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_CreateOrganization
    @UserId uniqueidentifier, @OrganizationId uniqueidentifier,
    @OrganizationName nvarchar(max), @MembershipId uniqueidentifier, @Description nvarchar(max) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC dbo.usp_LockCore;
        IF @UserId IS NULL OR @OrganizationId IS NULL OR @MembershipId IS NULL
    OR @OrganizationName IS NULL OR DATALENGTH(@OrganizationName) > 400 OR DATALENGTH(@Description) > 2000
    OR NOT EXISTS (SELECT 1 FROM dbo.Users WHERE Id = @UserId AND Status = N'active')
    THROW 51001, 'Invalid foundation creation parameters.', 1;
INSERT dbo.Organizations (Id, Name, Status, OwnerUserId, Description)
    VALUES (@OrganizationId, @OrganizationName, N'active', @UserId, @Description);
INSERT dbo.Memberships (Id, OrganizationId, UserId, RoleCode, IsActive)
    VALUES (@MembershipId, @OrganizationId, @UserId, N'Owner', 1);
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
GRANT EXECUTE ON [dbo].[usp_CreateOrganization] TO [CoreRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_CheckUserImagePurge
    @UserId uniqueidentifier, @OperationId uniqueidentifier
AS
BEGIN
    SET NOCOUNT ON;
    IF @@TRANCOUNT <> 0 THROW 51300, 'Image purge requires an independent transaction.', 1;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC dbo.usp_LockCore;
        IF @UserId IS NULL OR @OperationId IS NULL
            OR @UserId = CONVERT(uniqueidentifier, 0x0)
            OR @OperationId = CONVERT(uniqueidentifier, 0x0)
            THROW 51301, 'Invalid image purge parameters.', 1;
        IF NOT EXISTS (SELECT 1 FROM dbo.AccountDeletionRequests r
            JOIN dbo.Users u ON u.Id = r.UserId
            WHERE r.UserId = @UserId AND r.OperationId = @OperationId
                AND r.Completed = 0 AND u.Status = N'disabled')
            BEGIN COMMIT TRANSACTION; SELECT CONVERT(bit, 0); RETURN; END;
        COMMIT TRANSACTION; SELECT CONVERT(bit, 1);
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
GRANT EXECUTE ON [dbo].[usp_CheckUserImagePurge] TO [AccountDeletionRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_AddMembership
    @UserId uniqueidentifier, @OrganizationId uniqueidentifier,
    @MembershipId uniqueidentifier, @RoleCode nvarchar(max)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC dbo.usp_LockCore;
        IF @UserId IS NULL OR @OrganizationId IS NULL OR @MembershipId IS NULL
    OR NOT EXISTS (SELECT 1 FROM dbo.Users WHERE Id = @UserId AND Status = N'active')
    THROW 51001, 'Invalid foundation membership parameters.', 1;
EXEC dbo.usp_ValidateMemberRole @OrganizationId, @RoleCode;
INSERT dbo.Memberships (Id, OrganizationId, UserId, RoleCode, IsActive)
    VALUES (@MembershipId, @OrganizationId, @UserId, @RoleCode, 1);
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
GRANT EXECUTE ON [dbo].[usp_AddMembership] TO [CoreRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_ReadPendingImage
    @Kind tinyint, @OwnerId uniqueidentifier, @OperationId uniqueidentifier
AS
BEGIN
    SET NOCOUNT ON;
    IF @@TRANCOUNT <> 0 THROW 51300, 'Image recovery requires an independent transaction.', 1;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC dbo.usp_LockCore;
        IF @Kind IS NULL OR @Kind NOT IN (0, 1) OR @OwnerId IS NULL
            OR @OwnerId = CONVERT(uniqueidentifier, 0x0) OR @OperationId IS NULL
            OR @OperationId = CONVERT(uniqueidentifier, 0x0)
            THROW 51301, 'Invalid image recovery parameters.', 1;
        DECLARE @Content varbinary(max);
        IF @Kind = 0
            SELECT @Content = s.PendingContent FROM dbo.UserImageSlots s JOIN dbo.Users u ON u.Id = s.UserId
                WHERE s.UserId = @OwnerId AND s.PendingOperationId = @OperationId AND u.Status = N'active';
        ELSE
            SELECT @Content = s.PendingContent FROM dbo.OrganizationImageSlots s
                JOIN dbo.Organizations o ON o.Id = s.OrganizationId
                WHERE s.OrganizationId = @OwnerId AND s.PendingOperationId = @OperationId
                    AND o.Status IN (N'active', N'archived')
                    AND NOT EXISTS (SELECT 1 FROM dbo.OrganizationImagePurgeIntents i
                        WHERE i.OrganizationId = s.OrganizationId);
        COMMIT TRANSACTION;
        SELECT @Content AS Content;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
GRANT EXECUTE ON [dbo].[usp_ReadPendingImage] TO [ApiRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_ListPendingImages
    @AfterKind tinyint = NULL, @AfterOwnerId uniqueidentifier = NULL, @Limit int
AS
BEGIN
    SET NOCOUNT ON;
    IF @Limit IS NULL OR @Limit NOT BETWEEN 1 AND 100
        OR (@AfterKind IS NULL AND @AfterOwnerId IS NOT NULL)
        OR (@AfterKind IS NOT NULL AND (@AfterKind NOT IN (0, 1) OR @AfterOwnerId IS NULL
            OR @AfterOwnerId = CONVERT(uniqueidentifier, 0x0)))
        THROW 51301, 'Invalid image recovery pagination.', 1;
    SELECT TOP (@Limit) Kind, OwnerId, OperationId FROM (
        SELECT CONVERT(tinyint, 0) AS Kind, s.UserId AS OwnerId, s.PendingOperationId AS OperationId
            FROM dbo.UserImageSlots s JOIN dbo.Users u ON u.Id = s.UserId
            WHERE s.PendingOperationId IS NOT NULL AND u.Status = N'active'
        UNION ALL
        SELECT CONVERT(tinyint, 1), s.OrganizationId, s.PendingOperationId
            FROM dbo.OrganizationImageSlots s JOIN dbo.Organizations o ON o.Id = s.OrganizationId
            WHERE s.PendingOperationId IS NOT NULL AND o.Status IN (N'active', N'archived')
                AND NOT EXISTS (SELECT 1 FROM dbo.OrganizationImagePurgeIntents i
                    WHERE i.OrganizationId = s.OrganizationId)
    ) AS pending
    WHERE @AfterKind IS NULL OR Kind > @AfterKind OR (Kind = @AfterKind AND OwnerId > @AfterOwnerId)
    ORDER BY Kind, OwnerId;
END
GO
GRANT EXECUTE ON [dbo].[usp_ListPendingImages] TO [ApiRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_ListImageRecoveryEvidence
    @AfterKind tinyint = NULL, @AfterOwnerId uniqueidentifier = NULL, @Limit int
AS
BEGIN
    SET NOCOUNT ON;
    IF @Limit IS NULL OR @Limit NOT BETWEEN 1 AND 100
        OR (@AfterKind IS NULL AND @AfterOwnerId IS NOT NULL)
        OR (@AfterKind IS NOT NULL AND (@AfterKind NOT IN (0, 1) OR @AfterOwnerId IS NULL
            OR @AfterOwnerId = CONVERT(uniqueidentifier, 0x0)))
        THROW 51301, 'Invalid image evidence pagination.', 1;
    SELECT TOP (@Limit) Kind, OwnerId, HasImage, Pending, BlobVersionId, BlobContentSha256 FROM (
        SELECT CONVERT(tinyint, 0) AS Kind, UserId AS OwnerId, HasImage,
            CONVERT(bit, CASE WHEN PendingOperationId IS NULL THEN 0 ELSE 1 END) AS Pending,
            BlobVersionId, BlobContentSha256
            FROM dbo.UserImageSlots
        UNION ALL
        SELECT CONVERT(tinyint, 1), OrganizationId, HasImage,
            CONVERT(bit, CASE WHEN PendingOperationId IS NULL THEN 0 ELSE 1 END),
            BlobVersionId, BlobContentSha256
            FROM dbo.OrganizationImageSlots
    ) AS slots
    WHERE @AfterKind IS NULL OR Kind > @AfterKind OR (Kind = @AfterKind AND OwnerId > @AfterOwnerId)
    ORDER BY Kind, OwnerId;
END
GO
GRANT EXECUTE ON [dbo].[usp_ListImageRecoveryEvidence] TO [ImageRecoveryEvidenceReader] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_ImageRecoverySlotExists @Kind tinyint, @OwnerId uniqueidentifier
AS
BEGIN
    SET NOCOUNT ON;
    IF @Kind IS NULL OR @Kind NOT IN (0, 1) OR @OwnerId IS NULL
        OR @OwnerId = CONVERT(uniqueidentifier, 0x0)
        THROW 51301, 'Invalid image evidence owner.', 1;
    DECLARE @Exists bit = 0;
    IF @Kind = 0 AND EXISTS (SELECT 1 FROM dbo.UserImageSlots WHERE UserId = @OwnerId) SET @Exists = 1;
    IF @Kind = 1 AND EXISTS (SELECT 1 FROM dbo.OrganizationImageSlots WHERE OrganizationId = @OwnerId) SET @Exists = 1;
    SELECT @Exists;
END
GO
GRANT EXECUTE ON [dbo].[usp_ImageRecoverySlotExists] TO [ImageRecoveryEvidenceReader] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_HasSlotUserImagePurge
    @UserId uniqueidentifier, @OperationId uniqueidentifier
AS
BEGIN
    SET NOCOUNT ON;
    IF @@TRANCOUNT <> 0 THROW 51300, 'Image purge requires an independent transaction.', 1;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC dbo.usp_LockCore;
        IF @UserId IS NULL OR @OperationId IS NULL
            OR @UserId = CONVERT(uniqueidentifier, 0x0)
            OR @OperationId = CONVERT(uniqueidentifier, 0x0)
            THROW 51301, 'Invalid image purge parameters.', 1;
        IF NOT EXISTS (SELECT 1 FROM dbo.AccountDeletionRequests r
            JOIN dbo.Users u ON u.Id = r.UserId
            WHERE r.UserId = @UserId AND r.OperationId = @OperationId
                AND r.Completed = 0 AND u.Status = N'disabled')
            THROW 51306, 'Account image purge request is unavailable.', 1;
        DECLARE @HasSlot bit = CASE WHEN EXISTS (SELECT 1 FROM dbo.UserImageSlots WHERE UserId = @UserId) THEN 1 ELSE 0 END; COMMIT TRANSACTION; SELECT @HasSlot;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
GRANT EXECUTE ON [dbo].[usp_HasSlotUserImagePurge] TO [AccountDeletionRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_CompleteUserImagePurge
    @UserId uniqueidentifier, @OperationId uniqueidentifier
AS
BEGIN
    SET NOCOUNT ON;
    IF @@TRANCOUNT <> 0 THROW 51300, 'Image purge requires an independent transaction.', 1;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC dbo.usp_LockCore;
        IF @UserId IS NULL OR @OperationId IS NULL
            OR @UserId = CONVERT(uniqueidentifier, 0x0)
            OR @OperationId = CONVERT(uniqueidentifier, 0x0)
            THROW 51301, 'Invalid image purge parameters.', 1;
        IF NOT EXISTS (SELECT 1 FROM dbo.AccountDeletionRequests r
            JOIN dbo.Users u ON u.Id = r.UserId
            WHERE r.UserId = @UserId AND r.OperationId = @OperationId
                AND r.Completed = 0 AND u.Status = N'disabled')
            THROW 51306, 'Account image purge request is unavailable.', 1;
        DELETE dbo.UserImageSlots WHERE UserId = @UserId; COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
GRANT EXECUTE ON [dbo].[usp_CompleteUserImagePurge] TO [AccountDeletionRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_CompleteImage
    @Kind tinyint, @OwnerId uniqueidentifier, @OperationId uniqueidentifier, @BlobVersionId nvarchar(max) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF @@TRANCOUNT <> 0 THROW 51300, 'Image recovery requires an independent transaction.', 1;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC dbo.usp_LockCore;
        IF @Kind IS NULL OR @Kind NOT IN (0, 1) OR @OwnerId IS NULL
            OR @OwnerId = CONVERT(uniqueidentifier, 0x0) OR @OperationId IS NULL
            OR @OperationId = CONVERT(uniqueidentifier, 0x0)
            THROW 51301, 'Invalid image recovery parameters.', 1;
        IF @BlobVersionId IS NOT NULL AND
    (DATALENGTH(@BlobVersionId) > 512 OR LTRIM(RTRIM(@BlobVersionId)) = N'')
    THROW 51301, 'Invalid blob version identifier.', 1;
        IF @Kind = 0
            UPDATE dbo.UserImageSlots SET HasImage = CASE WHEN DATALENGTH(PendingContent) > 0 THEN 1 ELSE 0 END,
                PendingContent = NULL, PendingOperationId = NULL, BlobVersionId = @BlobVersionId, BlobContentSha256 = HASHBYTES('SHA2_256', PendingContent)
                WHERE UserId = @OwnerId AND PendingOperationId = @OperationId;
        ELSE
            UPDATE dbo.OrganizationImageSlots SET HasImage = CASE WHEN DATALENGTH(PendingContent) > 0 THEN 1 ELSE 0 END,
                PendingContent = NULL, PendingOperationId = NULL, BlobVersionId = @BlobVersionId, BlobContentSha256 = HASHBYTES('SHA2_256', PendingContent)
                WHERE OrganizationId = @OwnerId AND PendingOperationId = @OperationId;
        DECLARE @Updated bit = CASE WHEN @@ROWCOUNT = 1 THEN 1 ELSE 0 END;
        COMMIT TRANSACTION;
        SELECT @Updated AS Updated;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
GRANT EXECUTE ON [dbo].[usp_CompleteImage] TO [ApiRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_VerifyOrganizationDeletion
    @OrganizationId uniqueidentifier, @OperationId uniqueidentifier
AS
BEGIN
    SET NOCOUNT ON;
    IF @@TRANCOUNT <> 0 THROW 51006, 'Organization deletion recovery requires an independent transaction.', 1;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC dbo.usp_LockCore;
        IF @OrganizationId IS NULL OR @OperationId IS NULL
            OR @OrganizationId = CONVERT(uniqueidentifier, 0x0)
            OR @OperationId = CONVERT(uniqueidentifier, 0x0)
            THROW 51001, 'Invalid organization deletion parameters.', 1;
        DECLARE @same bit = 0, @conflict bit = 0;
        IF EXISTS (SELECT 1 FROM dbo.OrganizationDeletionMarkers
            WHERE OperationId = @OperationId AND OrganizationId = @OrganizationId)
            SET @same = 1;
        IF EXISTS (SELECT 1 FROM dbo.OrganizationDeletionMarkers
            WHERE (OperationId = @OperationId AND OrganizationId <> @OrganizationId)
               OR (OrganizationId = @OrganizationId AND OperationId <> @OperationId))
            SET @conflict = 1;
        IF @same = 1 AND (EXISTS (SELECT 1 FROM dbo.Organizations WHERE Id = @OrganizationId)
            OR EXISTS (SELECT 1 FROM dbo.Memberships WHERE OrganizationId = @OrganizationId)
            OR EXISTS (SELECT 1 FROM dbo.Invitations WHERE OrganizationId = @OrganizationId)
            OR EXISTS (SELECT 1 FROM dbo.OutboxSecrets WHERE OrganizationId = @OrganizationId)
            OR NOT EXISTS (SELECT 1 FROM dbo.AuditOrganizations WHERE Id = @OrganizationId))
            SET @conflict = 1;
        DECLARE @result int = CASE WHEN @conflict = 1 THEN 2 WHEN @same = 1 THEN 1 ELSE 0 END;
        COMMIT TRANSACTION;
        SELECT @result;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
GRANT EXECUTE ON [dbo].[usp_VerifyOrganizationDeletion] TO [OrganizationDeletionRecoveryRuntime] AS [dbo]
GO
GRANT EXECUTE ON [dbo].[usp_VerifyOrganizationDeletion] TO [OrganizationDeletionRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_DeleteArchivedOrganization
    @OrganizationId uniqueidentifier, @ExpectedVersion bigint, @Now datetimeoffset,
    @OperationId uniqueidentifier, @Verify tinyint = 0
AS
BEGIN
    SET NOCOUNT ON;
    IF @@TRANCOUNT <> 0
        THROW 51006, 'Organization deletion requires an independent transaction.', 1;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC dbo.usp_LockCore;
        IF @OrganizationId IS NULL OR @OperationId IS NULL OR @Verify IS NULL OR @Verify > 2
            OR @OrganizationId = CONVERT(uniqueidentifier, 0x0)
            OR @OperationId = CONVERT(uniqueidentifier, 0x0)
            THROW 51001, 'Invalid organization deletion parameters.', 1;
        IF @Verify = 2
        BEGIN
            DECLARE @markers TABLE (OperationId uniqueidentifier, OrganizationId uniqueidentifier);
            INSERT @markers SELECT OperationId, OrganizationId FROM dbo.OrganizationDeletionMarkers;
            COMMIT TRANSACTION;
            SELECT OperationId, OrganizationId FROM @markers;
            RETURN;
        END;
        DECLARE @same bit = 0, @conflict bit = 0;
        IF EXISTS (SELECT 1 FROM dbo.OrganizationDeletionMarkers
            WHERE OperationId = @OperationId AND OrganizationId = @OrganizationId)
            SET @same = 1;
        IF EXISTS (SELECT 1 FROM dbo.OrganizationDeletionMarkers
            WHERE (OperationId = @OperationId AND OrganizationId <> @OrganizationId)
               OR (OrganizationId = @OrganizationId AND OperationId <> @OperationId))
            SET @conflict = 1;
        IF @same = 1 AND (EXISTS (SELECT 1 FROM dbo.Organizations WHERE Id = @OrganizationId)
            OR EXISTS (SELECT 1 FROM dbo.Memberships WHERE OrganizationId = @OrganizationId)
            OR EXISTS (SELECT 1 FROM dbo.Invitations WHERE OrganizationId = @OrganizationId)
            OR EXISTS (SELECT 1 FROM dbo.OutboxSecrets WHERE OrganizationId = @OrganizationId)
            OR NOT EXISTS (SELECT 1 FROM dbo.AuditOrganizations WHERE Id = @OrganizationId))
            SET @conflict = 1;
        IF @Verify = 1
        BEGIN
            COMMIT TRANSACTION;
            SELECT CASE WHEN @conflict = 1 THEN 2 WHEN @same = 1 THEN 1 ELSE 0 END;
            RETURN;
        END;
        IF @conflict = 1 THROW 51002, 'Organization deletion marker conflicts with database state.', 1;
        IF @same = 1
        BEGIN
            COMMIT TRANSACTION;
            SELECT 1;
            RETURN;
        END;
        IF @ExpectedVersion IS NULL OR @Now IS NULL
            THROW 51001, 'Invalid organization deletion parameters.', 1;
        SET @Now = SWITCHOFFSET(@Now, '+00:00');
        IF @Now < CONVERT(datetimeoffset, '0001-01-31T00:00:00+00:00')
            THROW 51001, 'Invalid organization deletion parameters.', 1;
        IF NOT EXISTS (
            SELECT 1 FROM dbo.Organizations WITH (UPDLOCK, HOLDLOCK)
            WHERE Id = @OrganizationId AND Status = N'archived' AND Version = @ExpectedVersion
                AND ArchivedAt IS NOT NULL AND ArchivedAt <= DATEADD(day, -30, @Now)
                AND ArchivedAt <= DATEADD(day, -30, TODATETIMEOFFSET(SYSUTCDATETIME(), '+00:00')))
        BEGIN
            COMMIT TRANSACTION;
            SELECT 0;
            RETURN;
        END;
        IF EXISTS (SELECT 1 FROM dbo.OrganizationImagePurgeIntents
                WHERE OrganizationId = @OrganizationId AND OperationId <> @OperationId)
                THROW 51306, 'Organization image purge conflicts with deletion.', 1;
            DELETE dbo.OutboxSecrets WHERE OrganizationId = @OrganizationId;
        DELETE dbo.Invitations WHERE OrganizationId = @OrganizationId;
        DELETE dbo.Memberships WHERE OrganizationId = @OrganizationId;
        DELETE dbo.Organizations WHERE Id = @OrganizationId AND Version = @ExpectedVersion;
        IF @@ROWCOUNT <> 1 THROW 51002, 'Organization state changed.', 1;
        INSERT dbo.OrganizationDeletionMarkers (OperationId, OrganizationId)
            VALUES (@OperationId, @OrganizationId);
        COMMIT TRANSACTION;
        SELECT 1;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
GRANT EXECUTE ON [dbo].[usp_DeleteArchivedOrganization] TO [OrganizationDeletionRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_VerifyAccountDeletion
    @OperationId uniqueidentifier, @UserId uniqueidentifier
AS
BEGIN
    SET NOCOUNT ON;
    IF @@TRANCOUNT <> 0 THROW 51100, 'Account deletion recovery requires an independent transaction.', 1;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC dbo.usp_LockCore;
        IF @OperationId IS NULL OR @OperationId = CONVERT(uniqueidentifier, 0x0)
            OR @UserId IS NULL OR @UserId = CONVERT(uniqueidentifier, 0x0)
            THROW 51101, 'Invalid account deletion parameters.', 1;
        IF EXISTS (SELECT 1 FROM dbo.AccountDeletionRequests
            WHERE (OperationId = @OperationId AND UserId <> @UserId)
               OR (UserId = @UserId AND OperationId <> @OperationId))
            THROW 51102, 'Account deletion operation conflicts with database state.', 1;
        IF EXISTS (SELECT 1 FROM dbo.AccountDeletionRequests r LEFT JOIN dbo.Users u ON u.Id = r.UserId
            WHERE r.OperationId = @OperationId AND r.UserId = @UserId AND (u.Id IS NULL OR u.Status <> N'disabled'
OR NOT EXISTS (SELECT 1 FROM dbo.AccountDeletionIdentityLinks s WHERE s.OperationId = r.OperationId)
OR EXISTS (SELECT 1 FROM dbo.AccountDeletionIdentityLinks s
    LEFT JOIN dbo.ExternalIdentities i ON i.Id = s.ExternalIdentityId
    WHERE s.OperationId = r.OperationId AND
        (i.Id IS NULL OR i.UserId <> r.UserId OR i.Issuer <> s.Issuer OR i.Subject <> s.Subject))
OR EXISTS (SELECT 1 FROM dbo.ExternalIdentities i WHERE i.UserId = r.UserId AND NOT EXISTS
    (SELECT 1 FROM dbo.AccountDeletionIdentityLinks s WHERE s.OperationId = r.OperationId
        AND s.ExternalIdentityId = i.Id AND s.Issuer = i.Issuer AND s.Subject = i.Subject))
OR EXISTS (SELECT 1 FROM dbo.Organizations o WHERE o.OwnerUserId = r.UserId)
OR (r.Completed = 1 AND
    (EXISTS (SELECT 1 FROM dbo.Memberships m WHERE m.UserId = r.UserId)
     
     
     OR u.DisplayName IS NOT NULL OR DATALENGTH(u.Email) <> 0 OR DATALENGTH(u.NormalizedEmail) <> 0))))
            THROW 51102, 'Account deletion state is inconsistent.', 1;
        DECLARE @result int = 0;
        SELECT @result = CASE WHEN Completed = 1 THEN 2 ELSE 1 END
            FROM dbo.AccountDeletionRequests WHERE OperationId = @OperationId AND UserId = @UserId;
        COMMIT TRANSACTION;
        SELECT @result;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
GRANT EXECUTE ON [dbo].[usp_VerifyAccountDeletion] TO [AccountDeletionRecoveryRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_ListAccountDeletionRequests
AS
BEGIN
    SET NOCOUNT ON;
    IF @@TRANCOUNT <> 0 THROW 51100, 'Account deletion recovery requires an independent transaction.', 1;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC dbo.usp_LockCore;
        IF EXISTS (SELECT 1 FROM dbo.AccountDeletionRequests r LEFT JOIN dbo.Users u ON u.Id = r.UserId
            WHERE u.Id IS NULL OR u.Status <> N'disabled'
OR NOT EXISTS (SELECT 1 FROM dbo.AccountDeletionIdentityLinks s WHERE s.OperationId = r.OperationId)
OR EXISTS (SELECT 1 FROM dbo.AccountDeletionIdentityLinks s
    LEFT JOIN dbo.ExternalIdentities i ON i.Id = s.ExternalIdentityId
    WHERE s.OperationId = r.OperationId AND
        (i.Id IS NULL OR i.UserId <> r.UserId OR i.Issuer <> s.Issuer OR i.Subject <> s.Subject))
OR EXISTS (SELECT 1 FROM dbo.ExternalIdentities i WHERE i.UserId = r.UserId AND NOT EXISTS
    (SELECT 1 FROM dbo.AccountDeletionIdentityLinks s WHERE s.OperationId = r.OperationId
        AND s.ExternalIdentityId = i.Id AND s.Issuer = i.Issuer AND s.Subject = i.Subject))
OR EXISTS (SELECT 1 FROM dbo.Organizations o WHERE o.OwnerUserId = r.UserId)
OR (r.Completed = 1 AND
    (EXISTS (SELECT 1 FROM dbo.Memberships m WHERE m.UserId = r.UserId)
     
     
     OR u.DisplayName IS NOT NULL OR DATALENGTH(u.Email) <> 0 OR DATALENGTH(u.NormalizedEmail) <> 0)))
            THROW 51102, 'Account deletion state is inconsistent.', 1;
        DECLARE @results TABLE (OperationId uniqueidentifier, UserId uniqueidentifier,
            Completed bit, Issuer varbinary(513), Subject varbinary(513));
        INSERT @results
            SELECT r.OperationId, r.UserId, r.Completed, i.Issuer, i.Subject
            FROM dbo.AccountDeletionRequests r
            JOIN dbo.ExternalIdentities i ON i.UserId = r.UserId;
        COMMIT TRANSACTION;
        SELECT OperationId, UserId, Completed, Issuer, Subject FROM @results
            ORDER BY OperationId, Issuer, Subject;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
GRANT EXECUTE ON [dbo].[usp_ListAccountDeletionRequests] TO [AccountDeletionRecoveryRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_CheckImageAccess
    @Issuer varbinary(513), @Subject varbinary(513), @Kind tinyint, @OrganizationId uniqueidentifier = NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF @@TRANCOUNT <> 0 THROW 51300, 'Image access requires an independent transaction.', 1;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC dbo.usp_LockCore;
        IF @Issuer IS NULL OR @Subject IS NULL OR @Kind IS NULL OR @Kind NOT IN (0, 1)
            OR (@Kind = 0 AND @OrganizationId IS NOT NULL)
            OR (@Kind = 1 AND (@OrganizationId IS NULL OR @OrganizationId = CONVERT(uniqueidentifier, 0x0)))
            THROW 51301, 'Invalid image access parameters.', 1;
        DECLARE @OwnerId uniqueidentifier, @HasImage bit = 0, @Pending bit = 0;
        IF @Kind = 0
        BEGIN
            SELECT @OwnerId = u.Id FROM dbo.Users u JOIN dbo.ExternalIdentities i ON i.UserId = u.Id
                WHERE i.Issuer = @Issuer AND i.Subject = @Subject AND u.Status = N'active';
            SELECT @HasImage = HasImage, @Pending = CASE WHEN PendingOperationId IS NULL THEN 0 ELSE 1 END
                FROM dbo.UserImageSlots WHERE UserId = @OwnerId;
        END
        ELSE
        BEGIN
            SELECT @OwnerId = o.Id FROM dbo.ExternalIdentities i
                JOIN dbo.Users u ON u.Id = i.UserId AND u.Status = N'active'
                JOIN dbo.Memberships m ON m.UserId = u.Id AND m.IsActive = 1
                JOIN dbo.Organizations o ON o.Id = m.OrganizationId AND o.Status = N'active'
                WHERE i.Issuer = @Issuer AND i.Subject = @Subject AND o.Id = @OrganizationId;
            SELECT @HasImage = HasImage, @Pending = CASE WHEN PendingOperationId IS NULL THEN 0 ELSE 1 END
                FROM dbo.OrganizationImageSlots WHERE OrganizationId = @OwnerId;
        END;
        DECLARE @Result int = CASE WHEN @OwnerId IS NULL THEN 0 WHEN @Pending = 1 THEN 2
            WHEN @HasImage = 1 THEN 3 ELSE 1 END;
        COMMIT TRANSACTION;
        SELECT @Result AS Result, @OwnerId AS OwnerId;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
GRANT EXECUTE ON [dbo].[usp_CheckImageAccess] TO [ApiRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_ReplayFailedInvitationDelivery
    @OrganizationId uniqueidentifier, @ResourceId uniqueidentifier, @Kind nvarchar(max), @Reason nvarchar(max)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @OrganizationId IS NULL OR @ResourceId IS NULL OR @Kind IS NULL OR @Kind COLLATE Latin1_General_100_BIN2 <> N'invitation'
        OR DATALENGTH(@Kind) <> DATALENGTH(N'invitation') OR @Reason IS NULL OR LTRIM(RTRIM(@Reason)) = N'' OR DATALENGTH(@Reason) > 2000
        THROW 51020, 'Invalid replay request.', 1;
    BEGIN TRY
        BEGIN TRANSACTION;
        DECLARE @organizationStatus nvarchar(16), @auditOrganization uniqueidentifier, @status nvarchar(16),
            @attempts int, @invitationStatus nvarchar(16), @invitationExpires datetimeoffset, @secretExpires datetimeoffset,
            @replayed bit = 0;
        SELECT @organizationStatus = Status, @auditOrganization = Id FROM dbo.Organizations WITH (UPDLOCK, HOLDLOCK) WHERE Id = @OrganizationId;
        IF @auditOrganization IS NOT NULL
        BEGIN
            SELECT @status = s.DeliveryStatus, @attempts = s.DeliveryAttempts, @invitationStatus = i.Status,
                @invitationExpires = i.ExpiresAt, @secretExpires = s.ExpiresAt
            FROM dbo.OutboxSecrets AS s WITH (UPDLOCK, HOLDLOCK)
            JOIN dbo.Invitations AS i ON i.Id = s.InvitationId AND i.OrganizationId = s.OrganizationId
            WHERE s.MessageId = @ResourceId AND s.OrganizationId = @OrganizationId;
            IF @status = N'failed' AND @organizationStatus = N'active' AND @invitationStatus = N'pending'
                AND @invitationExpires > SYSUTCDATETIME() AND @secretExpires > SYSUTCDATETIME()
            BEGIN
                UPDATE dbo.OutboxSecrets SET DeliveryStatus = N'pending', DeliveryAttempts = 0,
                    DeliveryAvailableAt = SYSUTCDATETIME(), DeliveryLeaseOwner = NULL, DeliveryLeaseUntil = NULL,
                    DeliveryLastError = NULL WHERE MessageId = @ResourceId;
                SET @replayed = 1;
            END
        END
        DECLARE @after nvarchar(max) = (SELECT @replayed AS replayed, @attempts AS previousAttempts FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        INSERT dbo.AuditRecords (Id, OrganizationId, ActorType, ActorId, Action, TargetType, TargetId, OccurredAt, Reason, AfterJson, CorrelationId)
            VALUES (NEWID(), @auditOrganization, N'operator', USER_NAME(), N'outbox.replay_requested', N'invitation',
                CONVERT(nvarchar(36), @ResourceId), SYSDATETIMEOFFSET(), @Reason, @after, N'operator-replay');
        COMMIT TRANSACTION;
        SELECT @replayed AS Replayed;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_RecordProviderDeletionResolution
    @OperationId uniqueidentifier, @AttemptId uniqueidentifier, @Reason nvarchar(max)
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @@TRANCOUNT <> 0 OR (2 & @@OPTIONS) = 2
        THROW 51470, 'Provider request resolution requires an independent session.', 1;
    IF @OperationId IS NULL OR @OperationId = CONVERT(uniqueidentifier, 0x0)
        OR @AttemptId IS NULL OR @AttemptId = CONVERT(uniqueidentifier, 0x0)
        OR @Reason IS NULL OR LTRIM(RTRIM(@Reason)) = N'' OR DATALENGTH(@Reason) > 2000
        THROW 51471, 'Invalid provider request resolution.', 1;
    IF ISNULL(APPLOCK_MODE(N'public', N'Identity.AuditRetention', N'Session'), N'') <> N'Exclusive'
        THROW 51472, 'The deletion recovery barrier is not held by this session.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.AccountDeletionRequests AS r
        JOIN dbo.Users AS u ON u.Id = r.UserId
        WHERE r.OperationId = @OperationId AND r.Completed = 0 AND u.Status = N'disabled')
        THROW 51473, 'The pending account deletion is not proven in this database.', 1;
    INSERT dbo.AuditRecords (Id, ActorType, ActorId, Action, TargetType, TargetId, OccurredAt, Reason, AfterJson, CorrelationId)
        VALUES (NEWID(), N'operator', ORIGINAL_LOGIN(), N'provider.deletion.resolution_attested', N'provider_deletion_attempt',
            CONVERT(nvarchar(36), @AttemptId), SYSDATETIMEOFFSET(), @Reason,
            (SELECT @OperationId AS operationId FOR JSON PATH, WITHOUT_ARRAY_WRAPPER), N'provider-deletion-resolution');
END
GO
DENY EXECUTE ON [dbo].[usp_RecordProviderDeletionResolution] TO [AccountDeletionRecoveryRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_RecordProviderDeletionResolution] TO [AccountDeletionRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_RecordProviderDeletionResolution] TO [CoreRuntime] AS [dbo]
GO
GRANT EXECUTE ON [dbo].[usp_RecordProviderDeletionResolution] TO [DeletionRecoveryOperator] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_RecordProviderDeletionResolution] TO [OrganizationDeletionRecoveryRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_RecordProviderDeletionResolution] TO [OrganizationDeletionRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_RecordProviderDeletionResolution] TO [ProviderLogRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_RecordProviderDeletionResolution] TO [WorkerRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_PrepareAccountDeletionForUser
    @Issuer varbinary(513), @Subject varbinary(513), @ExpectedUserId uniqueidentifier,
    @OperationId uniqueidentifier, @CorrelationId nvarchar(64)
AS
BEGIN
    SET NOCOUNT ON;
    IF @@TRANCOUNT <> 0 THROW 51100, 'Account deletion requires an independent transaction.', 1;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC dbo.usp_LockCore;
        IF @Issuer IS NULL OR @Subject IS NULL OR @ExpectedUserId IS NULL
            OR @ExpectedUserId = CONVERT(uniqueidentifier, 0x0)
            OR @OperationId IS NULL OR @OperationId = CONVERT(uniqueidentifier, 0x0)
            OR @CorrelationId IS NULL OR LEN(@CorrelationId) = 0
            THROW 51101, 'Invalid account deletion parameters.', 1;
        DECLARE @UserId uniqueidentifier, @Status nvarchar(16), @Existing uniqueidentifier;
        SELECT @UserId = u.Id, @Status = u.Status
            FROM dbo.ExternalIdentities i JOIN dbo.Users u ON u.Id = i.UserId
            WHERE i.Issuer = @Issuer AND i.Subject = @Subject;
        IF EXISTS (SELECT 1 FROM dbo.AccountDeletionRequests
            WHERE (OperationId = @OperationId AND UserId <> @ExpectedUserId)
               OR (UserId = @ExpectedUserId AND OperationId <> @OperationId))
            THROW 51102, 'Account deletion operation conflicts with database state.', 1;
        SELECT @Existing = OperationId FROM dbo.AccountDeletionRequests WHERE UserId = @ExpectedUserId;
        IF @UserId IS NULL OR @UserId <> @ExpectedUserId
        BEGIN
            IF @Existing IS NOT NULL THROW 51102, 'Account deletion identity conflicts with database state.', 1;
            COMMIT TRANSACTION;
            SELECT 0 AS Result, CAST(NULL AS uniqueidentifier) AS UserId;
            RETURN;
        END;
        IF @Existing IS NOT NULL
        BEGIN
            IF @Status <> N'disabled' OR EXISTS (SELECT 1 FROM dbo.Organizations WHERE OwnerUserId = @UserId)
                THROW 51102, 'Account deletion state is inconsistent.', 1;
            COMMIT TRANSACTION;
            SELECT 2 AS Result, @UserId AS UserId;
            RETURN;
        END;
        IF @Status <> N'active'
        BEGIN
            COMMIT TRANSACTION;
            SELECT 0 AS Result, CAST(NULL AS uniqueidentifier) AS UserId;
            RETURN;
        END;
        IF EXISTS (SELECT 1 FROM dbo.Organizations WHERE OwnerUserId = @UserId)
        BEGIN
            COMMIT TRANSACTION;
            SELECT 1 AS Result, CAST(NULL AS uniqueidentifier) AS UserId;
            RETURN;
        END;
        UPDATE dbo.Users SET Status = N'disabled' WHERE Id = @UserId AND Status = N'active';
        IF @@ROWCOUNT <> 1 THROW 51102, 'Account state changed.', 1;
        INSERT dbo.AccountDeletionRequests (OperationId, UserId) VALUES (@OperationId, @UserId);
        INSERT dbo.AuditRecords (Id, ActorType, ActorId, SubjectUserId, Action, TargetType, TargetId, OccurredAt, CorrelationId)
            VALUES (NEWID(), N'user', CONVERT(nvarchar(36), @UserId), @UserId, N'account.deletion_prepared',
                N'user', CONVERT(nvarchar(36), @UserId), SYSDATETIMEOFFSET(), @CorrelationId);
        COMMIT TRANSACTION;
        SELECT 2 AS Result, @UserId AS UserId;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
GRANT EXECUTE ON [dbo].[usp_PrepareAccountDeletionForUser] TO [AccountDeletionRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_PrepareAccountDeletion
    @Issuer varbinary(513), @Subject varbinary(513), @OperationId uniqueidentifier,
    @CorrelationId nvarchar(64)
AS
BEGIN
    SET NOCOUNT ON;
    IF @@TRANCOUNT <> 0 THROW 51100, 'Account deletion requires an independent transaction.', 1;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC dbo.usp_LockCore;
        IF @Issuer IS NULL OR @Subject IS NULL OR @OperationId IS NULL
            OR @OperationId = CONVERT(uniqueidentifier, 0x0)
            OR @CorrelationId IS NULL OR LEN(@CorrelationId) = 0
            THROW 51101, 'Invalid account deletion parameters.', 1;
        DECLARE @UserId uniqueidentifier, @Status nvarchar(16), @Existing uniqueidentifier;
        SELECT @UserId = u.Id, @Status = u.Status
            FROM dbo.ExternalIdentities i JOIN dbo.Users u ON u.Id = i.UserId
            WHERE i.Issuer = @Issuer AND i.Subject = @Subject;
        IF EXISTS (SELECT 1 FROM dbo.AccountDeletionRequests
            WHERE OperationId = @OperationId AND (UserId <> @UserId OR @UserId IS NULL))
            THROW 51102, 'Account deletion operation conflicts with another user.', 1;
        SELECT @Existing = OperationId FROM dbo.AccountDeletionRequests WHERE UserId = @UserId;
        IF @Existing IS NOT NULL
        BEGIN
            IF @Existing <> @OperationId THROW 51102, 'Account already has a different deletion operation.', 1;
            IF @Status <> N'disabled' THROW 51102, 'Account deletion state is inconsistent.', 1;
            COMMIT TRANSACTION;
            SELECT 2 AS Result, @UserId AS UserId;
            RETURN;
        END;
        IF @UserId IS NULL OR @Status <> N'active'
        BEGIN
            COMMIT TRANSACTION;
            SELECT 0 AS Result, CAST(NULL AS uniqueidentifier) AS UserId;
            RETURN;
        END;
        IF EXISTS (SELECT 1 FROM dbo.Organizations WHERE OwnerUserId = @UserId)
        BEGIN
            COMMIT TRANSACTION;
            SELECT 1 AS Result, CAST(NULL AS uniqueidentifier) AS UserId;
            RETURN;
        END;
        UPDATE dbo.Users SET Status = N'disabled' WHERE Id = @UserId AND Status = N'active';
        IF @@ROWCOUNT <> 1 THROW 51102, 'Account state changed.', 1;
        INSERT dbo.AccountDeletionRequests (OperationId, UserId) VALUES (@OperationId, @UserId);
        INSERT dbo.AuditRecords (Id, ActorType, ActorId, SubjectUserId, Action, TargetType, TargetId, OccurredAt, CorrelationId)
            VALUES (NEWID(), N'user', CONVERT(nvarchar(36), @UserId), @UserId, N'account.deletion_prepared',
                N'user', CONVERT(nvarchar(36), @UserId), SYSDATETIMEOFFSET(), @CorrelationId);
        COMMIT TRANSACTION;
        SELECT 2 AS Result, @UserId AS UserId;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
GRANT EXECUTE ON [dbo].[usp_PrepareAccountDeletion] TO [AccountDeletionRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_CompleteAccountDeletionChecked
    @UserId uniqueidentifier, @OperationId uniqueidentifier, @CorrelationId nvarchar(64)
AS
BEGIN
    SET NOCOUNT ON;
    IF @@TRANCOUNT <> 0 THROW 51100, 'Account deletion requires an independent transaction.', 1;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC dbo.usp_LockCore;
        IF @UserId IS NULL OR @UserId = CONVERT(uniqueidentifier, 0x0)
            OR @OperationId IS NULL OR @OperationId = CONVERT(uniqueidentifier, 0x0)
            OR @CorrelationId IS NULL OR LEN(@CorrelationId) = 0
            THROW 51101, 'Invalid account deletion parameters.', 1;
        IF EXISTS (SELECT 1 FROM dbo.UserImageSlots WHERE UserId = @UserId)
        THROW 51303, 'Account image cleanup is required before deletion.', 1;
    DECLARE @Completed bit;
        SELECT @Completed = Completed FROM dbo.AccountDeletionRequests
            WHERE OperationId = @OperationId AND UserId = @UserId;
        IF @Completed IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.Users WHERE Id = @UserId AND Status = N'disabled')
            OR EXISTS (SELECT 1 FROM dbo.Organizations WHERE OwnerUserId = @UserId)
            OR NOT EXISTS (SELECT 1 FROM dbo.AccountDeletionIdentityLinks WHERE OperationId = @OperationId)
            OR EXISTS (SELECT 1 FROM dbo.AccountDeletionIdentityLinks s
                LEFT JOIN dbo.ExternalIdentities i ON i.Id = s.ExternalIdentityId
                WHERE s.OperationId = @OperationId AND
                    (i.Id IS NULL OR i.UserId <> @UserId OR i.Issuer <> s.Issuer OR i.Subject <> s.Subject))
            OR EXISTS (SELECT 1 FROM dbo.ExternalIdentities i WHERE i.UserId = @UserId AND NOT EXISTS
                (SELECT 1 FROM dbo.AccountDeletionIdentityLinks s WHERE s.OperationId = @OperationId
                    AND s.ExternalIdentityId = i.Id AND s.Issuer = i.Issuer AND s.Subject = i.Subject))
            THROW 51102, 'Account deletion state is inconsistent.', 1;
        IF @Completed = 1
        BEGIN
            IF EXISTS (SELECT 1 FROM dbo.Memberships WHERE UserId = @UserId)
                OR NOT EXISTS (SELECT 1 FROM dbo.Users WHERE Id = @UserId
                    
                    
                    AND DisplayName IS NULL AND DATALENGTH(Email) = 0 AND DATALENGTH(NormalizedEmail) = 0)
                THROW 51102, 'Account deletion state is inconsistent.', 1;
            COMMIT TRANSACTION;
            RETURN;
        END;
        DELETE dbo.Memberships WHERE UserId = @UserId;
        UPDATE dbo.Users SET DisplayName = NULL, Email = N'', NormalizedEmail = N'' WHERE Id = @UserId;
        UPDATE dbo.AccountDeletionRequests SET Completed = 1 WHERE OperationId = @OperationId;
        INSERT dbo.AuditRecords (Id, ActorType, ActorId, SubjectUserId, Action, TargetType, TargetId, OccurredAt, CorrelationId)
            VALUES (NEWID(), N'system', N'account-deletion', @UserId, N'account.deletion_completed',
                N'user', CONVERT(nvarchar(36), @UserId), SYSDATETIMEOFFSET(), @CorrelationId);
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
GRANT EXECUTE ON [dbo].[usp_CompleteAccountDeletionChecked] TO [AccountDeletionRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_CompleteAccountDeletion
    @UserId uniqueidentifier, @OperationId uniqueidentifier, @CorrelationId nvarchar(64)
AS
BEGIN
    SET NOCOUNT ON;
    IF @@TRANCOUNT <> 0 THROW 51100, 'Account deletion requires an independent transaction.', 1;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC dbo.usp_LockCore;
        IF @UserId IS NULL OR @UserId = CONVERT(uniqueidentifier, 0x0)
            OR @OperationId IS NULL OR @OperationId = CONVERT(uniqueidentifier, 0x0)
            OR @CorrelationId IS NULL OR LEN(@CorrelationId) = 0
            THROW 51101, 'Invalid account deletion parameters.', 1;
        IF EXISTS (SELECT 1 FROM dbo.UserImageSlots WHERE UserId = @UserId)
        THROW 51303, 'Account image cleanup is required before deletion.', 1;
    DECLARE @Completed bit;
        SELECT @Completed = Completed FROM dbo.AccountDeletionRequests
            WHERE OperationId = @OperationId AND UserId = @UserId;
        IF @Completed IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.Users WHERE Id = @UserId AND Status = N'disabled')
            THROW 51102, 'Account deletion request is unavailable or inconsistent.', 1;
        IF EXISTS (SELECT 1 FROM dbo.Organizations WHERE OwnerUserId = @UserId)
            THROW 51103, 'An organization owner cannot be deleted.', 1;
        IF @Completed = 1
        BEGIN
            IF EXISTS (SELECT 1 FROM dbo.Memberships WHERE UserId = @UserId)
                OR NOT EXISTS (SELECT 1 FROM dbo.Users WHERE Id = @UserId
                    AND DisplayName IS NULL AND Email = N'' AND NormalizedEmail = N'')
                THROW 51102, 'Completed account deletion state is inconsistent.', 1;
            COMMIT TRANSACTION;
            RETURN;
        END;
        DELETE dbo.Memberships WHERE UserId = @UserId;
        UPDATE dbo.Users SET DisplayName = NULL, Email = N'', NormalizedEmail = N''
            WHERE Id = @UserId;
        UPDATE dbo.AccountDeletionRequests SET Completed = 1 WHERE OperationId = @OperationId;
        INSERT dbo.AuditRecords (Id, ActorType, ActorId, SubjectUserId, Action, TargetType, TargetId, OccurredAt, CorrelationId)
            VALUES (NEWID(), N'system', N'account-deletion', @UserId, N'account.deletion_completed',
                N'user', CONVERT(nvarchar(36), @UserId), SYSDATETIMEOFFSET(), @CorrelationId);
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
DENY EXECUTE ON [dbo].[usp_CompleteAccountDeletion] TO [AccountDeletionRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_AcquireDevelopmentDeletionHoldGuard
AS
BEGIN
    SET NOCOUNT ON;
    IF @@TRANCOUNT <> 0 OR (2 & @@OPTIONS) = 2
        THROW 51420, 'The development hold guard requires an independent session.', 1;
    DECLARE @lock int;
    EXEC @lock = sys.sp_getapplock @Resource = N'Identity.AuditRetention', @LockMode = 'Exclusive',
        @LockOwner = 'Session', @LockTimeout = 30000, @DbPrincipal = 'public';
    IF @lock < 0 THROW 51421, 'Could not acquire the development deletion hold guard.', 1;
    IF EXISTS (SELECT 1 FROM dbo.AuditLegalHolds WHERE ReleasedAt IS NULL)
    BEGIN
        EXEC sys.sp_releaseapplock @Resource = N'Identity.AuditRetention',
            @LockOwner = 'Session', @DbPrincipal = 'public';
        THROW 51422, 'A registered hold blocks development deletion.', 1;
    END
    SELECT CONVERT(bit, 1);
END
GO
GRANT EXECUTE ON [dbo].[usp_AcquireDevelopmentDeletionHoldGuard] TO [AccountDeletionRuntime] AS [dbo]
GO
GRANT EXECUTE ON [dbo].[usp_AcquireDevelopmentDeletionHoldGuard] TO [OrganizationDeletionRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_StageOrganizationImage
    @Issuer varbinary(513), @Subject varbinary(513), @OrganizationId uniqueidentifier,
    @ExpectedVersion bigint, @OperationId uniqueidentifier, @Content varbinary(max),
    @CorrelationId nvarchar(64)
AS
BEGIN
    SET NOCOUNT ON;
    IF @@TRANCOUNT <> 0 THROW 51300, 'Image staging requires an independent transaction.', 1;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC dbo.usp_LockCore;
        IF @Issuer IS NULL OR @Subject IS NULL OR @OrganizationId IS NULL
            OR @OrganizationId = CONVERT(uniqueidentifier, 0x0) OR @OperationId IS NULL
            OR @OperationId = CONVERT(uniqueidentifier, 0x0) OR @ExpectedVersion IS NULL
            OR @ExpectedVersion < 0 OR @Content IS NULL OR DATALENGTH(@Content) > 5000000
            OR @CorrelationId IS NULL OR LEN(@CorrelationId) = 0
            THROW 51301, 'Invalid image staging parameters.', 1;

        DECLARE @UserId uniqueidentifier, @RoleCode nvarchar(64), @Version bigint, @Name nvarchar(200);
        SELECT @UserId = u.Id, @RoleCode = m.RoleCode, @Version = o.Version, @Name = o.Name
            FROM dbo.ExternalIdentities i JOIN dbo.Users u ON u.Id = i.UserId
            JOIN dbo.Memberships m ON m.UserId = u.Id
            JOIN dbo.Organizations o ON o.Id = m.OrganizationId
            WHERE i.Issuer = @Issuer AND i.Subject = @Subject AND u.Status = N'active'
                AND m.IsActive = 1 AND o.Id = @OrganizationId AND o.Status = N'active';
        IF @UserId IS NULL
        BEGIN
            COMMIT TRANSACTION;
            SELECT 0 AS Result, CAST(NULL AS bigint) AS Version;
            RETURN;
        END;
        IF NOT EXISTS (SELECT 1 FROM dbo.Roles r
            JOIN dbo.RolePermissions rp ON rp.RoleId = r.Id
            JOIN dbo.Permissions p ON p.Id = rp.PermissionId
            WHERE r.Code = @RoleCode AND p.Code = N'organization.write')
        BEGIN
            COMMIT TRANSACTION;
            SELECT 1 AS Result, CAST(NULL AS bigint) AS Version;
            RETURN;
        END;
        IF EXISTS (SELECT 1 FROM dbo.OrganizationImageSlots
            WHERE OrganizationId = @OrganizationId AND PendingOperationId IS NOT NULL)
        BEGIN
            IF EXISTS (SELECT 1 FROM dbo.OrganizationImageSlots WHERE OrganizationId = @OrganizationId
                AND PendingOperationId = @OperationId AND DATALENGTH(PendingContent) = DATALENGTH(@Content)
                AND PendingContent = @Content)
            BEGIN
                COMMIT TRANSACTION;
                SELECT 4 AS Result, @Version AS Version;
                RETURN;
            END;
            IF EXISTS (SELECT 1 FROM dbo.OrganizationImageSlots
                WHERE OrganizationId = @OrganizationId AND PendingOperationId = @OperationId)
                THROW 51302, 'Image operation conflicts with staged content.', 1;
            COMMIT TRANSACTION;
            SELECT 3 AS Result, CAST(NULL AS bigint) AS Version;
            RETURN;
        END;
        IF @Version <> @ExpectedVersion
        BEGIN
            COMMIT TRANSACTION;
            SELECT 2 AS Result, CAST(NULL AS bigint) AS Version;
            RETURN;
        END;
        IF NOT EXISTS (SELECT 1 FROM dbo.OrganizationImageSlots WHERE OrganizationId = @OrganizationId)
            INSERT dbo.OrganizationImageSlots (OrganizationId) VALUES (@OrganizationId);
        UPDATE dbo.OrganizationImageSlots SET PendingOperationId = @OperationId, PendingContent = @Content
            WHERE OrganizationId = @OrganizationId;
        EXEC dbo.usp_UpdateOrganization @OrganizationId = @OrganizationId, @ExpectedVersion = @ExpectedVersion,
            @Name = @Name, @Archive = 0, @Description = NULL, @UpdateDescription = 0;
        INSERT dbo.AuditRecords (Id, OrganizationId, ActorType, ActorId, Action, TargetType, TargetId, OccurredAt, CorrelationId)
            VALUES (NEWID(), @OrganizationId, N'user', CONVERT(nvarchar(36), @UserId),
                CASE WHEN DATALENGTH(@Content) = 0 THEN N'organization.logo_removed' ELSE N'organization.logo_updated' END,
                N'organization', CONVERT(nvarchar(36), @OrganizationId), SYSDATETIMEOFFSET(), @CorrelationId);
        COMMIT TRANSACTION;
        SELECT 4 AS Result, @Version + 1 AS Version;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
GRANT EXECUTE ON [dbo].[usp_StageOrganizationImage] TO [ApiRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_GetProviderCheckpointHealth
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    SELECT COUNT_BIG(*) AS checkpoint_count, COUNT_BIG(CASE WHEN UpdatedAt > SYSUTCDATETIME() THEN 1 END) AS future_count,
        COALESCE(CONVERT(float, DATEDIFF_BIG(microsecond, MIN(UpdatedAt), SYSUTCDATETIME())) / 1000000.0, 0) AS oldest_age_seconds
    FROM dbo.ProviderIngestionCheckpoints;
END
GO
GRANT EXECUTE ON [dbo].[usp_GetProviderCheckpointHealth] TO [WorkerRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_CreateStandaloneUser
    @UserId uniqueidentifier, @Email nvarchar(max), @NormalizedEmail nvarchar(max)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC dbo.usp_LockCore;
        IF @UserId IS NULL OR @Email IS NULL OR DATALENGTH(@Email) = 0 OR DATALENGTH(@Email) > 640
            OR @NormalizedEmail IS NULL OR DATALENGTH(@NormalizedEmail) = 0 OR DATALENGTH(@NormalizedEmail) > 640
            THROW 51001, 'Invalid account creation parameters.', 1;
        INSERT dbo.Users (Id, Status, Email, NormalizedEmail, DisplayName)
            VALUES (@UserId, N'active', @Email, @NormalizedEmail, @Email);
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
GRANT EXECUTE ON [dbo].[usp_CreateStandaloneUser] TO [ApiRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_AssertDeletionRecoveryGeneration @ExpectedGeneration bigint
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    IF @ExpectedGeneration IS NULL OR @ExpectedGeneration < 0
        THROW 51460, 'The deletion recovery generation is invalid.', 1;
    IF ISNULL(APPLOCK_MODE(N'public', N'Identity.AuditRetention', N'Session'), N'') <> N'Exclusive'
        THROW 51461, 'The deletion recovery barrier is not held by this session.', 1;
    DECLARE @actualGeneration bigint;
    SELECT @actualGeneration = Generation FROM dbo.DeletionRecoveryState WHERE Id = 1;
    IF @actualGeneration IS NULL OR @actualGeneration <> @ExpectedGeneration
        THROW 51462, 'The host deletion recovery generation is stale.', 1;
    SELECT CONVERT(bit, 1);
END

GO
GRANT EXECUTE ON [dbo].[usp_AssertDeletionRecoveryGeneration] TO [AccountDeletionRecoveryRuntime] AS [dbo]
GO
GRANT EXECUTE ON [dbo].[usp_AssertDeletionRecoveryGeneration] TO [AccountDeletionRuntime] AS [dbo]
GO
GRANT EXECUTE ON [dbo].[usp_AssertDeletionRecoveryGeneration] TO [AuditCleanupOperator] AS [dbo]
GO
GRANT EXECUTE ON [dbo].[usp_AssertDeletionRecoveryGeneration] TO [AuditHoldOperator] AS [dbo]
GO
GRANT EXECUTE ON [dbo].[usp_AssertDeletionRecoveryGeneration] TO [CoreRuntime] AS [dbo]
GO
GRANT EXECUTE ON [dbo].[usp_AssertDeletionRecoveryGeneration] TO [DeletionRecoveryOperator] AS [dbo]
GO
GRANT EXECUTE ON [dbo].[usp_AssertDeletionRecoveryGeneration] TO [OrganizationDeletionRecoveryRuntime] AS [dbo]
GO
GRANT EXECUTE ON [dbo].[usp_AssertDeletionRecoveryGeneration] TO [OrganizationDeletionRuntime] AS [dbo]
GO
GRANT EXECUTE ON [dbo].[usp_AssertDeletionRecoveryGeneration] TO [ProviderLogRuntime] AS [dbo]
GO
GRANT EXECUTE ON [dbo].[usp_AssertDeletionRecoveryGeneration] TO [WorkerRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_DeleteExpiredSsoTickets @MaximumCount int
AS
BEGIN
    SET NOCOUNT ON;
    IF @MaximumCount IS NULL OR @MaximumCount < 1 OR @MaximumCount > 1000
        THROW 51000, 'Invalid SSO ticket cleanup batch size.', 1;
    ;WITH expired AS (
        SELECT TOP (@MaximumCount) Id FROM dbo.OrganizationSsoTickets
            WITH (UPDLOCK, READPAST, READCOMMITTEDLOCK)
        WHERE CreatedAt <= TODATETIMEOFFSET(DATEADD(day, -7, SYSUTCDATETIME()), '+00:00')
        ORDER BY CreatedAt, Id
    )
    DELETE target FROM dbo.OrganizationSsoTickets AS target JOIN expired ON expired.Id = target.Id;
END
GO
GRANT EXECUTE ON [dbo].[usp_DeleteExpiredSsoTickets] TO [ApiRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_ReserveSharedRateLimit
    @Policy tinyint, @KeyFingerprint binary(32), @SourceHash binary(32), @SubjectHash binary(32),
    @AnonymousLimit int, @AuthenticatedLimit int, @GlobalLimit int
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @@TRANCOUNT <> 0 THROW 51200, 'Rate limiting requires an independent transaction.', 1;
    IF @Policy IS NULL OR @Policy NOT IN (1, 2, 3) OR @KeyFingerprint IS NULL OR @SourceHash IS NULL
        OR @AnonymousLimit IS NULL OR @AnonymousLimit NOT BETWEEN 1 AND 10000
        OR @AuthenticatedLimit IS NULL OR @AuthenticatedLimit NOT BETWEEN 1 AND 10000
        OR @GlobalLimit IS NULL OR @GlobalLimit NOT BETWEEN 1 AND 10000
        THROW 51200, 'Invalid rate-limit parameters.', 1;
    BEGIN TRY
        BEGIN TRANSACTION;
        DECLARE @lockResult int, @resource nvarchar(255) = CONCAT(N'Identity.SharedRateLimit:', @Policy);
        EXEC @lockResult = sys.sp_getapplock @Resource = @resource, @LockMode = 'Exclusive',
            @LockOwner = 'Transaction', @LockTimeout = 2000;
        IF @lockResult < 0 THROW 51201, 'Rate-limit lock unavailable.', 1;

        DECLARE @now datetime2 = SYSUTCDATETIME();
        DECLARE @window bigint = DATEDIFF_BIG(minute, '20000101', @now);
        DECLARE @globalHash binary(32) = CONVERT(binary(32), 0x00);
        DECLARE @global int = COALESCE((SELECT Hits FROM dbo.SharedRateLimitBuckets
            WHERE Policy = @Policy AND WindowId = @window AND Kind = 0 AND BucketHash = @globalHash), 0);
        IF @global > 0 AND EXISTS (SELECT 1 FROM dbo.SharedRateLimitBuckets
            WHERE Policy = @Policy AND WindowId = @window AND Kind = 0 AND BucketHash = @globalHash
            AND (KeyFingerprint <> @KeyFingerprint OR AnonymousLimit <> @AnonymousLimit
                OR AuthenticatedLimit <> @AuthenticatedLimit OR GlobalLimit <> @GlobalLimit
                OR KeyFingerprint IS NULL OR AnonymousLimit IS NULL OR AuthenticatedLimit IS NULL OR GlobalLimit IS NULL))
            THROW 51202, 'Inconsistent rate-limit configuration.', 1;
        DECLARE @source int = COALESCE((SELECT Hits FROM dbo.SharedRateLimitBuckets
            WHERE Policy = @Policy AND WindowId = @window AND Kind = 1 AND BucketHash = @SourceHash), 0);
        DECLARE @subject int = COALESCE((SELECT Hits FROM dbo.SharedRateLimitBuckets
            WHERE Policy = @Policy AND WindowId = @window AND Kind = 2 AND BucketHash = @SubjectHash), 0);
        DECLARE @callerLimit int = CASE WHEN @SubjectHash IS NULL THEN @AnonymousLimit ELSE @AuthenticatedLimit END;
        IF @global >= @GlobalLimit OR @source >= @callerLimit
            OR (@SubjectHash IS NOT NULL AND @subject >= @callerLimit)
        BEGIN
            DECLARE @retry int = CAST(60 - DATEDIFF_BIG(second, '20000101', @now) % 60 AS int);
            COMMIT TRANSACTION;
            SELECT CAST(0 AS bit), @retry;
            RETURN;
        END

        IF @global = 0
            DELETE FROM dbo.SharedRateLimitBuckets WHERE Policy = @Policy AND WindowId < @window - 1;
        UPDATE dbo.SharedRateLimitBuckets SET Hits = Hits + 1
            WHERE Policy = @Policy AND WindowId = @window AND Kind = 0 AND BucketHash = @globalHash;
        IF @@ROWCOUNT = 0 INSERT dbo.SharedRateLimitBuckets
            (Policy, WindowId, Kind, BucketHash, Hits, KeyFingerprint, AnonymousLimit, AuthenticatedLimit, GlobalLimit)
            VALUES (@Policy, @window, 0, @globalHash, 1, @KeyFingerprint, @AnonymousLimit, @AuthenticatedLimit, @GlobalLimit);
        UPDATE dbo.SharedRateLimitBuckets SET Hits = Hits + 1
            WHERE Policy = @Policy AND WindowId = @window AND Kind = 1 AND BucketHash = @SourceHash;
        IF @@ROWCOUNT = 0 INSERT dbo.SharedRateLimitBuckets (Policy, WindowId, Kind, BucketHash, Hits)
            VALUES (@Policy, @window, 1, @SourceHash, 1);
        IF @SubjectHash IS NOT NULL
        BEGIN
            UPDATE dbo.SharedRateLimitBuckets SET Hits = Hits + 1
                WHERE Policy = @Policy AND WindowId = @window AND Kind = 2 AND BucketHash = @SubjectHash;
            IF @@ROWCOUNT = 0 INSERT dbo.SharedRateLimitBuckets (Policy, WindowId, Kind, BucketHash, Hits)
                VALUES (@Policy, @window, 2, @SubjectHash, 1);
        END
        COMMIT TRANSACTION;
        SELECT CAST(1 AS bit), 0;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
GRANT EXECUTE ON [dbo].[usp_ReserveSharedRateLimit] TO [ApiRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_SetDeletionRecoveryGeneration @Generation bigint
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @@TRANCOUNT <> 0 OR (2 & @@OPTIONS) = 2
        THROW 51463, 'Updating the deletion recovery generation requires an independent session.', 1;
    IF @Generation IS NULL OR @Generation < 0
        THROW 51460, 'The deletion recovery generation is invalid.', 1;
    IF ISNULL(APPLOCK_MODE(N'public', N'Identity.AuditRetention', N'Session'), N'') <> N'Exclusive'
        THROW 51461, 'The deletion recovery barrier is not held by this session.', 1;
    DECLARE @actualGeneration bigint;
    SELECT @actualGeneration = Generation FROM dbo.DeletionRecoveryState WITH (UPDLOCK, HOLDLOCK) WHERE Id = 1;
    IF @actualGeneration IS NULL OR @Generation < @actualGeneration
        THROW 51464, 'The deletion recovery generation cannot move backwards.', 1;
    IF @Generation > @actualGeneration
        UPDATE dbo.DeletionRecoveryState SET Generation = @Generation WHERE Id = 1;
    SELECT @Generation;
END

GO
DENY EXECUTE ON [dbo].[usp_SetDeletionRecoveryGeneration] TO [AccountDeletionRecoveryRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_SetDeletionRecoveryGeneration] TO [AccountDeletionRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_SetDeletionRecoveryGeneration] TO [CoreRuntime] AS [dbo]
GO
GRANT EXECUTE ON [dbo].[usp_SetDeletionRecoveryGeneration] TO [DeletionRecoveryOperator] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_SetDeletionRecoveryGeneration] TO [OrganizationDeletionRecoveryRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_SetDeletionRecoveryGeneration] TO [OrganizationDeletionRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_SetDeletionRecoveryGeneration] TO [ProviderLogRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_SetDeletionRecoveryGeneration] TO [WorkerRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_StageUserImage
    @Issuer varbinary(513), @Subject varbinary(513), @OperationId uniqueidentifier,
    @Content varbinary(max), @CorrelationId nvarchar(64)
AS
BEGIN
    SET NOCOUNT ON;
    IF @@TRANCOUNT <> 0 THROW 51300, 'Image staging requires an independent transaction.', 1;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC dbo.usp_LockCore;
        IF @Issuer IS NULL OR @Subject IS NULL OR @OperationId IS NULL
            OR @OperationId = CONVERT(uniqueidentifier, 0x0) OR @Content IS NULL
            OR DATALENGTH(@Content) > 5000000 OR @CorrelationId IS NULL OR LEN(@CorrelationId) = 0
            THROW 51301, 'Invalid image staging parameters.', 1;

        DECLARE @UserId uniqueidentifier;
        SELECT @UserId = u.Id FROM dbo.Users u JOIN dbo.ExternalIdentities i ON i.UserId = u.Id
            WHERE i.Issuer = @Issuer AND i.Subject = @Subject AND u.Status = N'active';
        IF @UserId IS NULL
        BEGIN
            COMMIT TRANSACTION;
            SELECT 0 AS Result, CAST(NULL AS uniqueidentifier) AS UserId;
            RETURN;
        END;
        IF EXISTS (SELECT 1 FROM dbo.UserImageSlots WHERE UserId = @UserId AND PendingOperationId IS NOT NULL)
        BEGIN
            IF EXISTS (SELECT 1 FROM dbo.UserImageSlots WHERE UserId = @UserId
                AND PendingOperationId = @OperationId AND DATALENGTH(PendingContent) = DATALENGTH(@Content)
                AND PendingContent = @Content)
            BEGIN
                COMMIT TRANSACTION;
                SELECT 2 AS Result, @UserId AS UserId;
                RETURN;
            END;
            IF EXISTS (SELECT 1 FROM dbo.UserImageSlots WHERE UserId = @UserId AND PendingOperationId = @OperationId)
                THROW 51302, 'Image operation conflicts with staged content.', 1;
            COMMIT TRANSACTION;
            SELECT 1 AS Result, @UserId AS UserId;
            RETURN;
        END;
        IF NOT EXISTS (SELECT 1 FROM dbo.UserImageSlots WHERE UserId = @UserId)
            INSERT dbo.UserImageSlots (UserId) VALUES (@UserId);
        UPDATE dbo.UserImageSlots SET PendingOperationId = @OperationId, PendingContent = @Content
            WHERE UserId = @UserId;
        INSERT dbo.AuditRecords (Id, ActorType, ActorId, SubjectUserId, Action, TargetType, TargetId, OccurredAt, CorrelationId)
            VALUES (NEWID(), N'user', CONVERT(nvarchar(36), @UserId), @UserId,
                CASE WHEN DATALENGTH(@Content) = 0 THEN N'user.photo_removed' ELSE N'user.photo_updated' END,
                N'user', CONVERT(nvarchar(36), @UserId), SYSDATETIMEOFFSET(), @CorrelationId);
        COMMIT TRANSACTION;
        SELECT 2 AS Result, @UserId AS UserId;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
GRANT EXECUTE ON [dbo].[usp_StageUserImage] TO [ApiRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE   PROCEDURE dbo.usp_SetAuditRetentionPolicy @Unit nvarchar(max), @Amount int, @Reason nvarchar(max)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @@TRANCOUNT <> 0 OR (2 & @@OPTIONS) = 2 THROW 51400, 'An independent transaction with implicit transactions disabled is required.', 1;
    IF @Unit IS NULL OR @Amount IS NULL OR @Reason IS NULL OR LTRIM(RTRIM(@Reason)) = N''
        OR DATALENGTH(@Reason) > 2000 OR NOT (
            (@Unit COLLATE Latin1_General_100_BIN2 = N'days' AND DATALENGTH(@Unit) = 8 AND @Amount BETWEEN 90 AND 2555)
            OR (@Unit COLLATE Latin1_General_100_BIN2 = N'months' AND DATALENGTH(@Unit) = 12 AND @Amount BETWEEN 4 AND 84))
        THROW 51401, 'Invalid audit retention policy.', 1;
    BEGIN TRY
        BEGIN TRANSACTION;
        DECLARE @lock int;
        EXEC @lock = sys.sp_getapplock @Resource = N'Identity.AuditRetention', @LockMode = 'Exclusive',
            @LockOwner = 'Transaction', @LockTimeout = 30000, @DbPrincipal = 'public';
        IF @lock < 0 THROW 51402, 'Could not acquire audit retention lock.', 1;
        DECLARE @oldUnit nvarchar(6), @oldAmount int;
        SELECT @oldUnit = Unit, @oldAmount = Amount FROM dbo.AuditRetentionPolicy WITH (UPDLOCK, HOLDLOCK) WHERE Id = 1;
        IF @oldUnit IS NULL THROW 51403, 'Audit retention policy is missing.', 1;
        UPDATE dbo.AuditRetentionPolicy SET Unit = @Unit, Amount = @Amount, PolicyEverChanged = 1 WHERE Id = 1;
        DECLARE @before nvarchar(max) = (SELECT @oldUnit AS unit, @oldAmount AS amount FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
        DECLARE @after nvarchar(max) = (SELECT @Unit AS unit, @Amount AS amount FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
        INSERT dbo.AuditRecords (Id, ActorType, ActorId, Action, TargetType, TargetId, OccurredAt, Reason, BeforeJson, AfterJson, CorrelationId)
            VALUES (NEWID(), N'operator', USER_NAME(), N'audit.retention_changed', N'audit_policy', N'1',
                SYSDATETIMEOFFSET(), @Reason, @before, @after, N'audit-retention');
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
DENY EXECUTE ON [dbo].[usp_SetAuditRetentionPolicy] TO [AccountDeletionRecoveryRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_SetAuditRetentionPolicy] TO [AccountDeletionRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_SetAuditRetentionPolicy] TO [CoreRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_SetAuditRetentionPolicy] TO [OrganizationDeletionRecoveryRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_SetAuditRetentionPolicy] TO [OrganizationDeletionRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_SetAuditRetentionPolicy] TO [ProviderLogRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_SetAuditRetentionPolicy] TO [WorkerRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_UpdateCurrentUserDisplayName
    @Issuer varbinary(513), @Subject varbinary(513), @DisplayName nvarchar(max), @Updated bit OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC dbo.usp_LockCore;
        IF @Issuer IS NULL OR @Subject IS NULL OR @DisplayName IS NULL
            OR DATALENGTH(@DisplayName) = 0 OR DATALENGTH(@DisplayName) > 200
            THROW 51001, 'Invalid display name parameters.', 1;
        UPDATE u SET DisplayName = @DisplayName
            FROM dbo.Users u JOIN dbo.ExternalIdentities i ON i.UserId = u.Id
            WHERE i.Issuer = @Issuer AND i.Subject = @Subject AND u.Status = N'active';
        SET @Updated = CASE WHEN @@ROWCOUNT = 1 THEN 1 ELSE 0 END;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
GRANT EXECUTE ON [dbo].[usp_UpdateCurrentUserDisplayName] TO [ApiRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_ReplayProviderLogs
    @Issuer nvarchar(max), @EventId nvarchar(max), @ExpectedVersion bigint, @Reason nvarchar(max)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @issuerUtf8 varbinary(max) = CONVERT(varbinary(max), CONVERT(varchar(max), @Issuer COLLATE Latin1_General_100_BIN2_UTF8));
    DECLARE @issuerKey varbinary(max) = @issuerUtf8 + 0x01;
    DECLARE @eventKey varbinary(max) = CONVERT(varbinary(max), CONVERT(varchar(max), @EventId COLLATE Latin1_General_100_BIN2_UTF8)) + 0x01;
    IF @Issuer IS NULL OR LTRIM(RTRIM(@Issuer)) = N'' OR DATALENGTH(@issuerUtf8) > 512
        OR @EventId IS NULL OR @EventId = N'' OR DATALENGTH(@eventKey) > 257 OR @EventId COLLATE Latin1_General_100_BIN2 LIKE N'%[^A-Za-z0-9_-]%'
        OR @ExpectedVersion IS NULL OR @ExpectedVersion < 0 OR @Reason IS NULL OR LTRIM(RTRIM(@Reason)) = N'' OR DATALENGTH(@Reason) > 2000
        THROW 51021, 'Invalid provider log replay request.', 1;
    BEGIN TRY
        BEGIN TRANSACTION;
        DECLARE @currentVersion bigint, @replayed bit = 0;
        SELECT @currentVersion = Version FROM dbo.ProviderIngestionCheckpoints WITH (UPDLOCK, HOLDLOCK) WHERE Issuer = @issuerKey;
        IF @currentVersion = @ExpectedVersion AND EXISTS (SELECT 1 FROM dbo.ProviderEventReceipts WHERE Issuer = @issuerKey AND EventId = @eventKey)
        BEGIN
            UPDATE dbo.ProviderIngestionCheckpoints SET NextUrl = @Issuer + N'api/v2/logs?from=' + @EventId + N'&take=100', Version = Version + 1
                WHERE Issuer = @issuerKey;
            SET @replayed = 1;
        END
        DECLARE @before nvarchar(max) = (SELECT @currentVersion AS version FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        DECLARE @after nvarchar(max) = (SELECT @replayed AS replayed, @ExpectedVersion AS expectedVersion FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
        INSERT dbo.AuditRecords (Id, ActorType, ActorId, Action, TargetType, TargetId, OccurredAt, Reason, BeforeJson, AfterJson, CorrelationId)
            VALUES (NEWID(), N'operator', USER_NAME(), N'provider.logs.replay_requested', N'provider_checkpoint',
                LOWER(CONVERT(varchar(64), HASHBYTES('SHA2_256', @issuerUtf8), 2)), SYSDATETIMEOFFSET(), @Reason, @before, @after, N'operator-provider-replay');
        COMMIT TRANSACTION;
        SELECT @replayed AS Replayed;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_ReconcileProviderReceipts
    @Issuer nvarchar(max), @Events dbo.ProviderEventIds READONLY, @Reason nvarchar(max)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @issuerUtf8 varbinary(max) = CONVERT(varbinary(max), CONVERT(varchar(max), @Issuer COLLATE Latin1_General_100_BIN2_UTF8));
    DECLARE @issuerKey varbinary(max) = @issuerUtf8 + 0x01;
    DECLARE @provided int = (SELECT COUNT(*) FROM @Events);
    IF @Issuer IS NULL OR LTRIM(RTRIM(@Issuer)) = N'' OR DATALENGTH(@issuerUtf8) > 512 OR @provided NOT BETWEEN 1 AND 100
        OR @Reason IS NULL OR LTRIM(RTRIM(@Reason)) = N'' OR DATALENGTH(@Reason) > 2000
        OR EXISTS (SELECT 1 FROM @Events WHERE LTRIM(RTRIM(EventId)) = N'' OR DATALENGTH(CONVERT(varchar(max), EventId COLLATE Latin1_General_100_BIN2_UTF8)) > 256)
        OR EXISTS (SELECT 1 FROM @Events GROUP BY CONVERT(varbinary(257), CONVERT(varbinary(max), CONVERT(varchar(max), EventId COLLATE Latin1_General_100_BIN2_UTF8)) + 0x01) HAVING COUNT(*) > 1)
        THROW 51022, 'Invalid provider receipt reconciliation request.', 1;
    BEGIN TRY
        BEGIN TRANSACTION;
        DECLARE @matched int = (SELECT COUNT(*) FROM dbo.ProviderEventReceipts AS receipt
            JOIN @Events AS supplied ON receipt.EventId = CONVERT(varbinary(max), CONVERT(varchar(max), supplied.EventId COLLATE Latin1_General_100_BIN2_UTF8)) + 0x01
            WHERE receipt.Issuer = @issuerKey);
        DECLARE @after nvarchar(max) = (SELECT @provided AS provided, @matched AS matched FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
        INSERT dbo.AuditRecords (Id, ActorType, ActorId, Action, TargetType, TargetId, OccurredAt, Reason, AfterJson, CorrelationId)
            VALUES (NEWID(), N'operator', USER_NAME(), N'provider.logs.reconciled', N'provider_checkpoint',
                LOWER(CONVERT(varchar(64), HASHBYTES('SHA2_256', @issuerUtf8), 2)), SYSDATETIMEOFFSET(), @Reason, @after, N'operator-provider-reconcile');
        COMMIT TRANSACTION;
        SELECT @provided AS ProvidedCount, @matched AS MatchedCount;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_ReleaseAuditLegalHoldCoordinated
    @Id uniqueidentifier, @Scope nvarchar(max), @SubjectId uniqueidentifier, @Reason nvarchar(max)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @@TRANCOUNT <> 0 OR (2 & @@OPTIONS) = 2
        THROW 51400, 'An independent transaction with implicit transactions disabled is required.', 1;
    IF ISNULL(APPLOCK_MODE(N'public', N'Identity.AuditRetention', N'Session'), N'') <> N'Exclusive'
        THROW 51432, 'The audit hold barrier is not held by this session.', 1;
    IF @Id IS NULL OR @Id = CONVERT(uniqueidentifier, 0x0) OR @Scope IS NULL OR @Reason IS NULL
        OR LTRIM(RTRIM(@Reason)) = N'' OR DATALENGTH(@Reason) > 2000
        OR NOT (
            (@Scope COLLATE Latin1_General_100_BIN2 = N'global' AND DATALENGTH(@Scope) = 12 AND @SubjectId IS NULL)
            OR (@Scope COLLATE Latin1_General_100_BIN2 = N'organization' AND DATALENGTH(@Scope) = 24
                AND @SubjectId IS NOT NULL AND @SubjectId <> CONVERT(uniqueidentifier, 0x0))
            OR (@Scope COLLATE Latin1_General_100_BIN2 = N'user' AND DATALENGTH(@Scope) = 8
                AND @SubjectId IS NOT NULL AND @SubjectId <> CONVERT(uniqueidentifier, 0x0)))
        THROW 51404, 'Invalid legal hold release.', 1;
    BEGIN TRY
        BEGIN TRANSACTION;
        DECLARE @storedScope nvarchar(12), @storedSubjectId uniqueidentifier, @releasedAt datetimeoffset;
        SELECT @storedScope = Scope, @storedSubjectId = SubjectId, @releasedAt = ReleasedAt
            FROM dbo.AuditLegalHolds WITH (UPDLOCK, HOLDLOCK) WHERE Id = @Id;
        IF @@ROWCOUNT <> 1
            THROW 51405, 'Legal hold is missing.', 1;
        IF @storedScope COLLATE Latin1_General_100_BIN2 <> @Scope COLLATE Latin1_General_100_BIN2
            OR (@storedSubjectId IS NULL AND @SubjectId IS NOT NULL)
            OR (@storedSubjectId IS NOT NULL AND @SubjectId IS NULL)
            OR (@storedSubjectId IS NOT NULL AND @storedSubjectId <> @SubjectId)
            THROW 51433, 'The legal hold conflicts with external evidence.', 1;
        IF @releasedAt IS NULL
        BEGIN
            DECLARE @now datetimeoffset = SYSDATETIMEOFFSET();
            UPDATE dbo.AuditLegalHolds SET ReleasedAt = @now WHERE Id = @Id;
            INSERT dbo.AuditRecords (Id, ActorType, ActorId, Action, TargetType, TargetId, OccurredAt, Reason, CorrelationId)
                VALUES (NEWID(), N'operator', USER_NAME(), N'audit.hold_released', N'audit_hold', CONVERT(nvarchar(36), @Id),
                    @now, @Reason, N'audit-retention');
        END
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END

GO
DENY EXECUTE ON [dbo].[usp_ReleaseAuditLegalHoldCoordinated] TO [AccountDeletionRecoveryRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_ReleaseAuditLegalHoldCoordinated] TO [AccountDeletionRuntime] AS [dbo]
GO
GRANT EXECUTE ON [dbo].[usp_ReleaseAuditLegalHoldCoordinated] TO [AuditHoldOperator] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_ReleaseAuditLegalHoldCoordinated] TO [CoreRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_ReleaseAuditLegalHoldCoordinated] TO [OrganizationDeletionRecoveryRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_ReleaseAuditLegalHoldCoordinated] TO [OrganizationDeletionRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_ReleaseAuditLegalHoldCoordinated] TO [ProviderLogRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_ReleaseAuditLegalHoldCoordinated] TO [WorkerRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_ReleaseAuditLegalHold @Id uniqueidentifier, @Reason nvarchar(max)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @@TRANCOUNT <> 0 OR (2 & @@OPTIONS) = 2 THROW 51400, 'An independent transaction with implicit transactions disabled is required.', 1;
    IF @Id IS NULL OR @Id = CONVERT(uniqueidentifier, 0x0) OR @Reason IS NULL
        OR LTRIM(RTRIM(@Reason)) = N'' OR DATALENGTH(@Reason) > 2000
        THROW 51404, 'Invalid legal hold release.', 1;
    BEGIN TRY
        BEGIN TRANSACTION;
        DECLARE @lock int;
        EXEC @lock = sys.sp_getapplock @Resource = N'Identity.AuditRetention', @LockMode = 'Exclusive',
            @LockOwner = 'Transaction', @LockTimeout = 30000, @DbPrincipal = 'public';
        IF @lock < 0 THROW 51402, 'Could not acquire audit retention lock.', 1;
        DECLARE @now datetimeoffset = SYSDATETIMEOFFSET();
        UPDATE dbo.AuditLegalHolds SET ReleasedAt = @now WHERE Id = @Id AND ReleasedAt IS NULL;
        IF @@ROWCOUNT <> 1 THROW 51405, 'Legal hold is missing or already released.', 1;
        INSERT dbo.AuditRecords (Id, ActorType, ActorId, Action, TargetType, TargetId, OccurredAt, Reason, CorrelationId)
            VALUES (NEWID(), N'operator', USER_NAME(), N'audit.hold_released', N'audit_hold', CONVERT(nvarchar(36), @Id),
                @now, @Reason, N'audit-retention');
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
DENY EXECUTE ON [dbo].[usp_ReleaseAuditLegalHold] TO [AccountDeletionRecoveryRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_ReleaseAuditLegalHold] TO [AccountDeletionRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_ReleaseAuditLegalHold] TO [AuditHoldOperator] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_ReleaseAuditLegalHold] TO [CoreRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_ReleaseAuditLegalHold] TO [OrganizationDeletionRecoveryRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_ReleaseAuditLegalHold] TO [OrganizationDeletionRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_ReleaseAuditLegalHold] TO [ProviderLogRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_ReleaseAuditLegalHold] TO [WorkerRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_PlaceAuditLegalHoldCoordinated
    @Id uniqueidentifier, @Scope nvarchar(max), @SubjectId uniqueidentifier,
    @ExpectedReleased bit, @Reason nvarchar(max)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @@TRANCOUNT <> 0 OR (2 & @@OPTIONS) = 2
        THROW 51400, 'An independent transaction with implicit transactions disabled is required.', 1;
    IF ISNULL(APPLOCK_MODE(N'public', N'Identity.AuditRetention', N'Session'), N'') <> N'Exclusive'
        THROW 51432, 'The audit hold barrier is not held by this session.', 1;
    IF @Id IS NULL OR @Id = CONVERT(uniqueidentifier, 0x0) OR @Scope IS NULL OR @ExpectedReleased IS NULL OR @Reason IS NULL
        OR LTRIM(RTRIM(@Reason)) = N'' OR DATALENGTH(@Reason) > 2000 OR NOT (
            (@Scope COLLATE Latin1_General_100_BIN2 = N'global' AND DATALENGTH(@Scope) = 12 AND @SubjectId IS NULL)
            OR (@Scope COLLATE Latin1_General_100_BIN2 = N'organization' AND DATALENGTH(@Scope) = 24
                AND @SubjectId IS NOT NULL AND @SubjectId <> CONVERT(uniqueidentifier, 0x0))
            OR (@Scope COLLATE Latin1_General_100_BIN2 = N'user' AND DATALENGTH(@Scope) = 8
                AND @SubjectId IS NOT NULL AND @SubjectId <> CONVERT(uniqueidentifier, 0x0)))
        THROW 51404, 'Invalid legal hold.', 1;
    BEGIN TRY
        BEGIN TRANSACTION;
        DECLARE @existingScope nvarchar(12), @existingSubjectId uniqueidentifier, @releasedAt datetimeoffset;
        SELECT @existingScope = Scope, @existingSubjectId = SubjectId, @releasedAt = ReleasedAt
            FROM dbo.AuditLegalHolds WITH (UPDLOCK, HOLDLOCK) WHERE Id = @Id;
        IF @existingScope IS NOT NULL
        BEGIN
            IF @existingScope COLLATE Latin1_General_100_BIN2 <> @Scope COLLATE Latin1_General_100_BIN2
                OR (@existingSubjectId IS NULL AND @SubjectId IS NOT NULL)
                OR (@existingSubjectId IS NOT NULL AND @SubjectId IS NULL)
                OR (@existingSubjectId IS NOT NULL AND @existingSubjectId <> @SubjectId)
                OR (@releasedAt IS NOT NULL AND @ExpectedReleased = 0)
                THROW 51433, 'The existing legal hold conflicts with the requested placement.', 1;
        END
        ELSE
        BEGIN
            DECLARE @now datetimeoffset = SYSDATETIMEOFFSET();
            INSERT dbo.AuditLegalHolds (Id, Scope, SubjectId, PlacedAt) VALUES (@Id, @Scope, @SubjectId, @now);
            DECLARE @after nvarchar(max) = (SELECT @Scope AS scope, @SubjectId AS subjectId
                FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
            INSERT dbo.AuditRecords (Id, ActorType, ActorId, Action, TargetType, TargetId, OccurredAt, Reason, AfterJson, CorrelationId)
                VALUES (NEWID(), N'operator', USER_NAME(), N'audit.hold_placed', N'audit_hold', CONVERT(nvarchar(36), @Id),
                    @now, @Reason, @after, N'audit-retention');
        END
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END

GO
DENY EXECUTE ON [dbo].[usp_PlaceAuditLegalHoldCoordinated] TO [AccountDeletionRecoveryRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_PlaceAuditLegalHoldCoordinated] TO [AccountDeletionRuntime] AS [dbo]
GO
GRANT EXECUTE ON [dbo].[usp_PlaceAuditLegalHoldCoordinated] TO [AuditHoldOperator] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_PlaceAuditLegalHoldCoordinated] TO [CoreRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_PlaceAuditLegalHoldCoordinated] TO [OrganizationDeletionRecoveryRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_PlaceAuditLegalHoldCoordinated] TO [OrganizationDeletionRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_PlaceAuditLegalHoldCoordinated] TO [ProviderLogRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_PlaceAuditLegalHoldCoordinated] TO [WorkerRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_PlaceAuditLegalHold
    @Id uniqueidentifier, @Scope nvarchar(max), @SubjectId uniqueidentifier, @Reason nvarchar(max)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @@TRANCOUNT <> 0 OR (2 & @@OPTIONS) = 2 THROW 51400, 'An independent transaction with implicit transactions disabled is required.', 1;
    IF @Id IS NULL OR @Id = CONVERT(uniqueidentifier, 0x0) OR @Scope IS NULL OR @Reason IS NULL
        OR LTRIM(RTRIM(@Reason)) = N'' OR DATALENGTH(@Reason) > 2000 OR NOT (
            (@Scope COLLATE Latin1_General_100_BIN2 = N'global' AND DATALENGTH(@Scope) = 12 AND @SubjectId IS NULL)
            OR (@Scope COLLATE Latin1_General_100_BIN2 = N'organization' AND DATALENGTH(@Scope) = 24
                AND @SubjectId IS NOT NULL AND @SubjectId <> CONVERT(uniqueidentifier, 0x0))
            OR (@Scope COLLATE Latin1_General_100_BIN2 = N'user' AND DATALENGTH(@Scope) = 8
                AND @SubjectId IS NOT NULL AND @SubjectId <> CONVERT(uniqueidentifier, 0x0)))
        THROW 51404, 'Invalid legal hold.', 1;
    BEGIN TRY
        BEGIN TRANSACTION;
        DECLARE @lock int;
        EXEC @lock = sys.sp_getapplock @Resource = N'Identity.AuditRetention', @LockMode = 'Exclusive',
            @LockOwner = 'Transaction', @LockTimeout = 30000, @DbPrincipal = 'public';
        IF @lock < 0 THROW 51402, 'Could not acquire audit retention lock.', 1;
        DECLARE @now datetimeoffset = SYSDATETIMEOFFSET();
        INSERT dbo.AuditLegalHolds (Id, Scope, SubjectId, PlacedAt) VALUES (@Id, @Scope, @SubjectId, @now);
        DECLARE @after nvarchar(max) = (SELECT @Scope AS scope, @SubjectId AS subjectId FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        INSERT dbo.AuditRecords (Id, ActorType, ActorId, Action, TargetType, TargetId, OccurredAt, Reason, AfterJson, CorrelationId)
            VALUES (NEWID(), N'operator', USER_NAME(), N'audit.hold_placed', N'audit_hold', CONVERT(nvarchar(36), @Id),
                @now, @Reason, @after, N'audit-retention');
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
DENY EXECUTE ON [dbo].[usp_PlaceAuditLegalHold] TO [AccountDeletionRecoveryRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_PlaceAuditLegalHold] TO [AccountDeletionRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_PlaceAuditLegalHold] TO [AuditHoldOperator] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_PlaceAuditLegalHold] TO [CoreRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_PlaceAuditLegalHold] TO [OrganizationDeletionRecoveryRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_PlaceAuditLegalHold] TO [OrganizationDeletionRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_PlaceAuditLegalHold] TO [ProviderLogRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_PlaceAuditLegalHold] TO [WorkerRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_ListOrganizationDeletionMarkers
AS
BEGIN
    SET NOCOUNT ON;
    IF @@TRANCOUNT <> 0 THROW 51006, 'Organization deletion recovery requires an independent transaction.', 1;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC dbo.usp_LockCore;
        DECLARE @markers TABLE (OperationId uniqueidentifier, OrganizationId uniqueidentifier);
        INSERT @markers SELECT OperationId, OrganizationId FROM dbo.OrganizationDeletionMarkers;
        COMMIT TRANSACTION;
        SELECT OperationId, OrganizationId FROM @markers;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
GRANT EXECUTE ON [dbo].[usp_ListOrganizationDeletionMarkers] TO [OrganizationDeletionRecoveryRuntime] AS [dbo]
GO
GRANT EXECUTE ON [dbo].[usp_ListOrganizationDeletionMarkers] TO [OrganizationDeletionRuntime] AS [dbo]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE dbo.usp_CleanupAudit @MaximumCount int, @Reason nvarchar(max)
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @@TRANCOUNT <> 0 OR (2 & @@OPTIONS) = 2
        THROW 51410, 'Audit cleanup requires an independent transaction with implicit transactions disabled.', 1;
    IF @MaximumCount IS NULL OR @MaximumCount NOT BETWEEN 1 AND 500
        OR @Reason IS NULL OR LTRIM(RTRIM(@Reason)) = N'' OR DATALENGTH(@Reason) > 2000
        THROW 51411, 'Invalid audit cleanup request.', 1;
    IF EXISTS (SELECT 1 FROM sys.dm_exec_sessions WHERE session_id = @@SPID AND transaction_isolation_level = 5)
        THROW 51412, 'Snapshot isolation is not supported for audit cleanup.', 1;
    BEGIN TRY
        BEGIN TRANSACTION;
        DECLARE @lock int;
        EXEC @lock = sys.sp_getapplock @Resource = N'Identity.AuditRetention', @LockMode = 'Exclusive',
            @LockOwner = 'Transaction', @LockTimeout = 30000, @DbPrincipal = 'public';
        IF @lock < 0 THROW 51402, 'Could not acquire audit retention lock.', 1;

        DECLARE @unit nvarchar(6), @amount int;
        SELECT @unit = Unit, @amount = Amount FROM dbo.AuditRetentionPolicy WITH (UPDLOCK, HOLDLOCK) WHERE Id = 1;
        IF @unit IS NULL OR @amount IS NULL OR NOT (
            (@unit COLLATE Latin1_General_100_BIN2 = N'days' AND DATALENGTH(@unit) = 8 AND @amount BETWEEN 90 AND 2555)
            OR (@unit COLLATE Latin1_General_100_BIN2 = N'months' AND DATALENGTH(@unit) = 12 AND @amount BETWEEN 4 AND 84))
            THROW 51403, 'Audit retention policy is missing or invalid.', 1;
        IF NOT EXISTS (SELECT 1 FROM sys.triggers AS t
            WHERE t.object_id = OBJECT_ID(N'dbo.TR_AuditRecords_AppendOnly')
                AND t.parent_id = OBJECT_ID(N'dbo.AuditRecords') AND t.is_disabled = 0 AND t.is_instead_of_trigger = 1
                AND EXISTS (SELECT 1 FROM sys.trigger_events WHERE object_id = t.object_id AND type_desc = N'UPDATE')
                AND EXISTS (SELECT 1 FROM sys.trigger_events WHERE object_id = t.object_id AND type_desc = N'DELETE'))
            OR OBJECT_DEFINITION(OBJECT_ID(N'dbo.TR_AuditRecords_AppendOnly')) COLLATE Latin1_General_100_BIN2 <> N'CREATE TRIGGER dbo.TR_AuditRecords_AppendOnly ON dbo.AuditRecords INSTEAD OF UPDATE, DELETE AS BEGIN SET NOCOUNT ON; THROW 51009, ''Audit records are append-only.'', 1; END'
            OR OBJECT_DEFINITION(OBJECT_ID(N'dbo.TR_AuditRecords_AppendOnly')) IS NULL
            OR DATALENGTH(OBJECT_DEFINITION(OBJECT_ID(N'dbo.TR_AuditRecords_AppendOnly'))) <> DATALENGTH(N'CREATE TRIGGER dbo.TR_AuditRecords_AppendOnly ON dbo.AuditRecords INSTEAD OF UPDATE, DELETE AS BEGIN SET NOCOUNT ON; THROW 51009, ''Audit records are append-only.'', 1; END')
            THROW 51413, 'Audit append-only protection is unavailable or modified.', 1;

        DECLARE @blocked bit = CASE WHEN EXISTS (SELECT 1 FROM dbo.AuditLegalHolds WITH (HOLDLOCK) WHERE ReleasedAt IS NULL) THEN 1 ELSE 0 END;
        DECLARE @now datetimeoffset = TODATETIMEOFFSET(SYSUTCDATETIME(), '+00:00'), @deleted int = 0;
        IF @blocked = 0
        BEGIN
            SELECT TOP (@MaximumCount) Id INTO #AuditCleanupCandidates
            FROM dbo.AuditRecords WITH (READCOMMITTEDLOCK)
            WHERE dbo.ufn_IsAuditRetentionExpired(OccurredAt, @unit, @amount, @now) = 1
            ORDER BY OccurredAt, Id;
            IF EXISTS (SELECT 1 FROM #AuditCleanupCandidates)
            BEGIN
                DISABLE TRIGGER dbo.TR_AuditRecords_AppendOnly ON dbo.AuditRecords;
                DELETE audit FROM dbo.AuditRecords AS audit
                    JOIN #AuditCleanupCandidates AS selected ON selected.Id = audit.Id
                    WHERE dbo.ufn_IsAuditRetentionExpired(audit.OccurredAt, @unit, @amount, @now) = 1;
                SET @deleted = @@ROWCOUNT;
                ENABLE TRIGGER dbo.TR_AuditRecords_AppendOnly ON dbo.AuditRecords;
            END
        END
        DECLARE @after nvarchar(max) = (SELECT @unit AS unit, @amount AS amount, @deleted AS deleted,
            @blocked AS blockedByHold FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
        INSERT dbo.AuditRecords (Id, ActorType, ActorId, Action, TargetType, TargetId, OccurredAt, Reason, AfterJson, CorrelationId)
            VALUES (NEWID(), N'operator', ORIGINAL_LOGIN(), N'audit.cleanup', N'audit_policy', N'1',
                @now, @Reason, @after, N'audit-retention');
        COMMIT TRANSACTION;
        SELECT @deleted AS DeletedCount, @blocked AS BlockedByHold;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
DENY EXECUTE ON [dbo].[usp_CleanupAudit] TO [AccountDeletionRecoveryRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_CleanupAudit] TO [AccountDeletionRuntime] AS [dbo]
GO
GRANT EXECUTE ON [dbo].[usp_CleanupAudit] TO [AuditCleanupOperator] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_CleanupAudit] TO [CoreRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_CleanupAudit] TO [OrganizationDeletionRecoveryRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_CleanupAudit] TO [OrganizationDeletionRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_CleanupAudit] TO [ProviderLogRuntime] AS [dbo]
GO
DENY EXECUTE ON [dbo].[usp_CleanupAudit] TO [WorkerRuntime] AS [dbo]
GO
ALTER ROLE [CoreRuntime] ADD MEMBER [ApiRuntime];
GO
SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
GO
CREATE TRIGGER dbo.TR_AccountDeletionRequests_IdentityLinks
    ON dbo.AccountDeletionRequests AFTER INSERT AS
    BEGIN
        SET NOCOUNT ON;
        IF EXISTS (SELECT 1 FROM inserted r WHERE NOT EXISTS
            (SELECT 1 FROM dbo.ExternalIdentities i WHERE i.UserId = r.UserId))
            THROW 51102, 'Account deletion identity links are missing.', 1;
        INSERT dbo.AccountDeletionIdentityLinks (OperationId, ExternalIdentityId, Issuer, Subject)
            SELECT r.OperationId, i.Id, i.Issuer, i.Subject FROM inserted r
            JOIN dbo.ExternalIdentities i ON i.UserId = r.UserId;
    END
GO
SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
GO
CREATE TRIGGER dbo.TR_AuditRecords_AppendOnly ON dbo.AuditRecords INSTEAD OF UPDATE, DELETE AS BEGIN SET NOCOUNT ON; THROW 51009, 'Audit records are append-only.', 1; END
GO
SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
GO
CREATE TRIGGER dbo.TR_Organizations_AuditKey ON dbo.Organizations AFTER INSERT AS
BEGIN
    SET NOCOUNT ON;
    INSERT dbo.AuditOrganizations (Id) SELECT Id FROM inserted;
END
GO
SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
GO
CREATE TRIGGER dbo.TR_Organizations_SharedSsoManagement
ON dbo.Organizations AFTER UPDATE AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM inserted i
        JOIN deleted d ON d.Id = i.Id
        JOIN dbo.OrganizationSsoConnections manager ON manager.OrganizationId = i.Id
        JOIN dbo.OrganizationSsoConnections b ON b.SsoConnectionId = manager.SsoConnectionId
        WHERE d.Status = N'active' AND i.Status <> N'active' AND manager.CanManageConnection = 1
            AND b.OrganizationId <> i.Id AND b.Status = N'active')
        THROW 51214, 'Transfer shared SSO management before archiving the managing organization.', 1;
END
GO
SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
GO
CREATE TRIGGER dbo.TR_OrganizationSsoConnections_ActiveId
ON dbo.OrganizationSsoConnections AFTER INSERT, UPDATE AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM inserted i JOIN dbo.SsoConnections c ON c.Id = i.SsoConnectionId
               WHERE i.Status = N'active' AND c.ConnectionId IS NULL)
        THROW 51212, 'Active SSO bindings require a provider connection ID.', 1;
END
GO
SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
GO
CREATE TRIGGER dbo.TR_OrganizationSsoConnections_ProtectIssuance
ON dbo.OrganizationSsoConnections AFTER DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM deleted d JOIN dbo.SsoConnections c ON c.Id = d.SsoConnectionId
               WHERE c.IssuanceOperationId IS NOT NULL)
        THROW 51211, 'Cannot delete unresolved SSO issuance fences.', 1;
    IF EXISTS (SELECT 1 FROM deleted d
        JOIN dbo.OrganizationSsoConnections b ON b.SsoConnectionId = d.SsoConnectionId
        WHERE d.CanManageConnection = 1 AND b.OrganizationId <> d.OrganizationId
            AND b.Status = N'active')
        THROW 51214, 'Transfer shared SSO management before deleting the managing binding.', 1;
END
GO
SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
GO
CREATE TRIGGER dbo.TR_Permissions_Protect ON dbo.Permissions INSTEAD OF UPDATE, DELETE AS BEGIN SET NOCOUNT ON; THROW 51010, 'Authorization catalog changes require a controlled migration.', 1; END
GO
SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
GO
CREATE TRIGGER dbo.TR_RolePermissions_Protect ON dbo.RolePermissions INSTEAD OF UPDATE, DELETE AS BEGIN SET NOCOUNT ON; THROW 51010, 'Authorization catalog changes require a controlled migration.', 1; END
GO
SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
GO
CREATE TRIGGER dbo.TR_Roles_Protect ON dbo.Roles INSTEAD OF UPDATE, DELETE AS BEGIN SET NOCOUNT ON; THROW 51010, 'Authorization catalog changes require a controlled migration.', 1; END
GO
SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
GO
CREATE TRIGGER dbo.TR_SsoConnections_ActiveId
ON dbo.SsoConnections AFTER UPDATE AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM inserted i JOIN dbo.OrganizationSsoConnections b ON b.SsoConnectionId = i.Id
               WHERE i.ConnectionId IS NULL AND b.Status = N'active')
        THROW 51212, 'Active SSO bindings require a provider connection ID.', 1;
END
GO
INSERT [dbo].[Permissions] ([Id], [Code]) VALUES (N'd5d73ec4-943d-9407-610e-7568b50b7421', N'audit.read')
GO
INSERT [dbo].[Permissions] ([Id], [Code]) VALUES (N'edafd09a-fa1d-9de5-d063-93d01426fa1e', N'invitation.read')
GO
INSERT [dbo].[Permissions] ([Id], [Code]) VALUES (N'c453f89f-bdb5-8639-5190-6747d06a6eb8', N'invitation.write')
GO
INSERT [dbo].[Permissions] ([Id], [Code]) VALUES (N'a9271828-dde1-f8a9-e6d5-9347ecafba02', N'membership.read')
GO
INSERT [dbo].[Permissions] ([Id], [Code]) VALUES (N'bf34f2a4-ccc4-241a-1b1e-c1d608569a44', N'membership.write')
GO
INSERT [dbo].[Permissions] ([Id], [Code]) VALUES (N'dbca1786-42bd-0e69-5a95-4b7cc0d322c6', N'organization.read')
GO
INSERT [dbo].[Permissions] ([Id], [Code]) VALUES (N'e76d1841-e686-c1bc-0977-566e5ae05267', N'organization.write')
GO
INSERT [dbo].[Permissions] ([Id], [Code]) VALUES (N'8792bffe-ded3-8abd-737d-910ee2c87871', N'user.delete')
GO
INSERT [dbo].[Permissions] ([Id], [Code]) VALUES (N'2e962f47-d5e8-4fa6-aa9c-a668e74d0539', N'user.read')
GO
INSERT [dbo].[Permissions] ([Id], [Code]) VALUES (N'd4e76e31-36db-4faf-4a39-00c113f27e6f', N'user.write')
GO
INSERT [dbo].[Roles] ([Id], [Code]) VALUES (N'cedc332b-1f4e-c84b-fd73-8488758b7c35', N'Admin')
GO
INSERT [dbo].[Roles] ([Id], [Code]) VALUES (N'8718cb2f-45b5-7652-d154-c6c71b4cb7e8', N'Member')
GO
INSERT [dbo].[Roles] ([Id], [Code]) VALUES (N'c2b277c1-e1a9-2601-a172-101ac5ac5438', N'Owner')
GO
INSERT [dbo].[RolePermissions] ([RoleId], [PermissionId]) VALUES (N'c2b277c1-e1a9-2601-a172-101ac5ac5438', N'd4e76e31-36db-4faf-4a39-00c113f27e6f')
GO
INSERT [dbo].[RolePermissions] ([RoleId], [PermissionId]) VALUES (N'cedc332b-1f4e-c84b-fd73-8488758b7c35', N'd4e76e31-36db-4faf-4a39-00c113f27e6f')
GO
INSERT [dbo].[RolePermissions] ([RoleId], [PermissionId]) VALUES (N'c2b277c1-e1a9-2601-a172-101ac5ac5438', N'dbca1786-42bd-0e69-5a95-4b7cc0d322c6')
GO
INSERT [dbo].[RolePermissions] ([RoleId], [PermissionId]) VALUES (N'cedc332b-1f4e-c84b-fd73-8488758b7c35', N'dbca1786-42bd-0e69-5a95-4b7cc0d322c6')
GO
INSERT [dbo].[RolePermissions] ([RoleId], [PermissionId]) VALUES (N'8718cb2f-45b5-7652-d154-c6c71b4cb7e8', N'dbca1786-42bd-0e69-5a95-4b7cc0d322c6')
GO
INSERT [dbo].[RolePermissions] ([RoleId], [PermissionId]) VALUES (N'c2b277c1-e1a9-2601-a172-101ac5ac5438', N'e76d1841-e686-c1bc-0977-566e5ae05267')
GO
INSERT [dbo].[RolePermissions] ([RoleId], [PermissionId]) VALUES (N'cedc332b-1f4e-c84b-fd73-8488758b7c35', N'e76d1841-e686-c1bc-0977-566e5ae05267')
GO
INSERT [dbo].[RolePermissions] ([RoleId], [PermissionId]) VALUES (N'c2b277c1-e1a9-2601-a172-101ac5ac5438', N'c453f89f-bdb5-8639-5190-6747d06a6eb8')
GO
INSERT [dbo].[RolePermissions] ([RoleId], [PermissionId]) VALUES (N'cedc332b-1f4e-c84b-fd73-8488758b7c35', N'c453f89f-bdb5-8639-5190-6747d06a6eb8')
GO
INSERT [dbo].[RolePermissions] ([RoleId], [PermissionId]) VALUES (N'c2b277c1-e1a9-2601-a172-101ac5ac5438', N'd5d73ec4-943d-9407-610e-7568b50b7421')
GO
INSERT [dbo].[RolePermissions] ([RoleId], [PermissionId]) VALUES (N'cedc332b-1f4e-c84b-fd73-8488758b7c35', N'd5d73ec4-943d-9407-610e-7568b50b7421')
GO
INSERT [dbo].[RolePermissions] ([RoleId], [PermissionId]) VALUES (N'c2b277c1-e1a9-2601-a172-101ac5ac5438', N'8792bffe-ded3-8abd-737d-910ee2c87871')
GO
INSERT [dbo].[RolePermissions] ([RoleId], [PermissionId]) VALUES (N'cedc332b-1f4e-c84b-fd73-8488758b7c35', N'8792bffe-ded3-8abd-737d-910ee2c87871')
GO
INSERT [dbo].[RolePermissions] ([RoleId], [PermissionId]) VALUES (N'c2b277c1-e1a9-2601-a172-101ac5ac5438', N'a9271828-dde1-f8a9-e6d5-9347ecafba02')
GO
INSERT [dbo].[RolePermissions] ([RoleId], [PermissionId]) VALUES (N'cedc332b-1f4e-c84b-fd73-8488758b7c35', N'a9271828-dde1-f8a9-e6d5-9347ecafba02')
GO
INSERT [dbo].[RolePermissions] ([RoleId], [PermissionId]) VALUES (N'c2b277c1-e1a9-2601-a172-101ac5ac5438', N'edafd09a-fa1d-9de5-d063-93d01426fa1e')
GO
INSERT [dbo].[RolePermissions] ([RoleId], [PermissionId]) VALUES (N'cedc332b-1f4e-c84b-fd73-8488758b7c35', N'edafd09a-fa1d-9de5-d063-93d01426fa1e')
GO
INSERT [dbo].[RolePermissions] ([RoleId], [PermissionId]) VALUES (N'c2b277c1-e1a9-2601-a172-101ac5ac5438', N'2e962f47-d5e8-4fa6-aa9c-a668e74d0539')
GO
INSERT [dbo].[RolePermissions] ([RoleId], [PermissionId]) VALUES (N'cedc332b-1f4e-c84b-fd73-8488758b7c35', N'2e962f47-d5e8-4fa6-aa9c-a668e74d0539')
GO
INSERT [dbo].[RolePermissions] ([RoleId], [PermissionId]) VALUES (N'c2b277c1-e1a9-2601-a172-101ac5ac5438', N'bf34f2a4-ccc4-241a-1b1e-c1d608569a44')
GO
INSERT [dbo].[RolePermissions] ([RoleId], [PermissionId]) VALUES (N'cedc332b-1f4e-c84b-fd73-8488758b7c35', N'bf34f2a4-ccc4-241a-1b1e-c1d608569a44')
GO
INSERT [dbo].[AuditRetentionPolicy] ([Id], [Unit], [Amount], [PolicyEverChanged]) VALUES (1, N'months', 12, 0)
GO
INSERT [dbo].[DeletionRecoveryState] ([Id], [Generation]) VALUES (1, 0)