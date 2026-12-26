BeforeDiscovery {
    $root = Split-Path -Path $PSScriptRoot -Parent
    $scripts = foreach ($file in Get-ChildItem -Path $root -Recurse -Filter '*.ps1') {
        @{ Name = $file.FullName.Substring($root.Length + 1); FullName = $file.FullName }
    }

    # completions.ps1 differs by design: only Windows has WSL.
    $copies = foreach ($kind in 'public', 'private') {
        $kindRoot = [System.IO.Path]::Combine($root, 'assets', $kind)
        foreach ($os in 'macos', 'linux') {
            $osRoot = Join-Path $kindRoot $os
            foreach ($file in Get-ChildItem -Path $osRoot -Recurse -Filter '*.ps1') {
                $relative = $file.FullName.Substring($osRoot.Length + 1)
                if ($relative -eq 'completions.ps1' -or $relative -match '^completions[\\/]native') { continue }
                @{
                    Name = "$kind/$os/$relative"
                    FullName = $file.FullName
                    Windows = [System.IO.Path]::Combine($kindRoot, 'windows', $relative)
                }
            }
        }
    }
}

Describe 'Scripts' {
    It '<Name> has no syntax errors' -ForEach $scripts {
        $parseErrors = $null
        $null = [System.Management.Automation.Language.Parser]::ParseFile($FullName, [ref]$null, [ref]$parseErrors)
        $parseErrors | Should -BeNullOrEmpty
    }
}

Describe 'Cross-platform copies' {
    It '<Name> matches the windows copy' -ForEach $copies {
        $Windows | Should -Exist
        (Get-FileHash -LiteralPath $FullName).Hash | Should -Be (Get-FileHash -LiteralPath $Windows).Hash
    }

    It 'macOS and Linux have the same files' {
        $root = Split-Path -Path $PSScriptRoot -Parent
        foreach ($kind in 'public', 'private') {
            $names = foreach ($os in 'macos', 'linux') {
                $folder = [System.IO.Path]::Combine($root, 'assets', $kind, $os)
                , @((Get-ChildItem -Path $folder -Filter '*.ps1').Name | Sort-Object)
            }
            $names[0] | Should -Be $names[1]
        }
    }
}

Describe 'sample-config.json' {
    It 'has a four-part version with a CHANGELOG.md section' {
        $root = Split-Path -Path $PSScriptRoot -Parent
        $samplePath = [System.IO.Path]::Combine($root, 'assets', 'config', 'sample-config.json')
        $version = (Get-Content -Path $samplePath -Raw | ConvertFrom-Json).version
        $version | Should -Match '^\d+\.\d+\.\d+\.\d+$'
        Join-Path $root 'CHANGELOG.md' | Should -FileContentMatch "^## $([regex]::Escape($version)) - "
    }
}
