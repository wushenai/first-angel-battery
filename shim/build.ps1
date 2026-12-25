# Build the headsetcontrol shim (PyInstaller onefile).
# Usage:  powershell -ExecutionPolicy Bypass -File build.ps1
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $here

python -m PyInstaller --noconfirm --clean --onefile --console `
  --name headsetcontrol `
  --distpath "$here\dist" --workpath "$here\build" --specpath "$here" `
  --hidden-import hid `
  "$here\headsetcontrol_shim.py"
if ($LASTEXITCODE -ne 0) { throw "pyinstaller failed: $LASTEXITCODE" }

Get-FileHash "$here\dist\headsetcontrol.exe" -Algorithm SHA256 |
  ForEach-Object { "$($_.Hash)  $($_.Path)" }
