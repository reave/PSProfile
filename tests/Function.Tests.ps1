BeforeAll {
    . (Join-Path $PSScriptRoot 'TestHelper.ps1')
    Set-StrictMode -Version Latest
    $public = [System.IO.Path]::Combine($repoRoot, 'assets', 'public', $osFolder)
    foreach ($name in 'ConvertTo-Base64', 'Test-IsFileBinary', 'Find-StringInFile', 'Get-RandomString',
        'Get-Weather', 'Update-DynamicDNS') { . (Join-Path $public "$name.ps1") }
    $textFile = Join-Path $TestDrive 'text.txt'
    [System.IO.File]::WriteAllText($textFile, 'hello')
    $binaryFile = Join-Path $TestDrive 'binary.bin'
    [System.IO.File]::WriteAllBytes($binaryFile, [byte[]](1, 0, 2, 0))
}

Describe 'Reading bytes' {
    It 'ConvertTo-Base64 encodes a file' {
        ConvertTo-Base64 -Path $textFile | Should -Be 'aGVsbG8='
    }

    It 'Test-IsFileBinary tells text from binary' {
        Test-IsFileBinary -FilePath $textFile | Should -BeFalse
        Test-IsFileBinary -FilePath $binaryFile | Should -BeTrue
    }

    It 'Test-IsFileBinary handles <Name>' -ForEach @(
        @{ Name = 'an empty file'; Bytes = @() }
        @{ Name = 'a one-byte file'; Bytes = @(65) }
        @{ Name = 'UTF-32 BE'; Bytes = @(0, 0, 0xFE, 0xFF, 0, 0, 0, 65) }
    ) {
        $file = Join-Path $TestDrive 'sample.bin'
        [System.IO.File]::WriteAllBytes($file, [byte[]]$Bytes)
        Test-IsFileBinary -FilePath $file | Should -BeFalse
    }

    It 'Find-StringInFile finds a string' {
        $found = Find-StringInFile -Search 'hello' -Path $textFile
        $found.LineNumber | Should -Be 1
        $found.IsBinary | Should -BeFalse
    }

    It 'Get-EncodedFile writes base64 text' {
        . ([System.IO.Path]::Combine($repoRoot, 'assets', 'public', 'windows', 'Get-EncodedFile.ps1'))
        $encoded = [System.IO.Path]::Combine($TestDrive, 'encoded', 'out.txt')
        Get-EncodedFile -inputFile $textFile -outFile $encoded
        (Get-Content -Path $encoded -Raw).Trim() | Should -Be 'aGVsbG8='
    }
}

Describe 'Get-RandomString' {
    It 'returns letters and digits' {
        $value = Get-RandomString -Length 500
        $value | Should -Match '^[A-Za-z0-9]{500}$'
        $value | Should -Match '[A-Za-z]'
        $value | Should -Match '[0-9]'
    }
}

Describe 'head and tail' {
    BeforeAll {
        # Load only the function, because the files skip it where there's a native tool.
        foreach ($name in 'head', 'tail') {
            $file = Join-Path $public "$name.ps1"
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($file, [ref]$null, [ref]$null)
            $definition = $ast.Find({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)
            . ([scriptblock]::Create($definition.Extent.Text.Replace("function $name", "function Test-$name")))
        }
        $numbers = Join-Path $TestDrive 'numbers.txt'
        Set-Content -Path $numbers -Value (1..20)
    }

    It 'head reads a file and the pipeline' {
        Test-head $numbers -n 2 | Should -Be '1', '2'
        1..20 | Test-head -n 3 | Should -Be 1, 2, 3
    }

    It 'tail reads a file and the pipeline' {
        Test-tail $numbers -n 2 | Should -Be '19', '20'
        1..20 | Test-tail -n 3 | Should -Be 18, 19, 20
    }
}

Describe 'Get-NetStat' {
    It 'returns the process ID of each connection' {
        . ([System.IO.Path]::Combine($repoRoot, 'assets', 'public', 'windows', 'Get-Netstat.ps1'))
        function netstat {
            'Active Connections', '', 'header', '', '  TCP    0.0.0.0:135   0.0.0.0:0   LISTENING   999999'
        }
        (Get-NetStat).ProcessId | Should -Be 999999
    }
}

Describe 'Get-Weather' {
    BeforeAll {
        Mock Invoke-RestMethod { [pscustomobject]@{ loc = '40.71,-74.00' } }
        Mock Invoke-WebRequest {
            [pscustomobject]@{ Content = @'
<current><city name="New York"><coord lon="-74" lat="40.7"/><country>US</country><sun rise="a" set="b"/></city>
<temperature value="50" min="45" max="55"/><humidity value="40" unit="%"/><pressure value="1000" unit="hPa"/>
<wind><speed value="5" name="Breeze"/><direction value="90" name="East"/></wind><clouds name="clear"/>
<precipitation mode="no"/><weather value="clear sky"/></current>
'@
            }
        }
    }

    It 'uses HTTPS and your location when no place is given' {
        $weather = Get-Weather -APIKey 'key'
        $weather.City | Should -Be 'New York'
        $weather.NowTemperature | Should -Be '50*F'
        Should -Invoke Invoke-WebRequest -ParameterFilter {
            "$Uri" -like 'https://*' -and "$Uri" -like '*lat=40.71&lon=-74.00*'
        }
    }

    It 'writes an error without an API key' {
        Get-Weather -City 'Boston' -ErrorVariable problem -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
        "$problem" | Should -Match 'API key'
    }
}

Describe 'Update-DynamicDNS' {
    BeforeAll {
        $password = New-Object -TypeName System.Security.SecureString
        'pw'.ToCharArray() | ForEach-Object { $password.AppendChar($_) }
        $record = @{
            Server = 'dns.example.com'
            HostName = 'home.example.com'
            IPAddress = '203.0.113.7'
            Credential = New-Object -TypeName System.Management.Automation.PSCredential -ArgumentList 'me', $password
        }
    }

    It 'sends the update over HTTPS and returns the answer' {
        Mock Invoke-WebRequest { [pscustomobject]@{ Content = "good 203.0.113.7`n" } }
        (Update-DynamicDNS @record).Changed | Should -BeTrue
        Should -Invoke Invoke-WebRequest -ParameterFilter {
            "$Uri" -eq 'https://dns.example.com/nic/update?hostname=home.example.com&myip=203.0.113.7' -and
            $Headers.Authorization -eq 'Basic bWU6cHc='
        }
    }

    It 'writes an error when the provider refuses' {
        Mock Invoke-WebRequest { [pscustomobject]@{ Content = 'badauth' } }
        Update-DynamicDNS @record -ErrorVariable problem -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
        "$problem" | Should -Match 'badauth'
    }

    It 'sends nothing with -WhatIf' {
        Mock Invoke-WebRequest { }
        Update-DynamicDNS @record -WhatIf
        Should -Invoke Invoke-WebRequest -Times 0
    }
}

Describe 'Test-SensitiveLine' {
    BeforeAll {
        . ([System.IO.Path]::Combine($repoRoot, 'assets', 'private', $osFolder, 'Test-SensitiveLine.ps1'))
    }

    # Built from pieces, so that secret scanners don't take the samples for real tokens.
    It 'flags <Line>' -ForEach @(
        @{ Line = '$env:API_KEY = "x"' }
        @{ Line = "gh auth login --with-token $('ghp' + '_' + 'a' * 20)" }
        @{ Line = '$h = @{ Authorization = "Bearer abcdefgh" }' }
        @{ Line = "aws configure set x $('AKIA' + 'B' * 16)" }
        @{ Line = 'git clone https://me:hunter2@example.com/repo' }
        @{ Line = 'Connect-Thing -Password hunter2' }
        @{ Line = 'mysql --password=hunter2' }
        @{ Line = 'curl -u me:hunter2 https://example.com' }
        @{ Line = 'net user joe hunter2' }
        @{ Line = 'ConvertTo-SecureString "x" -AsPlainText -Force' }
        @{ Line = '{"client_secret": "x"}' }
    ) {
        Test-SensitiveLine -Line $Line | Should -BeTrue
    }

    It 'allows <Line>' -ForEach @(
        @{ Line = '' }
        @{ Line = 'Get-Command *-Secret*' }
        @{ Line = '$tokens = $null' }
        @{ Line = '$password = Read-Host -AsSecureString' }
        @{ Line = 'Connect-Thing -Credential $cred' }
        @{ Line = 'Connect-Thing -Credential (Get-Credential)' }
        @{ Line = 'git commit -m "Explain the token cache"' }
        @{ Line = 'curl https://example.com:8080/a' }
        @{ Line = 'Get-Process | Sort-Object CPU' }
    ) {
        Test-SensitiveLine -Line $Line | Should -BeFalse
    }
}

Describe 'Install-ProfileDependency' {
    BeforeAll {
        . (Join-Path $public 'Install-ProfileDependency.ps1')
        function Get-ProfileDependency { $testDependency }
        function winget { $global:LASTEXITCODE = $testExitCode }
        $testDependency = [pscustomobject]@{
            Type = 'Package'; Name = 'psprofile-test'; Id = 'Test.Id'; Source = 'winget'; Installed = $false
        }
        $testExitCode = 0
    }

    It 'returns <Status> when the package manager exits with <Code>' -ForEach @(
        @{ Code = 0; Status = 'Installed'; Detail = '' }
        @{ Code = 1; Status = 'Failed'; Detail = 'winget exited with code 1' }
        @{
            Code = -1978335135
            Status = 'Present'
            Detail = "Installed, but the psprofile-test command isn't on the path"
        }
    ) {
        $testExitCode = $Code
        $result = @(Install-ProfileDependency -ErrorAction SilentlyContinue)
        $result.Count | Should -Be 1
        $result[0].Status | Should -Be $Status
        $result[0].Detail | Should -Be $Detail
    }

    It 'leaves an installed package alone' {
        $testDependency = $testDependency.PSObject.Copy()
        $testDependency.Installed = $true
        (Install-ProfileDependency).Status | Should -Be 'Present'
    }
}
