@echo off
rem Wavelog Desktop - the Windows installer, after build.bat:
rem   WavelogDesktop_x.x.x_setup.exe (runs on XP ... Windows 11).
rem Needs Inno Setup 5.6.1 unicode (its setups still run on XP, Inno Setup 6 needs Vista):
rem   https://files.jrsoftware.org/is/5/innosetup-5.6.1-unicode.exe
rem GitHub Actions makes the installer by itself (build-windows.yml).
setlocal
cd /d "%~dp0"

set "ISCC="
if exist "C:\is5\ISCC.exe" set "ISCC=C:\is5\ISCC.exe"
if not defined ISCC if exist "%ProgramFiles%\Inno Setup 5\ISCC.exe" set "ISCC=%ProgramFiles%\Inno Setup 5\ISCC.exe"
if not defined ISCC if exist "%ProgramFiles(x86)%\Inno Setup 5\ISCC.exe" set "ISCC=%ProgramFiles(x86)%\Inno Setup 5\ISCC.exe"
if not defined ISCC (
  echo Inno Setup 5 not found. Install innosetup-5.6.1-unicode.exe
  echo from https://files.jrsoftware.org/is/5/ - or into C:\is5
  if not defined CI pause
  exit /b 1
)

if not exist bin\WavelogDesktop.exe (
  echo bin\WavelogDesktop.exe not found - run build.bat first.
  if not defined CI pause
  exit /b 1
)
if exist bin\settings.ini echo NOTE: bin\settings.ini is not put into the installer.

rem the version from src\uVersion.pas:  AppVersion = '0.9.0';
set VER=
for /f "tokens=2 delims='" %%v in ('findstr /b /c:"  AppVersion =" src\uVersion.pas') do set VER=%%v
if "%VER%"=="" (
  echo Version not found in src\uVersion.pas
  if not defined CI pause
  exit /b 1
)

"%ISCC%" /Q /DAppVer=%VER% setup\WavelogDesktop.iss
if errorlevel 1 (
  echo.
  echo SETUP FAILED - send the lines above to Claude.
  if not defined CI pause
  exit /b 1
)
echo.
echo OK: WavelogDesktop_%VER%_setup.exe
if not exist bin\libeay32.dll echo NOTE: no OpenSSL in bin - HTTPS will not work for the users.
if not defined CI pause
