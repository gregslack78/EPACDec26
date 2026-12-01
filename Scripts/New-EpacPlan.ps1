#Requires -Version 7.4
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateSet('dev', 'test')]
    [string] $PacEnvironmentSelector
)

$ErrorActionPreference = 'Stop'
& (Join-Path $PSScriptRoot 'Test-Definitions.ps1')
& (Join-Path $PSScriptRoot 'Install-Dependencies.ps1')
$root = Split-Path $PSScriptRoot -Parent
$output = Join-Path $root "Output\$PacEnvironmentSelector"
if (Test-Path -LiteralPath $output) {
    throw "Output folder already exists: $output. Archive or remove that specific previous plan before running a new plan."
}
Write-Warning 'FULL desired state: review every proposed deletion. This command only creates a plan.'
$scope = "/providers/Microsoft.Management/managementGroups/$PacEnvironmentSelector"
$response = Invoke-AzRestMethod -Method GET -Path "${scope}?api-version=2020-05-01"
if ($response.StatusCode -ne 200) { throw "Cannot read management group: HTTP $($response.StatusCode)" }
$group = $response.Content | ConvertFrom-Json
if ($group.properties.tenantId -ne '4ab847a5-91e5-489b-b943-d47397b011fb') {
    throw 'Management group tenant does not match the configured tenant.'
}
Write-Output "Azure connection verified: $($group.id)"
& (Join-Path $PSScriptRoot 'Deploy\Build-DeploymentPlans.ps1') -PacEnvironmentSelector $PacEnvironmentSelector `
    -DefinitionsRootFolder (Join-Path $root 'Definitions') -OutputFolder $output -InformationAction Continue
if (-not (Test-Path -LiteralPath $output)) {
    $null = New-Item -ItemType Directory -Path $output
}
"Planning only for $PacEnvironmentSelector. Azure connection verified. See workflow logs for EPAC details." |
    Set-Content -LiteralPath (Join-Path $output 'plan-summary.txt')
if ($env:GITHUB_STEP_SUMMARY) {
    @"
## EPAC plan: $PacEnvironmentSelector

Full desired state. **Planning only; nothing deployed.**
Review the artifact and logs, especially deletions and role grants. DINE controls can modify resources after deployment.
Deployment requires an explicitly enabled manual workflow using a plan from the same main commit.
"@ | Add-Content -LiteralPath $env:GITHUB_STEP_SUMMARY
}
