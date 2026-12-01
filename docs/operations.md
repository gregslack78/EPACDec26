# Setup and demo walkthrough

## Configured access

- Tenant: `4ab847a5-91e5-489b-b943-d47397b011fb`.
- Entra application: `epac-dec26-github`.
- Client ID: supplied to Actions through each environment's `AZURE_CLIENT_ID` secret.
- Owner grants: management groups `dev` and `test` only.
- No client secret, certificate, or Microsoft Graph application permissions.

GitHub environments: `dev-plan`, `test-plan`, `dev-deploy`, `test-deploy`.
Each allows the `main` branch only and has `AZURE_CLIENT_ID` / `AZURE_TENANT_ID`
environment secrets, matching the official EPAC templates. The superseded variables
have been removed. GitHub stores the IDs encrypted and masks them in Actions logs;
Azure login still uses OIDC, not an Entra application client secret.
The deployment-ready design also references separate `dev-deploy-roles` and
`test-deploy-roles` environments; these still need to be configured before deployment
is enabled. See [approval setup](#3-configure-approvals-before-enabling-deployment).

Client and tenant IDs are identifiers, not credentials. The tenant ID remains in
[global settings](../Definitions/global-settings.jsonc) for official local script
execution. Earlier Git history also contains the identifiers; moving the Actions
configuration to secrets does not remove that history.

The four federated credentials use issuer `https://token.actions.githubusercontent.com`,
audience `api://AzureADTokenExchange`, and subjects
`repo:gregslack78@85254974/EPACDec26@1479500364:environment:<environment-name>`.
This repository uses GitHub's immutable-subject format, including owner/repository IDs.
No PR or wildcard-branch federation is configured.

**Approval status:** this repository is now public, making required environment
reviewers available. The earlier attempts were rejected while it was private.
**Both policy and role deployment jobs remain explicitly disabled** until the
deployment environments are protected and verified. Changing visibility does not
automatically configure reviewers. An environment name by itself provides no
approval gate. The manual workflows can plan, but cannot currently deploy.

## 1. Export existing resources together

Run the checked-in official exporter, not the `EnterprisePolicyAsCode` module.
Use a fresh output folder for each run. With `-InputPacSelector '*'`, this
collects both configured PAC environments (`dev` and `test`).

```powershell
Connect-AzAccount -Tenant '4ab847a5-91e5-489b-b943-d47397b011fb'
$output = Join-Path $PWD ("Exports\baseline-" + (Get-Date -Format 'yyyyMMdd-HHmmss'))
if (Test-Path -LiteralPath $output) { throw "Export folder already exists: $output" }
.\Scripts\Operations\Export-AzPolicyResources.ps1 `
    -DefinitionsRootFolder (Join-Path $PWD 'Definitions') `
    -OutputFolder $output `
    -InputPacSelector '*' `
    -IncludeChildScopes `
    -IncludeAutoAssigned `
    -ExemptionFiles json `
    -Interactive $false
```

The exporter processes both PAC environments. Results are under
`<output>\export\Definitions`, with the ownership CSV alongside that directory.
It deletes/recreates that output `Definitions` subdirectory, so use a fresh ignored
export folder, never the repo root. This example requests JSON exemption files.
Review the ownership CSV, environment scopes, duplicates, inherited definitions,
child-scope definitions, and exemptions. The export explicitly includes child-scope definitions and Defender-generated
assignments for review; the repository still preserves Defender assignments during
deployment.

Copy the reviewed `policyDefinitions`, `policySetDefinitions`, `policyAssignments`,
and `policyExemptions` content into [Definitions](../Definitions), preserving
[global settings](../Definitions/global-settings.jsonc) and `pacOwnerId`.
Do not blindly overwrite one environment's files with another's. Keep an export backup.
The official EPAC scripts handle validation; there is no repository-specific validator.

See the [official export guide](https://azure.github.io/enterprise-azure-policy-as-code/start-extracting-policy-resources/).

### Initial baseline result

The December 1, 2026 export used the checked-in official script with both environments,
child-scope definitions, auto-assigned assignments, and JSON exemptions enabled.
Both `dev` and `test` had zero exportable policy definitions, policy set definitions,
assignments, and exemptions. Each scope tree contained one management group and no
subscriptions or resource groups. The ownership CSV had no resource rows; only empty
active-exemption placeholders were generated.

The ignored local snapshot is in `Exports\baseline-20261201-112756`; its `export.log`
records the run. Nothing was copied into the managed definitions and no deployment
was performed during that export.

## 2. Show a read-only plan

Use PowerShell with the Az dependencies described in the
[local instructions](../README.md#local-plans). Run the official planner directly:

```powershell
Connect-AzAccount -Tenant '4ab847a5-91e5-489b-b943-d47397b011fb'
.\Scripts\Deploy\Build-DeploymentPlans.ps1 -PacEnvironmentSelector dev -InformationAction Continue
.\Scripts\Deploy\Build-DeploymentPlans.ps1 -PacEnvironmentSelector test -InformationAction Continue
```

Default output is `Output\plans-dev` or `Output\plans-test`. Supply a fresh
`-OutputFolder` to retain earlier results.

After committing/pushing reviewed content, run **EPAC Dev Workflow** or
**EPAC Test Workflow** from `main` in GitHub Actions. The plan stage runs in
`dev-plan` or `test-plan`. Inspect its logs and the `plans-dev` or `plans-test`
artifact under the run's **Summary -> Artifacts**.

The reusable [plan workflow](../.github/workflows/plan.yml) directly invokes the
official planner. The subsequent policy and role jobs are skipped because their
conditions currently contain `false`. Reconcile every proposed deletion before
enabling deployment.

The [sample pack](../README.md#sample-policy-pack) now manages policy
definitions, initiatives, and assignments. Exemptions remain unmanaged because that
folder is absent. Planning reads the selected environment in Azure; it does not
create definitions, assignments, identities, or RBAC grants.

The initial sample plans were generated locally on December 1, 2026 using the official
checked-in scripts. Each environment proposed three new custom policies, two new
initiatives, and two new initiative assignments. Both assignments resolved to Audit,
including parameters omitted by EPAC because they matched initiative defaults.
There were no updates, replacements, deletions, or role changes. The ignored results
are in `Output\sample-audit-20261201-120934`, with separate `plans-dev` and `plans-test`
directories and run logs. These are local review evidence, not GitHub workflow artifacts;
the new workflows generate and consume their own same-run artifacts, rather than
accepting previous plan run IDs. Regenerate plans before any authorized deployment.

### DeployIfNotExists role demo

The storage initiative now also includes
[deploy-blob-soft-delete.jsonc](../Definitions/policyDefinitions/deploy-blob-soft-delete.jsonc).
The three existing storage built-ins remain on Audit, while the separate
`blobSoftDeleteEffect` parameter selects DeployIfNotExists. Retention is seven days
in both environments. No workspace or external destination is required.

For the demo, inspect these files in each downloaded artifact. Because the upstream
workflow uploads the output directory, its contents include a `plans-dev` or
`plans-test` subdirectory:

1. `plans-<environment>\policy-plan.json`: the storage assignment has
   `identityRequired=true`, `identity.type=SystemAssigned`, and
   `managedIdentityLocation=eastus2`. Its effective `blobSoftDeleteEffect` is
   `DeployIfNotExists`; default-matching retention parameters may be omitted by EPAC.
2. `plans-<environment>\roles-plan.json`: `roleAssignments.added` includes one
   **Storage Account Contributor** grant to the storage assignment identity, at
   `/providers/Microsoft.Management/managementGroups/<environment>`.
3. Before the assignment is deployed, the role plan's `principalId` is `null`.
   This is expected: the system-assigned identity does not exist yet.
4. Once deployment has been enabled with working environment approvals, the policy
   stage deploys definitions, initiatives, and assignments first. Azure creates the
   identity. The role stage then runs
   [Deploy-RolesPlan.ps1](../Scripts/Deploy/Deploy-RolesPlan.ps1), resolves the principal
   ID, and creates the planned RBAC grant after its separate environment approval.
   The role job depends on the policy job; it cannot race identity creation.

Local read-only plans on December 1, 2026 confirmed four new custom policies, two
new initiatives, two new assignments, and one added role grant per environment.
The current plans are under `Output\dev\plans-dev` and `Output\test\plans-test`.
The governance assignment still has no managed identity. No updates, replacements,
deletions, or existing role removals were planned. No identity or role was created.

**Review the permission impact:** this role includes storage-account management
and access to account keys. A management-group grant inherits to its child
subscriptions; it is broader than a soft-delete-only custom role. Even with no
subscriptions currently in scope, a deployed grant would apply to future children.

After an authorized deployment and RBAC propagation, successful create/update
operations on matching Standard GPv2 accounts can trigger the soft-delete deployment.
A normal compliance scan only marks existing accounts noncompliant; it does not
remediate them. Existing accounts require a separately approved remediation task,
which this repository does not create. Seven-day retained deleted blobs can incur
storage charges. Longer existing retention already meets the existence condition
and is not intentionally reduced.

These are plan-time checks, not proof of a successful Azure resource deployment.
No actual DINE execution or remediation has been performed. Generating new plans
does not create identities, grant roles, or change storage settings.
An authorized future deployment must use a fresh run and review the plan produced
within that run before approving its deployment stages.

## 3. Configure approvals before enabling deployment

**Current state: planning only.** No successful deployment has been performed.
The old separate plan/deploy mechanism has been removed. There is no custom
deployment guard, previous-plan-run-ID lookup, acknowledgement field, or
environment-variable enable/export-review gate.

The callers are based on the official
[GitHub-flow starter](https://github.com/Azure/enterprise-azure-policy-as-code/blob/7fdbee25aa99695376773d87d14d1a8d31c7a1e7/StarterKit/Pipelines/GitHubActions/GitHub-Flow/epac-dev-workflow.yml).
The [policy](../.github/workflows/deploy-policy.yml) and
[role](../.github/workflows/deploy-roles.yml) reusable workflows download the plan
artifact from their own run and directly invoke the official local deployment
scripts. The upstream input name `planGitHubEnvironment` is retained; in deployment
templates it selects the deployment environment, not the planning environment.

Before enabling either environment:

1. Keep required-reviewer support available; the repository is now public for that
   purpose. Do not treat the existing main-only branch rules as approval rules.
2. Configure and verify required reviewers on `dev-deploy` and `test-deploy` for
   policy deployment. Create `dev-deploy-roles` and `test-deploy-roles` for separate
   role-stage approval, also restricted to `main`, with required reviewers.
   Configure each role environment's `AZURE_CLIENT_ID` and `AZURE_TENANT_ID` secrets.
   Disable administrator bypass where available if every deployment must be reviewed.
3. Add Entra federated credentials for the two new role environments using the same
   issuer/audience and immutable-subject pattern documented above. Without those
   credentials their Azure login will fail. No new environments or credentials were
   created as part of preparing these disabled workflows.
4. Only after verifying those protections, remove `false &&` from both deployment
   conditions in the relevant [dev](../.github/workflows/epac-dev-workflow.yml) or
   [test](../.github/workflows/epac-test-workflow.yml) caller. Keep the upstream
   plan-change conditions and the role job's dependency on policy deployment.
   Commit/push the reviewed change; do not enable stages as an approval workaround.
5. Start a fresh manual run from `main`. Review the newly produced policy and role
   plans, then approve policy deployment in its environment. After it succeeds,
   separately approve the role deployment. Both stages consume that run's artifact.

Dev and test are independent. Avoid overlapping runs for the same PAC environment.
Artifacts use GitHub's configured default retention; they no longer have a custom
seven-day override. Regenerate plans after Azure drift or code changes rather than
approving stale work. Pushes and PR merges do not trigger either caller.
No scheduled enforcement or remediation workflow exists.
DeployIfNotExists/Modify assignments can still affect future resource changes once deployed.

## Recovery and maintenance

Deployments are not transactional. On failure, inspect Azure state and generate a
fresh plan. To reverse content, revert through a reviewed change, re-plan, and explicitly
deploy; Git revert alone changes nothing in Azure.

Keep the owner ID stable. Update the checked-in EPAC scripts, matching upstream
schemas, and script-based starter workflows together. Record the reviewed upstream
version and commit in the [README](../README.md#repository). Preserve this repository's
environment settings and disabled deployment conditions when refreshing templates.
There are no custom script wrappers or custom tests. Local runs and Actions both
invoke the official scripts by path. Local execution requires Az dependencies;
Actions uses the upstream starter's `azure/powershell` action with `azPSVersion: latest`.
Neither path installs/imports the EPAC module.
Review Dependabot action updates. To revoke automation, remove the federated credentials
or the two scoped Owner grants; never add a client secret as a workaround.
