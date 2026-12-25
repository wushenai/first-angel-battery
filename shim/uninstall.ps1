# Remove the FIRST ANGEL shim and restore the original headsetcontrol.exe.
#
#   powershell -ExecutionPolicy Bypass -File uninstall.ps1
[CmdletBinding()]
param(
  [string]$BatteryHubDir = (Join-Path $env:LOCALAPPDATA 'Programs\BatteryHub')
)

$ErrorActionPreference = 'Stop'
$target = Join-Path $BatteryHubDir 'headsetcontrol.exe'
$orig   = Join-Path $BatteryHubDir 'headsetcontrol.orig.exe'

if (-not (Test-Path $orig)) {
  throw "headsetcontrol.orig.exe not found in '$BatteryHubDir' - nothing to restore."
}

Copy-Item -LiteralPath $orig -Destination $target -Force
Remove-Item -LiteralPath $orig -Force

Get-FileHash -LiteralPath $target -Algorithm SHA256 |
  ForEach-Object { "{0}  {1}" -f $_.Hash, $_.Path }

Write-Host ""
Write-Host "Restored. Restart BatteryHub."
