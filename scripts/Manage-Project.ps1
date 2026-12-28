[CmdletBinding()]
param (
    [Parameter(Position = 0)]
    [ValidateSet('help', 'runclient', 'testclient', 'runserver', 'testserver', 'migrate')]
    [string]$Command = 'help',

    [string]$ProjectRoot,

    [switch]$OpenBrowser
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false

if ($Command -eq 'help') {
    @'
Manage-Project runs client commands in a project with a client/package.json.

  runclient -ProjectRoot <path> [-OpenBrowser]   Run npm start
  testclient -ProjectRoot <path>                 Run npm test with CI enabled
  runserver, testserver, migrate                 Server templates for you to configure
'@
    return
}

if ($OpenBrowser -and $Command -ne 'runclient') {
    throw '-OpenBrowser is only available with runclient.'
}

if ($Command -in 'runserver', 'testserver', 'migrate') {
    Write-Output "'$Command' is a server template. Configure a command for your project before using it."
    return
}

if ([string]::IsNullOrWhiteSpace($ProjectRoot)) {
    throw "Specify -ProjectRoot when running '$Command'."
}

$project = Get-Item -LiteralPath $ProjectRoot
if (-not $project.PSIsContainer -or $project.PSProvider.Name -ne 'FileSystem') {
    throw "ProjectRoot must be a filesystem directory. Received '$ProjectRoot'."
}

$clientPath = Join-Path $project.FullName 'client'
if (-not (Test-Path -LiteralPath $clientPath -PathType Container)) {
    throw "Client directory not found at '$clientPath'."
}

$packagePath = Join-Path $clientPath 'package.json'
if (-not (Test-Path -LiteralPath $packagePath -PathType Leaf)) {
    throw "package.json not found at '$packagePath'."
}

$originalBrowser = $env:BROWSER
$originalCI = $env:CI
Push-Location -LiteralPath $clientPath
try {
    if ($env:FNM_MULTISHELL_PATH) {
        # Let fnm apply its configured version-file strategy and engines support from the client directory.
        fnm use --silent-if-unchanged
        if (-not $?) {
            throw "fnm could not select the project's Node version (exit code $LASTEXITCODE)."
        }
    }

    $npm = Get-Command -Name npm
    if ($Command -eq 'runclient') {
        $npmAction = 'start'
        $env:BROWSER = 'none'
        if ($OpenBrowser) {
            Start-Process 'http://localhost:3000'
        }
    } else {
        $npmAction = 'test'
        $env:CI = 'true'
    }

    & $npm $npmAction
    if (-not $?) {
        throw "npm $npmAction failed (exit code $LASTEXITCODE)."
    }
} finally {
    $env:BROWSER = $originalBrowser
    $env:CI = $originalCI
    Pop-Location
}
