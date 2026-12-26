BeforeAll {
    . (Join-Path $PSScriptRoot 'TestHelper.ps1')
    $install = Join-Path $TestDrive 'install'
    New-TestInstall -Path $install
}

Describe 'Key handlers' {
    It 'are bound after an interactive load' {
        $interactive = Join-Path $TestDrive 'interactive'
        New-TestInstall -Path $interactive
        # The test session has no console, so make the profile treat it as interactive.
        $folder = [System.IO.Path]::Combine($interactive, 'assets', 'private', $osFolder)
        Set-Content -Path (Join-Path $folder 'Test-InteractiveShell.ps1') -Value 'function Test-InteractiveShell { $true }'

        $session = Invoke-ProfileSession -Path $interactive -Script @'
(Get-PSReadLineKeyHandler).Function | Where-Object { $_ -in 'SmartInsertQuote', 'SmartBackspace', 'ExpandAliases' } |
    Sort-Object -Unique
(Get-PSReadLineOption).EditMode
'@
        $session.LoadErrors | Should -BeNullOrEmpty
        $session.Output | Should -Be 'ExpandAliases', 'SmartBackspace', 'SmartInsertQuote', 'Windows'
    }

    It 'are not bound in a non-interactive session' {
        $session = Invoke-ProfileSession -Path $install -Script '[bool](Get-Module -Name PSReadLine)'
        $session.Output | Should -Be 'False'
    }
}

Describe 'Config' {
    It 'loads without errors from <Name>' -ForEach @(
        @{ Name = 'an empty object'; Json = '{}' }
        @{ Name = 'empty settings'; Json = '{ "version": "1.0.0.0", "settings": { "StrictModeVersion": "Latest" } }' }
        @{ Name = 'entries with missing fields'; Json = @'
{ "settings": { "StrictModeVersion": "Latest", "SplashCommand": {}, "PSReadLine": {} },
  "Aliases": [ { "Name": "testalias", "Value": "Get-Date" } ],
  "Modules": [], "Packages": [ { "Name": "pwsh-test-missing" } ], "NativeCompletions": [ { "Name": "nothing" } ] }
'@
        }
    ) {
        $partial = Join-Path $TestDrive ([guid]::NewGuid())
        New-TestInstall -Path $partial -ConfigJson $Json
        $session = Invoke-ProfileSession -Path $partial -Script '[bool](Get-Command -Name Get-RandomString)'
        $session.LoadErrors | Should -BeNullOrEmpty
        $session.Output | Should -Be 'True'
    }

    It 'reports invalid JSON once and still loads' {
        $broken = Join-Path $TestDrive 'broken'
        New-TestInstall -Path $broken -ConfigJson '{ "settings": '
        $session = Invoke-ProfileSession -Path $broken -Script '[bool](Get-Command -Name Get-RandomString)'
        @($session.LoadErrors).Count | Should -Be 1
        $session.LoadErrors | Should -Match 'Failed to load profile config'
        $session.Output | Should -Be 'True'
    }
}

Describe 'Import-GlobalScript' {
    It 'keeps functions, filters, aliases and variables after the calling function returns' {
        $script = Join-Path $TestDrive 'definitions.ps1'
        Set-Content -Path $script -Value @'
function Get-RandomString { 'replaced' }
function Test-NewFunction { 'new' }
filter Test-NewFilter { "$_!" }
Set-Alias -Name testnewalias -Value Test-NewFunction
$TestNewVariable = 5
'@
        $session = Invoke-ProfileSession -Path $install -Script @"
function Invoke-Reload { Import-GlobalScript -Path '$script' }
Invoke-Reload
Get-RandomString; Test-NewFunction; 'a' | Test-NewFilter; testnewalias; `$TestNewVariable
"@
        $session.Output | Should -Be 'replaced', 'new', 'a!', 'new', '5'
    }
}

Describe 'Update-Profile' {
    It 'reloads the profile into the session' -Skip:(-not (Get-Command -Name git -ErrorAction Ignore)) {
        $origin = Join-Path $TestDrive 'origin'
        $clone = Join-Path $TestDrive 'clone'
        New-TestInstall -Path $origin
        $git = '-c', 'user.name=test', '-c', 'user.email=test@example.com', '-c', 'commit.gpgsign=false'
        git -C $origin init --quiet 2>&1 | Out-Null
        git -C $origin add --all 2>&1 | Out-Null
        git -C $origin @git commit --quiet --message first 2>&1 | Out-Null
        git clone --quiet $origin $clone 2>&1 | Out-Null
        Set-Content -Path ([System.IO.Path]::Combine($origin, 'assets', 'public', $osFolder, 'Test-Added.ps1')) `
            -Value 'function Test-Added { "added" }'
        git -C $origin add --all 2>&1 | Out-Null
        git -C $origin @git commit --quiet --message second 2>&1 | Out-Null

        # $PROFILE points at the clone, so the reload never touches a real profile.
        $script = @"
`$PROFILE = [pscustomobject]@{ CurrentUserAllHosts = '$(Join-Path $clone 'profile.ps1')' }
Update-Profile -SkipCompletions *> `$null
Test-Added
"@
        (Invoke-ProfileSession -Path $clone -Script $script).Output | Should -Be 'added'
    }
}

Describe 'cd' {
    It 'goes home without a path, and back with -' {
        $session = Invoke-ProfileSession -Path $install -Script @"
Set-Location -LiteralPath '$TestDrive'
cd | Out-Null
(Get-Location).Path -eq `$HOME
if (`$PSVersionTable.PSVersion.Major -ge 7) { cd - | Out-Null; (Get-Location).Path -ne `$HOME } else { 'True' }
"@
        $session.Output | Should -Be 'True', 'True'
    }
}

Describe 'Dependencies' {
    BeforeAll {
        $withMissing = Join-Path $TestDrive 'missing'
        New-TestInstall -Path $withMissing -ConfigJson @'
{ "version": "9.0.0.0", "settings": { "StrictModeVersion": "Latest" },
  "Modules": [ { "Name": "PSProfileTestMissing", "OS": "All" }, { "Name": "WrongOs", "OS": "None" } ],
  "Packages": [ { "Name": "psprofile-test", "Id": "psprofile-test", "Source": "nosuchmanager" } ] }
'@
    }

    It 'installs nothing while the profile loads' {
        $session = Invoke-ProfileSession -Path $withMissing -Before 'function Install-Module { throw "installed" }' `
            -Script '[bool](Get-Module -Name PowerShellGet)'
        $session.LoadErrors | Should -BeNullOrEmpty
        $session.Output | Should -Be 'False'
    }

    It 'lists only the entries that apply here' {
        $session = Invoke-ProfileSession -Path $withMissing -Script (
            'Get-ProfileDependency | ForEach-Object { "$($_.Type) $($_.Name) $($_.Installed)" }')
        $session.Output | Should -Be 'Module PSProfileTestMissing False'
    }

    It 'installs nothing with -WhatIf' {
        $session = Invoke-ProfileSession -Path $withMissing -Script 'Install-ProfileDependency -WhatIf'
        $session.Output | Should -BeNullOrEmpty
    }

    It 'Test-ProfileHealth reports the missing module' {
        $session = Invoke-ProfileSession -Path $withMissing -Script (
            'Test-ProfileHealth | ForEach-Object { "$($_.Check)|$($_.Status)|$($_.Fix)" }')
        $session.Output | Should -Contain 'Config|OK|'
        $session.Output | Should -Contain 'Config version|OK|'
        $session.Output | Should -Contain 'Module PSProfileTestMissing|Warning|Install-ProfileDependency'
        @($session.Output -match '^Load time\|').Count | Should -Be 1
    }
}

Describe 'Sample defaults' {
    It 'finds built-in commands and drives' {
        $session = Invoke-ProfileSession -Path $install -Script (
            '[bool](Get-Command -Name Expand-Archive -ErrorAction Ignore); (Get-PSDrive -Name Env).Name')
        $session.Output | Should -Be 'True', 'Env'
    }
}

Describe 'Idle import' {
    BeforeAll {
        $idle = Join-Path $TestDrive 'idle'
        New-TestInstall -Path $idle -ConfigJson @'
{ "version": "9.0.0.0", "Modules": [ { "Name": "Microsoft.WinGet.CommandNotFound", "OS": "All" } ] }
'@
        $moduleRoot = Join-Path $TestDrive 'modules'
        $moduleFolder = Join-Path $moduleRoot 'Microsoft.WinGet.CommandNotFound'
        $null = New-Item -ItemType Directory -Path $moduleFolder -Force
        Set-Content -Path (Join-Path $moduleFolder 'Microsoft.WinGet.CommandNotFound.psm1') -Value ''
        $before = '$env:PSModulePath = ''{0}'' + [System.IO.Path]::PathSeparator + $env:PSModulePath' -f $moduleRoot
        $countScript = @'
@(Get-Module -Name Microsoft.WinGet.CommandNotFound).Count
$null = New-Event -SourceIdentifier PowerShell.OnIdle
Start-Sleep -Milliseconds 300
@(Get-Module -Name Microsoft.WinGet.CommandNotFound).Count
'@
    }

    It 'loads the WinGet suggestions after the profile in an interactive session' {
        $folder = [System.IO.Path]::Combine($idle, 'assets', 'private', $osFolder)
        $testFile = Join-Path $folder 'Test-InteractiveShell.ps1'
        $original = Get-Content -Path $testFile -Raw
        Set-Content -Path $testFile -Value 'function Test-InteractiveShell { $true }'
        $session = Invoke-ProfileSession -Path $idle -Before $before -Script $countScript
        Set-Content -Path $testFile -Value $original
        $session.LoadErrors | Should -BeNullOrEmpty
        $session.Output | Should -Be '0', '1'
    }

    It 'skips the WinGet suggestions in a non-interactive session' {
        $session = Invoke-ProfileSession -Path $idle -Before $before -Script $countScript
        $session.Output | Should -Be '0', '0'
    }
}

Describe 'First-use loading' {
    BeforeAll {
        $lazy = Join-Path $TestDrive 'lazy'
        New-TestInstall -Path $lazy
        $folder = [System.IO.Path]::Combine($lazy, 'assets', 'private', $osFolder)
        Set-Content -Path (Join-Path $folder 'Test-InteractiveShell.ps1') -Value 'function Test-InteractiveShell { $true }'
        $publicFolder = [System.IO.Path]::Combine($lazy, 'assets', 'public', $osFolder)
        Set-Content -Path (Join-Path $publicFolder 'Get-LazyTest.ps1') -Value @'
function Get-LazyTest {
    <# .SYNOPSIS
        Tests loading. #>
    [CmdletBinding(SupportsShouldProcess)]
    param([Parameter(ValueFromPipeline)][string]$Text, [int[]]$Number, [switch]$Flag)
    process { "$Text|$($Number -join ',')|$Flag|$WhatIfPreference|$($MyInvocation.MyCommand.Name)" }
}
'@
        Set-Content -Path (Join-Path $publicFolder 'Get-WrongName.ps1') -Value 'function Get-OtherName { }'
    }

    It 'passes arguments on the first call: <Call>' -ForEach @(
        @{ Call = "Get-LazyTest 'a b' 1, 2 -Flag"; Expected = 'a b|1,2|True|False|Get-LazyTest' }
        @{ Call = "Get-LazyTest -Number 3 -Text x -WhatIf"; Expected = 'x|3|False|True|Get-LazyTest' }
        @{ Call = 'Get-LazyTest -Flag:$false -Text:y'; Expected = 'y||False|False|Get-LazyTest' }
        @{ Call = 'Get-LazyTest z -WhatIf:$false -Flag'; Expected = 'z||True|False|Get-LazyTest' }
        @{ Call = "Get-LazyTest '-Flag' 5"; Expected = '-Flag|5|False|False|Get-LazyTest' }
        @{ Call = "'p', 'q' | Get-LazyTest -Number 4"; Expected = 'p|4|False|False|Get-LazyTest', 'q|4|False|False|Get-LazyTest' }
    ) {
        $session = Invoke-ProfileSession -Path $lazy -Script $Call
        $session.LoadErrors | Should -BeNullOrEmpty
        $session.Output | Should -Be $Expected
    }

    It 'replaces the placeholder after the first call' {
        $session = Invoke-ProfileSession -Path $lazy -Script @'
(Get-Command -Name Get-LazyTest).Parameters.ContainsKey('Flag')
$null = Get-LazyTest
(Get-Command -Name Get-LazyTest).Parameters.ContainsKey('Flag')
'@
        $session.Output | Should -Be 'False', 'True'
    }

    It 'loads the rest while the prompt is idle, and keeps a function the user replaced' {
        $session = Invoke-ProfileSession -Path $lazy -Script @'
function Get-Time { 'mine' }
for ($i = 0; $i -lt 60; $i++) { $null = New-Event -SourceIdentifier PowerShell.OnIdle }
for ($i = 0; $i -lt 50 -and $PSProfileWaiting.Names.Count -gt 0; $i++) { Start-Sleep -Milliseconds 100 }
$PSProfileWaiting.Names.Count
(Get-ChildItem -Path function: | Where-Object { "$($_.ScriptBlock)" -eq $PSProfileWaiting.Placeholder }).Name
Get-Time
'@
        # The file with the wrong function name keeps its placeholder, so calling it shows the problem.
        $session.Output | Should -Be '0', 'Get-WrongName', 'mine'
    }

    It 'puts the placeholders back when the profile reloads' {
        $session = Invoke-ProfileSession -Path $lazy -Script @'
$null = Get-LazyTest
Import-GlobalScript -Path (Join-Path $PSProfileRoot 'profile.ps1') 6>$null 3>$null
(Get-Command -Name Get-LazyTest).Parameters.ContainsKey('Flag')
Get-LazyTest again
'@
        $session.Output | Should -Be 'False', 'again||False|False|Get-LazyTest'
    }

    It 'says when a file does not define its function' {
        $session = Invoke-ProfileSession -Path $lazy -Script 'try { Get-WrongName } catch { "$_" }'
        $session.Output | Should -BeLike "*Get-WrongName.ps1 doesn't define a function named Get-WrongName."
    }

    It 'loads everything at once in a non-interactive session' {
        $session = Invoke-ProfileSession -Path $install -Script '(Get-Command Get-RandomString).Parameters.ContainsKey("Length")'
        $session.Output | Should -Be 'True'
    }

    It 'only waits with files that just define a function' {
        $profileText = Get-Content -Path (Join-Path $repoRoot 'profile.ps1') -Raw
        $loadNow = [regex]::Matches([regex]::Match($profileText, '(?m)^\$loadNow = (.*)$').Value, "'([^']+)'") |
            ForEach-Object { $_.Groups[1].Value }
        $files = Get-ChildItem -Path ([System.IO.Path]::Combine($repoRoot, 'assets', 'public')) -Recurse -Filter '*.ps1' |
            Where-Object { $_.BaseName -notin $loadNow }
        $other = foreach ($file in $files) {
            $tokens = $null
            $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$tokens, [ref]$errors)
            $functions = @($ast.EndBlock.Statements | Where-Object {
                    $_ -is [System.Management.Automation.Language.FunctionDefinitionAst] })
            $code = @($ast.EndBlock.Statements | Where-Object { $_ -notin $functions -and "$_" -notmatch 'alias:' })
            if ($functions.Count -ne 1 -or $functions[0].Name -ne $file.BaseName -or $code.Count -gt 0) { $file.FullName }
        }
        $other | Should -BeNullOrEmpty
    }
}
