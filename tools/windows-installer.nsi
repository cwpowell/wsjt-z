; The Windows installer, made by tools/build-windows.sh. It installs for the
; present user only, so it needs no administrator rights, and leaves any WSJT-X
; or WSJT-Z in C:\WSJT alone.

Unicode true
!include MUI2.nsh
!define NAME "WSJT-Z K4"
!define KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\WSJT-Z K4"

Name "${NAME}"
OutFile "${OUT}"
InstallDir "$LOCALAPPDATA\Programs\WSJT-Z K4"
RequestExecutionLevel user
SetCompressor /SOLID lzma

!define MUI_ICON "${ICON}"
!define MUI_UNICON "${ICON}"
!define MUI_FINISHPAGE_RUN "$INSTDIR\bin\wsjtz.exe"
!insertmacro MUI_PAGE_LICENSE "${APP}\COPYING"
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "English"

Section
  ; a running copy can't be replaced
  ClearErrors
  Delete "$INSTDIR\bin\wsjtz.exe"
  Delete "$INSTDIR\bin\wsjtx.exe"          ; its name in the first builds
  IfErrors 0 +3
    MessageBox MB_ICONSTOP "WSJT-Z K4 is running. Close it, then install again." /SD IDOK
    Abort
  RMDir /r "$INSTDIR\bin"
  RMDir /r "$INSTDIR\plugins"
  RMDir /r "$INSTDIR\share"
  SetOutPath "$INSTDIR"
  File /r "${APP}\*.*"
  SetOutPath "$INSTDIR\bin"
  CreateShortcut "$SMPROGRAMS\${NAME}.lnk" "$INSTDIR\bin\wsjtz.exe"
  CreateShortcut "$DESKTOP\${NAME}.lnk" "$INSTDIR\bin\wsjtz.exe"
  WriteUninstaller "$INSTDIR\uninstall.exe"
  WriteRegStr HKCU "${KEY}" "DisplayName" "${NAME}"
  WriteRegStr HKCU "${KEY}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "${KEY}" "DisplayIcon" "$INSTDIR\bin\wsjtz.exe"
  WriteRegStr HKCU "${KEY}" "UninstallString" '"$INSTDIR\uninstall.exe"'
SectionEnd

; settings and logs are elsewhere, and stay
Section "Uninstall"
  RMDir /r "$INSTDIR\bin"
  RMDir /r "$INSTDIR\plugins"
  RMDir /r "$INSTDIR\share"
  Delete "$INSTDIR\COPYING"
  Delete "$INSTDIR\QUICKSTART.md"
  Delete "$INSTDIR\uninstall.exe"
  RMDir "$INSTDIR"
  Delete "$SMPROGRAMS\${NAME}.lnk"
  Delete "$DESKTOP\${NAME}.lnk"
  DeleteRegKey HKCU "${KEY}"
SectionEnd
