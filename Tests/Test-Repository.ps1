#Requires -Version 7.4
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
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
Write-Output "PowerShell syntax passed; $($cases.Count + 1) deployment guard cases passed. No Azure operations executed."
