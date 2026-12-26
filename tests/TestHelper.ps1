# Shared by the test files. Every test works on a copy of the repository, never on an install.

$repoRoot = Split-Path -Path $PSScriptRoot -Parent
$onWindows = $PSVersionTable.PSEdition -eq 'Desktop' -or $IsWindows
$osFolder = if ($onWindows) { 'windows' } elseif ($IsMacOS) { 'macos' } else { 'linux' }

function New-TestInstall {
    <#
    .SYNOPSIS
        Copies the profile to a folder and gives it a config that installs nothing.
    .PARAMETER Path
        The folder to create.
    .PARAMETER ConfigJson
        The text of config.json. By default it's sample-config.json without modules and packages.
    .EXAMPLE
        New-TestInstall -Path (Join-Path $TestDrive 'install')
    #>
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '',
        Justification = 'Only writes to the test drive.')]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [string]$ConfigJson
    )

    $null = New-Item -ItemType Directory -Path $Path -Force
    Copy-Item -Path (Join-Path $repoRoot 'profile.ps1'), (Join-Path $repoRoot 'assets') -Destination $Path -Recurse
    $configFolder = Join-Path (Join-Path $Path 'assets') 'config'
    if (-not $ConfigJson) {
        $sample = Get-Content -Path (Join-Path $configFolder 'sample-config.json') -Raw | ConvertFrom-Json
        $sample.Modules = @()
        $sample.Packages = @()
        $ConfigJson = $sample | ConvertTo-Json -Depth 10
    }
    Set-Content -Path (Join-Path $configFolder 'config.json') -Value $ConfigJson
}

function Invoke-ProfileSession {
    <#
    .SYNOPSIS
        Loads an installed profile in a new PowerShell process and runs a script in it.
    .DESCRIPTION
        Returns an object with LoadErrors, the errors the profile wrote while loading, and Output,
        what the script returned.
    .PARAMETER Path
        The install to load.
    .PARAMETER Script
        What to run at global scope after the profile has loaded.
    .PARAMETER Before
        What to run before the profile loads.
    .EXAMPLE
        Invoke-ProfileSession -Path $install -Script '$PSProfileVersion'
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [string]$Script = '',

        [string]$Before = ''
    )

    $driver = Join-Path $Path 'driver.ps1'
    $result = Join-Path $Path 'result.json'
    $profileScript = Join-Path $Path 'profile.ps1'
    $profileEscaped = $profileScript.Replace("'", "''")
    $resultEscaped = $result.Replace("'", "''")
    Set-Content -Path $driver -Value @"
$Before
`$testLoad = @(. '$profileEscaped' *>&1)
`$testErrors = @(`$testLoad | Where-Object { `$_ -is [System.Management.Automation.ErrorRecord] } |
    ForEach-Object { "`$_ at `$(`$_.InvocationInfo.PositionMessage)" })
`$testOutput = @(. {
$Script
} 2>&1 | ForEach-Object { "`$_" })
@{ LoadErrors = `$testErrors; Output = `$testOutput } | ConvertTo-Json -Depth 4 |
    Set-Content -Path '$resultEscaped'
"@
    if (Test-Path -Path $result) { Remove-Item -Path $result }
    $engine = (Get-Process -Id $PID).Path
    $engineArguments = @('-NoProfile', '-NonInteractive')
    if ($onWindows) { $engineArguments += '-ExecutionPolicy', 'Bypass' }
    # An empty pipeline stops a prompt from waiting for input.
    $console = $null | & $engine @engineArguments -Command ". '$($driver.Replace("'", "''"))'" 2>&1 | Out-String
    if (-not (Test-Path -Path $result)) { throw "The profile session returned nothing. Console: $console" }
    Get-Content -Path $result -Raw | ConvertFrom-Json
}
