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

**No policies have been deployed. Existing policies will be exported together next.**
The policy folders are intentionally absent until that export; EPAC reports those
resource types as unmanaged. Once populated, `full` can delete unmanaged policy
resources missing from the repository. Review every proposed deletion before deploying.
Defender for Cloud security/plan assignments are preserved.

## Repository

- [Definitions](Definitions/global-settings.jsonc): environment settings and, after export,
  policy definitions, initiatives, assignments, and exemptions.
- [Scripts](Scripts): dependency installation, validation, read-only plans, and the deployment gate.
- [Schemas](Schemas): official EPAC schemas and upstream license, pinned to v11.5.13.
- [Workflows](.github/workflows): validation, manual planning, and manual deployment.
- [Operations](docs/operations.md): identity details, export, and demo steps.

EPAC and Az versions are pinned in [required-modules.psd1](required-modules.psd1).
GitHub Actions are commit-pinned; Dependabot proposes action updates.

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
`Build-DeploymentPlans`; they do not deploy. Output is ignored by Git. Archive/remove
the specific previous environment output before planning locally again.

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
