; Wavelog Desktop - the Windows installer.
; Inno Setup 5.6.1 (unicode): its setups still run on Windows XP
; (Inno Setup 6 makes setups for Vista and newer only).
; Made by make-setup.bat after build.bat:
;   ISCC /DAppVer=x.y.z setup\WavelogDesktop.iss  ->  WavelogDesktop_x.y.z_setup.exe
; The settings, the logbook and the map data are not in the program folder
; (%LOCALAPPDATA%\WavelogDesktop), so an update or removal does not touch them.
; Keep this file ASCII only: the texts come from the Inno Setup language files.

#ifndef AppVer
  #error Pass the version: ISCC /DAppVer=x.y.z setup\WavelogDesktop.iss
#endif

[Setup]
; the same AppId in every version: a new setup updates the installed program
AppId={{47A28E70-0ABD-45DC-BCC8-372F5326B9D0}
AppName=Wavelog Desktop
AppVersion={#AppVer}
AppVerName=Wavelog Desktop {#AppVer}
AppPublisher=UK8APK
AppPublisherURL=https://github.com/vikto88/WavelogDesktop
AppSupportURL=https://github.com/vikto88/WavelogDesktop/issues
AppUpdatesURL=https://github.com/vikto88/WavelogDesktop/releases
DefaultDirName={pf}\Wavelog Desktop
DefaultGroupName=Wavelog Desktop
DisableProgramGroupPage=yes
DisableDirPage=auto
AllowNoIcons=yes
MinVersion=5.1
PrivilegesRequired=admin
; the program holds this mutex while it runs: Setup asks to close it first
AppMutex=WavelogDesktop_Running
SetupIconFile=..\icons\WavelogDesktop.ico
UninstallDisplayIcon={app}\WavelogDesktop.exe
UninstallDisplayName=Wavelog Desktop
OutputDir=..
OutputBaseFilename=WavelogDesktop_{#AppVer}_setup
Compression=lzma2/max
SolidCompression=yes
ShowLanguageDialog=auto
VersionInfoVersion={#AppVer}
VersionInfoProductName=Wavelog Desktop
VersionInfoDescription=Wavelog Desktop setup

[Languages]
Name: "en"; MessagesFile: "compiler:Default.isl"
Name: "ru"; MessagesFile: "compiler:Languages\Russian.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
; everything build.bat put into bin: the exe, lang, sqlite3.dll, OpenSSL;
; never settings.ini (with it next to the exe the program becomes portable)
Source: "..\bin\*"; DestDir: "{app}"; Excludes: "settings.ini,errors.log,*.dbg"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\LICENSE"; DestDir: "{app}"; DestName: "LICENSE.txt"; Flags: ignoreversion
Source: "..\README.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\CHANGELOG.md"; DestDir: "{app}"; Flags: ignoreversion skipifsourcedoesntexist
Source: "..\OpenSSL License.txt"; DestDir: "{app}"; DestName: "OpenSSL-LICENSE.txt"; Flags: ignoreversion skipifsourcedoesntexist
Source: "..\OpenSSL-LICENSE.txt"; DestDir: "{app}"; Flags: ignoreversion skipifsourcedoesntexist

[Icons]
Name: "{group}\Wavelog Desktop"; Filename: "{app}\WavelogDesktop.exe"
Name: "{group}\{cm:UninstallProgram,Wavelog Desktop}"; Filename: "{uninstallexe}"
Name: "{commondesktop}\Wavelog Desktop"; Filename: "{app}\WavelogDesktop.exe"; Tasks: desktopicon

[Registry]
; autostart is switched on in the program (Settings); it goes away with the program
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: none; ValueName: "WavelogDesktop"; Flags: dontcreatekey uninsdeletevalue

[Run]
; postinstall: started as the user who ran Setup, not elevated
Filename: "{app}\WavelogDesktop.exe"; Description: "{cm:LaunchProgram,Wavelog Desktop}"; Flags: nowait postinstall skipifsilent
