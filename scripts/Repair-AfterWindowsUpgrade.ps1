<#
.SYNOPSIS
Puts the GT 330M setup back after a Windows feature upgrade.

.DESCRIPTION
Hides the Windows Update GT 330M driver, re-applies the stability fix, makes
sure Boot Camp cannot start with the backlight off, then checks the result. Run it elevated, as the user who signs in on the laptop,
because some settings are per user. Restart afterwards.
#>
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

try {
    & (Join-Path $PSScriptRoot "Hide-GT330M-DriverUpdate.ps1")
}
catch {
    Write-Warning "Could not hide the GT 330M driver update: $($_.Exception.Message)"
    Write-Warning "Hide it before installing any updates. See docs\windows-11-26h2-upgrade.md."
}

& (Join-Path $PSScriptRoot "Apply-GT330M-StabilityFix.ps1")
try {
    & (Join-Path $PSScriptRoot "Repair-DarkScreen.ps1")
}
catch {
    Write-Warning "Could not set up the backlight guard: $($_.Exception.Message)"
}

& (Join-Path $PSScriptRoot "Test-GT330M-StabilityFix.ps1")
exit $LASTEXITCODE
