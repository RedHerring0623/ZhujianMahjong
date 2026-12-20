@echo off
setlocal DisableDelayedExpansion
pushd "%~dp0" || exit /b 1
set "check=import sqlite3, ssl, sys; sys.exit(sys.version_info < (3, 9))"
set "launcher=py -3"
%launcher% -c "%check%" >nul 2>&1
if not errorlevel 1 goto run
set "launcher=python"
%launcher% -c "%check%" >nul 2>&1
if not errorlevel 1 goto run
echo Python 3.9+ with SQLite and SSL is required. Install Python for Windows and enable PATH.
set "status=1"
goto done
:run
%launcher% -X utf8 -u "server\start_windows.py" %*
set "status=%errorlevel%"
:done
popd
if not "%status%"=="0" if "%~1"=="" pause
exit /b %status%
