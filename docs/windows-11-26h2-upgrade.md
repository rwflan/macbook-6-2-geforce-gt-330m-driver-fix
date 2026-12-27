# Upgrading a MacBookPro6,2 to Windows 11 26H2

Tested on 25 and 26 December 2026 on one Mid-2010 15-inch MacBook Pro (Core i5-520M, 8 GB, GT 330M, legacy BIOS boot, no TPM). It went from 21H2 (`22000.2538`) to 26H2 (`26300.9457`) in place, keeping files and apps.

Microsoft does not support Windows 11 on this hardware. Later feature updates may need the same manual upgrade.

## Why it is needed

Windows 11 21H2 Home and Pro stopped getting security updates in October 2023. Windows Update kept offering Defender and .NET updates on this machine, but never a newer Windows release.

The i5-520M has SSE4.2, which Windows 11 24H2 and later require. The upgrade script checks for it.

## Before you start

- Plug the laptop in, keep the lid open and save your work.
- Have at least 25 GB free on `C:`.
- Download the x64 ISO from Microsoft in the language Windows was installed in. `dism /online /get-intl` shows it.
- Have another way in. The upgrade removed the OpenSSH server on the test machine, but Remote Desktop kept working.

## Upgrade

From an elevated PowerShell session in this repository:

```powershell
Set-ExecutionPolicy -Scope Process Bypass -Force
.\scripts\Start-Windows11Upgrade.ps1 -IsoPath C:\path\to\win11.iso -ScanOnly
.\scripts\Start-Windows11Upgrade.ps1 -IsoPath C:\path\to\win11.iso
```

On the test machine the scan took about 10 minutes, and the stage before the first restart about 45. A scan result of `0xC1900210` means no blocking problem was found.

## Afterwards

Do this before installing updates:

```powershell
.\scripts\Repair-AfterWindowsUpgrade.ps1
```

Then restart. `Test-GT330M-StabilityFix.ps1` repeats the check at any time without changing anything.

## What the upgrade changed

| Item | After the upgrade | Handled by |
|---|---|---|
| `TdrDelay`, `TdrDdiDelay`, `TdrLimitTime`, `TdrLimitCount` | Removed | `Repair-AfterWindowsUpgrade.ps1` |
| `OverlayTestMode` | Removed | `Repair-AfterWindowsUpgrade.ps1` |
| `nvsvc` | Back to automatic and running | `Repair-AfterWindowsUpgrade.ps1` |
| Hidden GT 330M driver in Windows Update (dated 2016-11-14) | Offered again | `Repair-AfterWindowsUpgrade.ps1` |
| OpenSSH server | Removed | See below |
| GT 330M driver `9.18.13.4181`, power plan, sign-in policies | Kept | Nothing to do |

The laptop showed a black screen after sign-in on an early start following the upgrade, before these settings were put back. Putting them back did not cure it: the cause was a saved Boot Camp brightness of 0, which turns the backlight off. `Repair-AfterWindowsUpgrade.ps1` now fixes that too. See `docs/dark-screen-backlight.md`.

Windows also blocks scripts from writing the two widgets values on this release: the per-user `TaskbarDa` and the `AllowNewsAndInterests` policy. Earlier versions of the apply script stopped there, before they disabled `nvsvc`. The script now leaves values that are already right alone, and warns and continues if a write is refused.

## Installing the first updates

The first cumulative update needed two rounds on the test machine. Windows Update reported success, but after the restart the build number had not changed and the System log showed error `0x800F0823`, which means the servicing stack had to be updated first. That restart installed the servicing stack. Installing the same update again then worked. It needed another restart, and Windows restarted once more by itself a few minutes after that. The build is then `26300.10251`.

Check the build with `winver` after each restart, and keep checking for updates until nothing is offered.

## Restoring SSH

Adding the `OpenSSH.Server` Windows capability hung on the test machine: the download finished, then `TiWorker.exe` used no more CPU. Microsoft's standalone package worked. From an elevated session:

```powershell
winget install --id Microsoft.OpenSSH.Preview --source winget
New-NetFirewallRule -DisplayName "SSH from local subnet" -Direction Inbound -Protocol TCP -LocalPort 22 -Action Allow -Profile Any -RemoteAddress LocalSubnet
Get-Service sshd
```

The existing host keys and authorized keys in `C:\ProgramData\ssh` still worked.

An `OpenSSH.Server` install that seems to have hung can still finish at a later restart. On the test machine the `sshd` service was missing after the next restart, and the capability showed as installed. Host keys and settings were kept. If `Get-Service sshd` finds nothing, create the service again from an elevated session:

```powershell
New-Service -Name sshd -BinaryPathName '"C:\Program Files\OpenSSH\sshd.exe"' -DisplayName "OpenSSH SSH Server" -StartupType Automatic
Start-Service sshd
```

If a console window seems stuck and its title starts with "Select", someone clicked inside it and paused the program. Press Esc.

## Going back

Windows keeps the old version in `C:\Windows.old` for 10 days by default. Use **Settings > System > Recovery > Go back**. Do not delete `Windows.old` until the laptop has proved stable.
