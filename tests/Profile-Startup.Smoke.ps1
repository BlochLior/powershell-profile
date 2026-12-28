# Run with -NoProfile -File, with console output redirected as in CI.
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
$repoRoot = Split-Path -Parent $PSScriptRoot
$repoProfile = Join-Path $repoRoot 'Microsoft.PowerShell_Profile.ps1'
$updater = Join-Path $repoRoot 'scripts\Update-Tools.ps1'

function Test-FnmStartup {
    param (
        [string]$Name,
        [string]$Hook = '',
        [int]$ExitCode = 0,
        [switch]$Missing,
        [switch]$Diagnostic,
        [switch]$UseAlias,
        [switch]$ExpectHook,
        [switch]$CheckNavigation
    )

    $env:PATH = if ($Missing) { $fixture.FullName } else { $toolsPath }
    $env:PROFILE_SMOKE_FNM_EXIT = [string]$ExitCode
    $env:PROFILE_SMOKE_FNM_DIAGNOSTIC = [string][bool]$Diagnostic
    $env:PROFILE_SMOKE_FNM_LOADED = $null
    Set-Content -LiteralPath $env:PROFILE_SMOKE_FNM_HOOK -Value $Hook -Encoding ascii
    if ($UseAlias) { Set-Alias -Name fnm -Value $fnmPath }

    $locations = [System.Collections.Generic.List[string]]::new()
    $nodeSelections = [System.Collections.Generic.List[string]]::new()
    function Set-Location {
        param([string]$Path)
        $locations.Add($Path)
    }
    function Invoke-FnmFixtureCd {
        param([string]$Path)
        Set-Location $Path
        $nodeSelections.Add($Path)
    }

    $output = @(. $repoProfile *>&1)
    if ($output.Count) { throw "${Name}: unexpected profile output [$($output -join '; ')]." }
    if ((Get-Command update-tools).Definition -ne $updater -or -not (Get-Command Set-PromptLayout)) {
        throw "${Name}: the profile did not finish loading."
    }
    if ([bool]$env:PROFILE_SMOKE_FNM_LOADED -ne [bool]$ExpectHook) {
        throw "${Name}: unexpected fnm hook state."
    }
    if ($ExpectHook -and (Get-Alias cd).Definition -ne 'Invoke-FnmFixtureCd') {
        throw "${Name}: the fnm cd alias was not installed."
    }
    if ($ErrorActionPreference -ne 'Stop' -or $PSNativeCommandUseErrorActionPreference -ne $true) {
        throw "${Name}: caller error preferences changed."
    }

    if ($CheckNavigation) {
        cdw
        cdu
        cd 'fnm-project'
        if (($locations -join '|') -ne '~\dev\work|~\dev\university|fnm-project' -or
            ($nodeSelections -join '|') -ne 'fnm-project') {
            throw "${Name}: locations [$($locations -join '; ')], Node selections [$($nodeSelections -join '; ')]."
        }
    }
    Write-Output "PASS $Name"
}

$tempRoot = (Get-Item -LiteralPath ([IO.Path]::GetTempPath())).FullName.TrimEnd('\')
$fixtureName = 'profile-startup-smoke-' + [guid]::NewGuid()
$fixture = [IO.Directory]::CreateDirectory((Join-Path $tempRoot $fixtureName))
try {
    $toolsPath = [IO.Directory]::CreateDirectory((Join-Path $fixture.FullName 'tools')).FullName
    $PROFILE = Join-Path $fixture.FullName 'profile.ps1'
    $env:PSModulePath = Join-Path $fixture.FullName 'modules'
    $env:PROFILE_SMOKE_FNM_HOOK = Join-Path $fixture.FullName 'fnm-hook.txt'
    $fnmPath = Join-Path $toolsPath 'fnm.cmd'
    Set-Content -LiteralPath $fnmPath -Encoding ascii -Value @'
@echo off
if not "%*"=="env --use-on-cd --shell powershell" exit /b 88
if "%PROFILE_SMOKE_FNM_DIAGNOSTIC%"=="True" echo fnm fixture diagnostic 1>&2
type "%PROFILE_SMOKE_FNM_HOOK%"
exit /b %PROFILE_SMOKE_FNM_EXIT%
'@

    $validHook = @'
$env:PROFILE_SMOKE_FNM_LOADED = 'yes'
Set-Alias -Name cd -Value Invoke-FnmFixtureCd -Option AllScope
'@
    Test-FnmStartup 'Profile loads quietly without fnm' -Missing
    Test-FnmStartup 'Nonzero fnm exit discards valid-looking stdout' -Hook $validHook -ExitCode 23
    Test-FnmStartup 'Failed fnm with stderr leaves startup quiet' -Hook $validHook -ExitCode 23 -Diagnostic
    Test-FnmStartup 'Blank fnm output leaves the profile usable' -Hook '  '
    Test-FnmStartup 'Invalid fnm script is rejected before executing' -Hook ($validHook + "`nif (")
    Test-FnmStartup 'A terminating hook error leaves the rest of startup usable' -Hook "throw 'fnm fixture error'"
    Test-FnmStartup 'Successful fnm hook runs, and only cd triggers Node selection' -Hook $validHook -ExpectHook -CheckNavigation
    Test-FnmStartup 'Successful aliased fnm stderr is kept separate from the hook' -Hook $validHook -Diagnostic -UseAlias -ExpectHook
} finally {
    if ($fixture.Parent.FullName -eq $tempRoot -and $fixture.Name -eq $fixtureName) {
        Remove-Item -LiteralPath $fixture.FullName -Recurse -Force
    }
}
