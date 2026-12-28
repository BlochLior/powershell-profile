# Run in a fresh -NoProfile process with output redirected, as in CI.
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$repoProfile = Join-Path $repoRoot 'Microsoft.PowerShell_Profile.ps1'

function cursor { param([string]$Path) "cursor|$Path" }
function code { param([string]$Path) "code|$Path" }
function notepad.exe { param([string]$Path) "notepad|$Path" }

function Assert-ProfileEditor {
    param([string]$Name, [string[]]$Result, [string]$Editor, [string]$Path)
    if ($Result.Count -ne 1 -or $Result[0] -ne "$Editor|$Path") {
        throw "${Name}: expected [$Editor|$Path], got [$($Result -join '; ')]."
    }
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "${Name}: file missing at '$Path'."
    }
    Write-Output "PASS $Name"
}

$tempRoot = (Get-Item -LiteralPath ([IO.Path]::GetTempPath())).FullName.TrimEnd('\')
$fixtureName = 'profile-editing-smoke-' + [guid]::NewGuid()
$fixture = [IO.Directory]::CreateDirectory((Join-Path $tempRoot $fixtureName))
try {
    $env:PATH = $fixture.FullName
    $env:PSModulePath = Join-Path $fixture.FullName 'modules'
    $profileDirectory = [IO.Directory]::CreateDirectory((Join-Path $fixture.FullName 'shell [fixture]')).FullName
    $hostProfile = Join-Path $profileDirectory 'Microsoft.PowerShell_profile.ps1'
    $allHosts = Join-Path $profileDirectory 'profile.ps1'
    $privateFile = Join-Path $profileDirectory 'private.ps1'
    $PROFILE = Add-Member -InputObject $hostProfile -NotePropertyName CurrentUserAllHosts -NotePropertyValue $allHosts -PassThru
    [IO.File]::WriteAllText($allHosts, '# all-hosts profile')
    . $repoProfile

    $result = @(bashrc)
    if (Test-Path -LiteralPath $hostProfile) { throw 'The all-hosts fallback created a host-specific profile.' }
    Assert-ProfileEditor 'bashrc opens an existing all-hosts profile when the host file is absent' -Result $result -Editor cursor -Path $allHosts

    $hostContents = '# existing host profile'
    [IO.File]::WriteAllText($hostProfile, $hostContents)
    $result = @(psprofile)
    if ([IO.File]::ReadAllText($hostProfile) -cne $hostContents) { throw 'The existing host profile was changed.' }
    Assert-ProfileEditor 'psprofile prefers the existing host-specific profile' -Result $result -Editor cursor -Path $hostProfile

    Assert-ProfileEditor 'bashrc -Private creates the file beside the host profile' -Result @(bashrc -Private) -Editor cursor -Path $privateFile
    $settings = '$ProfilePromptLayout = ''OneLine'''
    [IO.File]::WriteAllText($privateFile, $settings)
    $result = @(psprofile -Private)
    if ([IO.File]::ReadAllText($privateFile) -cne $settings) { throw 'The existing private settings were changed.' }
    Assert-ProfileEditor 'psprofile -Private opens existing settings without changing them' -Result $result -Editor cursor -Path $privateFile

    . $repoProfile
    if ($global:activeProfilePromptLayout -ne 'OneLine') { throw 'The profile did not load the private prompt setting.' }
    Write-Output 'PASS private.ps1 sets the startup prompt layout'

    Remove-Item -LiteralPath Function:\cursor
    Assert-ProfileEditor 'Profile editing falls back to VS Code' -Result @(bashrc -Private) -Editor code -Path $privateFile

    Remove-Item -LiteralPath Function:\code
    $PROFILE = Join-Path $fixture.FullName 'new host\Microsoft.PowerShell_profile.ps1'
    Assert-ProfileEditor 'Profile editing creates a missing host file and falls back to Notepad' -Result @(psprofile) -Editor notepad -Path $PROFILE

    Remove-Item -LiteralPath Function:\notepad.exe
    $missingDirectory = Join-Path $fixture.FullName 'no editor'
    $PROFILE = Join-Path $missingDirectory 'Microsoft.PowerShell_profile.ps1'
    foreach ($private in @($false, $true)) {
        $target = if ($private) { Join-Path $missingDirectory 'private.ps1' } else { [string]$PROFILE }
        $editorError = $null
        try {
            bashrc -Private:$private
        } catch {
            $editorError = $_
        }
        if (-not $editorError -or $editorError.Exception.Message -cne 'Profile editing requires Cursor, VS Code, or Notepad on PATH.') {
            throw "Expected the missing-editor error for '$target', got '$editorError'."
        }
        if ((Test-Path -LiteralPath $target) -or (Test-Path -LiteralPath $missingDirectory)) {
            throw "Profile editing created a file or folder without an editor for '$target'."
        }
        Write-Output "PASS Missing editor reports an error without creating '$target' or its folder"
    }
} finally {
    if ($fixture.Parent.FullName -eq $tempRoot -and $fixture.Name -eq $fixtureName) {
        Remove-Item -LiteralPath $fixture.FullName -Recurse -Force
    }
}
