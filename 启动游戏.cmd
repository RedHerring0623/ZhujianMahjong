@echo off
setlocal
set "mahjong_engine=%LOCALAPPDATA%\Godot\4.7.2\Godot_v4.7.2-stable_win64.exe"
if exist "%mahjong_engine%" goto play
set "mahjong_engine=%~dp0build\windows\tools\Godot_v4.7.2-stable_win64\Godot_v4.7.2-stable_win64.exe"
if exist "%mahjong_engine%" goto play
for %%G in (godot.exe godot4.exe) do if not "%%~$PATH:G"=="" (
    set "mahjong_engine=%%~$PATH:G"
    goto play
)
echo Open client/project.godot in Godot 4 and press F6 or F5 to play.
pause
exit /b 1
:play
if not exist "%~dp0client\override.cfg" (
    >"%~dp0client\override.cfg" echo [online]
    >>"%~dp0client\override.cfg" echo server_url="http://127.0.0.1:8080"
)
start "" /wait "%mahjong_engine%" --headless --path "%~dp0client" --import
if errorlevel 1 exit /b 1
start "" "%mahjong_engine%" --debug --path "%~dp0client"
