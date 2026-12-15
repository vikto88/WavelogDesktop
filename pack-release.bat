@echo off
rem Wavelog Desktop - makes the Windows release archive after build.bat:
rem   WavelogDesktop_x.x.x_win32.zip with the folder WavelogDesktop_x.x.x inside.
rem Needs Windows 7 SP1 or newer (PowerShell), the program itself runs on XP too.
setlocal
cd /d "%~dp0"

if not exist bin\WavelogDesktop.exe (
  echo bin\WavelogDesktop.exe not found - run build.bat first.
  if not defined CI pause
  exit /b 1
)

rem the version from src\uVersion.pas:  AppVersion = '0.8.3';
set VER=
for /f "tokens=2 delims='" %%v in ('findstr /b /c:"  AppVersion =" src\uVersion.pas') do set VER=%%v
if "%VER%"=="" (
  echo Version not found in src\uVersion.pas
  if not defined CI pause
  exit /b 1
)

set N=WavelogDesktop_%VER%
if exist dist rmdir /s /q dist
mkdir dist\%N%
xcopy /E /I /Y /Q bin dist\%N% >nul
copy /Y LICENSE dist\%N%\ >nul
copy /Y README.md dist\%N%\ >nul
if exist CHANGELOG.md copy /Y CHANGELOG.md dist\%N%\ >nul
rem the OpenSSL licence must go with the OpenSSL DLLs (either file name)
if exist "OpenSSL-LICENSE.txt" copy /Y "OpenSSL-LICENSE.txt" dist\%N%\ >nul
if exist "OpenSSL License.txt" copy /Y "OpenSSL License.txt" "dist\%N%\OpenSSL-LICENSE.txt" >nul
if exist bin\libeay32.dll if not exist "dist\%N%\OpenSSL-LICENSE.txt" echo WARNING: OpenSSL DLLs without the OpenSSL licence text - put "OpenSSL License.txt" next to build.bat
rem files that must not go to other people
if exist dist\%N%\settings.ini del dist\%N%\settings.ini
if exist dist\%N%\errors.log del dist\%N%\errors.log

if exist %N%_win32.zip del %N%_win32.zip
powershell -NoProfile -Command "Compress-Archive -Path 'dist\%N%' -DestinationPath '%N%_win32.zip'"
if errorlevel 1 (
  echo Could not create the zip.
  if not defined CI pause
  exit /b 1
)
rmdir /s /q dist
echo.
echo OK: %N%_win32.zip
if not exist bin\libeay32.dll echo NOTE: no OpenSSL in bin - HTTPS will not work for the users.
if not defined CI pause
