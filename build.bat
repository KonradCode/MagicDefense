@echo off
rem Budowanie gry "Magia i Miecz" przy uzyciu narzedzi z c:\lazarus4
setlocal
set LAZARUS=C:\lazarus4
set FPC=%LAZARUS%\fpc\3.2.2\bin\x86_64-win64\fpc.exe
cd /d %~dp0
if not exist build mkdir build
"%FPC%" MagiaIObrona.lpr -Fusrc -Fu%LAZARUS%\lcl\units\x86_64-win64 -Fu%LAZARUS%\lcl\units\x86_64-win64\win32 -Fu%LAZARUS%\components\lazutils\lib\x86_64-win64 -FUbuild -FE%~dp0 -oMagiaIObrona.exe
if errorlevel 1 (
  echo.
  echo BLAD: kompilacja nie powiodla sie.
  exit /b 1
)
echo.
echo OK: zbudowano MagiaIObrona.exe
