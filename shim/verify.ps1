# Verification suite for the headsetcontrol shim.
#   powershell -ExecutionPolicy Bypass -File verify.ps1
[CmdletBinding()]
param(
  [string]$BatteryHubDir = (Join-Path $env:LOCALAPPDATA 'Programs\BatteryHub'),
  [string]$OutDir = (Join-Path $PSScriptRoot 'verify-out')
)

$ErrorActionPreference = 'Continue'
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
Set-Location $BatteryHubDir
Remove-Item Env:HSC_SHIM_NO_DEVICE -ErrorAction SilentlyContinue
Remove-Item Env:HSC_SHIM_ORIG -ErrorAction SilentlyContinue

"### 1. battery json"
"roselink_running=" + ((Get-Process Roselink -ErrorAction SilentlyContinue | Measure-Object).Count)
$o1 = & .\headsetcontrol.exe -b -o json --timeout 1500 2>&1
"$o1"
"exit=$LASTEXITCODE"
$o1 | Out-File "$OutDir\case1_battery_json.log" -Encoding utf8

"### 2. timing (3 runs)"
$sw = 1..3 | ForEach-Object {
  $t = Measure-Command { $null = & .\headsetcontrol.exe -b -o json --timeout 1500 }
  [int]$t.TotalMilliseconds
}
"timing_ms=" + ($sw -join ',')
"timing_ms=$($sw -join ',')" | Out-File "$OutDir\case2_timing.log" -Encoding utf8

"### 3. version passthrough"
$o3 = & .\headsetcontrol.exe --version 2>&1
"$o3"; "exit=$LASTEXITCODE"
"$o3`nexit=$LASTEXITCODE" | Out-File "$OutDir\case3_version.log" -Encoding utf8

"### 4. -b text passthrough"
$o4 = & .\headsetcontrol.exe -b 2>&1
"$o4"; "exit=$LASTEXITCODE"
"$o4`nexit=$LASTEXITCODE" | Out-File "$OutDir\case4_text_passthrough.log" -Encoding utf8

"### 5. device-absent degrade path (HSC_SHIM_NO_DEVICE=1)"
$env:HSC_SHIM_NO_DEVICE = '1'
$o5 = & .\headsetcontrol.exe -b -o json --timeout 1500 2>&1
"$o5"; "exit=$LASTEXITCODE"
"$o5`nexit=$LASTEXITCODE" | Out-File "$OutDir\case5_nodevice.log" -Encoding utf8
Remove-Item Env:HSC_SHIM_NO_DEVICE

"### 6. json validity + fields"
$j = ($o1 | Out-String)
$i = $j.IndexOf('{')
if ($i -ge 0) { $j = $j.Substring($i) }
try {
  $d = $j | ConvertFrom-Json
  "device_count=$($d.device_count) devices=$($d.devices.Count)"
  foreach ($x in $d.devices) {
    "device=$($x.device) vid=$($x.id_vendor) pid=$($x.id_product) status=$($x.battery.status) level=$($x.battery.level)"
  }
} catch { "JSON PARSE FAIL: $_" }
