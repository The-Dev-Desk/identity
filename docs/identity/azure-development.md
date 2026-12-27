# Identity Azure development handoff

This is a development-only handoff, not proof that a new deployment is ready.
Do not use real users or data. An Azure development deployment exists, but
clean provisioning, provider flows, monitoring, and recovery still require
end-to-end verification. See the [Terraform root](https://github.com/The-Dev-Desk/identity/tree/main/infra/terraform).
The [readiness guide](production-readiness.md) describes the protected plan,
apply, deployment, and migration workflows and their prerequisites.

## Agree ownership and cost

Coordinate the shared Aspire AppHost and Azure resources with their owners.
The AppHost orchestrates local development; it does not deploy Azure resources.
Agree on subscription, region, resource groups, DNS, registry, networking,
state owners, database and application names before preparing plans. Use
separate state keys for Identity, Billing, and shared Platform components;
never let multiple states own the same resource.

Inventory existing state and plan storage, its keys, owners, and consumers
privately before changing them. Do not infer ownership or suitability for
reuse from names, and do not delete or adopt resources based on names alone.
Review SQL, logs, network, registry, storage, and email costs. Budgets are
alerts, not spending limits. A state-storage replacement or migration needs
its own reviewed plan, backups, and coordination with all consumers.

Identity and Billing can use separate databases on a Platform-owned SQL server
with independently scoped runtime and migration access. By default Identity
manages its own server. For a new development deployment, the optional
`external_development_foundation` references an existing workspace, SQL server,
and vault. An Identity/Billing-only vault belongs to Accounts; a vault shared
with future products belongs to Platform. The input does not adopt the vault
or configure its networking. Identity owns its database, not the shared
server. Set `manage_external_development_sql_network_rule = false` only after
the Accounts root owns the rule and any previous ownership is reconciled.
The referenced SQL server must match its configured ID and Azure SQL hostname
and be in the Identity region. Confirm Entra-only SQL authentication, network
paths, and permissions.

Do not switch an existing deployment by simply changing these inputs. Data
transfer, state ownership, network-rule ownership, rollback, and imports
require separate reviewed plans and recovery verification. The opt-in
`adopt_existing_development_database` imports an existing Identity database
without managing its configuration; it does not transfer data or server
ownership. Do not import a server managed elsewhere or share one database
between Identity and Billing.

The managed database's ID postcondition detects a mismatch with the configured
server. If the ID is unknown during planning, Terraform evaluates it after the
provider operation. It does not replace plan review, destruction protection,
or a verified backup.

## Configure Identity

1. Establish the resource group, Microsoft Entra SQL administrator, and
   Container Apps infrastructure subnet. Enable the necessary SQL and Key
   Vault service endpoints and verify connectivity and permissions. When
   reusing a separately managed environment, set
   `external_container_apps_environment_id` and, when needed,
   `workload_resource_group_name`; verify that the environment's actual
   subnet matches `container_apps_subnet_id`. A vault owner must separately
   configure networking for an external vault.
2. Copy `infra/terraform/development.tfvars.example` to a private, ignored
   `*.tfvars` file and fill in required values. Review the exact resource IDs,
   names, and ownership before using `resource_names` overrides. Overrides do
   not import resources; renaming may cause replacement or hit lifecycle
   protection. Inspect the complete plan, including identities, database,
   Application Insights, and any non-external foundation resources.
3. Configure the AzureRM backend using a private backend file based on
   `infra/terraform/backend.hcl.example`. Select an approved account,
   container, and unique development key; configure Entra data-plane access
   and locking. Do not commit credentials, private inputs, state, saved plans,
   or backend configuration. Review backend migration separately.
4. The example omits workloads. `app_images` requires immutable API, web,
   and worker image digests from `development_registry`; its migration image
   is required only when configuring the migration job. The registry password
   is a separately provisioned, versioned Key Vault secret. Setting
   `app_images` back to null plans deletion of managed workloads. Configure
   `iam` only after its distinct versioned SQL and Auth0 secrets exist.
   Provision and verify the SQL users and least-privilege roles separately.
   IAM needs either an explicitly trusted HTTP proxy network or development
   TCP TLS; do not trust arbitrary forwarded headers. Disabling tenant MFA
   requires the explicit Development host and is for test-only use.
5. Terraform creates the optional manual migration job but does not run it.
   Provision the separately scoped migration connection and SQL roles, then
   use the approved migration workflow before enabling dependent features.
   Worker processing, invitations, managed verification, image storage, and
   the Billing proxy are separately opt-in. The experimental Billing UI also
   requires `VITE_BILLING_ENABLED=true` when building the development web
   image. The development publication workflow sets
   `VITE_DEPLOYMENT_ENVIRONMENT=development`. Neither that build flag nor the
   runtime proxy provisions Billing or changes Billing's authorization and
   MFA requirements.

After a reviewed Terraform apply using a configuration that includes it,
Identity exports the API ingress hostname as `api_ingress_fqdn`; it is null
when application workloads are not configured. Existing state may not contain
the new output until such an apply. To retrieve the hostname directly from the
Azure Container App instead:

```powershell
az containerapp show --resource-group $group --name $apiApp --query properties.configuration.ingress.fqdn --output tsv
```

Set `$group` to the workload resource group and `$apiApp` to the Identity API
Container App name. For Billing's `development_api.identity_origin`,
construct the HTTPS origin using the actual hostname and selected ingress port,
for example `https://api.example.invalid:8080/` for development TCP TLS.
Confirm DNS from Billing, certificate SAN and trusted CA, SNI, and connectivity.
HTTP ingress instead requires verification of the trusted immediate proxy and
its header sanitization. A hostname alone establishes neither TLS nor proxy
trust; do not disable verification to make the integration work.

## Auth0, mail, and verification

Follow the [Auth0 guide](auth0.md), including its
[local/development mapping](auth0.md#shared-local-and-development-tenant).
Use a development SPA, API audience, connection, and server-side profile
client. The SPA's public client ID and audience must match its build and the
API's allowed clients. Register actual HTTPS callback, logout, and web origins.
The profile client requires `read:users`, not SPA credentials. Preserve
existing issuers, connection names, and subjects unless an identity migration
is reviewed; a shared tenant does not isolate tenant-wide management privileges.

For invitations, follow the [SendGrid and worker guide](invitations.md):
verify the sender, activate the dynamic invitation template, provision the
encryption key and a restricted Mail Send credential, and configure the worker
and HTTPS acceptance URL. Managed verification is a separate opt-in flow with
its own ticket client, SendGrid credential, and template; its API and SPA flags
must agree. When both flows are enabled they use the same encryption key name.
Keep secret values out of Terraform variables, browser builds, and logs; the
root accepts secret names and explicit versions, not values. Test actual
delivery and acceptance with test accounts: SendGrid HTTP 202 is not delivery.

## Review and verification gates

Use the protected, serialized development plan and apply workflows in the
[readiness guide](production-readiness.md). Review the exact private plan,
imports, existing state, and costs before applying; stop on unexpected create,
replacement, deletion, or ownership changes. Migrations and workload deployment
are separate operations. Verify DNS, TLS, subnet access, SQL role isolation,
provider callbacks and origins, image digests, health, email delivery,
invitation acceptance, rollback, and cost monitoring in the target environment.
Mock tests do not establish these live results. Coordinate shared-resource and
cross-repository changes with their owners.
