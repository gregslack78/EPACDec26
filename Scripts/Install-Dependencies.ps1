#Requires -Version 7.4
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$modules = Import-PowerShellDataFile (Join-Path $PSScriptRoot '..\required-modules.psd1')
if (-not (Get-PSResourceRepository | Where-Object Name -EQ 'PSGallery')) {
    Write-Information 'Registering the standard PowerShell Gallery repository to install declared dependencies.' -InformationAction Continue
    Register-PSResourceRepository -PSGallery
}
foreach ($name in @('Az.Accounts', 'Az.Resources', 'Az.ResourceGraph', 'EnterprisePolicyAsCode')) {
    $version = $modules[$name]
    if (-not (Get-Module -ListAvailable -Name $name | Where-Object Version -EQ $version)) {
        Install-PSResource -Name $name -Version $version -Repository PSGallery -Scope CurrentUser -TrustRepository
    }
    Import-Module -Name $name -RequiredVersion $version -Global -ErrorAction Stop
}
