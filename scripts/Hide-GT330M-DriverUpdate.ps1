<#
.SYNOPSIS
Hides Windows Update's GT 330M driver so it cannot replace the validated one.

.DESCRIPTION
A feature upgrade forgets which updates were hidden. Run this from an elevated
local session. Windows Update refuses the change over SSH, so over SSH run it
from a scheduled task as SYSTEM instead. Use -Unhide to offer the driver again.
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [switch]$Unhide
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$session = New-Object -ComObject Microsoft.Update.Session
$found = $session.CreateUpdateSearcher().Search("IsInstalled=0 and Type='Driver'").Updates
$matched = @($found | Where-Object { $_.Title -match "GT 330M" })

if ($matched.Count -eq 0) {
    Write-Output "Windows Update is not offering a GT 330M driver."
    return
}

foreach ($update in $matched) {
    if ($update.IsHidden -eq (-not $Unhide)) {
        Write-Output "$($update.Title): already hidden = $($update.IsHidden)"
        continue
    }
    if ($PSCmdlet.ShouldProcess($update.Title, "set hidden to $(-not $Unhide)")) {
        $update.IsHidden = -not $Unhide
        Write-Output "$($update.Title): hidden = $($update.IsHidden)"
    }
}
