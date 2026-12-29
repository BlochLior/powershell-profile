# Run in a fresh -NoProfile process with output redirected, as in CI.
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$repoProfile = Join-Path $repoRoot 'Microsoft.PowerShell_Profile.ps1'

function Assert-PowerShellListing {
    param([string]$Name)

    if ((Get-Alias ls).Definition -ne 'Get-ChildItem' -or
        (Get-Command ls -All | Where-Object CommandType -eq Function)) {
        throw "${Name}: expected the built-in Get-ChildItem alias and no ls function."
    }
    $result = @(ls -LiteralPath $listingFile)
    if ($result.Count -ne 1 -or $result[0] -isnot [IO.FileInfo] -or $result[0].FullName -cne $listingFile) {
        throw "${Name}: ls did not return the expected FileInfo object."
    }
    Write-Output "PASS $Name"
}

function New-JavaFixture {
    param([string]$BinPath, [string]$Version)

    [IO.Directory]::CreateDirectory($BinPath) | Out-Null
    Set-Content -LiteralPath (Join-Path $BinPath 'java.cmd') -Encoding ascii -Value @"
@echo off
if not "%*"=="-version" exit /b 81
echo fixture Java $Version
"@
}

function Assert-JdkSwitch {
    param([string]$Version, [string]$JdkHome, [string]$ExpectedPath)

    $output = @(setjdk $Version 3>&1)
    if ($output.Count -ne 1 -or $output[0] -cne "fixture Java $Version") {
        throw "setjdk $Version did not run the selected java -version. Output: [$($output -join '; ')]."
    }
    if ($env:JAVA_HOME -cne $JdkHome -or $env:PATH -cne $ExpectedPath) {
        throw "setjdk $Version set JAVA_HOME to '$env:JAVA_HOME' and PATH to '$env:PATH'. Expected '$JdkHome' and '$ExpectedPath'."
    }
}

$tempRoot = (Get-Item -LiteralPath ([IO.Path]::GetTempPath())).FullName.TrimEnd('\')
$fixtureName = 'profile-shortcuts-smoke-' + [guid]::NewGuid()
$fixture = [IO.Directory]::CreateDirectory((Join-Path $tempRoot $fixtureName))
try {
    $env:PATH = $fixture.FullName
    $env:PSModulePath = Join-Path $fixture.FullName 'modules'
    $PROFILE = Join-Path $fixture.FullName 'profile.ps1'
    $listingFile = Join-Path $fixture.FullName 'listing [fixture].txt'
    Set-Content -LiteralPath $listingFile -Value 'fixture'
    . $repoProfile
    Assert-PowerShellListing 'ls returns file objects without eza'

    function eza { ($args | ForEach-Object { $_ }) -join '|' }
    . $repoProfile
    Assert-PowerShellListing 'ls returns file objects with eza available'

    $ezaArguments = [ordered]@{
        l = '--grid|--across|--icons|--group-directories-first'
        ll = '-l|--no-permissions|--icons|--header|--git|--group-directories-first'
        la = '-la|--no-permissions|--icons|--header|--git|--group-directories-first'
        lt = '--tree|--level=2|--icons|--group-directories-first'
        llt = '-l|--tree|--level=2|--no-permissions|--icons|--git|--group-directories-first'
    }
    foreach ($shortcut in $ezaArguments.Keys) {
        $output = & $shortcut $listingFile
        if ($output -cne "$($ezaArguments[$shortcut])|$listingFile") {
            throw "The $shortcut shortcut passed unexpected arguments to eza: [$output]."
        }
    }
    Write-Output 'PASS Explicit eza shortcuts forward options and paths'

    $fixtureHome = [IO.Directory]::CreateDirectory((Join-Path $fixture.FullName 'home [fixture]')).FullName
    Set-Variable -Name HOME -Value $fixtureHome -Force
    $jdk17 = Join-Path $HOME 'scoop\apps\temurin17-jdk\current'
    $jdk21 = Join-Path $HOME 'scoop\apps\temurin21-jdk\current'
    $bin17 = Join-Path $jdk17 'bin'
    $bin21 = Join-Path $jdk21 'bin'
    New-JavaFixture -BinPath $bin21 -Version 21

    $otherPath = "$env:SystemRoot\System32;;$($fixture.FullName);"
    $staleBin17 = $bin17.ToUpperInvariant().Replace('\', '/') + '/'
    $env:PATH = "$staleBin17;$bin21;$bin21;$otherPath"
    Assert-JdkSwitch -Version 21 -JdkHome $jdk21 -ExpectedPath "$bin21;$otherPath"
    $activePath = $env:PATH
    Assert-JdkSwitch -Version 21 -JdkHome $jdk21 -ExpectedPath $activePath
    Write-Output 'PASS A single installed JDK can be selected repeatedly without changing unrelated PATH entries'

    [IO.Directory]::CreateDirectory($jdk17) | Out-Null
    $warnings = @(setjdk 17 3>&1)
    if ($warnings.Count -ne 1 -or $warnings[0] -isnot [System.Management.Automation.WarningRecord] -or
        $warnings[0].Message -notlike '*17*' -or $env:JAVA_HOME -cne $jdk21 -or $env:PATH -cne $activePath) {
        throw 'A JDK with no bin directory should warn and leave the active Java environment intact.'
    }
    Write-Output 'PASS Missing JDK bin directory preserves JAVA_HOME and PATH'

    New-JavaFixture -BinPath $bin17 -Version 17
    Assert-JdkSwitch -Version 17 -JdkHome $jdk17 -ExpectedPath "$bin17;$otherPath"
    Assert-JdkSwitch -Version 21 -JdkHome $jdk21 -ExpectedPath $activePath
    Assert-JdkSwitch -Version 17 -JdkHome $jdk17 -ExpectedPath "$bin17;$otherPath"
    Write-Output 'PASS Repeated switches leave only the selected JDK bin at the front of PATH'

    $env:PATH = $null
    Assert-JdkSwitch -Version 17 -JdkHome $jdk17 -ExpectedPath $bin17
    Write-Output 'PASS Selecting a JDK with an unset PATH adds only its bin directory'
} finally {
    if ($fixture.Parent.FullName -eq $tempRoot -and $fixture.Name -eq $fixtureName) {
        Remove-Item -LiteralPath $fixture.FullName -Recurse -Force
    }
}
