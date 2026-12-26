<#
.SYNOPSIS
    Regenerates cached native PowerShell completions for the tools listed in
    config.json's NativeCompletions.
.DESCRIPTION
    For each NativeCompletions entry whose Name resolves via Get-Command, runs its
    GenerateCommand (e.g. `docker completion powershell`) and writes the output to
    assets\private\<os>\completions\native\<Name>.ps1, then immediately dot-sources
    it into the current session. completions.ps1 dot-sources these same cached files
    on every future profile load, so this is the only place that actually shells out
    to each tool - a normal shell start never pays that cost. Entries whose tool isn't
    installed are skipped, not errored on.

    Called automatically by Update-Profile after it reloads the profile. Safe to run
    directly any time - e.g. right after installing a new CLI - to pick it up without
    a full profile update.
.EXAMPLE
    Update-Completion
.OUTPUTS
    None
#>
function Update-Completion {
    [CmdletBinding(SupportsShouldProcess)]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidGlobalVars', '',
        Justification = 'profile.ps1 sets PSProfileRoot so functions in other files can find the install.')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingInvokeExpression', '',
        Justification = 'Runs GenerateCommand from the user''s own config.json, as the README documents.')]
    param()

    # Show informational messages unless the caller chose otherwise with -InformationAction.
    if (-not $PSBoundParameters.ContainsKey('InformationAction')) { $InformationPreference = 'Continue' }
    if (-not $Global:PSProfileRoot) {
        Write-Error 'Could not determine the PSProfile install directory ($Global:PSProfileRoot is unset).'
        return
    }

    $config = Get-PSProfileConfig
    if (-not $config.NativeCompletions) {
        Write-Verbose 'No NativeCompletions configured in config.json - nothing to do.'
        return
    }

    # $IsWindows, $IsMacOS and $IsLinux don't exist in Windows PowerShell 5.1 and throw under
    # strict mode there, so check the edition first.
    $onWindows = $PSVersionTable.PSEdition -eq 'Desktop' -or $IsWindows
    $osFolder = if ($onWindows) { 'windows' } elseif ($IsMacOS) { 'macos' } else { 'linux' }
    $nativeDir = Join-Path $Global:PSProfileRoot "assets\private\$osFolder\completions\native"
    if (-not (Test-Path -Path $nativeDir)) {
        New-Item -ItemType Directory -Path $nativeDir -Force | Out-Null
    }

    foreach ($nc in $config.NativeCompletions) {
        if (-not (Get-Command -Name $nc.Name -ErrorAction SilentlyContinue)) {
            Write-Verbose "Skipping $($nc.Name): not installed."
            continue
        }

        if (-not $PSCmdlet.ShouldProcess($nc.Name, 'Regenerate cached PowerShell completion')) { continue }

        try {
            $script = Invoke-Expression $nc.GenerateCommand | Out-String
            if (-not $script.Trim()) { throw 'generator produced no output' }

            $outPath = Join-Path $nativeDir "$($nc.Name).ps1"
            Set-Content -Path $outPath -Value $script -Force -Encoding utf8
            Import-GlobalScript -Path $outPath
            Write-Information -MessageData "Updated completion: $($nc.Name)"
        } catch {
            Write-Error "Failed to generate completion for $($nc.Name): $_"
        }
    }
}
