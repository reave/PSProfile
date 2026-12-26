# Changelog

All notable changes to PSProfile are listed here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/). The version of the profile is the
`version` in `assets/config/sample-config.json`, written as Major.Minor.Build.Revision so it
casts to `[version]` in PowerShell.

## 2.0.2.0 - 2026-12-25

### Changed

- In an interactive shell, each function in `assets/public` loads the first time you use it, and the
  rest load while the prompt is idle. The prompt appears sooner.

## 2.0.1.0 - 2026-12-25

### Changed

- `Microsoft.WinGet.CommandNotFound` loads once the prompt is idle, so the prompt appears sooner.

## 2.0.0.0 - 2026-12-25

Loading the profile no longer installs anything. After you update, run
`Install-ProfileDependency` if a module or package from your `config.json` is missing.

### Added

- `Install-ProfileDependency`, which installs the modules and packages listed in `config.json`.
  `setup.ps1` runs it; use `-SkipDependency` to leave it out.
- `Test-ProfileHealth`, which checks the profile link, config, modules, packages, key handlers and
  load time, and shows how to fix each problem.
- `Update-DynamicDNS`, for any provider that supports the dyndns2 protocol.
- `$PSProfileLoadTime`, which holds how long the profile took to load.
- Pester tests, and CI on Windows, macOS and Linux.

### Changed

- Modules load on demand once the profile has loaded: `ModuleAutoLoadingPreference` is now `All`.
- `FilterSecretsFromHistory` recognizes token formats, bearer tokens and names such as `API_KEY`, and
  keeps those lines available in the current session.
- `head`, `tail`, `pgrep`, `pkill` and `unzip` are only defined where there's no native tool.
- `cd` without a path goes to your home folder.
- Every key in `config.json` is optional.

### Removed

- `Update-GoogleDNS`. Use `Update-DynamicDNS`.
- The `*-PSDrive:PSProvider` default, which hid drives such as `Env:`.
- `Microsoft.PowerShell.LocalAccounts` from the sample modules. It loads on demand.

### Fixed

- The custom PSReadLine keys stay bound after the profile loads, and work at the end of a line.
- `Update-Profile` and `Update-Completion` keep what they reload in the session.
- `ConvertTo-Base64`, `Test-IsFileBinary`, `Find-StringInFile` and `Get-EncodedFile` work on
  PowerShell 7.
- `Get-NetStat` returns each connection's process ID.
- `Get-RandomString` returns letters as well as digits.
- `Get-Weather` uses HTTPS and finds your location again.

## 1.0.0.0 - 2026-11-24

The first release.

### Added

- One `profile.ps1` for Windows PowerShell 5.1 and PowerShell 7 on Windows, macOS and Linux,
  driven by `assets/config/config.json`.
- `setup.ps1`, which installs the profile, creates `config.json` from `sample-config.json` and
  links `$PROFILE` to the install.
- Config-driven modules, packages, aliases, PSReadLine settings and native completions.
- A library of helper functions, split by the operating systems each one supports.
- `Update-Profile`, which pulls the latest version and reloads the profile.
- `Update-ProfileConfig`, which adds new settings from `sample-config.json` to `config.json` and
  keeps your own settings. `Update-Profile` runs it after each update.
- `$PSProfileVersion`, and a startup warning when `config.json` was made from an older sample.
