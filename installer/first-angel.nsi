; BatteryHub 1.1.4 + FIRST ANGEL 电量 mod 安装包（NSIS 3.x）
; 编译： "C:\Program Files (x86)\NSIS\Bin\makensis.exe" /INPUTCHARSET UTF8 first-angel.nsi
; 需要先由 build-installer.ps1 把 payload\ 填好

Unicode true
!include "MUI2.nsh"

!define APPNAME      "BatteryHub"
!define APPVER       "1.1.4"
!define PUBLISHER    "BatteryHub contributors"
!define MODVER       "1.1.4-first-angel-1.0.0"
!define UNKEY        "BatteryHubFirstAngel"
!define PAYLOAD      "payload"

Name "${APPNAME} ${APPVER} (FIRST ANGEL mod)"
OutFile "..\dist\BatteryHub-Setup-1.1.4-first-angel.exe"
InstallDir "$LOCALAPPDATA\Programs\BatteryHub"
InstallDirRegKey HKCU "Software\WirelessBattery" "InstallLocation"
RequestExecutionLevel user
ShowInstDetails show
ShowUnInstDetails show
SetCompressor /SOLID lzma

!define MUI_ABORTWARNING
!define MUI_FINISHPAGE_RUN "$INSTDIR\BatteryHub.exe"
!define MUI_FINISHPAGE_RUN_TEXT "立即启动 BatteryHub"
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "SimpChinese"

Section "BatteryHub (FIRST ANGEL mod)" SecMain
  SectionIn RO

  ; 1. 关掉正在运行的 BatteryHub，否则文件占用
  nsExec::ExecToLog 'taskkill /IM BatteryHub.exe /F'
  Pop $0

  ; 2. 目标目录里如果还留着原版 Inno Setup 的卸载器，静默退休它（避免两套卸载记录打架）
  IfFileExists "$INSTDIR\unins000.exe" 0 skip_inno
    nsExec::ExecToLog '"$INSTDIR\unins000.exe" /VERYSILENT /SUPPRESSMSGBOXES /NORESTART'
    Pop $0
    Sleep 1000
  skip_inno:

  ; 3. 落文件
  SetOutPath "$INSTDIR"
  SetOverwrite on
  File "${PAYLOAD}\BatteryHub.exe"
  File "${PAYLOAD}\headsetcontrol.exe"
  File "${PAYLOAD}\headsetcontrol.orig.exe"
  File "${PAYLOAD}\LICENSE.txt"
  File "${PAYLOAD}\THIRD_PARTY_NOTICES.txt"
  File "${PAYLOAD}\LICENSE-FIRST-ANGEL-MOD.txt"

  ; 4. 卸载器
  WriteUninstaller "$INSTDIR\uninstall.exe"

  ; 5. 注册表
  WriteRegStr HKCU "Software\WirelessBattery" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Run" "WirelessBattery" '"$INSTDIR\BatteryHub.exe"'
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\${UNKEY}" "DisplayName"     "${APPNAME} (FIRST ANGEL mod)"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\${UNKEY}" "DisplayVersion"  "${APPVER}"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\${UNKEY}" "Publisher"       "${PUBLISHER}"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\${UNKEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\${UNKEY}" "DisplayIcon"     "$INSTDIR\BatteryHub.exe"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\${UNKEY}" "UninstallString" '"$INSTDIR\uninstall.exe"'
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\${UNKEY}" "NoModify"        "1"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\${UNKEY}" "NoRepair"        "1"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\${UNKEY}" "ModVersion"      "${MODVER}"

  ; 6. 开始菜单快捷方式
  CreateDirectory "$SMPROGRAMS"
  CreateShortCut "$SMPROGRAMS\BatteryHub.lnk" "$INSTDIR\BatteryHub.exe"
SectionEnd

Section "Uninstall"
  nsExec::ExecToLog 'taskkill /IM BatteryHub.exe /F'
  Pop $0

  Delete "$INSTDIR\BatteryHub.exe"
  Delete "$INSTDIR\headsetcontrol.exe"
  Delete "$INSTDIR\headsetcontrol.orig.exe"
  Delete "$INSTDIR\LICENSE.txt"
  Delete "$INSTDIR\THIRD_PARTY_NOTICES.txt"
  Delete "$INSTDIR\LICENSE-FIRST-ANGEL-MOD.txt"
  Delete "$INSTDIR\uninstall.exe"
  Delete "$INSTDIR\unins000.exe"
  Delete "$INSTDIR\unins000.dat"
  Delete "$INSTDIR\unins000.msg"

  Delete "$SMPROGRAMS\BatteryHub.lnk"
  DeleteRegValue HKCU "Software\Microsoft\Windows\CurrentVersion\Run" "WirelessBattery"
  DeleteRegKey  HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\${UNKEY}"
  DeleteRegKey  HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\{7E0B5C2A-3F4D-4C8E-9B61-2D5A8F1C4E93}_is1"
  RMDir "$INSTDIR"
SectionEnd
