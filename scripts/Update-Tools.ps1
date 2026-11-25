param (
    [switch]$IncludePSModules
)

function Invoke-Step {
    param([string]$Title, [scriptblock]$Action)
    Write-Host "`n==> Updating $Title..." -ForegroundColor Cyan
    & $Action
}

# 1. Scoop (CLI tools, JDKs, eza, etc.)
if (Get-Command scoop -ErrorAction SilentlyContinue) {
    Invoke-Step "Scoop" {
        scoop update *
        scoop cleanup * # Optional: removes old versions
    }
}

# 2. Winget (Windows apps & CLI tools)
if (Get-Command winget -ErrorAction SilentlyContinue) {
    Invoke-Step "Winget" {
        winget upgrade --all --accept-source-agreements --accept-package-agreements
    }
}

# 3. Chocolatey (if used on another machine)
if (Get-Command choco -ErrorAction SilentlyContinue) {
    Invoke-Step "Chocolatey" {
        choco upgrade all -y
    }
}

# 4. PowerShell Modules (opt-in because Update-Module can be slow)
if ($IncludePSModules) {
    Invoke-Step "PowerShell Modules" {
        Update-Module
    }
}

Write-Host "`n✅ All available tool updates finished." -ForegroundColor Green