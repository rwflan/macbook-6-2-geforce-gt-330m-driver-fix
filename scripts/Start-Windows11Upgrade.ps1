<#
.SYNOPSIS
Upgrades this unsupported MacBook in place to a current Windows 11 release.

.DESCRIPTION
Checks the machine, checks that the installer is signed by Microsoft, runs
Setup's compatibility scan, then starts the upgrade. Files and apps are kept.
"/product server" skips the TPM and CPU model checks. It cannot add missing CPU
instructions, so SSE4.2 is still required. Microsoft does not support this.

.PARAMETER IsoPath
A Windows 11 x64 ISO from Microsoft in the same language as this installation.

.PARAMETER ScanOnly
Stop after the compatibility scan. Nothing is changed.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$IsoPath,
    [switch]$ScanOnly
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$scanPassed = "C1900210"
$commonArguments = "/product server /auto upgrade /quiet /eula accept /dynamicupdate disable"

$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw "Run this script from an elevated PowerShell session."
}

$kernel = Add-Type -PassThru -Namespace Upgrade -Name Kernel -MemberDefinition '[DllImport("kernel32.dll")] public static extern bool IsProcessorFeaturePresent(uint feature);'
if (-not $kernel::IsProcessorFeaturePresent(38)) {
    throw "This CPU has no SSE4.2. Windows 11 24H2 and later will not start on it."
}

$battery = Get-CimInstance Win32_Battery | Select-Object -First 1
if ($battery -and $battery.BatteryStatus -eq 1) {
    throw "The laptop is running on battery. Plug it in first."
}

$freeGb = [math]::Round((Get-PSDrive -Name C).Free / 1GB, 1)
if ($freeGb -lt 25) {
    throw "Only $freeGb GB is free on C:. Free up at least 25 GB first."
}

$resolvedIso = (Resolve-Path -LiteralPath $IsoPath).Path
$image = Get-DiskImage -ImagePath $resolvedIso
if (-not $image.Attached) {
    $image = Mount-DiskImage -ImagePath $resolvedIso -PassThru
    Start-Sleep -Seconds 3
}
$drive = "$(($image | Get-Volume).DriveLetter):"

foreach ($file in "$drive\setup.exe", "$drive\sources\setupprep.exe") {
    $signature = Get-AuthenticodeSignature -LiteralPath $file
    if ($signature.Status -ne "Valid" -or $signature.SignerCertificate.Subject -notmatch "O=Microsoft Corporation") {
        throw "$file is not validly signed by Microsoft."
    }
}

Write-Output "Running the compatibility scan. This takes about 10 minutes."
$scan = Start-Process -FilePath "$drive\setup.exe" -ArgumentList "$commonArguments /compat scanonly" -Wait -PassThru
$scanCode = "{0:X8}" -f $scan.ExitCode
if ($scanCode -ne $scanPassed) {
    throw "The compatibility scan returned 0x$scanCode instead of 0x$scanPassed. Nothing was changed."
}
Write-Output "The compatibility scan passed."

if ($ScanOnly) {
    return
}

Write-Output "Starting the upgrade. The laptop restarts by itself. Keep it plugged in with the lid open."
$upgrade = Start-Process -FilePath "$drive\setup.exe" -ArgumentList "$commonArguments /compat ignorewarning /migratedrivers all /showoobe none" -Wait -PassThru
Write-Output ("Setup exited with 0x{0:X8}. After the final restart, run scripts\Repair-AfterWindowsUpgrade.ps1." -f $upgrade.ExitCode)
