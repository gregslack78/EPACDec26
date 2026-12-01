# Setup and demo walkthrough

## Configured access

- Tenant: `4ab847a5-91e5-489b-b943-d47397b011fb`.
- Entra application: `epac-dec26-github`.
- Client ID: `4c17cf38-8b49-4d54-be01-4ea99e48d47b`.
- Service principal object ID: `05f5c0db-38f4-46e9-9e02-f674afd477e7`.
- Owner grants: management groups `dev` and `test` only.
- No client secret, certificate, or Microsoft Graph application permissions.

GitHub environments: `dev-plan`, `test-plan`, `dev-deploy`, `test-deploy`.
Each allows the `main` branch only and has `AZURE_CLIENT_ID` / `AZURE_TENANT_ID`
variables. Deployment environments have both `EPAC_DEPLOYMENTS_ENABLED=false`
and `EPAC_EXPORT_REVIEWED=false`.

The four federated credentials use issuer `https://token.actions.githubusercontent.com`,
audience `api://AzureADTokenExchange`, and subjects
`repo:gregslack78@85254974/EPACDec26@1479500364:environment:<environment-name>`.
This repository uses GitHub's immutable-subject format, including owner/repository IDs.
No PR or wildcard-branch federation is configured.

**GitHub limitation:** this private repository's billing plan rejected required
environment reviewers and main-branch protection. Proceeding without environment
reviewers was explicitly approved; branch protection also requires a GitHub plan upgrade.
Manual dispatch, main-only environments, deployment/export gates, and explicit
confirmation remain in place. These are demo safeguards, not separation of duties.

## 1. Export existing resources together

Run the checked-in official exporter, not the `EnterprisePolicyAsCode` module.
Use a fresh output folder for each run. With `-InputPacSelector '*'`, this
collects both configured PAC environments (`dev` and `test`).

```powershell
.\Scripts\Install-Dependencies.ps1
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
export folder, never the repo root. JSON exemptions are requested to match the
repository validator.
Review the ownership CSV, environment scopes, duplicates, inherited definitions,
child-scope definitions, and exemptions. The export explicitly includes child-scope definitions and Defender-generated
assignments for review; the repository still preserves Defender assignments during
deployment.

Copy the reviewed `policyDefinitions`, `policySetDefinitions`, `policyAssignments`,
and `policyExemptions` content into [Definitions](../Definitions), preserving
[global settings](../Definitions/global-settings.jsonc) and `pacOwnerId`.
Do not blindly overwrite one environment's files with another's. Keep an export backup.
The validator supports JSON/JSONC; add CSV support deliberately if needed later.

See the [official export guide](https://azure.github.io/enterprise-azure-policy-as-code/start-extracting-policy-resources/).

### Initial baseline result

The December 1, 2026 export used the checked-in official script with both environments,
child-scope definitions, auto-assigned assignments, and JSON exemptions enabled.
Both `dev` and `test` had zero exportable policy definitions, policy set definitions,
assignments, and exemptions. Each scope tree contained one management group and no
subscriptions or resource groups. The ownership CSV had no resource rows; only empty
active-exemption placeholders were generated.

The ignored local snapshot is in `Exports\baseline-20261201-112756`; its `export.log`
records the run. Nothing was copied into the managed definitions and neither
deployment gate was enabled.

## 2. Show a read-only plan

Commit/push the reviewed content. In GitHub Actions, run **Plan EPAC** from `main`,
select `dev` or `test`, and inspect logs plus the plan artifact.
Reconcile every proposed deletion before enabling deployment.

The audit-only [sample pack](../README.md#audit-only-sample-pack) now manages policy
definitions, initiatives, and assignments. Exemptions remain unmanaged because that
folder is absent. The workflow also reads the selected management group to verify
OIDC/Azure connectivity.

The initial sample plans were generated locally on December 1, 2026 using the official
checked-in scripts. Each environment proposed three new custom policies, two new
initiatives, and two new initiative assignments. Both assignments resolved to Audit,
including parameters omitted by EPAC because they matched initiative defaults.
There were no updates, replacements, deletions, or role changes. The ignored results
are in `Output\sample-audit-20261201-120934`, with separate `plans-dev` and `plans-test`
directories and run logs. These are local review evidence, not GitHub workflow artifacts;
the deployment workflow still requires a successful manual plan run from the same
main commit. Regenerate plans before any authorized deployment.

## 3. Deploy only when separately authorized

No deployment was authorized during initial setup.

After export reconciliation and explicit deployment approval:

1. Set `EPAC_EXPORT_REVIEWED=true` on the selected `<environment>-deploy` environment.
2. Set `EPAC_DEPLOYMENTS_ENABLED=true` there.
3. Run **Deploy EPAC** from `main` with the successful **Plan EPAC** run ID for the
   same main commit and environment; enter `deploy-dev` / `deploy-test`.
4. The workflow applies that artifact's policy plan, then its role plan.
5. Reset `EPAC_DEPLOYMENTS_ENABLED=false` after the demo window.

Dev and test are independent. Plans and deployments share a per-environment concurrency
group. Artifacts expire after seven days; regenerate plans after Azure drift or code changes.
Merging a PR never deploys. No scheduled enforcement or remediation workflow exists.
DeployIfNotExists/Modify assignments can still affect future resource changes once deployed.

## Recovery and maintenance

Deployments are not transactional. On failure, inspect Azure state and generate a
fresh plan. To reverse content, revert through a reviewed change, re-plan, and explicitly
deploy; Git revert alone changes nothing in Azure.

Keep the owner ID stable. Update the checked-in EPAC scripts, their provenance in
[Scripts/upstream.psd1](../Scripts/upstream.psd1), and matching upstream schemas together.
The root-level scripts in `Scripts` are repository-specific wrappers; do not overwrite
them when refreshing official script subdirectories. Local runs and Actions both invoke
the official scripts by path. Dependency installation installs/imports only the pinned
Az modules, not the EPAC module.
Review Dependabot action updates. To revoke automation, remove the federated credentials
or the two scoped Owner grants; never add a client secret as a workaround.
