Unicode true
Name "竹间麻将"
OutFile "${PACKAGE}"
RequestExecutionLevel user
SilentInstall silent
SetCompressor zlib

!include "FileFunc.nsh"

Section
    InitPluginsDir
    SetOutPath "$PLUGINSDIR"
    File /r "${PAYLOAD}\*"
    ${GetParameters} $0
    ClearErrors
    ExecWait '"$PLUGINSDIR\Mahjong.exe" $0' $1
    IfErrors launch_failed
    SetOutPath "$TEMP"
    SetErrorLevel $1
    Goto done
launch_failed:
    MessageBox MB_ICONSTOP "无法启动竹间麻将，请检查临时目录是否可写。"
    SetErrorLevel 1
done:
SectionEnd
