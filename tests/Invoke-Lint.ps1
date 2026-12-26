<#
.SYNOPSIS
    Runs PSScriptAnalyzer with the repository's settings and fails on errors.
.DESCRIPTION
    Checks the root scripts, the tests and the windows folders. The macOS and Linux folders hold
    identical copies, which the tests confirm. Files with a License line in their header come from
    other projects and aren't checked. Warnings are listed but don't fail the run.
.EXAMPLE
    ./tests/Invoke-Lint.ps1
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
Import-Module -Name PSScriptAnalyzer -MinimumVersion 1.25.0

$root = Split-Path -Path $PSScriptRoot -Parent
$settings = Join-Path $root 'PSScriptAnalyzerSettings.psd1'
$files = Get-ChildItem -Path $root -Recurse -Filter '*.ps1' |
    Where-Object { $_.FullName -notmatch '[\\/](macos|linux|native)[\\/]' } |
    Where-Object { -not (Select-String -LiteralPath $_.FullName -Pattern '^# License ' -Quiet) }

$results = foreach ($file in $files) {
    $lintParams = @{ Path = $file.FullName; Settings = $settings; ErrorAction = 'Stop' }
    # Pester adds the commands the tests use and shares variables between their blocks.
    if ($file.DirectoryName -eq $PSScriptRoot) {
        $lintParams.ExcludeRule = 'PSUseCompatibleCommands', 'PSUseDeclaredVarsMoreThanAssignments'
    }
    # PSScriptAnalyzer's rules run in parallel and now and then one fails for no reason, so try again.
    for ($attempt = 1; ; $attempt++) {
        try {
            Invoke-ScriptAnalyzer @lintParams
            break
        } catch {
            if ($attempt -ge 5) { throw }
            Write-Verbose "Retrying $($file.Name): $_"
            Import-Module -Name PSScriptAnalyzer -MinimumVersion 1.25.0 -Force
        }
    }
}

$results | Group-Object -Property Severity, RuleName -NoElement | Sort-Object -Property Name |
    Format-Table -Property Count, Name -AutoSize | Out-String | Write-Output
$results | Where-Object { $_.RuleName -ne 'PSAvoidLongLines' } |
    ForEach-Object { '{0}: {1}:{2} {3}' -f $_.Severity, $_.ScriptName, $_.Line, $_.RuleName }

$errorCount = @($results | Where-Object { $_.Severity -in 'Error', 'ParseError' }).Count
if ($errorCount -gt 0) { throw "PSScriptAnalyzer found $errorCount error(s)." }
