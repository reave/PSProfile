function Get-ProfileDependency {
    <#
    .SYNOPSIS
        Lists the configured modules and packages that apply to this computer.
    .DESCRIPTION
        Reads Modules and Packages from the profile config. Leaves out modules for another OS or
        PowerShell version, and packages whose package manager isn't here.
    .PARAMETER Config
        The config to read. The default is the profile's config.
    .EXAMPLE
        Get-ProfileDependency | Where-Object { -not $_.Installed }

        Lists what Install-ProfileDependency would install.
    .OUTPUTS
        System.Management.Automation.PSCustomObject
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [object]$Config = (Get-PSProfileConfig)
    )

    $psMajor = $PSVersionTable.PSVersion.Major
    foreach ($module in $Config.Modules) {
        if (-not (Test-PSProfileOSMatch -OSField $module.OS)) { continue }
        if ($module.PSVersionMajor -and $psMajor -lt [int]$module.PSVersionMajor) { continue }
        if ($module.PSVersionMajorMax -and $psMajor -gt [int]$module.PSVersionMajorMax) { continue }
        [pscustomobject]@{
            Type      = 'Module'
            Name      = $module.Name
            Id        = $module.Name
            Source    = 'PSGallery'
            Installed = [bool](Get-Module -Name $module.Name -ListAvailable -ErrorAction SilentlyContinue)
        }
    }

    $managers = @{ winget = 'winget'; brew = 'brew'; apt = 'apt-get'; yum = 'dnf', 'yum'; pacman = 'pacman' }
    foreach ($package in $Config.Packages) {
        if (-not $package.Source -or -not $managers.ContainsKey($package.Source)) { continue }
        $manager = Get-Command -Name $managers[$package.Source] -CommandType Application -ErrorAction Ignore
        if (-not $manager) { continue }
        [pscustomobject]@{
            Type      = 'Package'
            Name      = $package.Name
            Id        = $package.Id
            Source    = $package.Source
            Installed = [bool](Get-Command -Name $package.Name -ErrorAction Ignore)
        }
    }
}
