#Requires -Version 7.4
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$modules = Import-PowerShellDataFile (Join-Path $root 'required-modules.psd1')
if ($modules.ContainsKey('EnterprisePolicyAsCode')) {
    throw 'EPAC must run from the checked-in official scripts, not the PowerShell module.'
}
$entryPoints = @(
    'Deploy\Build-DeploymentPlans.ps1'
    'Deploy\Deploy-PolicyPlan.ps1'
    'Deploy\Deploy-RolesPlan.ps1'
    'Operations\Export-AzPolicyResources.ps1'
)
foreach ($entryPoint in $entryPoints) {
    $command = Get-Command (Join-Path $root "Scripts\$entryPoint") -ErrorAction Stop
    $parameters = if ($entryPoint -eq 'Operations\Export-AzPolicyResources.ps1') {
        @('DefinitionsRootFolder', 'OutputFolder', 'InputPacSelector', 'ExemptionFiles', 'Interactive')
    }
    elseif ($entryPoint -eq 'Deploy\Build-DeploymentPlans.ps1') {
        @('DefinitionsRootFolder', 'OutputFolder', 'PacEnvironmentSelector')
    }
    else {
        @('DefinitionsRootFolder', 'InputFolder', 'PacEnvironmentSelector')
    }
    foreach ($parameter in $parameters) {
        if (-not $command.Parameters.ContainsKey($parameter)) {
            throw "Official script $entryPoint is missing parameter $parameter."
        }
    }
}
& {
    . (Join-Path $root 'Scripts\Helpers\Add-HelperScripts.ps1')
    foreach ($selector in @('dev', 'test')) {
        $environment = Select-PacEnvironment $selector -DefinitionsRootFolder (Join-Path $root 'Definitions') -Interactive $false
        if ($environment.deploymentRootScope -ne "/providers/Microsoft.Management/managementGroups/$selector") {
            throw "Local EPAC helpers selected the wrong deployment scope for $selector."
        }
    }
}
foreach ($file in Get-ChildItem -LiteralPath $root -Recurse -File -Include '*.ps1', '*.psd1') {
    $tokens = $null
    $parseErrors = $null
    $null = [Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$tokens, [ref]$parseErrors)
    if ($parseErrors.Count) { throw "$($file.FullName): $($parseErrors.Message -join '; ')" }
}
$guard = Join-Path $root 'Scripts\Assert-DeploymentReady.ps1'
$names = @('EPAC_DEPLOYMENTS_ENABLED', 'EPAC_EXPORT_REVIEWED', 'GITHUB_EVENT_NAME', 'GITHUB_REF', 'GITHUB_REPOSITORY')
$saved = @{}
foreach ($name in $names) { $saved[$name] = [Environment]::GetEnvironmentVariable($name) }
$cases = @(
    @{ enabled = ''; reviewed = 'true'; event = 'workflow_dispatch'; ref = 'refs/heads/main'; repo = 'gregslack78/EPACDec26'; ack = 'deploy-dev'; allowed = $false },
    @{ enabled = 'false'; reviewed = 'true'; event = 'workflow_dispatch'; ref = 'refs/heads/main'; repo = 'gregslack78/EPACDec26'; ack = 'deploy-dev'; allowed = $false },
    @{ enabled = 'TRUE'; reviewed = 'true'; event = 'workflow_dispatch'; ref = 'refs/heads/main'; repo = 'gregslack78/EPACDec26'; ack = 'deploy-dev'; allowed = $false },
    @{ enabled = 'true'; reviewed = 'false'; event = 'workflow_dispatch'; ref = 'refs/heads/main'; repo = 'gregslack78/EPACDec26'; ack = 'deploy-dev'; allowed = $false },
    @{ enabled = 'true'; reviewed = 'true'; event = 'pull_request'; ref = 'refs/heads/main'; repo = 'gregslack78/EPACDec26'; ack = 'deploy-dev'; allowed = $false },
    @{ enabled = 'true'; reviewed = 'true'; event = 'workflow_dispatch'; ref = 'refs/heads/feature'; repo = 'gregslack78/EPACDec26'; ack = 'deploy-dev'; allowed = $false },
    @{ enabled = 'true'; reviewed = 'true'; event = 'workflow_dispatch'; ref = 'refs/heads/main'; repo = 'someone/fork'; ack = 'deploy-dev'; allowed = $false },
    @{ enabled = 'true'; reviewed = 'true'; event = 'workflow_dispatch'; ref = 'refs/heads/main'; repo = 'gregslack78/EPACDec26'; ack = 'deploy-test'; allowed = $false },
    @{ enabled = 'true'; reviewed = 'true'; event = 'workflow_dispatch'; ref = 'refs/heads/main'; repo = 'gregslack78/EPACDec26'; ack = 'deploy-dev'; allowed = $true }
)
try {
    foreach ($case in $cases) {
        $env:EPAC_DEPLOYMENTS_ENABLED = $case.enabled
        $env:EPAC_EXPORT_REVIEWED = $case.reviewed
        $env:GITHUB_EVENT_NAME = $case.event
        $env:GITHUB_REF = $case.ref
        $env:GITHUB_REPOSITORY = $case.repo
        $allowed = $true
        try { & $guard -PacEnvironmentSelector dev -Acknowledgement $case.ack }
        catch { $allowed = $false }
        if ($allowed -ne $case.allowed) { throw "Unexpected deployment gate result: $($case | ConvertTo-Json -Compress)" }
    }
    & $guard -PacEnvironmentSelector test -Acknowledgement deploy-test
}
finally {
    foreach ($name in $names) { [Environment]::SetEnvironmentVariable($name, $saved[$name]) }
}
& (Join-Path $PSScriptRoot 'Test-SamplePolicies.ps1')
Write-Output "Local EPAC entry points and helpers passed for dev/test; PowerShell syntax passed; $($cases.Count + 1) deployment guard cases passed. No Azure operations executed."
