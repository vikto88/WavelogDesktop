@echo off
rem Wavelog Desktop - makes the Windows release archive after build.bat:
rem   WavelogDesktop_x.x.x_win32.zip with the folder WavelogDesktop_x.x.x inside.
rem Needs Windows 7 SP1 or newer (PowerShell), the program itself runs on XP too.
setlocal
cd /d "%~dp0"

if not exist bin\WavelogDesktop.exe (
  echo bin\WavelogDesktop.exe not found - run build.bat first.
  pause
  exit /b 1
)

rem the version from src\uTheme.pas:  AppVersion = '0.8.3';
set VER=
for /f "tokens=2 delims='" %%v in ('findstr /c:"AppVersion =" src\uTheme.pas') do set VER=%%v
if "%VER%"=="" (
  echo Version not found in src\uTheme.pas
  pause
  exit /b 1
)

set N=WavelogDesktop_%VER%
if exist dist rmdir /s /q dist
mkdir dist\%N%
xcopy /E /I /Y /Q bin dist\%N% >nul
copy /Y LICENSE dist\%N%\ >nul
copy /Y README.md dist\%N%\ >nul
if exist "OpenSSL-LICENSE.txt" copy /Y "OpenSSL-LICENSE.txt" dist\%N%\ >nul
rem files that must not go to other people
if exist dist\%N%\settings.ini del dist\%N%\settings.ini
if exist dist\%N%\errors.log del dist\%N%\errors.log

if exist %N%_win32.zip del %N%_win32.zip
powershell -NoProfile -Command "Compress-Archive -Path 'dist\%N%' -DestinationPath '%N%_win32.zip'"
if errorlevel 1 (
  echo Could not create the zip.
  pause
  exit /b 1
)
rmdir /s /q dist
echo.
echo OK: %N%_win32.zip
if not exist bin\libeay32.dll echo NOTE: no OpenSSL in bin - HTTPS will not work for the users.
pause
