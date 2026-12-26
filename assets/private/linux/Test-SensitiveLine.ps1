function Test-SensitiveLine {
    <#
    .SYNOPSIS
        Tests whether a command line looks like it contains a secret.
    .DESCRIPTION
        Looks for known token formats, bearer tokens, URLs with a password, and values given to names
        such as password, token or API_KEY. A line that only mentions such a name, or that gets the
        value from a variable, Read-Host or a Get- command, isn't sensitive.
    .PARAMETER Line
        The command line to test.
    .EXAMPLE
        Test-SensitiveLine -Line '$env:API_KEY = "abc"'

        Returns True.
    .OUTPUTS
        System.Boolean
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [AllowEmptyString()]
        [string]$Line
    )

    $names = @(
        'password', 'passwd', 'passphrase', 'pwd', 'secret', 'token', 'credential', 'authorization'
        '(api|access|account|private|storage|shared)[_-]?key', 'connection[_-]?string'
    )
    $name = '(' + ($names -join '|') + ')'
    # A value that's typed out, rather than read from somewhere else.
    $value = '\s*(?!\s|\$|\(?\s*(Read-Host|Get-))\S'
    $patterns = @(
        # GitHub, GitLab, AWS, OpenAI and similar, Slack, Google, and JSON web tokens
        '\b(gh[opsur]_|github_pat_|glpat-)\w{8,}'
        '\b(AKIA|ASIA)[0-9A-Z]{12,}'
        '\bsk-[\w-]{16,}'
        '\bxox[a-z]-[\w-]{8,}'
        '\bAIza[\w-]{20,}'
        '\beyJ[\w-]{8,}\.'
        '\bbearer\s+[\w.~+/-]{6,}'
        # https://user:password@host
        '://[^/\s:@]+:[^/\s@]+@'
        # API_KEY=x, $token = 'x', "password": "x"
        ($name + '\w*["'']?\s*[:=]' + $value)
        # -Password x, --token x
        ('(^|\s)--?[\w-]*' + $name + '[\w-]*\s' + $value)
        '\s-AsPlainText\b'
        '\bnet1?(\.exe)?\s+user\s+[^\s/]+\s+[^\s/]'
        '\bnet1?(\.exe)?\s+use\s.*/user:'
        '\bcurl(\.exe)?\s.*(-u|--user)\s*[^\s:]+:\S'
        '\baz\s+login\s.*-p\s'
        '\bmysql\w*\s.*-p\S'
    )
    foreach ($pattern in $patterns) {
        if ($Line -match $pattern) { return $true }
    }
    return $false
}
