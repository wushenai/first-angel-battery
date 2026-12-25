# Build BatteryHub-Setup-1.1.4-first-angel.exe (NSIS).
#
#   powershell -ExecutionPolicy Bypass -File build-installer.ps1
#   powershell -ExecutionPolicy Bypass -File build-installer.ps1 -BatteryHubDir "D:\Apps\BatteryHub"
#
# Needs:
#   - BatteryHub 1.1.4 installed (provides BatteryHub.exe, LICENSE.txt, THIRD_PARTY_NOTICES.txt,
#     and the untouched original headsetcontrol.exe)
#   - the shim built by ..\shim\build.ps1  ->  ..\shim\dist\headsetcontrol.exe
#   - NSIS 3.x (makensis.exe); default path C:\Program Files (x86)\NSIS\Bin\makensis.exe
[CmdletBinding()]
param(
  [string]$BatteryHubDir = (Join-Path $env:LOCALAPPDATA 'Programs\BatteryHub'),
  [string]$Shim = (Join-Path $PSScriptRoot '..\shim\dist\headsetcontrol.exe'),
  [string]$Original = '',            # untouched HeadsetControl 4.3.0; default: look for headsetcontrol.orig.exe
  [string]$Makensis = 'C:\Program Files (x86)\NSIS\Bin\makensis.exe'
)

$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$payload = Join-Path $here 'payload'
$dist = Join-Path $here '..\dist'

if (-not (Test-Path (Join-Path $BatteryHubDir 'BatteryHub.exe'))) {
  throw "BatteryHub.exe not found in '$BatteryHubDir' (install BatteryHub 1.1.4 or pass -BatteryHubDir)."
}
if (-not (Test-Path $Shim)) {
  throw "shim not built: '$Shim' (run ..\shim\build.ps1 first)."
}
if (-not $Original) {
  $cand = Join-Path $BatteryHubDir 'headsetcontrol.orig.exe'
  if (Test-Path $cand) { $Original = $cand }
}
if (-not $Original -or -not (Test-Path $Original)) {
  throw "original HeadsetControl not found. Pass -Original <path to pristine headsetcontrol.exe>."
}

Remove-Item $payload -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path $payload, $dist | Out-Null

Copy-Item (Join-Path $BatteryHubDir 'BatteryHub.exe')            (Join-Path $payload 'BatteryHub.exe')            -Force
Copy-Item $Shim                                                  (Join-Path $payload 'headsetcontrol.exe')        -Force
Copy-Item $Original                                              (Join-Path $payload 'headsetcontrol.orig.exe')   -Force
Copy-Item (Join-Path $BatteryHubDir 'LICENSE.txt')               (Join-Path $payload 'LICENSE.txt')               -Force
Copy-Item (Join-Path $BatteryHubDir 'THIRD_PARTY_NOTICES.txt')   (Join-Path $payload 'THIRD_PARTY_NOTICES.txt')   -Force
Copy-Item (Join-Path $here '..\LICENSE')                         (Join-Path $payload 'LICENSE-FIRST-ANGEL-MOD.txt') -Force

Push-Location $here
try {
  & $Makensis /V2 /INPUTCHARSET UTF8 'first-angel.nsi'
  if ($LASTEXITCODE -ne 0) { throw "makensis failed: $LASTEXITCODE" }
} finally { Pop-Location }

Get-FileHash (Join-Path $dist 'BatteryHub-Setup-1.1.4-first-angel.exe') -Algorithm SHA256 |
  ForEach-Object { "{0}  {1}" -f $_.Hash, $_.Path }
