#Requires -Version 7.4
[CmdletBinding()]
param(
    [string] $DefinitionsRootFolder = (Join-Path $PSScriptRoot '..\Definitions')
)

$ErrorActionPreference = 'Stop'
$schemaFolder = Join-Path $PSScriptRoot '..\Schemas'
function Test-EpacJson {
    param([string] $Json, [string] $SchemaFile)
    $normalized = $Json | ConvertFrom-Json -AsHashtable -Depth 100 | ConvertTo-Json -Depth 100
    Test-Json -Json $normalized -SchemaFile $SchemaFile
}
$settingsFile = Join-Path $DefinitionsRootFolder 'global-settings.jsonc'
$settingsJson = Get-Content -LiteralPath $settingsFile -Raw
if (-not (Test-EpacJson -Json $settingsJson -SchemaFile (Join-Path $schemaFolder 'global-settings-schema.json'))) {
    throw 'Global settings failed EPAC schema validation.'
}
$settings = $settingsJson | ConvertFrom-Json -AsHashtable
if ($settings.pacOwnerId -ne '451f6be4-79c3-463f-b32f-97c6e37252d3') {
    throw 'Do not change pacOwnerId: it identifies this repository ownership.'
}
if (($settings.pacEnvironments.pacSelector | Sort-Object) -join ',' -ne 'dev,test') {
    throw 'Exactly two PAC environments, dev and test, are required.'
}
foreach ($environment in $settings.pacEnvironments) {
    $expectedRoot = "/providers/Microsoft.Management/managementGroups/$($environment.pacSelector)"
    if ($environment.tenantId -ne '4ab847a5-91e5-489b-b943-d47397b011fb' -or
        $environment.deploymentRootScope -ne $expectedRoot -or
        $environment.cloud -ne 'AzureCloud' -or
        $environment.desiredState.strategy -ne 'full' -or
        $environment.managedIdentityLocation -ne 'eastus2') {
        throw "Unexpected deployment boundary or settings for $($environment.pacSelector)."
    }
}

$schemas = @{
    policyDefinitions = 'policy-definition-schema.json'
    policySetDefinitions = 'policy-set-definition-schema.json'
    policyAssignments = 'policy-assignment-schema.json'
    policyExemptions = 'policy-exemption-schema.json'
}
$count = 0
foreach ($folder in $schemas.Keys) {
    $path = Join-Path $DefinitionsRootFolder $folder
    if (-not (Test-Path -LiteralPath $path)) { continue }
    foreach ($file in Get-ChildItem -LiteralPath $path -Recurse -File) {
        if ($file.Extension -notin '.json', '.jsonc') {
            throw "Unsupported definition file: $($file.FullName). Review CSV exemptions separately before adopting them."
        }
        if (-not (Test-EpacJson -Json (Get-Content -LiteralPath $file.FullName -Raw) -SchemaFile (Join-Path $schemaFolder $schemas[$folder]))) {
            throw "EPAC schema validation failed: $($file.FullName)"
        }
        $count++
    }
}
Write-Output "Validated global settings and $count policy files. Live EPAC plans provide semantic and Azure-reference validation."
