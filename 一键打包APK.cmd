@echo off
setlocal
pushd "%~dp0" || exit /b 1
where py.exe >nul 2>&1
if errorlevel 1 goto python
py -3 "packaging\build_android.py"
goto done
:python
python "packaging\build_android.py"
:done
set "build_status=%errorlevel%"
popd
if not "%build_status%"=="0" pause
exit /b %build_status%
