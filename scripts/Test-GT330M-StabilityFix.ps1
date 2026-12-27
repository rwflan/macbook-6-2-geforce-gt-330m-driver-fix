<#
.SYNOPSIS
Reports whether the GT 330M stability settings are still in place.

.DESCRIPTION
Read-only. A Windows feature upgrade removes some of the settings, so run this
after every upgrade. Exits 0 when everything matches and 1 when anything drifted.
#>
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$graphicsKey = "HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers"
$policyRoot = "HKLM:\SOFTWARE\Policies\Microsoft"
$userRoot = "HKCU:\Software\Microsoft\Windows\CurrentVersion"
$drift = 0

$expected = @(
    @{ Path = $graphicsKey; Name = "TdrDelay"; Allowed = @(20) },
    @{ Path = $graphicsKey; Name = "TdrDdiDelay"; Allowed = @(30) },
    @{ Path = $graphicsKey; Name = "TdrLimitTime"; Allowed = @(600) },
    @{ Path = $graphicsKey; Name = "TdrLimitCount"; Allowed = @(20) },
    @{ Path = "HKLM:\SOFTWARE\Microsoft\Windows\Dwm"; Name = "OverlayTestMode"; Allowed = @(5) },
    @{ Path = "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power"; Name = "HiberbootEnabled"; Allowed = @(0) },
    @{ Path = "$policyRoot\Windows\System"; Name = "DisableAcrylicBackgroundOnLogon"; Allowed = @(1) },
    @{ Path = "$policyRoot\Windows\System"; Name = "DisableLogonBackgroundImage"; Allowed = @(1) },
    @{ Path = "$policyRoot\Windows\System"; Name = "EnableFirstLogonAnimation"; Allowed = @(0) },
    @{ Path = "$policyRoot\Windows\Personalization"; Name = "NoLockScreen"; Allowed = @(1) },
    @{ Path = "$policyRoot\Dsh"; Name = "AllowNewsAndInterests"; Allowed = @(0) },
    @{ Path = "$userRoot\Themes\Personalize"; Name = "EnableTransparency"; Allowed = @(0) },
    @{ Path = "$userRoot\Explorer\Advanced"; Name = "TaskbarAnimations"; Allowed = @(0) },
    @{ Path = "$userRoot\Search"; Name = "SearchboxTaskbarMode"; Allowed = @(0, 1) }
)

function Write-Result {
    param([bool]$Ok, [string]$Text)

    if ($Ok) {
        Write-Output "OK     $Text"
    }
    else {
        $script:drift++
        Write-Output "DRIFT  $Text"
    }
}

foreach ($entry in $expected) {
    $item = Get-ItemProperty -Path $entry.Path -Name $entry.Name -ErrorAction SilentlyContinue
    $value = if ($null -ne $item) { $item.($entry.Name) } else { $null }
    $shown = if ($null -eq $value) { "missing" } else { $value }
    Write-Result -Ok ($null -ne $value -and $entry.Allowed -contains $value) -Text "$($entry.Name) = $shown (expected $($entry.Allowed -join ' or '))"
}

foreach ($name in "nvsvc", "Stereo Service", "GfExperienceService", "NvNetworkService", "NvStreamSvc", "NvStreamNetworkSvc") {
    $service = Get-CimInstance Win32_Service -Filter "Name='$name'" -ErrorAction SilentlyContinue
    if ($service) {
        Write-Result -Ok ($service.StartMode -eq "Disabled") -Text "service $name is $($service.StartMode) (expected Disabled)"
    }
}

$aspm = powercfg /Q SCHEME_CURRENT SUB_PCIEXPRESS ASPM | Out-String
Write-Result -Ok (([regex]::Matches($aspm, "Current (AC|DC) Power Setting Index:\s+0x0+\s")).Count -eq 2) -Text "PCIe link power saving is off on AC and battery"

$driver = Get-CimInstance Win32_VideoController | Where-Object { $_.Name -match "GT 330M" } | Select-Object -First 1
if ($driver) {
    Write-Result -Ok ($driver.DriverVersion -eq "9.18.13.4181") -Text "GT 330M driver $($driver.DriverVersion) (validated 9.18.13.4181)"
}

$brightness = Get-ItemProperty -Path "HKCU:\Software\Apple Inc.\Brightness" -Name lastBrightness -ErrorAction SilentlyContinue
if ($brightness) {
    Write-Result -Ok ($brightness.lastBrightness -gt 0) -Text "Boot Camp saved brightness = $($brightness.lastBrightness) (0 turns the backlight off at sign-in)"
}
$guard = Get-ScheduledTask -TaskName "GT330M Backlight Guard" -ErrorAction SilentlyContinue
Write-Result -Ok ($null -ne $guard -and $guard.State -ne "Disabled") -Text "backlight guard task is installed and enabled"

if ($drift -gt 0) {
    Write-Output "$drift setting(s) drifted. Run scripts\Repair-AfterWindowsUpgrade.ps1 and restart."
    exit 1
}

Write-Output "All stability settings are in place."
exit 0
