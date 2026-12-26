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

$root = Split-Path -Path $PSScriptRoot -Parent
$settings = Join-Path $root 'PSScriptAnalyzerSettings.psd1'
$files = Get-ChildItem -Path $root -Recurse -Filter '*.ps1' |
    Where-Object { $_.FullName -notmatch '[\\/](macos|linux|native)[\\/]' } |
    Where-Object { -not (Select-String -LiteralPath $_.FullName -Pattern '^# License ' -Quiet) }

# PSScriptAnalyzer runs its rules in parallel, and now and then a race breaks it for the rest of the
# process. Each round runs in a new process and stops at a failure, and the next one carries on there.
$lintRound = {
    param([string[]]$Path, [string]$Settings, [string]$TestFolder)

    Import-Module -Name PSScriptAnalyzer -MinimumVersion 1.25.0
    foreach ($file in $Path) {
        $lintParams = @{ Path = $file; Settings = $Settings; ErrorAction = 'Stop' }
        # Pester adds the commands the tests use and shares variables between their blocks.
        if ((Split-Path -Path $file -Parent) -eq $TestFolder) {
            $lintParams.ExcludeRule = 'PSUseCompatibleCommands', 'PSUseDeclaredVarsMoreThanAssignments'
        }
        try {
            $found = @(Invoke-ScriptAnalyzer @lintParams | ForEach-Object {
                    [pscustomobject]@{
                        Severity   = "$($_.Severity)"
                        RuleName   = $_.RuleName
                        ScriptName = $_.ScriptName
                        Line       = $_.Line
                    }
                })
        } catch {
            [pscustomobject]@{ File = $file; Problem = "$_"; Found = @() }
            return
        }
        [pscustomobject]@{ File = $file; Problem = ''; Found = $found }
    }
}

$remaining = @($files.FullName)
$failures = 0
$results = while ($remaining.Count -gt 0) {
    $job = Start-Job -ScriptBlock $lintRound -ArgumentList $remaining, $settings, $PSScriptRoot
    $checked = @($job | Receive-Job -Wait -AutoRemoveJob)
    $checked | ForEach-Object { $_.Found }

    $done = @($checked | Where-Object { -not $_.Problem } | ForEach-Object { $_.File })
    $remaining = @($remaining | Where-Object { $_ -notin $done })
    if ($remaining.Count -gt 0) {
        $failures++
        $problem = @($checked | Where-Object { $_.Problem })
        $message = if ($problem) { "$($problem[0].File): $($problem[0].Problem)" } else { 'the process stopped' }
        if ($failures -ge 5) { throw "PSScriptAnalyzer failed $failures times. Last: $message" }
        Write-Warning "Retrying in a new process after $message"
    }
}

$results | Group-Object -Property Severity, RuleName -NoElement | Sort-Object -Property Name |
    Format-Table -Property Count, Name -AutoSize | Out-String | Write-Output
$results | Where-Object { $_.RuleName -ne 'PSAvoidLongLines' } |
    ForEach-Object { '{0}: {1}:{2} {3}' -f $_.Severity, $_.ScriptName, $_.Line, $_.RuleName }

$errorCount = @($results | Where-Object { $_.Severity -in 'Error', 'ParseError' }).Count
if ($errorCount -gt 0) { throw "PSScriptAnalyzer found $errorCount error(s)." }
