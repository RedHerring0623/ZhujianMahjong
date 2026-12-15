@echo off
setlocal
cd /d "%~dp0"
if defined GODOT if exist "%GODOT%" goto run
set "GODOT=%LOCALAPPDATA%\Godot\4.7.2\Godot_v4.7.2-stable_win64.exe"
if exist "%GODOT%" goto run
set "GODOT=%~dp0build\windows\tools\Godot_v4.7.2-stable_win64\Godot_v4.7.2-stable_win64.exe"
if exist "%GODOT%" goto run
for %%G in (godot.exe godot4.exe) do if not "%%~$PATH:G"=="" (
    set "GODOT=%%~$PATH:G"
    goto run
)
echo Godot 4.7.2 not found. Set GODOT to its full path.
pause
exit /b 1
:run
start "" /wait "%GODOT%" --headless --path client --import
if errorlevel 1 exit /b 1
start "" "%GODOT%" --path client --script ../tools/augment_editor.gd
