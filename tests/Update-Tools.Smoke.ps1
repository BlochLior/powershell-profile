# Run in a fresh PowerShell process. Every package manager lookup is replaced with a fixture.
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
Set-Alias -Name update-tools -Value (Join-Path $PSScriptRoot '..\scripts\Update-Tools.ps1')

function Get-Command {
    [CmdletBinding()]
    param([string]$Name)

    if ($fixtureExitCodes.ContainsKey($Name)) {
        Microsoft.PowerShell.Core\Get-Command "Invoke-$Name-Fixture" -CommandType Function
    }
}

function Invoke-Scoop-Fixture {
    $calls.Add('scoop ' + ($args -join ' '))
    if ($scoopWritesError) {
        Write-Error "Scoop $($args[0]) fixture recoverable error."
        $calls.Add('scoop ' + $args[0] + ' continued')
    }
    if ($args[0] -eq 'cleanup') {
        if ($scoopCleanupThrows) { throw 'Scoop cleanup fixture failed.' }
        & $env:ComSpec /d /c exit $scoopCleanupExitCode
    } else {
        if ($scoopMessage) { Write-Host $scoopMessage -ForegroundColor Yellow }
        & $env:ComSpec /d /c exit $fixtureExitCodes['scoop']
    }
}

function Invoke-WinGet-Fixture {
    $calls.Add('winget ' + ($args -join ' '))
    & $env:ComSpec /d /c exit $fixtureExitCodes['winget']
}

function Invoke-Choco-Fixture {
    $calls.Add('choco ' + ($args -join ' '))
    & $env:ComSpec /d /c exit $fixtureExitCodes['choco']
}

function Get-InstalledModule {
    [CmdletBinding()]
    param()

    $calls.Add('Get-InstalledModule')
    if ($moduleLookupFails) {
        Write-Error 'Module inventory fixture failed.'
        return
    }
    if (-not $noInstalledModules) {
        [pscustomobject]@{ Name = 'first' }
        [pscustomobject]@{ Name = 'second' }
    }
}

function Update-Module {
    [CmdletBinding()]
    param()

    foreach ($module in 'first', 'second') {
        $calls.Add("Update-Module $module")
        if ($module -eq 'first') {
            if ($moduleThrows) { throw 'Module update fixture terminated.' }
            if ($moduleFails) { Write-Error 'Module update fixture failed.' }
        }
    }
}

function Test-UpdateResult {
    param(
        [string]$Name,
        [hashtable]$FixtureExitCodes = @{},
        [string[]]$ExpectedCalls = @(),
        [string[]]$ExpectedMessages,
        [hashtable]$Options = @{},
        [int]$ExpectedExitCode = 0,
        [string]$ScoopMessage,
        [int]$ScoopCleanupExitCode = 0,
        [switch]$ScoopWritesError,
        [switch]$ScoopCleanupThrows,
        [switch]$NoInstalledModules,
        [switch]$ModuleLookupFails,
        [switch]$ModuleFails,
        [switch]$ModuleThrows
    )

    $calls = [System.Collections.Generic.List[string]]::new()
    $report = @(update-tools @Options 6>&1 2>&1) -join "`n"
    $actualExitCode = $LASTEXITCODE

    if ($actualExitCode -ne $ExpectedExitCode) {
        throw "${Name}: expected exit $ExpectedExitCode, got $actualExitCode. Output: $report"
    }
    if (($calls -join ' | ') -ne ($ExpectedCalls -join ' | ')) {
        throw "${Name}: unexpected calls: $($calls -join ' | ')"
    }
    foreach ($message in $ExpectedMessages) {
        if (-not $report.Contains($message)) {
            throw "${Name}: missing '$message'. Output: $report"
        }
    }
    Write-Output "PASS $Name"
}

$wingetCall = 'winget upgrade --all --accept-source-agreements --accept-package-agreements'
$chocoCall = 'choco upgrade all -y'
$cleanup = @{ CleanupScoop = $true }
$modules = @{ IncludePSModules = $true }

Test-UpdateResult 'No managers' -ExpectedMessages 'No supported package managers found.'

Test-UpdateResult 'Default updates without cleanup or modules' -FixtureExitCodes @{ scoop = 0; winget = 0; choco = 0 } `
    -ExpectedCalls @('scoop update *', $wingetCall, $chocoCall) `
    -ExpectedMessages @('Scoop: Completed.', 'WinGet: Completed.', 'Chocolatey: Completed.')

Test-UpdateResult 'Recoverable Scoop errors allow updates, cleanup and later managers' `
    -FixtureExitCodes @{ scoop = 0; winget = 0; choco = 0 } -Options $cleanup -ScoopWritesError `
    -ExpectedCalls @('scoop update *', 'scoop update continued', 'scoop cleanup *', 'scoop cleanup continued', $wingetCall, $chocoCall) `
    -ExpectedMessages @('Scoop update fixture recoverable error.', 'Scoop cleanup fixture recoverable error.', `
        'Scoop: Completed.', 'Scoop cleanup: Completed.', 'WinGet: Completed.', 'Chocolatey: Completed.')

Test-UpdateResult 'Opt-in cleanup after no Scoop app upgrades' -FixtureExitCodes @{ scoop = 0 } -Options $cleanup `
    -ScoopMessage 'Latest versions for all apps are installed!' -ExpectedCalls @('scoop update *', 'scoop cleanup *') `
    -ExpectedMessages @('Scoop: No app upgrades needed.', 'Scoop cleanup: Completed.')

Test-UpdateResult 'Scoop failure skips cleanup and WinGet still runs' -FixtureExitCodes @{ scoop = 23; winget = 0x8A15002B } `
    -Options $cleanup -ExpectedExitCode 1 -ExpectedCalls @('scoop update *', $wingetCall) `
    -ExpectedMessages @('Scoop: Failed (exit code 23).', 'Scoop cleanup: Skipped', 'WinGet: No applicable upgrades.')

foreach ($skip in 'Running process detected, skip updating.', "ERROR No manifest available for 'fixture'.") {
    Test-UpdateResult "Scoop skip: $skip" -FixtureExitCodes @{ scoop = 0; winget = 0 } -Options $cleanup `
        -ScoopMessage $skip -ExpectedExitCode 1 -ExpectedCalls @('scoop update *', $wingetCall) `
        -ExpectedMessages @($skip, 'Scoop: Incomplete.', 'Scoop cleanup: Skipped', 'WinGet: Completed.')
}

Test-UpdateResult 'Cleanup failure' -FixtureExitCodes @{ scoop = 0; winget = 0 } -Options $cleanup -ScoopCleanupExitCode 5 `
    -ExpectedExitCode 1 -ExpectedCalls @('scoop update *', 'scoop cleanup *', $wingetCall) `
    -ExpectedMessages @('Scoop cleanup: Failed (exit code 5).', 'WinGet: Completed.')

Test-UpdateResult 'Cleanup exception still allows later managers' `
    -FixtureExitCodes @{ scoop = 0; winget = 0; choco = 0 } -Options $cleanup -ScoopCleanupThrows `
    -ExpectedExitCode 1 -ExpectedCalls @('scoop update *', 'scoop cleanup *', $wingetCall, $chocoCall) `
    -ExpectedMessages @('Scoop cleanup: Failed. Scoop cleanup fixture failed.', 'WinGet: Completed.', 'Chocolatey: Completed.')

Test-UpdateResult 'Requested cleanup with Scoop unavailable' -Options $cleanup -ExpectedExitCode 1 `
    -ExpectedMessages 'Scoop cleanup: Scoop was not found.'

Test-UpdateResult 'WinGet no applicable upgrades' -FixtureExitCodes @{ winget = 0x8A15002B } -ExpectedCalls $wingetCall `
    -ExpectedMessages 'WinGet: No applicable upgrades.'

Test-UpdateResult 'WinGet failure' -FixtureExitCodes @{ winget = 0x8A15002C } -ExpectedCalls $wingetCall `
    -ExpectedExitCode 1 -ExpectedMessages 'WinGet: Failed (exit code -1978335188).'

$chocoCases = @(
    @{ Code = 2; Exit = 0; Message = 'No packages to upgrade.' }
    @{ Code = 1641; Exit = 0; Message = 'A reboot was initiated' }
    @{ Code = 3010; Exit = 0; Message = 'A reboot is required' }
    @{ Code = 350; Exit = 1; Message = 'A pending reboot prevented upgrades' }
    @{ Code = 1604; Exit = 1; Message = 'Upgrades stopped because a reboot is pending' }
    @{ Code = 1; Exit = 1; Message = 'Failed (exit code 1).' }
)
foreach ($case in $chocoCases) {
    Test-UpdateResult "Chocolatey exit $($case.Code)" -FixtureExitCodes @{ choco = $case.Code } `
        -ExpectedExitCode $case.Exit -ExpectedCalls $chocoCall -ExpectedMessages $case.Message
}

Test-UpdateResult 'Empty module inventory skips updates' -Options $modules -NoInstalledModules `
    -ExpectedCalls 'Get-InstalledModule' -ExpectedMessages 'PowerShell Modules: No PowerShellGet modules to update.'

Test-UpdateResult 'An empty module inventory preserves an earlier failure' -Options $modules -NoInstalledModules `
    -FixtureExitCodes @{ winget = 1 } -ExpectedExitCode 1 -ExpectedCalls @($wingetCall, 'Get-InstalledModule') `
    -ExpectedMessages @('WinGet: Failed (exit code 1).', 'PowerShell Modules: No PowerShellGet modules to update.')

Test-UpdateResult 'Module inventory failure skips updates and fails the run' -Options $modules -ModuleLookupFails `
    -ExpectedExitCode 1 -ExpectedCalls 'Get-InstalledModule' -ExpectedMessages 'PowerShell Modules: Failed. Module inventory fixture failed.'

$moduleCalls = @('Get-InstalledModule', 'Update-Module first', 'Update-Module second')
Test-UpdateResult 'Opt-in module updates' -Options $modules -ExpectedCalls $moduleCalls `
    -ExpectedMessages 'PowerShell Modules: Completed.'

Test-UpdateResult 'Recoverable module failure still attempts remaining modules' -Options $modules -ModuleFails -ExpectedExitCode 1 `
    -ExpectedCalls $moduleCalls `
    -ExpectedMessages 'PowerShell Modules: Failed. Module update fixture failed.'

Test-UpdateResult 'Terminating module failure' -Options $modules -ModuleThrows -ExpectedExitCode 1 `
    -ExpectedCalls @('Get-InstalledModule', 'Update-Module first') `
    -ExpectedMessages 'PowerShell Modules: Failed. Module update fixture terminated.'
