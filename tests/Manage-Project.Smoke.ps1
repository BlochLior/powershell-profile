# Run with -NoProfile -File so the tool fixtures and test environment are isolated.
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$projectScript = Join-Path $PSScriptRoot '..\scripts\Manage-Project.ps1'

function Test-ProjectResult {
    param (
        [string]$Name,
        [hashtable]$Options = @{},
        [string]$ExpectedOutput,
        [string]$ExpectedError,
        [string[]]$ExpectedCalls = @()
    )

    Clear-Content -LiteralPath $env:PROJECT_SMOKE_LOG
    $originalLocation = (Get-Location).Path
    $originalBrowser = $env:BROWSER
    $originalCI = $env:CI
    $failure = $null

    try {
        $output = & $projectScript @Options
    } catch {
        $failure = $_.Exception.Message
    }

    if ($ExpectedError) {
        if ($failure -notlike $ExpectedError) { throw "${Name}: unexpected failure '$failure'." }
    } elseif ($failure) {
        throw "${Name}: $failure"
    }
    if ($ExpectedOutput -and ($output -join "`n") -notlike $ExpectedOutput) {
        throw "${Name}: expected output matching '$ExpectedOutput'."
    }
    $calls = @(Get-Content -LiteralPath $env:PROJECT_SMOKE_LOG)
    if (($calls -join "`n") -cne ($ExpectedCalls -join "`n")) {
        throw "${Name}: unexpected calls [$($calls -join '; ')]."
    }
    if ((Get-Location).Path -cne $originalLocation -or $env:BROWSER -cne $originalBrowser -or $env:CI -cne $originalCI) {
        throw "${Name}: caller location or environment changed."
    }
    Write-Output "PASS $Name"
}

function Start-BrowserFixture {
    param([string]$FilePath)
    Add-Content -LiteralPath $env:PROJECT_SMOKE_LOG -Value "browser $FilePath"
}

$tempRoot = (Get-Item -LiteralPath ([IO.Path]::GetTempPath())).FullName.TrimEnd('\')
$fixtureName = 'profile-project-smoke-' + [guid]::NewGuid()
$fixture = [IO.Directory]::CreateDirectory((Join-Path $tempRoot $fixtureName))
try {
    $root = Join-Path $fixture.FullName 'project [fixture]'
    [IO.Directory]::CreateDirectory($root) | Out-Null
    $env:PROJECT_SMOKE_CLIENT = Join-Path $root 'client'
    $env:PROJECT_SMOKE_LOG = Join-Path $fixture.FullName 'calls.txt'
    [IO.File]::WriteAllText($env:PROJECT_SMOKE_LOG, '')

    $fnmFixture = Join-Path $fixture.FullName 'fnm.cmd'
    $npmFixture = Join-Path $fixture.FullName 'npm.cmd'
    Set-Content -LiteralPath $fnmFixture -Encoding ascii -Value @'
@echo off
if /i not "%CD%"=="%PROJECT_SMOKE_CLIENT%" exit /b 88
>>"%PROJECT_SMOKE_LOG%" echo fnm %* "%FNM_VERSION_FILE_STRATEGY%" "%FNM_RESOLVE_ENGINES%"
exit /b %PROJECT_SMOKE_FNM_EXIT%
'@
    Set-Content -LiteralPath $npmFixture -Encoding ascii -Value @'
@echo off
if /i not "%CD%"=="%PROJECT_SMOKE_CLIENT%" exit /b 88
>>"%PROJECT_SMOKE_LOG%" echo npm %* "%BROWSER%" "%CI%"
exit /b %PROJECT_SMOKE_NPM_EXIT%
'@
    Set-Alias -Name fnm -Value $fnmFixture
    Set-Alias -Name npm -Value $npmFixture
    Set-Alias -Name Start-Process -Value Start-BrowserFixture

    $env:PROJECT_SMOKE_FNM_EXIT = '0'
    $env:PROJECT_SMOKE_NPM_EXIT = '0'
    $env:FNM_MULTISHELL_PATH = $null
    $env:BROWSER = 'caller-browser'
    $env:CI = 'caller-ci'

    Test-ProjectResult 'Help without arguments' -ExpectedOutput '*Manage-Project runs*'
    Test-ProjectResult 'Client action requires a root' -Options @{ Command = 'runclient' } -ExpectedError '*Specify -ProjectRoot*'
    Test-ProjectResult 'Missing project root' -Options @{ Command = 'runclient'; ProjectRoot = (Join-Path $fixture.FullName 'absent-root') } -ExpectedError '*absent-root*'

    $runClient = @{ Command = 'runclient'; ProjectRoot = $root }
    $testClient = @{ Command = 'testclient'; ProjectRoot = $root }
    $withBrowser = @{ Command = 'runclient'; ProjectRoot = $root; OpenBrowser = $true }
    Test-ProjectResult 'Missing client directory' -Options $runClient -ExpectedError '*Client directory not found*'
    [IO.Directory]::CreateDirectory($env:PROJECT_SMOKE_CLIENT) | Out-Null
    $env:FNM_MULTISHELL_PATH = Join-Path $fixture.FullName 'fnm-session'
    Test-ProjectResult 'Missing client manifest stops before fnm or browser' -Options $withBrowser -ExpectedError '*package.json not found*'
    $env:FNM_MULTISHELL_PATH = $null
    [IO.File]::WriteAllText((Join-Path $env:PROJECT_SMOKE_CLIENT 'package.json'), '{}')

    foreach ($action in 'runserver', 'testserver', 'migrate') {
        Test-ProjectResult "$action is a server template" -Options @{ Command = $action } -ExpectedOutput '*server template*'
    }
    Test-ProjectResult 'Browser switch is only accepted for runclient' -Options @{ Command = 'testclient'; ProjectRoot = $root; OpenBrowser = $true } -ExpectedError '*only available with runclient*'
    Test-ProjectResult 'Start client with no browser or fnm' -Options $runClient -ExpectedCalls 'npm start "none" "caller-ci"'
    Test-ProjectResult 'Explicit browser opt-in' -Options $withBrowser -ExpectedCalls 'browser http://localhost:3000', 'npm start "none" "caller-ci"'
    Test-ProjectResult 'Client tests enable CI' -Options $testClient -ExpectedCalls 'npm test "caller-browser" "true"'

    $env:BROWSER = $null
    $env:CI = $null
    $env:FNM_MULTISHELL_PATH = Join-Path $fixture.FullName 'fnm-session'
    $env:FNM_VERSION_FILE_STRATEGY = 'local'
    $env:FNM_RESOLVE_ENGINES = 'true'
    Test-ProjectResult 'fnm preserves active Node when package.json has no engines' -Options $runClient `
        -ExpectedCalls 'fnm use --silent-if-unchanged "local" "true"', 'npm start "none" ""'

    [IO.File]::WriteAllText((Join-Path $root '.node-version'), '22')
    $env:FNM_VERSION_FILE_STRATEGY = 'recursive'
    Test-ProjectResult 'fnm can resolve a parent version declaration' -Options $testClient `
        -ExpectedCalls 'fnm use --silent-if-unchanged "recursive" "true"', 'npm test "" "true"'
    $env:FNM_RESOLVE_ENGINES = 'false'
    Test-ProjectResult 'fnm checks parent version files with engines disabled' -Options $testClient `
        -ExpectedCalls 'fnm use --silent-if-unchanged "recursive" "false"', 'npm test "" "true"'

    $env:PROJECT_SMOKE_FNM_EXIT = '23'
    Test-ProjectResult 'Node selection failure stops before npm or browser' -Options $withBrowser `
        -ExpectedError '*fnm could not select*(exit code 23)*' -ExpectedCalls 'fnm use --silent-if-unchanged "recursive" "false"'

    $env:FNM_MULTISHELL_PATH = $null
    $env:PROJECT_SMOKE_NPM_EXIT = '17'
    Test-ProjectResult 'npm failure restores caller state' -Options $testClient `
        -ExpectedError '*npm test failed (exit code 17)*' -ExpectedCalls 'npm test "" "true"'
} finally {
    if ($fixture.Parent.FullName -eq $tempRoot -and $fixture.Name -eq $fixtureName) {
        Remove-Item -LiteralPath $fixture.FullName -Recurse -Force
    }
}
