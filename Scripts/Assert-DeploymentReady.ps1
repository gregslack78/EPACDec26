#Requires -Version 7.4
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateSet('dev', 'test')]
    [string] $PacEnvironmentSelector,
    [Parameter(Mandatory)]
    [string] $Acknowledgement
)

$ErrorActionPreference = 'Stop'
if ($env:EPAC_DEPLOYMENTS_ENABLED -cne 'true') {
    throw 'Deployment is disabled. EPAC_DEPLOYMENTS_ENABLED must explicitly equal true.'
}
if ($env:EPAC_EXPORT_REVIEWED -cne 'true') {
    throw 'Export is not reviewed. Reconcile existing policy resources before setting EPAC_EXPORT_REVIEWED=true.'
}
if ($Acknowledgement -cne "deploy-$PacEnvironmentSelector") {
    throw "Acknowledgement must equal deploy-$PacEnvironmentSelector."
}
if ($env:GITHUB_EVENT_NAME -ne 'workflow_dispatch' -or $env:GITHUB_REF -ne 'refs/heads/main') {
    throw 'Deployment is only allowed through a manual workflow from main.'
}
if ($env:GITHUB_REPOSITORY -ne 'gregslack78/EPACDec26') {
    throw 'Deployment repository does not match the authorized OIDC repository.'
}
