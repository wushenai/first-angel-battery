# Install the FIRST ANGEL shim as BatteryHub's headsetcontrol.exe.
#
#   powershell -ExecutionPolicy Bypass -File install.ps1
#   powershell -ExecutionPolicy Bypass -File install.ps1 -BatteryHubDir "D:\Apps\BatteryHub"
#
# What it does:
#   1. renames the original <dir>\headsetcontrol.exe  ->  headsetcontrol.orig.exe
#   2. copies this folder's headsetcontrol.exe (the shim) into <dir>\headsetcontrol.exe
#   3. prints SHA256 of both files
#
# The original stays next to the shim: everything except the battery JSON query is
# forwarded to it verbatim, so other HID headsets keep working.
[CmdletBinding()]
param(
  [string]$BatteryHubDir = (Join-Path $env:LOCALAPPDATA 'Programs\BatteryHub'),
  [string]$Shim = (Join-Path $PSScriptRoot 'headsetcontrol.exe')
)

$ErrorActionPreference = 'Stop'
$target = Join-Path $BatteryHubDir 'headsetcontrol.exe'
$orig   = Join-Path $BatteryHubDir 'headsetcontrol.orig.exe'

if (-not (Test-Path (Join-Path $BatteryHubDir 'BatteryHub.exe'))) {
  throw "BatteryHub.exe not found in '$BatteryHubDir'. Install BatteryHub 1.1.4 first, or pass -BatteryHubDir."
}
if (-not (Test-Path $Shim)) {
  throw "shim not found: '$Shim'. Run install.ps1 from the extracted release folder."
}

$shimHash = (Get-FileHash $Shim -Algorithm SHA256).Hash

if (-not (Test-Path $orig)) {
  if (-not (Test-Path $target)) {
    throw "headsetcontrol.exe not found in '$BatteryHubDir' - BatteryHub 1.1.4 ships it next to BatteryHub.exe."
  }
  if ((Get-FileHash $target -Algorithm SHA256).Hash -eq $shimHash) {
    throw "headsetcontrol.exe is already the shim but headsetcontrol.orig.exe is missing. Reinstall BatteryHub and run again."
  }
  Move-Item -LiteralPath $target -Destination $orig -Force
  Write-Host "backed up  $target -> $orig"
} else {
  Write-Host "original  already kept at $orig"
}

Copy-Item -LiteralPath $Shim -Destination $target -Force
Write-Host "installed $target"

Get-FileHash -LiteralPath $target, $orig -Algorithm SHA256 |
  ForEach-Object { "{0}  {1}" -f $_.Hash, $_.Path }

Write-Host ""
Write-Host "Restart BatteryHub (quit from the tray, start it again) and wait one 50 s poll."
