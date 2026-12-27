<#
.SYNOPSIS
Fixes a screen that goes black shortly after sign-in because the backlight is off.

.DESCRIPTION
Bootcamp.exe sets the panel to the brightness saved in
HKCU\Software\Apple Inc.\Brightness\lastBrightness each time it starts. If 0 is
saved, the backlight goes off while Windows keeps drawing the desktop normally.

This turns the backlight back on if it is off, replaces a saved 0 with full
brightness, and adds a sign-in task that does the same replacement before
Bootcamp.exe starts. Other saved levels are left alone.

Run it elevated, as the user who signs in on the laptop. It works over SSH.

.PARAMETER Remove
Removes the sign-in task and changes nothing else.
#>
[CmdletBinding()]
param([switch]$Remove)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$taskName = "GT330M Backlight Guard"
$fullBrightness = 15

$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw "Run this script from an elevated PowerShell session."
}

if ($Remove) {
    if (Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue) {
        Unregister-ScheduledTask -TaskName $taskName -Confirm:$false
        Write-Output "Removed the '$taskName' task."
    }
    else {
        Write-Output "The '$taskName' task is not installed."
    }
    return
}

Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;

public static class PanelBacklight
{
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern IntPtr CreateFileW(string name, uint access, uint share, IntPtr security, uint disposition, uint flags, IntPtr template);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool DeviceIoControl(IntPtr device, uint code, byte[] input, int inputSize, byte[] output, int outputSize, out int returned, IntPtr overlapped);
    [DllImport("kernel32.dll")]
    static extern bool CloseHandle(IntPtr handle);

    static byte[] Send(uint code, byte[] input, int outputSize)
    {
        IntPtr device = CreateFileW(@"\\.\MacHALDriver", 0x80000000, 3, IntPtr.Zero, 3, 0x80, IntPtr.Zero);
        if (device == new IntPtr(-1)) throw new Win32Exception(Marshal.GetLastWin32Error());
        try
        {
            byte[] output = new byte[outputSize];
            int returned;
            if (!DeviceIoControl(device, code, input, input.Length, output, outputSize, out returned, IntPtr.Zero))
                throw new Win32Exception(Marshal.GetLastWin32Error());
            if (returned < outputSize) throw new InvalidOperationException("The driver returned no data.");
            return output;
        }
        finally { CloseHandle(device); }
    }

    // The same two calls Bootcamp.exe 5.0.1.0 makes. Levels run from 0 (off) to 15.
    public static int Get() { return Send(0x9C40244C, new byte[0], 1)[0]; }
    public static void Set(byte level) { Send(0x9C402450, new byte[] { level }, 0); }
}
'@

$guard = @'
$key = 'HKCU:\Software\Apple Inc.\Brightness'
if ((Get-ItemProperty -Path $key -ErrorAction SilentlyContinue).lastBrightness -eq 0) {
    Set-ItemProperty -Path $key -Name lastBrightness -Value 15 -Type DWord
}
'@

$saved = Get-ItemProperty -Path "HKCU:\Software\Apple Inc.\Brightness" -Name lastBrightness -ErrorAction SilentlyContinue
Write-Output "Saved brightness before: $(if ($saved) { $saved.lastBrightness } else { 'not set (full)' })"
& ([scriptblock]::Create($guard))

$user = [Security.Principal.WindowsIdentity]::GetCurrent().Name
$encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($guard))
$task = @{
    TaskName    = $taskName
    Description = "Stops Boot Camp from starting with the screen backlight off."
    Action      = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-NoProfile -NonInteractive -EncodedCommand $encoded"
    Trigger     = New-ScheduledTaskTrigger -AtLogOn -User $user
    Principal   = New-ScheduledTaskPrincipal -UserId $user -LogonType S4U
    Settings    = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -Priority 4 -ExecutionTimeLimit (New-TimeSpan -Minutes 2)
    Force       = $true
}
Register-ScheduledTask @task | Out-Null
Write-Output "Installed the '$taskName' sign-in task."

try {
    $level = [PanelBacklight]::Get()
    if ($level -eq 0) {
        [PanelBacklight]::Set($fullBrightness)
        Write-Output "The backlight was off. It is now at $([PanelBacklight]::Get()) of $fullBrightness."
    }
    else {
        Write-Output "The backlight is on, at $level of $fullBrightness."
    }
}
catch {
    Write-Warning "Could not reach the backlight driver: $($_.Exception.Message)"
    Write-Warning "The saved brightness is fixed, so restart the laptop."
}
