param (
    [switch]$IncludePSModules,
    [switch]$CleanupScoop
)

$stepResults = @{}

function Write-UpdateResult {
    param([string]$Name, [string]$Message, [switch]$Incomplete)

    $stepResults[$Name] = -not $Incomplete
    $color = if ($Incomplete) { 'Yellow' } else { 'Green' }
    Write-Host "${Name}: $Message" -ForegroundColor $color
}

function Invoke-ManagerUpdate {
    [CmdletBinding()]
    param(
        [string]$Name,
        [System.Management.Automation.CommandInfo]$Command,
        [string[]]$Arguments
    )

    Write-Host "`n==> $Name" -ForegroundColor Cyan
    # Scoop and its manifest hooks expect non-terminating errors to remain recoverable.
    $ErrorActionPreference = 'Continue'
    # Handle each manager's native exit codes even when the caller opts into native errors.
    $PSNativeCommandUseErrorActionPreference = $false
    $global:LASTEXITCODE = 0
    $scoopSkippedUpdate = $false
    $scoopAppsCurrent = $false

    try {
        if ($Name -eq 'Scoop') {
            # Scoop reports some skipped updates via Write-Host and still exits zero.
            & $Command @Arguments 6>&1 | ForEach-Object {
                if ($_ -is [System.Management.Automation.InformationRecord]) {
                    $message = [string]$_.MessageData
                    $PSCmdlet.WriteInformation($_)
                } else {
                    $message = [string]$_
                    $_
                }

                if ($message -match '^Running process detected, skip updating\.$|^(?:ERROR\s+)?No manifest available for ') {
                    $scoopSkippedUpdate = $true
                } elseif ($message -like 'Latest versions for all apps are installed!*') {
                    $scoopAppsCurrent = $true
                }
            }
        } else {
            & $Command @Arguments
        }
        $exitCode = $global:LASTEXITCODE
    } catch {
        Write-UpdateResult $Name "Failed. $($_.Exception.Message)" -Incomplete
        return
    }

    if ($Name -eq 'Scoop' -and $exitCode -eq 0) {
        if ($scoopSkippedUpdate) {
            Write-UpdateResult $Name 'Incomplete. At least one update was skipped due to a running process or missing manifest.' -Incomplete
            return
        }
        if ($scoopAppsCurrent) {
            Write-UpdateResult $Name 'No app upgrades needed.'
            return
        }
    }

    # APPINSTALLER_CLI_ERROR_UPDATE_NOT_APPLICABLE
    if ($Name -eq 'WinGet' -and $exitCode -eq 0x8A15002B) {
        Write-UpdateResult $Name 'No applicable upgrades.'
        return
    }

    if ($Name -eq 'Chocolatey') {
        switch ($exitCode) {
            2 {
                Write-UpdateResult $Name 'No packages to upgrade.'
                return
            }
            1641 {
                Write-UpdateResult $Name 'Completed. A reboot was initiated (exit code 1641).'
                return
            }
            3010 {
                Write-UpdateResult $Name 'Completed. A reboot is required (exit code 3010).'
                return
            }
            350 {
                Write-UpdateResult $Name 'Skipped. A pending reboot prevented upgrades (exit code 350).' -Incomplete
                return
            }
            1604 {
                Write-UpdateResult $Name 'Incomplete. Upgrades stopped because a reboot is pending (exit code 1604).' -Incomplete
                return
            }
        }
    }

    if ($exitCode -eq 0) {
        Write-UpdateResult $Name 'Completed.'
    } else {
        Write-UpdateResult $Name "Failed (exit code $exitCode)." -Incomplete
    }
}

$scoop = Get-Command scoop -ErrorAction Ignore
if ($scoop) {
    Invoke-ManagerUpdate 'Scoop' $scoop @('update', '*')
}

if ($CleanupScoop) {
    if (-not $scoop) {
        Write-UpdateResult 'Scoop cleanup' 'Scoop was not found.' -Incomplete
    } elseif ($stepResults['Scoop']) {
        Invoke-ManagerUpdate 'Scoop cleanup' $scoop @('cleanup', '*')
    } else {
        Write-Host 'Scoop cleanup: Skipped because the Scoop update was incomplete.' -ForegroundColor Yellow
    }
}

$winget = Get-Command winget -ErrorAction Ignore
if ($winget) {
    Invoke-ManagerUpdate 'WinGet' $winget @('upgrade', '--all', '--accept-source-agreements', '--accept-package-agreements')
}

$chocolatey = Get-Command choco -ErrorAction Ignore
if ($chocolatey) {
    Invoke-ManagerUpdate 'Chocolatey' $chocolatey @('upgrade', 'all', '-y')
}

if ($IncludePSModules) {
    Write-Host "`n==> PowerShell Modules" -ForegroundColor Cyan
    try {
        # An explicit wildcard lookup can raise a no-match error for an empty inventory.
        $installedModules = @(Get-InstalledModule -ErrorAction Stop)
        if ($installedModules.Count -eq 0) {
            Write-UpdateResult 'PowerShell Modules' 'No PowerShellGet modules to update.'
        } else {
            # Let Update-Module attempt the remaining modules while recording any errors.
            $moduleErrors = @()
            Update-Module -ErrorAction Continue -ErrorVariable moduleErrors
            if ($moduleErrors.Count -gt 0) {
                Write-UpdateResult 'PowerShell Modules' "Failed. $($moduleErrors -join ' ')" -Incomplete
            } else {
                Write-UpdateResult 'PowerShell Modules' 'Completed.'
            }
        }
    } catch {
        Write-UpdateResult 'PowerShell Modules' "Failed. $($_.Exception.Message)" -Incomplete
    }
}

if ($stepResults.Values -contains $false) {
    Write-Host "`nSome requested update steps were incomplete." -ForegroundColor Yellow
    exit 1
}

if ($stepResults.Count -eq 0) {
    Write-Host 'No supported package managers found.'
}
exit 0
