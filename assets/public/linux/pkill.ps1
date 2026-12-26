if (Test-Path -Path Alias:\pkill) { Remove-Item -Path "alias:\pkill" -Force -ErrorAction SilentlyContinue }
# Use the native pkill where there is one.
if (Get-Command -Name pkill -CommandType Application -ErrorAction Ignore) { return }

<#
.SYNOPSIS
    Kills processes by name.
.DESCRIPTION
    Shorthand for finding processes by name and forcibly stopping them.
    Only defined when there's no native pkill.
.PARAMETER Name
    Process name to match (same as Get-Process -Name).
.EXAMPLE
    pkill notepad
.OUTPUTS
    None
#>
function pkill {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Name
    )
    Get-Process -Name $Name -ErrorAction SilentlyContinue | Stop-Process -Force
}
