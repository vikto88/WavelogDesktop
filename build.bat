@echo off
rem Wavelog Desktop - Windows build (32-bit, runs on XP ... Windows 11)
rem 1) Install Lazarus 2.2.6 (32-bit, with FPC 3.2.2). 2) Fix the path below if needed.
rem (GitHub Actions sets CI=true: no "pause" there)
setlocal
set LAZ=C:\lazarus

if not exist "%LAZ%\lazbuild.exe" (
  echo lazbuild.exe not found in %LAZ%
  echo Edit build.bat and set LAZ to your Lazarus folder.
  if not defined CI pause
  exit /b 1
)

rem the icon lives in icons\; Lazarus takes the project icon from the project folder
copy /Y icons\WavelogDesktop.ico WavelogDesktop.ico >nul
"%LAZ%\lazbuild.exe" --cpu=i386 --os=win32 --widgetset=win32 WavelogDesktop.lpi
set ERR=%ERRORLEVEL%
del WavelogDesktop.ico >nul 2>nul
if not "%ERR%"=="0" (
  echo.
  echo BUILD FAILED - copy the lines with "Error:" and send them to Claude.
  if not defined CI pause
  exit /b 1
)

xcopy /E /I /Y lang bin\lang >nul
if exist sqlite3.dll copy /Y sqlite3.dll bin\ >nul
if exist libeay32.dll copy /Y libeay32.dll bin\ >nul
if exist ssleay32.dll copy /Y ssleay32.dll bin\ >nul
echo.
echo OK: bin\WavelogDesktop.exe
echo For HTTPS put libeay32.dll and ssleay32.dll (OpenSSL 1.0.2u, 32-bit) next to build.bat - they are copied to bin\
echo For the local logbook (no server) sqlite3.dll is needed in bin\ (it comes with the project)
if not defined CI pause
