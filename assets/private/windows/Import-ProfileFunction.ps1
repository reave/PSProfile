function Import-ProfileFunction {
    <#
    .SYNOPSIS
        Loads one public function into the global scope.
    .DESCRIPTION
        An interactive shell starts with a placeholder for each file in assets/public. This loads the
        file and replaces the placeholder with the function in it. The function must have the same name
        as the file.
    .PARAMETER Name
        The name of the function, which is also the name of its file.
    .EXAMPLE
        Import-ProfileFunction -Name Get-RandomString

        Loads Get-RandomString.ps1 and returns the function.
    .OUTPUTS
        System.Management.Automation.FunctionInfo
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.FunctionInfo])]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidGlobalVars', '',
        Justification = 'profile.ps1 sets PSProfileRoot so functions in other files can read it.')]
    param(
        [Parameter(Mandatory)]
        [string]$Name
    )

    # $IsWindows and $IsMacOS don't exist in Windows PowerShell 5.1; check the edition first.
    $osFolder = if ($PSVersionTable.PSEdition -eq 'Desktop' -or $IsWindows) {
        'windows'
    } elseif ($IsMacOS) {
        'macos'
    } else {
        'linux'
    }
    $path = [System.IO.Path]::Combine($Global:PSProfileRoot, 'assets', 'public', $osFolder, "$Name.ps1")

    # The file defines the function in this scope, so copy it to where the session can see it.
    $before = Get-Item -LiteralPath "function:$Name"
    . $path
    $function = Get-Item -LiteralPath "function:$Name"
    if ([object]::ReferenceEquals($function.ScriptBlock, $before.ScriptBlock)) {
        throw "$path doesn't define a function named $Name."
    }
    Set-Item -LiteralPath "function:global:$Name" -Value $function.ScriptBlock -Force
    $function
}
