function Install-ProfileDependency {
    <#
    .SYNOPSIS
        Installs the modules and packages listed in the profile config.
    .DESCRIPTION
        Installs what Modules and Packages in config.json list for this computer, and skips what's
        already there. Modules come from the PowerShell Gallery for the current user and are imported.
        Packages come from winget, brew, apt, yum or dnf, and pacman.

        apt, yum and pacman need root. Without it, the package is skipped and the result shows the
        command to run.
    .EXAMPLE
        Install-ProfileDependency

        Installs everything that's missing.
    .EXAMPLE
        Install-ProfileDependency -WhatIf

        Shows what would be installed.
    .OUTPUTS
        System.Management.Automation.PSCustomObject
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([pscustomobject])]
    param()

    foreach ($dependency in Get-ProfileDependency) {
        $result = [pscustomobject]@{
            Type   = $dependency.Type
            Name   = $dependency.Name
            Source = $dependency.Source
            Status = 'Present'
            Detail = ''
        }

        # Check again: an earlier entry may have installed the same command from another source.
        $isPresent = $dependency.Installed -or ($dependency.Type -eq 'Package' -and
            (Get-Command -Name $dependency.Name -ErrorAction Ignore))
        if ($isPresent) {
            $result
            continue
        }

        if (-not $PSCmdlet.ShouldProcess("$($dependency.Id) from $($dependency.Source)", 'Install')) { continue }

        try {
            if ($dependency.Type -eq 'Module') {
                # Module autoloading may be off, so load PowerShellGet first.
                Import-Module -Name PowerShellGet -ErrorAction Stop
                # Windows PowerShell 5.1 installs for all users by default, which needs admin rights.
                Install-Module -Name $dependency.Id -Scope CurrentUser -Force -ErrorAction Stop
                Import-Module -Name $dependency.Id -ErrorAction Stop
            } else {
                $command = switch ($dependency.Source) {
                    'winget' {
                        'winget', 'install', '--id', $dependency.Id, '--exact', '--silent', '--no-upgrade',
                        '--accept-source-agreements', '--accept-package-agreements'
                    }
                    'brew' { 'brew', 'install', $dependency.Id }
                    'apt' { 'apt-get', 'install', '-y', $dependency.Id }
                    'yum' {
                        $yum = if (Get-Command -Name dnf -CommandType Application -ErrorAction Ignore) {
                            'dnf'
                        } else {
                            'yum'
                        }
                        $yum, 'install', '-y', $dependency.Id
                    }
                    'pacman' { 'pacman', '-S', '--noconfirm', $dependency.Id }
                }
                if ($dependency.Source -in 'apt', 'yum', 'pacman' -and (id -u) -ne '0') {
                    $result.Status = 'Skipped'
                    $result.Detail = "Needs root. Run: sudo $($command -join ' ')"
                    $result
                    continue
                }
                $program, $programArguments = $command
                & $program @programArguments | Out-Host
                # winget's code for a package that's already installed, but whose command isn't on the path.
                if ($program -eq 'winget' -and $LASTEXITCODE -eq -1978335135) {
                    $result.Detail = "Installed, but the $($dependency.Name) command isn't on the path"
                    $result
                    continue
                }
                if ($LASTEXITCODE -ne 0) { throw "$program exited with code $LASTEXITCODE" }
            }
            $result.Status = 'Installed'
        } catch {
            $result.Status = 'Failed'
            $result.Detail = $_.Exception.Message
            Write-Error "Unable to install $($dependency.Id) from $($dependency.Source): $($_.Exception.Message)"
        }
        $result
    }
}
