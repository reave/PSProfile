#- Set default settings for advanced cmdlets
using namespace System.Management.Automation
using namespace System.Management.Automation.Language
using namespace System.Management.Automation.Completion
using namespace System.Management.Automation.Host
using namespace System.Management.Automation.Runspaces

[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '',
    Justification = 'The startup banners are console output by design, which STYLE.md allows.')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingInvokeExpression', '',
    Justification = 'oh-my-posh init is run this way by design; the splash command is from config.json.')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseCompatibleCommands', '',
    Justification = 'PredictionSource and PredictionViewStyle are set inside a try/catch.')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Scope = 'Function',
    Target = '__oh-my-posh_escapeStringWithSpecialChars',
    Justification = 'Internal helper whose name follows the oh-my-posh completion script it mirrors.')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Scope = 'Function',
    Target = '__oh-my-posh_escapeStringWithSpecialChars',
    Justification = 'The generated oh-my-posh completion script calls this helper by this exact name.')]
param()

#- Set Filters

<#
.SYNOPSIS
    Filters pipeline input to items with a Length at or below a given size.
.DESCRIPTION
    Intended for use after Get-ChildItem to filter files by size.
.PARAMETER size
    The maximum size, in bytes, an item's Length may be to pass the filter.
.EXAMPLE
    Get-ChildItem | FileSizeBelow 1MB
.OUTPUTS
    System.IO.FileSystemInfo
#>
filter FileSizeBelow($size) { if ($_.length -le $size) { $_ } }

<#
.SYNOPSIS
    Filters pipeline input to items with a Length at or above a given size.
.DESCRIPTION
    Intended for use after Get-ChildItem to filter files by size.
.PARAMETER size
    The minimum size, in bytes, an item's Length must be to pass the filter.
.EXAMPLE
    Get-ChildItem | FileSizeAbove 1MB
.OUTPUTS
    System.IO.FileSystemInfo
#>
filter FileSizeAbove($size) { if ($_.Length -ge $size) { $_ } }

<#
.SYNOPSIS
    Filters pipeline input to items with a Length within a given range.
.DESCRIPTION
    Intended for use after Get-ChildItem to filter files by size.
.PARAMETER min
    The minimum size, in bytes, an item's Length must be to pass the filter.
.PARAMETER max
    The maximum size, in bytes, an item's Length may be to pass the filter.
.EXAMPLE
    Get-ChildItem | FileSizeBetween 1MB 10MB
.OUTPUTS
    System.IO.FileSystemInfo
#>
filter FileSizeBetween($min, $max) { if ($_.Length -ge $min -and $_.Length -le $max) { $_ } }

<#
.SYNOPSIS
    Escapes PowerShell special characters in a string.
.DESCRIPTION
    Backtick-escapes whitespace and characters PowerShell treats specially
    (#, @, $, ;, comma, quotes, braces, parens, backtick, pipe, angle brackets, &)
    so a value can be safely embedded in a command line, e.g. an oh-my-posh segment
    value passed through Invoke-Expression.
.EXAMPLE
    "some value" | __oh-my-posh_escapeStringWithSpecialChars
.OUTPUTS
    System.String
#>
filter __oh-my-posh_escapeStringWithSpecialChars {
    $_ -replace '\s|#|@|\$|;|,|''|\{|\}|\(|\)|"|`|\||<|>|&', '`$&'
}

#---------------------------------------------------------------
# Configuration
#---------------------------------------------------------------

<#
.SYNOPSIS
    Fills in the parts of a profile config that are missing.
.DESCRIPTION
    Reading a property that doesn't exist throws under strict mode. This adds every key the
    profile reads: empty lists for missing sections, and $null for missing settings and for
    missing fields of Modules, Packages, Aliases and NativeCompletions entries. Keys that are
    already there keep their values.
.PARAMETER Config
    The config to complete, or $null for an empty one.
.EXAMPLE
    Add-PSProfileConfigDefault -Config $config
.OUTPUTS
    System.Management.Automation.PSCustomObject
#>
function Add-PSProfileConfigDefault {
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [AllowNull()]
        [object]$Config
    )

    function Add-MissingProperty {
        <#
        .SYNOPSIS
            Adds properties that an object doesn't have, with the value $null.
        .PARAMETER InputObject
            The object to change.
        .PARAMETER Name
            The properties it should have.
        .EXAMPLE
            Add-MissingProperty -InputObject $config -Name 'settings'
        #>
        param([object]$InputObject, [string[]]$Name)

        foreach ($propertyName in $Name) {
            if (-not $InputObject.PSObject.Properties[$propertyName]) {
                $InputObject | Add-Member -MemberType NoteProperty -Name $propertyName -Value $null
            }
        }
    }

    if ($Config -isnot [System.Management.Automation.PSCustomObject]) { $Config = [PSCustomObject]@{} }

    $entryFields = @{
        Aliases = 'Name', 'Value', 'Description'
        Modules = 'Name', 'OS', 'PSVersionMajor', 'PSVersionMajorMax'
        Packages = 'Name', 'Id', 'Source'
        NativeCompletions = 'Name', 'GenerateCommand'
    }
    Add-MissingProperty -InputObject $Config -Name (@('settings') + $entryFields.Keys)
    foreach ($section in $entryFields.Keys) {
        $Config.$section = @($Config.$section | Where-Object { $_ -is [System.Management.Automation.PSCustomObject] })
        foreach ($entry in $Config.$section) { Add-MissingProperty -InputObject $entry -Name $entryFields[$section] }
    }

    if ($Config.settings -isnot [System.Management.Automation.PSCustomObject]) {
        $Config.settings = [PSCustomObject]@{}
    }
    $settings = $Config.settings
    Add-MissingProperty -InputObject $settings -Name @(
        'MaximumHistoryCount', 'ErrorView', 'StrictModeVersion', 'ModuleAutoLoadingPreference', 'TelemetryOptOut'
        'OneDrivePath', 'PoshTheme', 'ShowWindowTitle', 'ShowSplashScreen', 'SplashCommand', 'ShowElevatedWarning'
        'RunUpdateHelpOnElevated', 'ShowPSVersionBanner', 'DefaultParameterValues', 'PSReadLine'
    )
    if ($settings.SplashCommand -isnot [System.Management.Automation.PSCustomObject]) {
        $settings.SplashCommand = [PSCustomObject]@{}
    }
    Add-MissingProperty -InputObject $settings.SplashCommand -Name 'Windows', 'MacOS', 'Linux'
    if ($settings.PSReadLine -is [System.Management.Automation.PSCustomObject]) {
        Add-MissingProperty -InputObject $settings.PSReadLine -Name @(
            'PredictionSource', 'PredictionViewStyle', 'EditMode', 'HistorySearchArrowKeys'
            'FilterSecretsFromHistory', 'Colors'
        )
    }
    return $Config
}

<#
.SYNOPSIS
    Loads the PSProfile JSON configuration.
.DESCRIPTION
    Looks for a personal config at assets\config\config.json, relative to this
    profile script's directory. If it isn't present, falls back to the checked-in
    assets\config\sample-config.json template and emits a warning.

    Every key is optional. Missing sections come back empty and missing settings
    come back as $null, so callers can read any known key under strict mode. If no
    file exists or the JSON fails to parse, the whole config comes back that way.
.EXAMPLE
    $config = Get-PSProfileConfig
    $config.settings.MaximumHistoryCount
.OUTPUTS
    System.Management.Automation.PSCustomObject
.NOTES
    Copy sample-config.json to config.json and edit it to customize this profile.
    config.json is gitignored so personal paths never get committed.
#>
function Get-PSProfileConfig {
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param()

    $configPath = Join-Path $PSScriptRoot 'assets\config\config.json'
    $samplePath = Join-Path $PSScriptRoot 'assets\config\sample-config.json'

    $path = if (Test-Path -Path $configPath) { $configPath } else { $samplePath }
    if ($path -eq $samplePath -and (Test-Path -Path $samplePath)) {
        Write-Warning ("assets\config\config.json not found - falling back to sample-config.json. " +
            "Copy sample-config.json to config.json and adjust it for your machine.")
    }

    $config = $null
    if (Test-Path -Path $path) {
        try {
            $config = Get-Content -Path $path -Raw | ConvertFrom-Json
        } catch {
            Write-Error "Failed to load profile config from $path`: $_"
        }
    } else {
        Write-Warning "No profile config found at $path - continuing with built-in defaults."
    }

    return Add-PSProfileConfigDefault -Config $config
}

<#
.SYNOPSIS
    Tests whether the current OS matches a config entry's OS field.
.DESCRIPTION
    Compares the running platform ($IsWindows/$IsMacOS/$IsLinux) against a
    comma-separated list of OS names from profile config, e.g. "Windows,MacOS".
    A blank value or the literal "All" matches every OS.
.PARAMETER OSField
    The OS field from a config entry (e.g. a Modules[] item), such as "Windows",
    "MacOS,Linux", or "All".
.EXAMPLE
    Test-PSProfileOSMatch -OSField 'Windows,MacOS'
.OUTPUTS
    System.Boolean
#>
function Test-PSProfileOSMatch {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [string]$OSField
    )

    if ([string]::IsNullOrWhiteSpace($OSField) -or $OSField -eq 'All') { return $true }
    $osList = $OSField -split '\s*,\s*'
    if ($onWindows -and $osList -contains 'Windows') { return $true }
    if ($onMacOS -and $osList -contains 'MacOS') { return $true }
    if ($onLinux -and $osList -contains 'Linux') { return $true }
    return $false
}

#- Platform flags. $IsWindows, $IsMacOS and $IsLinux don't exist in Windows PowerShell 5.1 and
#- throw under strict mode there, so they're only read when the edition isn't Desktop.
$onWindows = $PSVersionTable.PSEdition -eq 'Desktop' -or $IsWindows
$onMacOS = $PSVersionTable.PSEdition -ne 'Desktop' -and $IsMacOS
$onLinux = $PSVersionTable.PSEdition -ne 'Desktop' -and $IsLinux

$PSProfileConfig = Get-PSProfileConfig
$PSProfileSettings = $PSProfileConfig.settings

#- The profile's version is the "version" in the sample-config.json it ships with, so the sample
#- always matches the profile. Update it there, and add a CHANGELOG.md entry, for each release.
$PSProfileVersion = $null
try {
    $sampleConfig = Get-Content -Path (Join-Path $PSScriptRoot 'assets\config\sample-config.json') -Raw |
        ConvertFrom-Json
    $PSProfileVersion = [string]$sampleConfig.version
} catch {
    Write-Verbose "Could not read the profile version from sample-config.json: $_"
}
Set-Variable -Name PSProfileVersion -Value $PSProfileVersion -Scope Global

#- Point out a config.json made from an older sample, which may be missing newer settings.
$parsedSampleVersion = $null
$parsedConfigVersion = $null
$configVersionProperty = $PSProfileConfig.PSObject.Properties['version']
if ((Test-Path -Path (Join-Path $PSScriptRoot 'assets\config\config.json')) -and
    [version]::TryParse($PSProfileVersion, [ref]$parsedSampleVersion)) {
    $configVersionText = if ($configVersionProperty) { [string]$configVersionProperty.Value } else { '' }
    if (-not [version]::TryParse($configVersionText, [ref]$parsedConfigVersion) -or
        $parsedConfigVersion -lt $parsedSampleVersion) {
        $configVersionLabel = if ($configVersionText) { "version $configVersionText" } else { 'no version' }
        Write-Warning ("config.json has $configVersionLabel and this profile is $PSProfileVersion. " +
            'Run Update-ProfileConfig to add the newer settings; your own settings are kept.')
    }
}

#- Set constants
$MaximumHistoryCount = if ($PSProfileSettings.MaximumHistoryCount) {
    $PSProfileSettings.MaximumHistoryCount
} else {
    8192
}

if ($PSProfileSettings.ErrorView) { $ErrorView = $PSProfileSettings.ErrorView }
if ($PSProfileSettings.StrictModeVersion) { Set-StrictMode -Version $PSProfileSettings.StrictModeVersion }
if ($PSProfileSettings.ModuleAutoLoadingPreference) {
    $PSModuleAutoLoadingPreference = $PSProfileSettings.ModuleAutoLoadingPreference
}
if ($PSProfileSettings.TelemetryOptOut) { $env:POWERSHELL_TELEMETRY_OPTOUT = '1' }

if ($PSProfileSettings.DefaultParameterValues) {
    foreach ($property in $PSProfileSettings.DefaultParameterValues.PSObject.Properties) {
        $PSDefaultParameterValues[$property.Name] = $property.Value
    }
}

#---------------------------------------------------------------
# Functions
#---------------------------------------------------------------
# Exposed so functions dot-sourced from assets\public\* (whose own $PSScriptRoot
# points at their own file, not this one) can still find the install root - e.g.
# Update-Profile's git pull.
Set-Variable -Name PSProfileRoot -Value $PSScriptRoot -Scope Global

$OSFolder = if ($onWindows) { 'windows' } elseif ($onMacOS) { 'macos' } elseif ($onLinux) { 'linux' }

#- Dot Source Public Functions (assets\public\<windows|macos|linux>\*.ps1)
$functions = Get-ChildItem -Path "$PSScriptRoot\assets\public\$OSFolder\*.ps1" -ErrorAction SilentlyContinue
foreach ($function in $functions) {
    try { . $function.FullName }
    catch { Write-Error -Message "Failed to import $($function.Name)" }
}

#- Dot Source Private Functions (assets\private\<windows|macos|linux>\*.ps1)
#- history.ps1 binds keys rather than defining functions; the PSReadLine section below loads it.
$functions = Get-ChildItem -Path "$PSScriptRoot\assets\private\$OSFolder\*.ps1" -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -ne 'history.ps1' }
foreach ($function in $functions) {
    try { . $function.FullName }
    catch { Write-Error -Message "Failed to import $($function.Name)" }
}

# Module autoloading may be off, and the version banner uses Get-ExecutionPolicy from this module.
Import-Module -Name Microsoft.PowerShell.Security -ErrorAction SilentlyContinue
Enable-Tls12
Initialize-HomebrewPath
$IsInteractiveShell = Test-InteractiveShell

#---------------------------------------------------------------
# Document Roots
#---------------------------------------------------------------
Set-Variable -Name MyDocs -Value ([Environment]::GetFolderPath([Environment+SpecialFolder]::MyDocuments)) -Scope Global

$configuredOneDrivePath = $PSProfileSettings.OneDrivePath
if ($configuredOneDrivePath -and (Test-Path -Path $configuredOneDrivePath -ErrorAction SilentlyContinue)) {
    [string]$OneDriveRoot = $configuredOneDrivePath
} elseif ($onWindows -and (Test-Path -Path $env:USERPROFILE\OneDrive -ErrorAction SilentlyContinue)) {
    [string]$OneDriveRoot = "$env:USERPROFILE\OneDrive"
} elseif (-not $onWindows -and (Test-Path -Path "$env:HOME/OneDrive" -ErrorAction SilentlyContinue)) {
    [string]$OneDriveRoot = "$env:HOME/OneDrive"
} else {
    [string]$OneDriveRoot = "OneDrive is not configured"
}

#---------------------------------------------------------------
# Modules
#---------------------------------------------------------------
# Terminal-Icons re-exports its theme cache on every import with a non-atomic Export-Clixml,
# so two shells starting at once can read a half-written file ("Root element is missing").
# A named mutex makes concurrent profile loads take turns importing.
$moduleImportMutex = [System.Threading.Mutex]::new($false, 'PSProfile-ModuleImport')
foreach ($module in $PSProfileConfig.Modules) {
    if (-not (Test-PSProfileOSMatch -OSField $module.OS)) { continue }
    $psMajor = $PSVersionTable.PSVersion.Major
    if ($module.PSVersionMajor -and $psMajor -lt [int]$module.PSVersionMajor) { continue }
    if ($module.PSVersionMajorMax -and $psMajor -gt [int]$module.PSVersionMajorMax) { continue }

    if (Get-Module -Name $module.Name -ListAvailable -ErrorAction SilentlyContinue) {
        $hasImportMutex = $false
        try {
            # A shell that died mid-import abandons the mutex; ownership still passes to us.
            try { $hasImportMutex = $moduleImportMutex.WaitOne(10000) }
            catch [System.Threading.AbandonedMutexException] { $hasImportMutex = $true }
            try { Import-Module -Name $module.Name -ErrorAction Stop }
            catch {
                if ($module.Name -ne 'Terminal-Icons') { throw }
                # A shell closed mid-write still leaves a truncated theme file, and the module stops
                # before rewriting it, so every later load fails too. Drop unreadable files and retry
                # once; the module regenerates its built-in themes on import.
                $themeCacheBase = if ($onLinux -or $onMacOS) {
                    if ($env:XDG_CONFIG_HOME) {
                        $env:XDG_CONFIG_HOME
                    } else {
                        [IO.Path]::Combine($HOME, '.local', 'share')
                    }
                } else { $env:APPDATA }
                $themeCachePath = [IO.Path]::Combine($themeCacheBase, 'powershell', 'Community', 'Terminal-Icons')
                $themeFileParams = @{
                    Path = $themeCachePath
                    Filter = '*.xml'
                    ErrorAction = 'SilentlyContinue'
                }
                foreach ($themeFile in Get-ChildItem @themeFileParams) {
                    try { $null = Import-Clixml -Path $themeFile.FullName -ErrorAction Stop }
                    catch { Remove-Item -LiteralPath $themeFile.FullName -Force }
                }
                Import-Module -Name $module.Name -ErrorAction Stop
            }
        } catch { Write-Error "Unable to import $($module.Name) module: $($_.Exception.Message)" }
        finally { if ($hasImportMutex) { $moduleImportMutex.ReleaseMutex() } }
    } else {
        try {
            # Module autoloading may be off (ModuleAutoLoadingPreference), so load PowerShellGet first.
            Import-Module -Name PowerShellGet -ErrorAction Stop
            # CurrentUser needs no admin rights. It's already the default on PowerShell 7, but
            # Windows PowerShell 5.1's PowerShellGet defaults to AllUsers.
            Install-Module -Name $module.Name -Scope CurrentUser -Force -ErrorAction Stop
            Import-Module -Name $module.Name -ErrorAction Stop
        } catch { Write-Error "Unable to install $($module.Name) module" }
    }
}
$moduleImportMutex.Dispose()

$IsElevated = if ($onWindows) {
    ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
        [Security.Principal.WindowsBuiltInRole] "Administrator"
    )
} else {
    try { (id -u) -eq '0' } catch { $false }
}

#---------------------------------------------------------------
# Packages
#---------------------------------------------------------------
# Supported Source values: winget (Windows), brew (macOS/Linuxbrew), apt, yum, pacman (Linux).
# Each entry only acts if its package manager's command is actually present, so a config can
# safely list entries for every OS/manager and the ones that don't apply are silently skipped.
# apt/yum/pacman require root and are skipped (with a warning) when not elevated, rather than
# invoking sudo interactively and risking a password prompt hanging profile load.
foreach ($package in $PSProfileConfig.Packages) {
    if (Get-Command -Name $package.Name -ErrorAction SilentlyContinue) { continue }

    switch ($package.Source) {
        'winget' {
            if (-not (Get-Command -Name winget -ErrorAction SilentlyContinue)) { continue }
            try {
                # Imported here rather than eagerly in the Modules loop above: once every
                # configured package is already installed (the common case after first
                # setup), this branch never runs, so the module's import cost is skipped too.
                if (-not (Get-Command -Name Install-WinGetPackage -ErrorAction SilentlyContinue)) {
                    Import-Module -Name Microsoft.WinGet.Client -ErrorAction Stop
                }
                Install-WinGetPackage -Id $package.Id -Mode Silent -ErrorAction Stop
            } catch { Write-Error "Unable to install $($package.Id) via winget" }
        }
        'brew' {
            if (-not (Get-Command -Name brew -ErrorAction SilentlyContinue)) { continue }
            # try/catch doesn't see a native command failing, so check its exit code.
            try {
                & brew install $package.Id
                if ($LASTEXITCODE -ne 0) { throw "brew exited with code $LASTEXITCODE" }
            } catch { Write-Error "Unable to install $($package.Id) via brew: $($_.Exception.Message)" }
        }
        'apt' {
            $aptCmd = Get-Command -Name apt-get -ErrorAction SilentlyContinue
            if (-not $aptCmd) { continue }
            if (-not $IsElevated) {
                Write-Warning "Skipping apt install of $($package.Id): not running as root."
                continue
            }
            try {
                & apt-get install -y $package.Id
                if ($LASTEXITCODE -ne 0) { throw "apt-get exited with code $LASTEXITCODE" }
            } catch { Write-Error "Unable to install $($package.Id) via apt: $($_.Exception.Message)" }
        }
        'yum' {
            $yumCmd = Get-Command -Name dnf -ErrorAction SilentlyContinue
            if (-not $yumCmd) { $yumCmd = Get-Command -Name yum -ErrorAction SilentlyContinue }
            if (-not $yumCmd) { continue }
            if (-not $IsElevated) {
                Write-Warning "Skipping $($yumCmd.Name) install of $($package.Id): not running as root."
                continue
            }
            try {
                & $yumCmd.Name install -y $package.Id
                if ($LASTEXITCODE -ne 0) { throw "$($yumCmd.Name) exited with code $LASTEXITCODE" }
            } catch { Write-Error "Unable to install $($package.Id) via $($yumCmd.Name): $($_.Exception.Message)" }
        }
        'pacman' {
            if (-not (Get-Command -Name pacman -ErrorAction SilentlyContinue)) { continue }
            if (-not $IsElevated) {
                Write-Warning "Skipping pacman install of $($package.Id): not running as root."
                continue
            }
            try {
                & pacman -S --noconfirm $package.Id
                if ($LASTEXITCODE -ne 0) { throw "pacman exited with code $LASTEXITCODE" }
            } catch { Write-Error "Unable to install $($package.Id) via pacman: $($_.Exception.Message)" }
        }
    }
}

#---------------------------------------------------------------
# Aliases
#---------------------------------------------------------------
foreach ($alias in $PSProfileConfig.Aliases) {
    New-Alias -Name $alias.Name -Value $alias.Value -Description $alias.Description -Force
}

#---------------------------------------------------------------
# PSReadLine
#---------------------------------------------------------------
$readlineConfig = $PSProfileSettings.PSReadLine
if ($IsInteractiveShell -and (Get-Module -Name PSReadLine -ListAvailable -ErrorAction SilentlyContinue)) {
    # Module autoloading may be off, so load it before using it.
    if (-not (Get-Module -Name PSReadLine)) { Import-Module -Name PSReadLine -ErrorAction SilentlyContinue }

    # Setting EditMode resets every key binding, so it comes before anything that binds a key.
    try {
        if ($readlineConfig -and $readlineConfig.EditMode) {
            Set-PSReadLineOption -EditMode $readlineConfig.EditMode -ErrorAction Stop
        }
    } catch { Write-Warning "Skipping PSReadLine's EditMode: $_" }

    try { . "$PSScriptRoot\assets\private\$OSFolder\history.ps1" }
    catch { Write-Error -Message "Failed to import history.ps1: $_" }

    if ($readlineConfig) {
        # On their own, because they throw when the host doesn't support virtual terminal processing
        # (redirected output, some remote/CI shells) or when PSReadLine is older than 2.2.
        try {
            if ($readlineConfig.PredictionSource) {
                Set-PSReadLineOption -PredictionSource $readlineConfig.PredictionSource -ErrorAction Stop
            }
            if ($readlineConfig.PredictionViewStyle) {
                Set-PSReadLineOption -PredictionViewStyle $readlineConfig.PredictionViewStyle -ErrorAction Stop
            }
        } catch { Write-Verbose "Skipping PSReadLine predictions: $_" }

        try {
            if ($readlineConfig.HistorySearchArrowKeys) {
                Set-PSReadLineKeyHandler -Key UpArrow -Function HistorySearchBackward -ErrorAction Stop
                Set-PSReadLineKeyHandler -Key DownArrow -Function HistorySearchForward -ErrorAction Stop
            }
            if ($readlineConfig.FilterSecretsFromHistory) {
                # Keeps lines that look like they contain a secret out of PSReadLine's
                # plaintext on-disk history file. Doesn't stop the command from running.
                Set-PSReadLineOption -AddToHistoryHandler {
                    param([string]$line)
                    $line -notmatch '(?i)(password|secret|token|apikey|connectionstring)'
                } -ErrorAction Stop
            }
            if ($readlineConfig.Colors) {
                $colorTable = @{}
                foreach ($colorProperty in $readlineConfig.Colors.PSObject.Properties) {
                    $colorTable[$colorProperty.Name] = $colorProperty.Value
                }
                Set-PSReadLineOption -Colors $colorTable -ErrorAction Stop
            }
        } catch { Write-Verbose "Skipping PSReadLine configuration: $_" }
    }
}

#---------------------------------------------------------------
# Windows Section
#---------------------------------------------------------------
if ($onWindows -and $IsInteractiveShell) {
    if ($PSProfileSettings.ShowWindowTitle) {
        Set-ProfileWindowTitle
    }

    if ($PSProfileSettings.ShowSplashScreen) {
        $splashCommand = $PSProfileSettings.SplashCommand.Windows
        if ($splashCommand -and (Get-Command -Name ($splashCommand -split '\s+')[0] -ErrorAction SilentlyContinue)) {
            Invoke-Expression $splashCommand
        }
    }

    if ($PSProfileSettings.ShowElevatedWarning -and $IsElevated) {
        Write-Host "--------------------------------------------" -ForegroundColor Red
        Write-Host "  THIS CONSOLE IS AN ELEVATED CONSOLE.  " -ForegroundColor Red
        Write-Host "---------------------------------------------" -ForegroundColor Red
    }

    if ($PSProfileSettings.RunUpdateHelpOnElevated -and $IsElevated) {
        $updateHelpJobParams = @{
            Name = "UpdateHelp"
            ScriptBlock = { Update-Help -Force -ErrorAction SilentlyContinue }
            ErrorAction = 'SilentlyContinue'
        }
        Start-Job @updateHelpJobParams | Out-Null
    }

    if ($PSProfileSettings.ShowPSVersionBanner) {
        $bannerParams = @{
            Object = "PowerShell Version: $($PSVersionTable.PSVersion) - ExecutionPolicy: $(Get-ExecutionPolicy)"
            ForegroundColor = 'Yellow'
        }
        Write-Host @bannerParams
    }

    if ($PSProfileSettings.PoshTheme -and (Get-Command -Name oh-my-posh -ErrorAction SilentlyContinue)) {
        $themePath = Resolve-PoshTheme -PoshTheme $PSProfileSettings.PoshTheme
        if ($themePath) {
            oh-my-posh init pwsh --config $themePath | Invoke-Expression
        } else {
            oh-my-posh init pwsh | Invoke-Expression
        }
    }
}
#---------------------------------------------------------------
# macOS Section
#---------------------------------------------------------------
elseif ($onMacOS -and $IsInteractiveShell) {
    if ($PSProfileSettings.ShowWindowTitle) {
        Set-ProfileWindowTitle
    }

    if ($PSProfileSettings.ShowSplashScreen) {
        $splashCommand = $PSProfileSettings.SplashCommand.MacOS
        if ($splashCommand -and (Get-Command -Name ($splashCommand -split '\s+')[0] -ErrorAction SilentlyContinue)) {
            Invoke-Expression $splashCommand
        }
    }

    if ($PSProfileSettings.ShowElevatedWarning -and $IsElevated) {
        Write-Host "--------------------------------------------" -ForegroundColor Red
        Write-Host "  THIS SHELL IS RUNNING AS ROOT.  " -ForegroundColor Red
        Write-Host "---------------------------------------------" -ForegroundColor Red
    }

    if ($PSProfileSettings.RunUpdateHelpOnElevated -and $IsElevated) {
        $updateHelpJobParams = @{
            Name = "UpdateHelp"
            ScriptBlock = { Update-Help -Force -ErrorAction SilentlyContinue }
            ErrorAction = 'SilentlyContinue'
        }
        Start-Job @updateHelpJobParams | Out-Null
    }

    if ($PSProfileSettings.ShowPSVersionBanner) {
        $bannerParams = @{
            Object = "PowerShell Version: $($PSVersionTable.PSVersion) - ExecutionPolicy: $(Get-ExecutionPolicy)"
            ForegroundColor = 'Yellow'
        }
        Write-Host @bannerParams
    }

    if ($PSProfileSettings.PoshTheme -and (Get-Command -Name oh-my-posh -ErrorAction SilentlyContinue)) {
        $themePath = Resolve-PoshTheme -PoshTheme $PSProfileSettings.PoshTheme
        if ($themePath) {
            oh-my-posh init pwsh --config $themePath | Invoke-Expression
        } else {
            oh-my-posh init pwsh | Invoke-Expression
        }
    }
}
#---------------------------------------------------------------
# Linux Section
#---------------------------------------------------------------
elseif ($onLinux -and $IsInteractiveShell) {
    if ($PSProfileSettings.ShowWindowTitle) {
        Set-ProfileWindowTitle
    }

    if ($PSProfileSettings.ShowSplashScreen) {
        $splashCommand = $PSProfileSettings.SplashCommand.Linux
        if ($splashCommand -and (Get-Command -Name ($splashCommand -split '\s+')[0] -ErrorAction SilentlyContinue)) {
            Invoke-Expression $splashCommand
        }
    }

    if ($PSProfileSettings.ShowElevatedWarning -and $IsElevated) {
        Write-Host "--------------------------------------------" -ForegroundColor Red
        Write-Host "  THIS SHELL IS RUNNING AS ROOT.  " -ForegroundColor Red
        Write-Host "---------------------------------------------" -ForegroundColor Red
    }

    if ($PSProfileSettings.RunUpdateHelpOnElevated -and $IsElevated) {
        $updateHelpJobParams = @{
            Name = "UpdateHelp"
            ScriptBlock = { Update-Help -Force -ErrorAction SilentlyContinue }
            ErrorAction = 'SilentlyContinue'
        }
        Start-Job @updateHelpJobParams | Out-Null
    }

    if ($PSProfileSettings.ShowPSVersionBanner) {
        $bannerParams = @{
            Object = "PowerShell Version: $($PSVersionTable.PSVersion) - ExecutionPolicy: $(Get-ExecutionPolicy)"
            ForegroundColor = 'Yellow'
        }
        Write-Host @bannerParams
    }

    if ($PSProfileSettings.PoshTheme -and (Get-Command -Name oh-my-posh -ErrorAction SilentlyContinue)) {
        $themePath = Resolve-PoshTheme -PoshTheme $PSProfileSettings.PoshTheme
        if ($themePath) {
            oh-my-posh init pwsh --config $themePath | Invoke-Expression
        } else {
            oh-my-posh init pwsh | Invoke-Expression
        }
    }
}
