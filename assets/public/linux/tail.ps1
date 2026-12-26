if (Test-Path -Path Alias:\tail) { Remove-Item -Path "alias:\tail" -Force -ErrorAction SilentlyContinue }
# Use the native tail where there is one.
if (Get-Command -Name tail -CommandType Application -ErrorAction Ignore) { return }

<#
.SYNOPSIS
    Shows the last lines of a file or of pipeline input, optionally following new content.
.DESCRIPTION
    Thin wrapper around Get-Content -Tail, with a -f switch matching Unix
    `tail -f` for continuously streaming appended lines. Only defined when
    there's no native tail.
.PARAMETER Path
    File to read. Leave it out to read from the pipeline.
.PARAMETER InputObject
    Pipeline input to take the last items of.
.PARAMETER n
    Number of trailing lines to show. Default 10.
.PARAMETER f
    Keep the file open and stream new lines as they're written. Ignored for pipeline input.
.EXAMPLE
    tail app.log
    tail app.log -n 50 -f
.OUTPUTS
    System.String, or the piped objects.
#>
function tail {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Position = 0)]
        [string]$Path,
        [int]$n = 10,
        [switch]$f,
        [Parameter(ValueFromPipeline = $true)]
        [psobject]$InputObject
    )
    begin { $items = [System.Collections.Generic.Queue[object]]::new() }
    process {
        if (-not $Path -and $MyInvocation.ExpectingInput) {
            $items.Enqueue($InputObject)
            if ($items.Count -gt $n) { $null = $items.Dequeue() }
        }
    }
    end {
        if ($Path) {
            Get-Content -Path $Path -Tail $n -Wait:$f
        } elseif ($MyInvocation.ExpectingInput) {
            $items.ToArray()
        } else {
            Write-Error 'Give tail a file, or pipe something to it.'
        }
    }
}
