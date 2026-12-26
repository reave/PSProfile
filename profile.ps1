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

#- Test-ProfileHealth reports how long the load took.
$loadTimer = [System.Diagnostics.Stopwatch]::StartNew()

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
#- Looking for a command that isn't installed searches every module, so autoloading is off while the
#- profile loads. The configured value applies once everything that probes for commands is done.
$moduleAutoLoading = if ($PSProfileSettings.ModuleAutoLoadingPreference) {
    $PSProfileSettings.ModuleAutoLoadingPreference
} elseif (Test-Path -Path variable:PSModuleAutoLoadingPreference) {
    $PSModuleAutoLoadingPreference
} else {
    'All'
}
$PSModuleAutoLoadingPreference = 'None'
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

#- Dot Source Private Functions (assets\private\<windows|macos|linux>\*.ps1)
#- history.ps1 binds keys rather than defining functions; the PSReadLine section below loads it.
$functions = Get-ChildItem -Path "$PSScriptRoot\assets\private\$OSFolder\*.ps1" -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -ne 'history.ps1' }
foreach ($function in $functions) {
    try { . $function.FullName }
    catch { Write-Error -Message "Failed to import $($function.Name)" }
}
$IsInteractiveShell = Test-InteractiveShell

#- Public Functions (assets\public\<windows|macos|linux>\*.ps1)
#- Reading every file takes most of the load time, so an interactive shell gets placeholders. A
#- placeholder loads its file the first time it runs, and the rest load a few at a time while the
#- prompt is idle, so help and parameter completion work too.
#- These files do more than define a function with the name of the file, so they always load now.
$loadNow = 'Get-LocalAdministrator', 'head', 'pgrep', 'pkill', 'Set-LocationAndList', 'tail', 'unzip'
$placeholder = {
    $function = Import-ProfileFunction -Name $MyInvocation.MyCommand.Name
    # Splatting $args turns -Confirm:$false into -Confirm $false, which means $true. Pass those by name.
    $named = @{}
    # PowerShell marks which strings in $args are parameter names, and adding them to a list loses the mark.
    $others = @(for ($i = 0; $i -lt $args.Count; $i++) {
            if ($args[$i] -is [string] -and $args[$i] -match '^-(\w+):$' -and $i + 1 -lt $args.Count) {
                $named[$Matches[1]] = $args[++$i]
            } else {
                , $args[$i]
            }
        })
    if ($MyInvocation.ExpectingInput) { $input | & $function @named @others } else { & $function @named @others }
}
$waiting = [System.Collections.Generic.Queue[string]]::new()
$functions = Get-ChildItem -Path "$PSScriptRoot\assets\public\$OSFolder\*.ps1" -ErrorAction SilentlyContinue
foreach ($function in $functions) {
    if ($IsInteractiveShell -and $function.BaseName -notin $loadNow) {
        # An alias would win over a function with the same name.
        if (Test-Path -LiteralPath "alias:$($function.BaseName)") {
            Remove-Item -LiteralPath "alias:$($function.BaseName)" -Force
        }
        Set-Item -LiteralPath "function:$($function.BaseName)" -Value $placeholder
        $waiting.Enqueue($function.BaseName)
        continue
    }
    try { . $function.FullName }
    catch { Write-Error -Message "Failed to import $($function.Name)" }
}
if ($waiting.Count -gt 0) {
    # An engine event's action can't see MessageData or the variables here, so share these globally.
    $waitingState = @{ Names = $waiting; Placeholder = "$placeholder" }
    Set-Variable -Name PSProfileWaiting -Value $waitingState -Scope Global
    $idleParams = @{
        SourceIdentifier = 'PowerShell.OnIdle'
        SupportEvent = $true
        Action = {
            $waiting = $PSProfileWaiting.Names
            for ($i = 0; $i -lt 4 -and $waiting.Count -gt 0; $i++) {
                $name = $waiting.Dequeue()
                $current = Get-Item -LiteralPath "function:$name" -ErrorAction Ignore
                # Leave a function alone once it has loaded, or when the user has replaced it.
                if (-not $current -or "$($current.ScriptBlock)" -ne $PSProfileWaiting.Placeholder) { continue }
                # A file that can't load reports its error when the function runs.
                try { $null = Import-ProfileFunction -Name $name } catch { continue }
            }
            if ($waiting.Count -eq 0) {
                Unregister-Event -SubscriptionId $EventSubscriber.SubscriptionId -Force
            }
        }
    }
    Register-EngineEvent @idleParams
}

# Module autoloading may be off, and the version banner uses Get-ExecutionPolicy from this module.
Import-Module -Name Microsoft.PowerShell.Security -ErrorAction SilentlyContinue
Enable-Tls12
Initialize-HomebrewPath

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
# Nothing is installed here: Install-ProfileDependency does that when the user runs it.
$dependencies = @(Get-ProfileDependency -Config $PSProfileConfig)
foreach ($module in $dependencies | Where-Object { $_.Type -eq 'Module' -and $_.Installed }) {
    # This module only answers a mistyped command, and can take over a second to load. An interactive shell
    # imports it once the prompt is idle, and nothing else needs it.
    if ($module.Name -eq 'Microsoft.WinGet.CommandNotFound') {
        if ($IsInteractiveShell -and -not (Get-Module -Name $module.Name)) {
            $idleParams = @{
                SourceIdentifier = 'PowerShell.OnIdle'
                MaxTriggerCount = 1
                SupportEvent = $true
                Action = { Import-Module -Name Microsoft.WinGet.CommandNotFound -Global }
            }
            Register-EngineEvent @idleParams
        }
        continue
    }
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
                    if (-not (Test-SensitiveLine -Line $line)) { return $true }
                    # PSReadLine 2.1 and later can keep the line for this session only.
                    $option = 'Microsoft.PowerShell.AddToHistoryOption' -as [type]
                    if ($option) { return $option::MemoryOnly }
                    return $false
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

$PSModuleAutoLoadingPreference = $moduleAutoLoading

if ($IsInteractiveShell) {
    $missing = @($dependencies | Where-Object { -not $_.Installed } | ForEach-Object { $_.Name } | Sort-Object -Unique)
    if ($missing.Count -gt 0) {
        Write-Warning ("Not installed: $($missing -join ', '). Run Install-ProfileDependency to install, or " +
            'remove the entries from config.json.')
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

$loadTimer.Stop()
Set-Variable -Name PSProfileLoadTime -Value $loadTimer.Elapsed -Scope Global
