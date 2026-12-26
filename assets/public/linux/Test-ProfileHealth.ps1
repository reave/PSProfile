function Test-ProfileHealth {
    <#
    .SYNOPSIS
        Checks the installed profile and shows how to fix what's wrong.
    .DESCRIPTION
        Checks that $PROFILE loads this install, that config.json is valid and up to date, that the
        configured modules and packages are installed, that the key handlers are bound, and how long
        the profile took to load. Changes nothing.
    .PARAMETER MaximumLoadSeconds
        The load time to warn above. The default is 2 seconds.
    .EXAMPLE
        Test-ProfileHealth

        Shows every check.
    .EXAMPLE
        Test-ProfileHealth | Where-Object Status -ne 'OK'

        Shows only what needs attention.
    .OUTPUTS
        System.Management.Automation.PSCustomObject
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidGlobalVars', '',
        Justification = 'profile.ps1 sets these so functions in other files can read them.')]
    param(
        [double]$MaximumLoadSeconds = 2
    )

    function Write-CheckResult {
        <#
        .SYNOPSIS
            Returns the result of one check.
        .PARAMETER Check
            What was checked.
        .PARAMETER Status
            OK, Warning or Error.
        .PARAMETER Detail
            What was found.
        .PARAMETER Fix
            What to do about it.
        .EXAMPLE
            Write-CheckResult -Check 'Config' -Detail 'Valid'
        #>
        param([string]$Check, [string]$Status = 'OK', [string]$Detail, [string]$Fix = '')
        [pscustomobject]@{ Check = $Check; Status = $Status; Detail = $Detail; Fix = $Fix }
    }

    $profilePath = $PROFILE.CurrentUserAllHosts
    $profileText = if (Test-Path -LiteralPath $profilePath) { Get-Content -LiteralPath $profilePath -Raw } else { '' }
    if ("$profileText" -match '(?m)^\s*\.\s.*profile\.ps1') {
        Write-CheckResult -Check 'Profile link' -Detail "$profilePath loads a profile.ps1"
    } else {
        $link = @{
            Check = 'Profile link'
            Status = 'Warning'
            Detail = "$profilePath doesn't load PSProfile"
            Fix = "Add this line to it: . `"$(Join-Path $Global:PSProfileRoot 'profile.ps1')`""
        }
        Write-CheckResult @link
    }

    $configPath = [System.IO.Path]::Combine($Global:PSProfileRoot, 'assets', 'config', 'config.json')
    if (-not (Test-Path -LiteralPath $configPath)) {
        $missing = @{
            Check = 'Config'
            Status = 'Warning'
            Detail = 'config.json is missing, so the sample is in use'
            Fix = 'Update-ProfileConfig'
        }
        Write-CheckResult @missing
    } else {
        try {
            $config = Get-Content -LiteralPath $configPath -Raw | ConvertFrom-Json -ErrorAction Stop
            Write-CheckResult -Check 'Config' -Detail 'config.json is valid'

            $versionProperty = $config.PSObject.Properties['version']
            $configVersion = $null
            $versionText = if ($versionProperty) { [string]$versionProperty.Value } else { '' }
            $hasVersion = [version]::TryParse($versionText, [ref]$configVersion)
            if ($hasVersion -and $configVersion -ge [version]$Global:PSProfileVersion) {
                Write-CheckResult -Check 'Config version' -Detail "$configVersion"
            } else {
                $old = if ($hasVersion) { "version $configVersion" } else { 'no version' }
                $behind = @{
                    Check = 'Config version'
                    Status = 'Warning'
                    Detail = "config.json has $old and the profile is $Global:PSProfileVersion"
                    Fix = 'Update-ProfileConfig'
                }
                Write-CheckResult @behind
            }
        } catch {
            $invalid = @{
                Check = 'Config'
                Status = 'Error'
                Detail = "config.json isn't valid JSON: $($_.Exception.Message)"
                Fix = "Correct $configPath"
            }
            Write-CheckResult @invalid
        }
    }

    foreach ($dependency in Get-ProfileDependency -Config $Global:PSProfileConfig) {
        $check = "$($dependency.Type) $($dependency.Name)"
        if ($dependency.Installed) {
            Write-CheckResult -Check $check -Detail 'Installed'
        } else {
            $absent = @{
                Check = $check
                Status = 'Warning'
                Detail = "Not installed (source: $($dependency.Source))"
                Fix = 'Install-ProfileDependency'
            }
            Write-CheckResult @absent
        }
    }

    if (-not (Test-InteractiveShell)) {
        Write-CheckResult -Check 'Key handlers' -Detail 'Not used in a non-interactive session'
    } elseif ((Get-Module -Name PSReadLine) -and
        @(Get-PSReadLineKeyHandler | Where-Object { $_.Function -eq 'SmartInsertQuote' }).Count -gt 0) {
        Write-CheckResult -Check 'Key handlers' -Detail 'Bound'
    } else {
        $unbound = @{
            Check = 'Key handlers'
            Status = 'Warning'
            Detail = 'The custom PSReadLine keys are not bound'
            Fix = 'Remove any Set-PSReadLineOption -EditMode that runs after the profile, then restart the shell'
        }
        Write-CheckResult @unbound
    }

    $seconds = [math]::Round($Global:PSProfileLoadTime.TotalSeconds, 2)
    if ($seconds -le $MaximumLoadSeconds) {
        Write-CheckResult -Check 'Load time' -Detail "$seconds seconds"
    } else {
        $slow = @{
            Check = 'Load time'
            Status = 'Warning'
            Detail = "$seconds seconds"
            Fix = 'Remove modules you do not need from Modules in config.json, or turn off ShowSplashScreen'
        }
        Write-CheckResult @slow
    }
}
