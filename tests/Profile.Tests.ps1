BeforeAll {
    . (Join-Path $PSScriptRoot 'TestHelper.ps1')
    $install = Join-Path $TestDrive 'install'
    New-TestInstall -Path $install
}

Describe 'Loading the profile' {
    It 'loads under strict mode without errors' {
        $session = Invoke-ProfileSession -Path $install -Script '$PSProfileVersion'
        $session.LoadErrors | Should -BeNullOrEmpty
        $session.Output | Should -Match '^\d+\.\d+\.\d+\.\d+$'
    }

    It 'defines every public function' {
        $publicFolder = [System.IO.Path]::Combine($install, 'assets', 'public', $osFolder)
        $names = foreach ($file in Get-ChildItem -Path $publicFolder -Filter '*.ps1') {
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$null)
            foreach ($statement in $ast.EndBlock.Statements) {
                if ($statement -is [System.Management.Automation.Language.FunctionDefinitionAst]) { $statement.Name }
            }
        }
        $list = "'" + ($names -join "', '") + "'"
        # Some shortcuts give way to a native tool of the same name.
        $session = Invoke-ProfileSession -Path $install -Script (
            "$list | Where-Object { -not (Test-Path -Path function:`$_) } |
                Where-Object { -not (Get-Command -Name `$_ -CommandType Application -ErrorAction Ignore) }")
        $session.Output | Should -BeNullOrEmpty
    }
}
