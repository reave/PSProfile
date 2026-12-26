function Import-GlobalScript {
    <#
    .SYNOPSIS
        Dot-sources a script into the global scope from inside a function.
    .DESCRIPTION
        A script that's dot-sourced in a function leaves its functions, aliases and variables in that
        function's scope, where they disappear when it returns. This runs the script and then copies
        what it defined to the global scope, so the session keeps it.
    .PARAMETER Path
        The script to run.
    .EXAMPLE
        Import-GlobalScript -Path $PROFILE.CurrentUserAllHosts

        Reloads the profile into the current session.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    # Prefixed names, because the script runs in this scope and may define variables of its own.
    $__importFunctions = @{}
    foreach ($__importItem in Get-ChildItem -Path function:) {
        $__importFunctions[$__importItem.Name] = $__importItem.ScriptBlock
    }
    $__importAliases = @{}
    foreach ($__importItem in Get-Alias -Scope Local) { $__importAliases[$__importItem.Name] = $__importItem }
    $__importVariables = @((Get-Variable -Scope Local).Name)

    . $Path

    foreach ($__importItem in Get-ChildItem -Path function:) {
        if (-not [object]::ReferenceEquals($__importFunctions[$__importItem.Name], $__importItem.ScriptBlock)) {
            Set-Item -LiteralPath "function:global:$($__importItem.Name)" -Value $__importItem.ScriptBlock -Force
        }
    }
    foreach ($__importItem in Get-Alias -Scope Local) {
        if (-not [object]::ReferenceEquals($__importAliases[$__importItem.Name], $__importItem)) {
            $__importAliasParams = @{
                Name = $__importItem.Name
                Value = $__importItem.Definition
                Description = $__importItem.Description
                Scope = 'Global'
                Force = $true
            }
            Set-Alias @__importAliasParams
        }
    }
    $__importOptions = [System.Management.Automation.ScopedItemOptions]'ReadOnly, Constant'
    foreach ($__importItem in Get-Variable -Scope Local) {
        if ($__importItem.Name -in $__importVariables -or $__importItem.Name -like '__import*' -or
            $__importItem.Options -band $__importOptions) { continue }
        Set-Variable -Name $__importItem.Name -Value $__importItem.Value -Scope Global
    }
}
