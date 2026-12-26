#- If called Swap the CD Alias to my custom function
Remove-Item -Path alias:\cd -Force -ErrorAction SilentlyContinue
New-Alias -Name cd -Value Set-LocationAndList -Description "Change Directory and List" -Force

function Set-LocationAndList {
    <#
    .SYNOPSIS
        Changes to a folder and lists its contents.

    .DESCRIPTION
        Resolves path, makes it the current location, and lists everything in it, including hidden
        items. Writes an error if the path doesn't exist. Without a path it goes to your home folder.
        On PowerShell 7, - goes back to the last location and + goes forward again. This script also
        makes cd an alias for this function.

    .PARAMETER path
        The folder to change to. Accepts pipeline input. The default is your home folder.

    .EXAMPLE
        Set-LocationAndList -path "$HOME\Documents"

        Changes to your Documents folder and lists what's in it.

    .NOTES
        Name: Set-LocationAndList
        Author: reave (https://github.com/reave)
    #>
    [cmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '',
        Justification = 'Only changes the current location of the session.')]
    param(
        [Parameter(
            Mandatory = $false,
            ValueFromPipeline = $true
        )]
        [string]$path = $HOME
    )
    process {
        if ($path -in '-', '+' -and $PSVersionTable.PSVersion.Major -ge 7) {
            Set-Location -Path $path
        } elseif (Test-Path -LiteralPath $path) {
            Set-Location -LiteralPath $path
        } elseif (Test-Path -Path $path) {
            Set-Location -Path $path
        } else {
            Write-Error "Could not find path $path"
            return
        }
        Get-ChildItem -Force
    }
}
