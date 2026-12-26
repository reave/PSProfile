if (Test-Path -Path Alias:\head) { Remove-Item -Path "alias:\head" -Force -ErrorAction SilentlyContinue }
# Use the native head where there is one.
if (Get-Command -Name head -CommandType Application -ErrorAction Ignore) { return }

<#
.SYNOPSIS
    Shows the first lines of a file or of pipeline input.
.DESCRIPTION
    Thin wrapper around Get-Content -TotalCount - the natural counterpart to
    this profile's tail function. Only defined when there's no native head.
.PARAMETER Path
    File to read. Leave it out to read from the pipeline.
.PARAMETER InputObject
    Pipeline input to take the first items of.
.PARAMETER n
    Number of leading lines to show. Default 10.
.EXAMPLE
    head app.log
    head app.log -n 50
    Get-Process | head -n 5
.OUTPUTS
    System.String, or the piped objects.
#>
function head {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Position = 0)]
        [string]$Path,
        [int]$n = 10,
        [Parameter(ValueFromPipeline = $true)]
        [psobject]$InputObject
    )
    begin { $count = 0 }
    process {
        if (-not $Path -and $MyInvocation.ExpectingInput -and $count -lt $n) {
            $count++
            $InputObject
        }
    }
    end {
        if ($Path) {
            Get-Content -Path $Path -TotalCount $n
        } elseif (-not $MyInvocation.ExpectingInput) {
            Write-Error 'Give head a file, or pipe something to it.'
        }
    }
}
