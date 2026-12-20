@echo off
setlocal DisableDelayedExpansion
pushd "%~dp0" || exit /b 1
set "launcher=py -3"
%launcher% -c "import sys; sys.exit(sys.version_info < (3, 9))" >nul 2>&1
if errorlevel 1 set "launcher=python"
%launcher% -X utf8 -u "packaging\build_android_perf.py"
if errorlevel 1 goto done
%launcher% -X utf8 -u "tools\android_perf.py" %*
:done
set "status=%errorlevel%"
popd
if "%~1"=="" pause
exit /b %status%
