#Requires -Version 7.4
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$definitions = Join-Path $PSScriptRoot '..\Definitions'
$policies = @{}
foreach ($file in Get-ChildItem -LiteralPath (Join-Path $definitions 'policyDefinitions') -File) {
    $policy = Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json -AsHashtable
    $policies[$policy.name] = $policy.properties
}
$initiatives = @{}
foreach ($file in Get-ChildItem -LiteralPath (Join-Path $definitions 'policySetDefinitions') -File) {
    $initiative = Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json -AsHashtable
    $initiatives[$initiative.name] = $initiative.properties
}
if ($policies.Count -ne 3 -or $initiatives.Count -ne 2) {
    throw 'The demo pack must contain three custom policies and two initiatives.'
}
foreach ($definition in @($policies.Values) + @($initiatives.Values)) {
    $effect = $definition.parameters.effect
    if ($effect.defaultValue -cne 'Audit' -or
        (($effect.allowedValues | Sort-Object) -join ',') -cne 'Audit,Disabled') {
        throw 'Demo policies and initiatives must default to Audit and allow only Audit or Disabled.'
    }
}
foreach ($policy in $policies.Values) {
    if ($policy.policyRule.then.effect -cne "[parameters('effect')]") {
        throw 'Every custom demo policy must use the audit-only effect parameter.'
    }
}
foreach ($initiative in $initiatives.Values) {
    if ($initiative.policyDefinitions.Count -ne 3) { throw 'Each demo initiative must contain three controls.' }
    foreach ($reference in $initiative.policyDefinitions) {
        if ($reference.parameters.effect.value -cne "[parameters('effect')]") {
            throw 'Each initiative control must inherit its audit-only effect parameter.'
        }
        if ($reference.policyDefinitionName -and -not $policies.ContainsKey($reference.policyDefinitionName)) {
            throw "Unknown custom demo policy: $($reference.policyDefinitionName)"
        }
    }
}
$expectedBuiltIns = @{
    '404c3081-a854-4457-ae30-26a93ef643f9' = '2.*.*'
    'fe83a0eb-a853-422d-aac2-1bffd182c5d0' = '1.*.*'
    '4fa4b6c0-31ca-4c0d-b10d-24b96f62a751' = '3.*.*'
}
foreach ($reference in $initiatives['epac-demo-storage'].policyDefinitions) {
    $id = $reference.policyDefinitionId -replace '^/providers/Microsoft.Authorization/policyDefinitions/', ''
    if (-not $expectedBuiltIns.ContainsKey($id) -or $reference.definitionVersion -ne $expectedBuiltIns[$id]) {
        throw "Unexpected or unpinned storage built-in: $($reference.policyDefinitionId)"
    }
}
$assignmentFiles = @(Get-ChildItem -LiteralPath (Join-Path $definitions 'policyAssignments') -File)
if ($assignmentFiles.Count -ne 2) { throw 'The demo pack must contain two shared assignment files.' }
$assignedInitiatives = @()
foreach ($file in $assignmentFiles) {
    $assignment = Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json -AsHashtable
    $name = $assignment.definitionEntry.policySetName
    if (-not $initiatives.ContainsKey($name)) { throw "Unknown demo initiative: $name" }
    $assignedInitiatives += $name
    if ($assignment.parameters.effect -cne 'Audit' -or $assignment.enforcementMode -cne 'Default' -or
        $assignment.assignment.name.Length -gt 24 -or $assignment.overrides -or
        $assignment.additionalRoleAssignments -or $assignment.userAssignedIdentity) {
        throw "Demo assignment must be an audit-only initiative assignment without roles or overrides: $($file.Name)"
    }
    $scopes = $assignment.scope
    if ($name -eq 'epac-demo-governance') {
        if ($assignment.scope -or $assignment.parameters.ContainsKey('allowedLocations') -or
            $assignment.children.Count -ne 2) {
            throw 'Governance must define scopes and allowedLocations in two environment children, not on the parent.'
        }
        $scopes = @{}
        foreach ($child in $assignment.children) {
            $selector = $child.nodeName.TrimEnd('/')
            if ($selector -notin @('dev', 'test') -or $scopes.ContainsKey($selector) -or
                $child.scope.Count -ne 1 -or -not $child.scope.ContainsKey($selector) -or
                $child.parameters.Count -ne 1 -or -not $child.parameters.ContainsKey('allowedLocations') -or
                $child.children -or $child.overrides -or $child.enforcementMode -or
                $child.assignment -or $child.definitionEntry -or $child.definitionEntryList -or
                $child.additionalRoleAssignments -or $child.userAssignedIdentity) {
                throw 'Each governance child must only specialize allowedLocations and its matching environment scope.'
            }
            $expectedLocations = if ($selector -eq 'dev') { 'eastus2,westus2' } else { 'eastus2' }
            if (($child.parameters.allowedLocations -join ',') -cne $expectedLocations) {
                throw "Unexpected allowedLocations for $selector."
            }
            $scopes[$selector] = $child.scope[$selector]
        }
    }
    elseif ($assignment.children) {
        throw 'The storage sample must remain a flat assignment.'
    }
    if (($scopes.Keys | Sort-Object) -join ',' -ne 'dev,test') {
        throw 'Demo assignments must target exactly dev and test.'
    }
    foreach ($selector in @('dev', 'test')) {
        if ($scopes[$selector].Count -ne 1 -or
            $scopes[$selector][0] -ne "/providers/Microsoft.Management/managementGroups/$selector") {
            throw "Unexpected demo assignment scope for $selector."
        }
    }
}
if (@($assignedInitiatives | Select-Object -Unique).Count -ne 2) {
    throw 'Both demo initiatives must be assigned.'
}
Write-Output 'Demo policy checks passed: three custom policies, two initiatives, and audit-only assignments for dev/test.'
