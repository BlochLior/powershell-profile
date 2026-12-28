# Fixtures always run in a fresh process, even when launched from a daily shell.
param([switch]$FixtureProcess)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false

if (-not $FixtureProcess) {
    $powerShellExe = (Get-Process -Id $PID).Path
    $originalEnvironment = @{}
    foreach ($name in 'PATH', 'PSModulePath', 'CONDA_DEFAULT_ENV', 'VIRTUAL_ENV') {
        $originalEnvironment[$name] = [Environment]::GetEnvironmentVariable($name, 'Process')
    }
    $originalLayout = Get-Variable -Name activeProfilePromptLayout -Scope Global -ErrorAction Ignore
    $originalLayoutExists = $null -ne $originalLayout
    $originalLayoutValue = if ($originalLayoutExists) { $originalLayout.Value }
    $originalModules = @(Get-Module)

    & $powerShellExe -NoLogo -NoProfile -NonInteractive -File $PSCommandPath -FixtureProcess
    $fixtureExitCode = $LASTEXITCODE

    foreach ($name in $originalEnvironment.Keys) {
        if ([Environment]::GetEnvironmentVariable($name, 'Process') -cne $originalEnvironment[$name]) {
            throw "The smoke test changed the caller's $name environment variable."
        }
    }
    $currentLayout = Get-Variable -Name activeProfilePromptLayout -Scope Global -ErrorAction Ignore
    if (($null -ne $currentLayout) -ne $originalLayoutExists -or
        ($originalLayoutExists -and $currentLayout.Value -cne $originalLayoutValue)) {
        throw "The smoke test changed the caller's prompt layout."
    }
    $currentModules = @(Get-Module)
    if ($currentModules.Count -ne $originalModules.Count) {
        throw "The smoke test changed the caller's loaded modules."
    }
    foreach ($module in $currentModules) {
        if ($originalModules -notcontains $module) {
            throw "The smoke test replaced a module in the caller's shell."
        }
    }
    Write-Output 'PASS Caller environment, prompt layout and loaded modules are unchanged'
    exit $fixtureExitCode
}

$repoProfile = Join-Path $PSScriptRoot '..\Microsoft.PowerShell_Profile.ps1'
$trialRoot = Join-Path ([IO.Path]::GetTempPath()) ('profile-prompt-' + [guid]::NewGuid())
$PROFILE = Join-Path $trialRoot 'profile.ps1'
$env:PATH = ''
$env:PSModulePath = Join-Path $trialRoot 'modules'
$env:CONDA_DEFAULT_ENV = 'uni'
$env:VIRTUAL_ENV = 'C:\dev\project\.venv'

function Get-Date {
    param([string]$Format)
    ([datetime]'2000-01-01T10:12:09').ToString($Format, [Globalization.CultureInfo]::InvariantCulture)
}

function Get-History {
    param([int]$Count)
    $start = [datetime]'2000-01-01T10:12:00'
    [pscustomobject]@{ StartExecutionTime = $start; EndExecutionTime = $start.AddSeconds(2) }
}

function Get-Location {
    [pscustomobject]@{ Path = "$HOME\dev\work\example-web-app\src\api" }
}

function Assert-Prompt {
    param(
        [string]$Name,
        [object[]]$Records,
        [string]$ExpectedText,
        [switch]$Failed
    )

    $inputValues = @($Records | Where-Object { $_ -is [string] })
    if ($inputValues.Count -ne 1) { throw "${Name}: expected one returned prompt string." }
    $color = if ($Failed) { 196 } else { 46 }
    if (-not $inputValues[0].Contains("$([char]27)[38;5;${color}m")) {
        throw "${Name}: returned arrow has the wrong status color."
    }

    $visible = ($Records -join '') -replace '\x1b\[[0-?]*[ -/]*[@-~]', ''
    $visible = $visible -replace '\r\n', "`n"
    if ($visible -cne $ExpectedText) { throw "${Name}: unexpected prompt [$visible]." }
    Write-Output "PASS $Name"
}

Remove-Variable ProfilePromptLayout -ErrorAction Ignore
. $repoProfile
function Get-PromptCursorColumn { 0 }

$bom = [IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $repoProfile).Path)
if ([BitConverter]::ToString($bom[0..2]) -ne 'EF-BB-BF') { throw 'The profile must have a UTF-8 BOM.' }

$ellipsis = [char]0x2026
$compactArrow = [char]0x203A
$defaultText = "`n$([char]0x256D)$([char]0x2500) [10:12:09] (uni) ~\dev\work\example-web-app\src\api $([char]0x23F3) $(2.0.ToString('F1'))s `n$([char]0x2570)$([char]0x2500) $([char]0x276F) "
$compactPath = "$ellipsis\work\example-web-app\src\api"
$compactTime = '[00:00]'
$compactText = "$compactTime (u) $compactPath $compactArrow "
Assert-Prompt 'Default two-line clock, path, duration and arrow' -Records @(prompt 6>&1) -ExpectedText $defaultText

$pathCases = [ordered]@{
    'C:\' = 'C:\'
    '~' = '~'
    '~\dev\work\example-web-app\src' = '~\dev\work\example-web-app\src'
    '~\dev\work\example-web-app\src\api' = $compactPath
    'HKCU:\Software\Microsoft\Windows\CurrentVersion' = "$ellipsis\Windows\CurrentVersion"
    'Microsoft.PowerShell.Core\FileSystem::\\server\share\team\project' = "$ellipsis\server\share\team\project"
    '~\dev\an-unusually-long-final-directory-name' = "$ellipsis\an-unusually-long-final-directory-name"
}
foreach ($case in $pathCases.GetEnumerator()) {
    $actual = Get-CompactPromptPath $case.Key
    if ($actual -cne $case.Value) { throw "Unexpected compact path for '$($case.Key)': '$actual'." }
}
Write-Output "PASS $($pathCases.Count) agreed path examples and UTF-8 BOM"

Set-PromptLayout OneLine
Assert-Prompt 'Compact session switch and Conda precedence' -Records @(prompt 6>&1) -ExpectedText $compactText
function Get-PromptCursorColumn { 4 }
Assert-Prompt 'Compact mid-row cursor starts exactly one new row' -Records @(prompt 6>&1) -ExpectedText "`n$compactText"
function Get-PromptCursorColumn { throw 'Fixture host cannot read cursor coordinates.' }
Assert-Prompt 'Compact unavailable cursor adds no line break' -Records @(prompt 6>&1) -ExpectedText $compactText
function Get-PromptCursorColumn { 0 }
Assert-Prompt 'Compact column-zero cursor adds no blank row' -Records @(prompt 6>&1) -ExpectedText $compactText
$nativeFailure = & {
    & $env:ComSpec /d /c exit 23
    prompt
} 6>&1
Assert-Prompt 'Compact native failure' -Records $nativeFailure -ExpectedText $compactText -Failed
$nativeSuccess = & {
    & $env:ComSpec /d /c exit 0
    prompt
} 6>&1
Assert-Prompt 'Compact native success' -Records $nativeSuccess -ExpectedText $compactText
$cmdletFailure = & {
    Write-Error 'Fixture command failed.' -ErrorAction SilentlyContinue
    prompt
} 6>&1
Assert-Prompt 'Compact PowerShell failure with a prior native success' -Records $cmdletFailure -ExpectedText $compactText -Failed

$env:CONDA_DEFAULT_ENV = 'D:\conda-envs\py311'
Assert-Prompt 'Conda prefix marker' -Records @(prompt 6>&1) -ExpectedText "$compactTime (p) $compactPath $compactArrow "
$env:CONDA_DEFAULT_ENV = $null
Assert-Prompt 'Dot-prefixed virtual environment marker' -Records @(prompt 6>&1) -ExpectedText "$compactTime (v) $compactPath $compactArrow "
$env:VIRTUAL_ENV = $null
Assert-Prompt 'No active environment' -Records @(prompt 6>&1) -ExpectedText "$compactTime $compactPath $compactArrow "

foreach ($gitMode in 'Ansi', 'Host', 'OutsideGit') {
    $fixtureGit = New-Module -Name posh-git -ArgumentList $gitMode -ScriptBlock {
        param($Mode)
        function Write-VcsStatus {
            if ($Mode -eq 'Ansi') { ' [feature]' }
            if ($Mode -eq 'Host') { Write-Host ' [feature]' -NoNewline }
        }
        Export-ModuleMember -Function Write-VcsStatus
    }
    try {
        Import-Module $fixtureGit
        $gitStatus = if ($gitMode -eq 'OutsideGit') { '' } else { ' [feature]' }
        Assert-Prompt "Compact Git mode $gitMode" -Records @(prompt 6>&1) -ExpectedText "$compactTime $compactPath$gitStatus $compactArrow "
    } finally {
        Remove-Module posh-git
    }
}

$env:CONDA_DEFAULT_ENV = 'uni'
Set-PromptLayout TwoLine
Assert-Prompt 'Session switch back to default' -Records @(prompt 6>&1) -ExpectedText $defaultText
$ProfilePromptLayout = 'oneline'
. $repoProfile
function Get-PromptCursorColumn { 0 }
Assert-Prompt 'Case-insensitive saved preference on reload' -Records @(prompt 6>&1) -ExpectedText $compactText
Set-PromptLayout TwoLine
. $repoProfile
function Get-PromptCursorColumn { 0 }
Assert-Prompt 'Session switch leaves the saved preference intact' -Records @(prompt 6>&1) -ExpectedText $compactText

$ProfilePromptLayout = 'invalid'
$warnings = @(. $repoProfile 3>&1)
function Get-PromptCursorColumn { 0 }
if ($warnings.Count -ne 1 -or $warnings[0].Message -notlike 'ProfilePromptLayout*Using TwoLine.') {
    throw 'An invalid startup preference should warn once.'
}
Assert-Prompt 'Invalid preference falls back to default' -Records @(prompt 6>&1) -ExpectedText $defaultText
