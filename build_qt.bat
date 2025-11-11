@echo off
call "C:\Program Files (x86)\Microsoft Visual Studio\2019\Community\VC\Auxiliary\Build\vcvarsall.bat" x64
cd /d "e:\skj\buddy\Mahjong"
"C:\Qt\Qt\5.15.2\msvc2019_64\bin\qmake.exe" MahjongGame.pro
nmake
pause
