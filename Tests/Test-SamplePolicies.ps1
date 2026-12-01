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
$dinePolicyName = 'epac-demo-deploy-blob-soft-delete'
$storageRoleId = '/providers/Microsoft.Authorization/roleDefinitions/17d1049b-9a84-46fb-8f53-869881c3d3ab'
if ($policies.Count -ne 4 -or -not $policies.ContainsKey($dinePolicyName) -or $initiatives.Count -ne 2) {
    throw 'The demo pack must contain three custom audit policies, one DINE policy, and two initiatives.'
}
$auditDefinitions = @($policies.GetEnumerator() | Where-Object Key -NE $dinePolicyName | ForEach-Object Value)
foreach ($definition in $auditDefinitions + @($initiatives.Values)) {
    $effect = $definition.parameters.effect
    if ($effect.defaultValue -cne 'Audit' -or
        (($effect.allowedValues | Sort-Object) -join ',') -cne 'Audit,Disabled') {
        throw 'The original audit controls must default to Audit and allow only Audit or Disabled.'
    }
}
foreach ($policy in $policies.Values) {
    if ($policy.policyRule.then.effect -cne "[parameters('effect')]") {
        throw 'Every custom demo policy must use its effect parameter.'
    }
}
foreach ($entry in $initiatives.GetEnumerator()) {
    $initiative = $entry.Value
    $expectedCount = if ($entry.Key -eq 'epac-demo-storage') { 4 } else { 3 }
    if ($initiative.policyDefinitions.Count -ne $expectedCount) { throw "Unexpected control count in $($entry.Key)." }
    foreach ($reference in $initiative.policyDefinitions) {
        $expectedEffect = if ($reference.policyDefinitionName -eq $dinePolicyName) {
            "[parameters('blobSoftDeleteEffect')]"
        }
        else {
            "[parameters('effect')]"
        }
        if ($reference.parameters.effect.value -cne $expectedEffect) {
            throw 'Each initiative control must inherit its designated audit or DINE effect parameter.'
        }
        $dine = $policies[$dinePolicyName]
        $storage = $initiatives['epac-demo-storage']
        foreach ($effect in @($dine.parameters.effect, $storage.parameters.blobSoftDeleteEffect)) {
            if ($effect.defaultValue -cne 'AuditIfNotExists' -or
                (($effect.allowedValues | Sort-Object) -join ',') -cne 'AuditIfNotExists,DeployIfNotExists,Disabled') {
                throw 'Soft-delete definitions must offer DINE with a safe AuditIfNotExists default.'
            }
        }
        $dineReferences = @($storage.policyDefinitions | Where-Object policyDefinitionName -EQ $dinePolicyName)
        if ($dineReferences.Count -ne 1 -or
            $dineReferences[0].parameters.retentionDays.value -cne "[parameters('blobSoftDeleteRetentionDays')]") {
            throw 'The storage initiative must include exactly one soft-delete control with its retention parameter wired.'
        }
        $details = $dine.policyRule.then.details
        $template = $details.deployment.properties.template
        if ($details.roleDefinitionIds.Count -ne 1 -or $details.roleDefinitionIds[0] -ne $storageRoleId -or
            $details.type -ne 'Microsoft.Storage/storageAccounts/blobServices' -or
            $details.name -cne "[concat(field('name'), '/default')]" -or
            $details.existenceScope -ne 'ResourceGroup' -or $details.deploymentScope -ne 'ResourceGroup' -or
            $details.evaluationDelay -ne 'AfterProvisioningSuccess' -or
            $details.deployment.properties.mode -ne 'Incremental') {
            throw 'DINE must use only Storage Account Contributor and deploy the related blob service in its resource group.'
        }
        $conditions = $details.existenceCondition.allOf
        if ($conditions.Count -ne 2 -or
            $conditions[0].field -ne 'Microsoft.Storage/storageAccounts/blobServices/deleteRetentionPolicy.enabled' -or
            $conditions[0].equals -cne $true -or
            $conditions[1].field -ne 'Microsoft.Storage/storageAccounts/blobServices/deleteRetentionPolicy.days' -or
            $conditions[1].greaterOrEquals -cne "[parameters('retentionDays')]") {
            throw 'Existing enabled soft delete with equal or longer retention must satisfy the DINE existence condition.'
        }
        $targets = $dine.policyRule.if.allOf
        if ($dine.mode -ne 'Indexed' -or $targets.Count -ne 3 -or
            $targets[0].field -ne 'type' -or $targets[0].equals -ne 'Microsoft.Storage/storageAccounts' -or
            $targets[1].field -ne 'kind' -or $targets[1].equals -ne 'StorageV2' -or
            $targets[2].field -ne 'Microsoft.Storage/storageAccounts/sku.tier' -or $targets[2].equals -ne 'Standard') {
            throw 'The DINE sample must target only Standard GPv2 storage accounts.'
        }
        if ($details.deployment.properties.parameters.storageAccountName.value -cne "[field('name')]" -or
            $details.deployment.properties.parameters.retentionDays.value -cne "[parameters('retentionDays')]" -or
            $template.resources.Count -ne 1 -or
            $template.resources[0].type -ne 'Microsoft.Storage/storageAccounts/blobServices' -or
            $template.resources[0].name -cne "[concat(parameters('storageAccountName'), '/default')]" -or
            $template.resources[0].properties.deleteRetentionPolicy.enabled -cne $true -or
            $template.resources[0].properties.deleteRetentionPolicy.days -cne "[parameters('retentionDays')]") {
            throw 'The embedded template must only enable blob soft delete on the evaluated account with the selected retention.'
        }
        foreach ($parameter in @($dine.parameters.retentionDays, $storage.parameters.blobSoftDeleteRetentionDays)) {
            if ($parameter.defaultValue -ne 7 -or ($parameter.allowedValues -join ',') -ne '7,14,30') {
                throw 'Soft-delete retention must default to seven days with matching supported values.'
            }
        }
        if (($template.parameters.retentionDays.allowedValues -join ',') -ne '7,14,30') {
            throw 'The embedded template must accept the same retention values as the policy.'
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
foreach ($reference in $storage.policyDefinitions | Where-Object { $_.ContainsKey('policyDefinitionId') }) {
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
        throw "Demo assignment must keep existing controls on Audit, without manual roles or overrides: $($file.Name)"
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
    if ($name -eq 'epac-demo-storage' -and
        ($assignment.parameters.blobSoftDeleteEffect -cne 'DeployIfNotExists' -or
         $assignment.parameters.blobSoftDeleteRetentionDays -ne 7)) {
        throw 'The storage assignment must explicitly select DINE with seven-day retention for the role demo.'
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
Write-Output 'Demo checks passed: three custom audit policies, one DINE policy, two initiatives, and dev/test assignments with explicit soft-delete deployment.'
