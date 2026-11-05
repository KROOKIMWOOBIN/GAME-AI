Unicode True
!include "MUI2.nsh"
!include "x64.nsh"
Name "잔불의 서약"
OutFile "${PROJECT_ROOT}\dist\EmberOath-Setup.exe"
InstallDir "$LOCALAPPDATA\Programs\EmberOath"
InstallDirRegKey HKCU "Software\EmberOath" "InstallDir"
RequestExecutionLevel user
ManifestDPIAware True
SetCompressor /SOLID lzma
VIProductVersion "${GAME_VERSION}.0"
VIAddVersionKey /LANG=1042 "ProductName" "잔불의 서약"
VIAddVersionKey /LANG=1042 "FileDescription" "잔불의 서약 설치 프로그램"
VIAddVersionKey /LANG=1042 "FileVersion" "${GAME_VERSION}"
VIAddVersionKey /LANG=1042 "LegalCopyright" "Ember Oath contributors"
!define MUI_ABORTWARNING
!define MUI_FINISHPAGE_RUN "$INSTDIR\EmberOath.exe"
!define MUI_FINISHPAGE_RUN_TEXT "잔불의 서약 실행"
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_COMPONENTS
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "Korean"

Function .onInit
  ${IfNot} ${RunningX64}
    MessageBox MB_ICONSTOP "64비트 Windows가 필요합니다."
    Abort
  ${EndIf}
FunctionEnd

Section "게임 파일 (필수)" MainFiles
  SectionIn RO
  SetShellVarContext current
  SetOutPath "$INSTDIR"
  File "${PROJECT_ROOT}\dist\EmberOath\EmberOath.exe"
  File "${PROJECT_ROOT}\dist\EmberOath\THIRD-PARTY-NOTICES.txt"
  File "${PROJECT_ROOT}\dist\EmberOath\FONT-LICENSE.txt"
  File "${PROJECT_ROOT}\dist\EmberOath\GODOT-LICENSE.txt"
  File "${PROJECT_ROOT}\dist\EmberOath\GODOT-COPYRIGHT.txt"
  File "${PROJECT_ROOT}\dist\EmberOath\플레이 안내.txt"
  File /oname=NSIS-LICENSE.txt "${NSISDIR}\COPYING"
  WriteUninstaller "$INSTDIR\Uninstall.exe"
  WriteRegStr HKCU "Software\EmberOath" "InstallDir" "$INSTDIR"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\EmberOath" "DisplayName" "잔불의 서약"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\EmberOath" "DisplayVersion" "${GAME_VERSION}"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\EmberOath" "Publisher" "Ember Oath"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\EmberOath" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\EmberOath" "DisplayIcon" "$INSTDIR\EmberOath.exe"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\EmberOath" "UninstallString" '$\"$INSTDIR\Uninstall.exe$\"'
  WriteRegDWORD HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\EmberOath" "NoModify" 1
  WriteRegDWORD HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\EmberOath" "NoRepair" 1
  CreateDirectory "$SMPROGRAMS\잔불의 서약"
  CreateShortcut "$SMPROGRAMS\잔불의 서약\잔불의 서약.lnk" "$INSTDIR\EmberOath.exe"
  CreateShortcut "$SMPROGRAMS\잔불의 서약\제거.lnk" "$INSTDIR\Uninstall.exe"
SectionEnd

Section "바탕화면 바로가기" DesktopShortcut
  SetShellVarContext current
  CreateShortcut "$DESKTOP\잔불의 서약.lnk" "$INSTDIR\EmberOath.exe"
SectionEnd

Section "Uninstall"
  SetShellVarContext current
  Delete "$INSTDIR\EmberOath.exe"
  Delete "$INSTDIR\THIRD-PARTY-NOTICES.txt"
  Delete "$INSTDIR\FONT-LICENSE.txt"
  Delete "$INSTDIR\GODOT-LICENSE.txt"
  Delete "$INSTDIR\GODOT-COPYRIGHT.txt"
  Delete "$INSTDIR\NSIS-LICENSE.txt"
  Delete "$INSTDIR\플레이 안내.txt"
  Delete "$INSTDIR\Uninstall.exe"
  Delete "$DESKTOP\잔불의 서약.lnk"
  Delete "$SMPROGRAMS\잔불의 서약\잔불의 서약.lnk"
  Delete "$SMPROGRAMS\잔불의 서약\제거.lnk"
  RMDir "$SMPROGRAMS\잔불의 서약"
  RMDir "$INSTDIR"
  DeleteRegKey HKCU "Software\EmberOath"
  DeleteRegKey HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\EmberOath"
  ; Godot user saves are deliberately preserved.
SectionEnd
