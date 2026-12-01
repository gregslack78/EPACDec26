# EPACDec26

A straightforward [Enterprise Azure Policy as Code](https://azure.github.io/enterprise-azure-policy-as-code/)
demo using GitHub Actions, based on the approach in
[Greg's quick-start guide](https://techfootonion.com/enterprise-policy-as-code-a-quick-start-setup-guide/).

## Environments

| PAC environment | Management-group ID | Desired state |
|---|---|---|
| `dev` | `dev` | `full` |
| `test` | `test` | `full` |

Both use tenant `4ab847a5-91e5-489b-b943-d47397b011fb` and `eastus2` for
policy-assignment managed identities. There is no tenant-root deployment.

**No policies have been deployed. The initial local-script export on December 1, 2026
found no exportable policy resources in dev or test.**
The repository includes audit samples and a blob soft-delete deployment demo, described below. With policy folders
populated, `full` can delete unmanaged policy resources missing from the repository.
Review every proposed deletion before deploying.
Defender for Cloud security/plan assignments are preserved.

## Repository

- [Definitions](Definitions/global-settings.jsonc): environment settings, sample
  policy definitions, initiatives, and assignments. No exemptions are managed yet.
- [Scripts](Scripts): checked-in official EPAC scripts.
  Official entry points are in [Deploy](Scripts/Deploy) and [Operations](Scripts/Operations);
  their shared dependencies are also included unchanged from upstream.
- [Schemas](Schemas): official EPAC schemas and upstream license, pinned to v11.5.13.
- [Workflows](.github/workflows): official script-based reusable workflows and
  independent manual dev/test callers with environment approvals before deployment.
- [Operations](docs/operations.md): identity details, export, and demo steps.

EPAC scripts are pinned to v11.5.13 and commit
[`7fdbee25aa99695376773d87d14d1a8d31c7a1e7`](https://github.com/Azure/enterprise-azure-policy-as-code/tree/7fdbee25aa99695376773d87d14d1a8d31c7a1e7),
with the upstream [license](Scripts/LICENSE). Both local runs and GitHub Actions
execute these files by path; neither installs nor imports the `EnterprisePolicyAsCode`
module. The workflows use the upstream starter's `azure/powershell` action with
`azPSVersion: latest`. Dependabot proposes action updates.

## Sample policy pack

The same samples target the `dev` and `test` management groups independently:

| Initiative | Controls | Assignment |
|---|---|---|
| [Governance audit baseline](Definitions/policySetDefinitions/governance-baseline.jsonc) | Required `Owner` tag on taggable resources; required `CostCenter` tag on resource groups; regional resources in `eastus2`/`westus2` for dev, `eastus2` only for test | [epac-demo-governance](Definitions/policyAssignments/governance-baseline.jsonc) |
| [Storage security baseline](Definitions/policySetDefinitions/storage-baseline.jsonc) | Audit secure transfer, minimum TLS 1.2, and anonymous blob access; deploy blob soft delete with at least seven-day retention | [epac-demo-storage](Definitions/policyAssignments/storage-baseline.jsonc) |

The governance initiative uses three custom [policy definitions](Definitions/policyDefinitions).
Tags are audited when missing or empty. The location sample excludes global resources
and resource groups and uses `Indexed` mode, so it checks taggable regional resources,
not every resource type. It is intentionally custom: the built-in Allowed locations
policy uses Deny rather than providing the audit-only behavior needed for this demo.

The governance assignment demonstrates parent/child inheritance: the parent holds
the initiative reference, assignment identity, audit effect, and tag parameters.
Its `dev/` and `test/` children each define their own environment scope and
`allowedLocations` parameter. Only the matching child produces an assignment for
the selected PAC environment; the assignment name stays the same in both scopes.

The storage initiative references three Microsoft built-ins rather than copying their rules.
Definitions and parameters were verified in Azure, with AzAdvertizer as the catalog:

- [Secure transfer](https://www.azadvertizer.net/azpolicyadvertizer/404c3081-a854-4457-ae30-26a93ef643f9.html), pinned to major version 2.
- [Minimum TLS version](https://www.azadvertizer.net/azpolicyadvertizer/fe83a0eb-a853-422d-aac2-1bffd182c5d0.html), pinned to major version 1.
- [Anonymous blob access](https://www.azadvertizer.net/azpolicyadvertizer/4fa4b6c0-31ca-4c0d-b10d-24b96f62a751.html), pinned to major version 3. This is not a public-network-access restriction.

The three original custom policies and the built-in storage checks remain on `Audit`.
Their initiative `effect` parameters allow only `Audit` or `Disabled`. Both assignment
files explicitly select `Audit` for those controls. `enforcementMode` is `Default`;
the individual control's effect determines whether it audits or deploys.
Edit the assignment parameters to change the demo tag names or regions.

### DeployIfNotExists and role-assignment demo

The custom [blob soft-delete policy](Definitions/policyDefinitions/deploy-blob-soft-delete.jsonc)
is the storage initiative's fourth control. It targets **Standard StorageV2 (GPv2)**
accounts, not premium accounts, legacy GPv1 accounts, or file-only accounts. It
deploys the account's existing/default blob-service configuration to enable blob
soft delete when it is disabled or its retention is below the selected minimum.
An enabled configuration with longer retention already satisfies the policy.
It needs no Log Analytics workspace or other destination.

The policy and initiative default this new control to `AuditIfNotExists` for reuse.
The storage assignment deliberately overrides `blobSoftDeleteEffect` to
**`DeployIfNotExists`** for both dev and test, with `blobSoftDeleteRetentionDays=7`.
Supported retention values are 7, 14, and 30 days. This is intentionally **not**
an audit-only assignment anymore: once deployed, it can configure matching storage
accounts following successful create/update operations. Existing noncompliant
accounts require a separately authorized remediation task. Retained deleted blobs
can incur storage charges.

The policy declares **Storage Account Contributor**
(`17d1049b-9a84-46fb-8f53-869881c3d3ab`) in `roleDefinitionIds`. EPAC derives a
system-assigned identity for `epac-demo-storage`, hosted in `eastus2`, and a role
grant at that assignment's **dev or test management-group scope**. No duplicate
manual role entry or separately provisioned identity is needed in the assignment file.
The governance assignment remains audit-only and has no identity.

**Permission warning:** Storage Account Contributor can manage storage accounts
and retrieve account keys, potentially giving access to their data. Its grant
inherits to subscriptions beneath the selected management group. This built-in
role is convenient for demonstrating EPAC role plans, not a least-privilege
soft-delete-only role. Review the scope and permissions before deployment.

See the [operations walkthrough](docs/operations.md#deployifnotexists-role-demo)
for the policy-plan/role-plan sequence. This implementation was checked with
read-only plans; actual resource deployment and remediation have not been tested.
References: [AzAdvertizer soft-delete example](https://www.azadvertizer.net/azpolicyadvertizer/dcff4ec6-f894-4975-964f-5e41f8db90a3.html),
[Microsoft blob soft-delete configuration](https://learn.microsoft.com/en-us/azure/storage/blobs/soft-delete-blob-enable),
and [DeployIfNotExists behavior](https://learn.microsoft.com/en-us/azure/governance/policy/concepts/effect-deploy-if-not-exists).

After deployment, compliance data requires applicable resources under the management
groups and time for Azure Policy evaluation. The initial export found no subscriptions
under either group, so an empty compliance view is expected until resources are in scope.
Creating files and generating plans do not deploy assignments or produce compliance data.

## Local plans

Use PowerShell 7.4 or newer with `Az.Accounts`, `Az.Resources`, and `Az.ResourceGraph`
available. If those dependencies are missing, install them from PowerShell Gallery:

```powershell
Install-Module Az.Accounts, Az.Resources, Az.ResourceGraph -Scope CurrentUser -Repository PSGallery
```

Run the official planner directly:

```powershell
Connect-AzAccount -Tenant '4ab847a5-91e5-489b-b943-d47397b011fb'
.\Scripts\Deploy\Build-DeploymentPlans.ps1 -PacEnvironmentSelector dev -InformationAction Continue
.\Scripts\Deploy\Build-DeploymentPlans.ps1 -PacEnvironmentSelector test -InformationAction Continue
```

Plans read Azure and validate definitions using the official
[Build-DeploymentPlans.ps1](Scripts/Deploy/Build-DeploymentPlans.ps1); they do not
deploy. Plans are written beneath `Output\plans-dev` and `Output\plans-test`, ignored
by Git. Use a fresh `-OutputFolder` when retaining earlier plans for comparison.

For exports, use the local [Export-AzPolicyResources.ps1](Scripts/Operations/Export-AzPolicyResources.ps1)
as shown in the [operations guide](docs/operations.md). Keep exported files separate
from `Definitions` until reviewed.

To update EPAC, download the `Scripts` directory and license from the official
[EPAC repository](https://github.com/Azure/enterprise-azure-policy-as-code) at a
reviewed commit. Update the matching schemas, script-based starter workflows, and
the version/commit recorded above together, preserving this repository's environment
configuration, environment approvals, and deployment ordering. Generate fresh plans for both
environments before deploying any updated version.

## GitHub Actions

Run **EPAC Dev Workflow** or **EPAC Test Workflow** manually from `main`. Each follows
the official EPAC GitHub-flow sequence: **Plan -> Deploy Policy -> Deploy Roles**,
using the checked-in scripts and an artifact from the same workflow run. There is
no separate deployment workflow, previous-plan-run-ID input, acknowledgement input,
custom deployment guard, or repository-specific script/test wrapper.

The reusable workflows come from the pinned upstream
[script-based templates](https://github.com/Azure/enterprise-azure-policy-as-code/tree/7fdbee25aa99695376773d87d14d1a8d31c7a1e7/StarterKit/Pipelines/GitHubActions/templates-ps1-scripts).
They read `AZURE_CLIENT_ID` and `AZURE_TENANT_ID` from GitHub environment **secrets**,
matching the upstream templates. These IDs are identifiers, not credentials; login
still uses OIDC without an Entra client secret. The callers adapt the upstream
[GitHub-flow starter](https://github.com/Azure/enterprise-azure-policy-as-code/blob/7fdbee25aa99695376773d87d14d1a8d31c7a1e7/StarterKit/Pipelines/GitHubActions/GitHub-Flow/epac-dev-workflow.yml)
for independent dev/test runs, manual-only triggers, repository environment names,
and separate policy/role deployment approval environments.

Deployment is enabled behind required environment approvals:

| Stage | Dev environment | Test environment | Required reviewer |
|---|---|---|---|
| Plan | `dev-plan` | `test-plan` | None |
| Deploy policies and assignments | `dev-deploy` | `test-deploy` | `gregslack78` |
| Deploy role assignments | `dev-deploy-roles` | `test-deploy-roles` | `gregslack78` |

All six environments are restricted to `main`. The four deployment environments
require `gregslack78` as the sole reviewer and disallow administrator bypass.
Self-approval is allowed so the same user can start and approve this solo demo.
After planning, review the artifact and approve policy deployment; after that
succeeds, separately approve role deployment. Stages run only when the plan calls
for changes. See the [walkthrough](docs/operations.md#3-run-an-approved-deployment).
Pushes and merges do not automatically run these workflows.

Moving identifiers into secrets does not rewrite Git history. Earlier commits still
contain client/tenant IDs, and the tenant ID remains in the EPAC environment settings
for direct local script execution. Those identifiers do not grant Azure access.

On the run's **Summary -> Artifacts**, download `plans-dev` or `plans-test` to inspect
the policy and role JSON plans. These new artifacts are consumed only within their
own run; older standalone-plan artifacts are not used. No remediation workflow is
configured.

One secretless OIDC identity has Owner on dev/test only, as requested. This simplifies
the demo but is broader than EPAC's recommended separate least-privilege identities.
Planning credentials can technically write; trusted main-branch code is essential.
