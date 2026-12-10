program WavelogDesktop;

{$mode objfpc}{$H+}

{ project resources: the application icon (icons/WavelogDesktop.ico, put next to the
  project by build.bat / build.sh while building) }
{$R *.res}

uses
  {$IFDEF UNIX}
  cthreads,
  {$ENDIF}
  Interfaces, // LCL widgetset: win32 on Windows, gtk2 on Linux
  Forms, Dialogs, SysUtils, Math,
  uTheme, uLang, uSettings, uApi, uControls, uSingle, uMain;

{ settings folder name: %LOCALAPPDATA%\WavelogDesktop, ~/.config/WavelogDesktop
  (fixed, so it does not depend on how the exe file is named) }
function AppNameForConfig: string;
begin
  Result := 'WavelogDesktop';
end;

begin
  { C libraries (sqlite3, the system libraries) expect the floating point
    exceptions to be masked, as in C programs. With Pascal's default an
    overflow inside sqlite3.dll breaks out in the middle of its code. }
  SetExceptionMask([exInvalidOp, exDenormalized, exZeroDivide, exOverflow,
    exUnderflow, exPrecision]);
  OnGetApplicationName := @AppNameForConfig;
  RequireDerivedFormResource := False; // the form is built in code, there is no .lfm
  Application.Title := 'Wavelog Desktop';
  Application.Initialize;
  LoadSettings;
  UIScale := Cfg.Scale;
  LoadLang(Cfg.Lang);
  { one copy per settings folder: a second start shows the running one }
  if not AcquireSingleInstance(ExtractFilePath(SettingsFile) + 'instance.lock') then
  begin
    ActivateOtherInstance(AppName);
    {$IFNDEF WINDOWS}
    ShowMessage(Tr('Wavelog Desktop is already running.'));
    {$ENDIF}
    Exit;
  end;
  ApplyTheme(Cfg.Dark);
  UIFontName := PickFontName;
  MonoFontName := PickMonoFontName;
  Application.CreateForm(TMainForm, MainForm);
  Application.Run;
end.
