# Black screen after sign-in: the backlight is off

Diagnosed on 27 December 2026 on the `MacBookPro6,2` test machine, running Windows 11 26H2 (`26300.10251`), GT 330M driver `9.18.13.4181` and `Bootcamp.exe` 5.0.1.0, while the screen was black.

## Cause

`Bootcamp.exe` starts from the `Apple_KbdMgr` entry in `HKLM\Software\Microsoft\Windows\CurrentVersion\Run`. On this machine that was 36 seconds after sign-in. As it starts, it reads `lastBrightness` from `HKCU\Software\Apple Inc.\Brightness` and sends that level to the panel through `MacHalDriver.sys`. The saved value was `0`, which is backlight off. When there is no saved value it uses 15, the maximum.

## Evidence

| Check | Result |
|---|---|
| Desktop captured while the panel was black | Drawn normally at 1680x1050 |
| Driver resets, bug checks, live kernel reports since the start | None |
| Backlight level read from the driver | 0 of 15 |
| Level set to 15 | Stayed at 15 for 25 seconds; the light sensor reading rose |
| `Bootcamp.exe` stopped and started with `0` saved | Level went from 15 to 0 within 0.3 seconds |

The value was already `0` in the profile kept in `C:\Windows.old`, so the Windows upgrade did not create it. Why the screen was not black at sign-in before the upgrade is not known.

## Fix

`scripts\Repair-DarkScreen.ps1` turns the backlight on, replaces a saved `0` with 15 and installs the `GT330M Backlight Guard` task. The task runs at sign-in, because turning brightness all the way down saves `0` again. Any other saved level is kept.

## Telling this apart from a GPU fault

With a backlight fault, Remote Desktop and SSH keep working, and the System log has no `Display` 4101 event. A torch held close to the panel may show a faint desktop. If there are 4101 events or live kernel reports, use `Collect-GT330M-Evidence.ps1` instead.
