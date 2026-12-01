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
The repository now includes audit-only samples, described below. With policy folders
populated, `full` can delete unmanaged policy resources missing from the repository.
Review every proposed deletion before deploying.
Defender for Cloud security/plan assignments are preserved.

## Repository

- [Definitions](Definitions/global-settings.jsonc): environment settings, sample
  policy definitions, initiatives, and assignments. No exemptions are managed yet.
- [Scripts](Scripts): checked-in official EPAC scripts plus repository-specific helpers.
  Official entry points are in [Deploy](Scripts/Deploy) and [Operations](Scripts/Operations);
  their shared dependencies are also included unchanged from upstream.
  The four scripts directly under `Scripts` are repository-specific: Az dependency
  installation, definition validation, the read-only plan wrapper, and the deployment gate.
- [Schemas](Schemas): official EPAC schemas and upstream license, pinned to v11.5.13.
- [Workflows](.github/workflows): validation, manual planning, and manual deployment.
- [Operations](docs/operations.md): identity details, export, and demo steps.

EPAC scripts are pinned to v11.5.13 and commit
`7fdbee25aa99695376773d87d14d1a8d31c7a1e7` in [upstream.psd1](Scripts/upstream.psd1),
with the upstream [license](Scripts/LICENSE). Both local runs and GitHub Actions
execute these files by path; neither installs nor imports the `EnterprisePolicyAsCode`
module. Only Az modules are pinned in [required-modules.psd1](required-modules.psd1).
GitHub Actions are commit-pinned; Dependabot proposes action updates.

## Audit-only sample pack

The same samples target the `dev` and `test` management groups independently:

| Initiative | Controls | Assignment |
|---|---|---|
| [Governance audit baseline](Definitions/policySetDefinitions/governance-baseline.jsonc) | Required `Owner` tag on taggable resources; required `CostCenter` tag on resource groups; regional resources in `eastus2`/`westus2` for dev, `eastus2` only for test | [epac-demo-governance](Definitions/policyAssignments/governance-baseline.jsonc) |
| [Storage security audit baseline](Definitions/policySetDefinitions/storage-baseline.jsonc) | Secure transfer; minimum TLS 1.2; anonymous blob access disabled | [epac-demo-storage](Definitions/policyAssignments/storage-baseline.jsonc) |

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

The storage initiative references Microsoft built-ins rather than copying their rules.
Definitions and parameters were verified in Azure, with AzAdvertizer as the catalog:

- [Secure transfer](https://www.azadvertizer.net/azpolicyadvertizer/404c3081-a854-4457-ae30-26a93ef643f9.html), pinned to major version 2.
- [Minimum TLS version](https://www.azadvertizer.net/azpolicyadvertizer/fe83a0eb-a853-422d-aac2-1bffd182c5d0.html), pinned to major version 1.
- [Anonymous blob access](https://www.azadvertizer.net/azpolicyadvertizer/4fa4b6c0-31ca-4c0d-b10d-24b96f62a751.html), pinned to major version 3. This is not a public-network-access restriction.

All custom policies and both initiatives allow only `Audit` or `Disabled`, defaulting
to `Audit`. Both assignment files explicitly select `Audit`. `enforcementMode` is
`Default` so auditing remains active; it does not turn Audit into Deny. These samples
do not block requests, modify resources, deploy resources, create managed identities,
or grant roles. Edit the assignment parameters to change the demo tag names or regions.

After deployment, compliance data requires applicable resources under the management
groups and time for Azure Policy evaluation. The initial export found no subscriptions
under either group, so an empty compliance view is expected until resources are in scope.
Creating files and generating plans do not deploy assignments or produce compliance data.

## Local checks and plans

Use PowerShell 7.4 or newer:

```powershell
.\Scripts\Test-Definitions.ps1
.\Tests\Test-Repository.ps1

.\Scripts\Install-Dependencies.ps1
Connect-AzAccount -Tenant '4ab847a5-91e5-489b-b943-d47397b011fb'
.\Scripts\New-EpacPlan.ps1 -PacEnvironmentSelector dev
.\Scripts\New-EpacPlan.ps1 -PacEnvironmentSelector test
```

Validation needs no Azure credentials. Plans verify management-group access and run
the official [Build-DeploymentPlans.ps1](Scripts/Deploy/Build-DeploymentPlans.ps1);
they do not deploy. Output is ignored by Git. Archive/remove
the specific previous environment output before planning locally again.

For exports, use the local [Export-AzPolicyResources.ps1](Scripts/Operations/Export-AzPolicyResources.ps1)
as shown in the [operations guide](docs/operations.md). Keep exported files separate
from `Definitions` until reviewed.

To update EPAC, download the `Scripts` directory and license from the official
[EPAC repository](https://github.com/Azure/enterprise-azure-policy-as-code) at a
reviewed commit. Replace only the upstream subdirectories, leaving the four
repository-specific scripts intact. Update `Scripts/upstream.psd1` and the matching
schemas together, then run the checks above before planning.

## GitHub Actions

1. **Validate** runs on PRs and pushes to main, without Azure login.
2. **Plan EPAC** runs manually from main; select `dev` or `test` and review logs/artifacts.
3. **Deploy EPAC** runs manually from main using the reviewed plan run ID for the same
   commit. It deploys policies first, then managed-identity roles. Dev/test are independent.

Deployment is disabled. Both environment variables must explicitly be `true`:
`EPAC_EXPORT_REVIEWED` and `EPAC_DEPLOYMENTS_ENABLED`. The workflow also requires
`deploy-dev` / `deploy-test` confirmation. No remediation workflow is configured.

One secretless OIDC identity has Owner on dev/test only, as requested. This simplifies
the demo but is broader than EPAC's recommended separate least-privilege identities.
Planning credentials can technically write; trusted main-branch code is essential.
