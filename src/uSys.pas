unit uSys;

{ Small OS-specific helpers: "always on top" and autostart.
  Windows: WinAPI + registry (works on XP too); Linux: freedesktop autostart. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils;

{ puts the window above all others (or back to normal).
  Windows: WinAPI; Linux (gtk2): the window manager's "keep above" }
procedure SetTopMost(AHandle: THandle; AOn: Boolean);
function GetAutostart: Boolean;
function SetAutostart(AOn: Boolean): Boolean;
{ autostart already on: point it at this exe (and drop the pre-0.5.4 entry) }
procedure RefreshAutostart;

implementation

{$IFDEF WINDOWS}
uses
  Windows, Registry;

const
  RunKey = 'Software\Microsoft\Windows\CurrentVersion\Run';
  RunName = 'WavelogDesktop';
  OldRunName = 'WavelogLaz';  { up to 0.5.3; removed when autostart is rewritten }

procedure SetTopMost(AHandle: THandle; AOn: Boolean);
var
  After: HWND;
begin
  if AHandle = 0 then Exit;
  if AOn then After := HWND_TOPMOST else After := HWND_NOTOPMOST;
  SetWindowPos(AHandle, After, 0, 0, 0, 0,
    SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE or SWP_NOOWNERZORDER);
end;

function GetAutostart: Boolean;
var
  R: TRegistry;
begin
  Result := False;
  R := TRegistry.Create(KEY_READ);
  try
    R.RootKey := HKEY_CURRENT_USER;
    if R.OpenKeyReadOnly(RunKey) then
      Result := R.ValueExists(RunName) or R.ValueExists(OldRunName);
  finally
    R.Free;
  end;
end;

function SetAutostart(AOn: Boolean): Boolean;
var
  R: TRegistry;
begin
  Result := False;
  R := TRegistry.Create(KEY_READ or KEY_WRITE);
  try
    R.RootKey := HKEY_CURRENT_USER;
    if R.OpenKey(RunKey, True) then
    begin
      if AOn then
        R.WriteString(RunName, '"' + ParamStr(0) + '"')
      else if R.ValueExists(RunName) then
        R.DeleteValue(RunName);
      if R.ValueExists(OldRunName) then R.DeleteValue(OldRunName);
      Result := True;
    end;
  finally
    R.Free;
  end;
end;

{$ELSE}

{$IFDEF LCLGTK2}
uses
  gtk2;
{$ENDIF}

procedure SetTopMost(AHandle: THandle; AOn: Boolean);
begin
  { LCL's fsStayOnTop is set only when the window is created; Cinnamon, KDE, Xfce
    and others follow the "keep above" hint, which can be changed at any time }
  {$IFDEF LCLGTK2}
  if AHandle <> 0 then
    gtk_window_set_keep_above(PGtkWindow(AHandle), AOn);
  {$ENDIF}
end;

function AutostartDir: string;
begin
  Result := GetEnvironmentVariable('XDG_CONFIG_HOME');
  if Result = '' then Result := GetEnvironmentVariable('HOME') + '/.config';
  Result := IncludeTrailingPathDelimiter(Result) + 'autostart/';
end;

function DesktopFile: string;
begin
  Result := AutostartDir + 'wavelogdesktop.desktop';
end;

{ up to 0.5.3; removed when autostart is rewritten }
function OldDesktopFile: string;
begin
  Result := AutostartDir + 'waveloglaz.desktop';
end;

function GetAutostart: Boolean;
begin
  Result := FileExists(DesktopFile) or FileExists(OldDesktopFile);
end;

function SetAutostart(AOn: Boolean): Boolean;
var
  L: TStringList;
begin
  Result := False;
  try
    if AOn then
    begin
      ForceDirectories(ExtractFilePath(DesktopFile));
      L := TStringList.Create;
      try
        L.Add('[Desktop Entry]');
        L.Add('Type=Application');
        L.Add('Name=Wavelog Desktop');
        L.Add('Exec="' + ParamStr(0) + '"');
        if FileExists(ExtractFilePath(ParamStr(0)) + 'icons/wavelogdesktop.png') then
          L.Add('Icon=' + ExtractFilePath(ParamStr(0)) + 'icons/wavelogdesktop.png');
        L.Add('StartupWMClass=WavelogDesktop');
        L.Add('X-GNOME-Autostart-enabled=true');
        L.SaveToFile(DesktopFile);
      finally
        L.Free;
      end;
    end
    else if FileExists(DesktopFile) then
      DeleteFile(DesktopFile);
    if FileExists(OldDesktopFile) then DeleteFile(OldDesktopFile);
    Result := True;
  except
    Result := False;
  end;
end;

{$ENDIF}

procedure RefreshAutostart;
begin
  try
    if GetAutostart then SetAutostart(True);
  except
  end;
end;

end.
