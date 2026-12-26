<#
.SYNOPSIS
    Runs the Pester tests and fails if any test fails.
.EXAMPLE
    ./tests/Invoke-Test.ps1
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
Import-Module -Name Pester -MinimumVersion 5.7.1 -MaximumVersion 5.99.99

$configuration = New-PesterConfiguration
$configuration.Run.Path = $PSScriptRoot
$configuration.Run.Throw = $true
$configuration.Output.Verbosity = 'Detailed'
Invoke-Pester -Configuration $configuration
