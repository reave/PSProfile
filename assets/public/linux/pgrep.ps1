if (Test-Path -Path Alias:\pgrep) { Remove-Item -Path "alias:\pgrep" -Force -ErrorAction SilentlyContinue }
# Use the native pgrep where there is one.
if (Get-Command -Name pgrep -CommandType Application -ErrorAction Ignore) { return }

<#
.SYNOPSIS
    Finds processes by name.
.DESCRIPTION
    Shorthand for Get-Process -Name, tolerating no match instead of erroring.
    Only defined when there's no native pgrep.
.PARAMETER Name
    Process name to match.
.EXAMPLE
    pgrep notepad
.OUTPUTS
    System.Diagnostics.Process
#>
function pgrep {
    [CmdletBinding()]
    [OutputType([System.Diagnostics.Process])]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Name
    )
    Get-Process -Name $Name -ErrorAction SilentlyContinue
}
