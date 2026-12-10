unit uSettings;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, IniFiles, uKeys;

const
  NoPos = -32000;
  { every band the program knows, in frequency order }
  BandNames = '160m,80m,60m,40m,30m,20m,17m,15m,12m,10m,6m,2m,70cm,23cm';

type
  { per-band settings: shown as a button?, calling frequency for SSB (also AM)
    and for FM, frequently used frequencies (comma separated, MHz) }
  TBandCfg = record
    Name: string;
    Enabled: Boolean;
    CallSsb: string;
    CallFm: string;
    Favs: string;
  end;
  TBandCfgArray = array of TBandCfg;

  { window position; W = 0 means "never saved" }
  TWinPos = record
    L, T, W, H: Integer;
    Max: Boolean;
    CL, CT: Integer;   { compact window left/top, NoPos = not saved }
  end;

  TAppSettings = record
    ServerUrl: string;
    ApiKey: string;
    StationId: string;
    Power: string;
    Lang: string;
    Dark: Boolean;
    TimeoutSec: Integer;
    Freq, Mode, MyGrid: string;
    Compact: Boolean;
    MapRelief: Boolean;   { satellite / relief layer on the map }
    MapGrid, MapNames: Boolean;  { map: locator grid / country names }
    { main window blocks }
    ShowPills, ShowSession, ShowGrey, ShowBandMarks: Boolean;
    { compact window: always on top, opacity 70..100 % }
    CompactTop: Boolean;
    CompactAlpha: Integer;
    { after a QSO is logged: clear the fields (each one can be kept) }
    ClearAfter, ClearCall, ClearName, ClearQth, ClearLoc, ClearComment, ClearRst: Boolean;
    Offline: Boolean;     { local SQLite logbook instead of a Wavelog server }
    LocalStation: Int64;  { selected station of the local logbook }
    Scale: Integer;        { percent: 100, 115, 130, 150 }
    AutoRefresh: Integer;  { minutes, 0 = off }
    SoundDxcc, SoundDupe: Boolean;  { beeps: new country / dupe }
    UpdateUrl: string;     { update check address, empty = off }
    SkipVersion: string;   { "skip this version" in the update window }
    Win: TWinPos;
  end;

var
  Cfg: TAppSettings;
  Bands: TBandCfgArray;

function BandIndex(const AName: string): Integer;
{ 6m, 2m, 70cm: FM and AM are offered only there }
function IsVhfBand(const AName: string): Boolean;
{ errors.log next to settings.ini }
function ErrorLogFile: string;
procedure LogError(const AMsg: string);
function SettingsFile: string;
procedure LoadSettings;
procedure SaveSettings;

implementation

const
  DefSsb: array[0..13] of string = ('1.850', '3.700', '5.357', '7.150', '',
    '14.200', '18.130', '21.300', '24.950', '28.500', '50.150', '144.300', '432.200',
    '1296.200');
  DefFm: array[0..13] of string = ('', '', '', '', '',
    '', '', '', '', '29.600', '51.000', '145.500', '433.500', '1297.500');

function BandIndex(const AName: string): Integer;
var
  I: Integer;
begin
  Result := -1;
  for I := 0 to High(Bands) do
    if SameText(Bands[I].Name, AName) then
    begin
      Result := I;
      Exit;
    end;
end;

function IsVhfBand(const AName: string): Boolean;
begin
  Result := (AName = '6m') or (AName = '2m') or (AName = '70cm') or (AName = '23cm');
end;

procedure DefaultBands;
var
  L: TStringList;
  I: Integer;
begin
  L := TStringList.Create;
  try
    L.CommaText := BandNames;
    SetLength(Bands, L.Count);
    for I := 0 to L.Count - 1 do
    begin
      Bands[I].Name := L[I];
      Bands[I].Enabled := (L[I] <> '60m');
      Bands[I].CallSsb := '';
      Bands[I].CallFm := '';
      if I <= High(DefSsb) then
      begin
        Bands[I].CallSsb := DefSsb[I];
        Bands[I].CallFm := DefFm[I];
      end;
      Bands[I].Favs := '';
    end;
  finally
    L.Free;
  end;
end;

{ [bands] 2m=1|144.300|145.550|145.500,144.300   (enabled|SSB|FM|favourites)
  The 0.3.4 format had three parts (enabled|calling|favourites): the old
  calling frequency then goes to SSB on HF and to FM on 6m and up. }
procedure ReadBand(var B: TBandCfg; const S: string);
var
  L: TStringList;
  Old: string;
begin
  if S = '' then Exit;
  L := TStringList.Create;
  try
    L.Delimiter := '|';
    L.StrictDelimiter := True;
    L.DelimitedText := S;
    if L.Count >= 1 then B.Enabled := (Trim(L[0]) = '1');
    if L.Count = 3 then
    begin
      Old := Trim(L[1]);
      if Old <> '' then
      begin
        if IsVhfBand(B.Name) then
          B.CallFm := Old
        else
          B.CallSsb := Old;
      end;
      B.Favs := Trim(L[2]);
    end
    else if L.Count >= 4 then
    begin
      B.CallSsb := Trim(L[1]);
      B.CallFm := Trim(L[2]);
      B.Favs := Trim(L[3]);
    end;
  finally
    L.Free;
  end;
end;

{ If settings.ini lies next to the exe, the program is "portable" and uses it.
  Otherwise the per-user config folder is used (AppData on Windows, ~/.config on Linux). }
{ Versions up to 0.5.3 kept the settings in a folder with the project's old
  name. On the first start the file is copied to the new folder once. }
procedure MigrateOldSettings;
const
  OldFolder = 'WavelogLaz';
var
  NewF, OldF: string;
  L: TStringList;
begin
  try
    NewF := GetAppConfigDir(False) + 'settings.ini';
    if FileExists(ExtractFilePath(ParamStr(0)) + 'settings.ini') or FileExists(NewF) then Exit;
    OldF := ExtractFilePath(ExcludeTrailingPathDelimiter(GetAppConfigDir(False))) +
      OldFolder + PathDelim + 'settings.ini';
    if not FileExists(OldF) then Exit;
    L := TStringList.Create;
    try
      L.LoadFromFile(OldF);
      ForceDirectories(GetAppConfigDir(False));
      L.SaveToFile(NewF);
    finally
      L.Free;
    end;
  except
    { nothing to migrate - start with defaults }
  end;
end;

function ErrorLogFile: string;
begin
  Result := ExtractFilePath(SettingsFile) + 'errors.log';
end;

procedure LogError(const AMsg: string);
var
  F: TextFile;
begin
  try
    ForceDirectories(ExtractFilePath(ErrorLogFile));
    AssignFile(F, ErrorLogFile);
    if FileExists(ErrorLogFile) then Append(F) else Rewrite(F);
    try
      WriteLn(F, FormatDateTime('yyyy-mm-dd hh:nn:ss', Now) + '  ' + AMsg);
    finally
      CloseFile(F);
    end;
  except
    { the log itself must never fail the program }
  end;
end;

function SettingsFile: string;
var
  Portable: string;
begin
  Portable := ExtractFilePath(ParamStr(0)) + 'settings.ini';
  if FileExists(Portable) then
    Result := Portable
  else
    Result := GetAppConfigDir(False) + 'settings.ini';
end;

procedure LoadSettings;
var
  Ini: TIniFile;
  Path, S: string;
  I: Integer;
  A: THotAction;
begin
  MigrateOldSettings;
  Path := SettingsFile;
  Cfg.ServerUrl := '';
  Cfg.ApiKey := '';
  Cfg.StationId := '1';
  Cfg.Power := '10';
  Cfg.Lang := 'ru';
  Cfg.Dark := True;
  Cfg.TimeoutSec := 10;
  Cfg.Freq := '';
  Cfg.Mode := 'SSB';
  Cfg.MyGrid := '';
  Cfg.Compact := False;
  Cfg.MapRelief := True;
  Cfg.Offline := False;
  Cfg.LocalStation := 0;
  Cfg.Scale := 100;
  Cfg.AutoRefresh := 0;
  Cfg.SoundDxcc := True;
  Cfg.MapGrid := True;
  Cfg.ShowPills := True;
  Cfg.ShowSession := True;
  Cfg.ShowGrey := True;
  Cfg.ShowBandMarks := True;
  Cfg.CompactTop := True;
  Cfg.CompactAlpha := 100;
  Cfg.ClearAfter := True;
  Cfg.ClearCall := True;
  Cfg.ClearName := True;
  Cfg.ClearQth := True;
  Cfg.ClearLoc := True;
  Cfg.ClearComment := True;
  Cfg.ClearRst := False;
  Cfg.MapNames := True;
  Cfg.SoundDupe := True;
  Cfg.UpdateUrl := 'https://api.github.com/repos/vikto88/WavelogDesktop/releases/latest';
  Cfg.Win.L := 0;
  Cfg.Win.T := 0;
  Cfg.Win.W := 0;
  Cfg.Win.H := 0;
  Cfg.Win.Max := False;
  Cfg.Win.CL := NoPos;
  Cfg.Win.CT := NoPos;
  DefaultBands;
  DefaultHotKeys;
  if not FileExists(Path) then Exit;
  Ini := TIniFile.Create(Path);
  try
    Cfg.ServerUrl := Ini.ReadString('server', 'url', Cfg.ServerUrl);
    Cfg.ApiKey := Ini.ReadString('server', 'key', Cfg.ApiKey);
    Cfg.StationId := Ini.ReadString('server', 'station', Cfg.StationId);
    Cfg.TimeoutSec := Ini.ReadInteger('server', 'timeout', Cfg.TimeoutSec);
    Cfg.AutoRefresh := Ini.ReadInteger('server', 'autorefresh', Cfg.AutoRefresh);
    Cfg.Offline := SameText(Ini.ReadString('server', 'mode', 'wavelog'), 'local');
    Cfg.Power := Ini.ReadString('station', 'power', Cfg.Power);
    Cfg.MyGrid := Ini.ReadString('station', 'grid', Cfg.MyGrid);
    Cfg.LocalStation := StrToInt64Def(Ini.ReadString('station', 'local_id', '0'), 0);
    Cfg.Freq := Ini.ReadString('station', 'freq', Cfg.Freq);
    Cfg.Mode := Ini.ReadString('station', 'mode', Cfg.Mode);
    Cfg.Lang := Ini.ReadString('ui', 'lang', Cfg.Lang);
    Cfg.Dark := Ini.ReadBool('ui', 'dark', Cfg.Dark);
    Cfg.Compact := Ini.ReadBool('ui', 'compact', Cfg.Compact);
    Cfg.MapRelief := Ini.ReadBool('ui', 'map_relief', Cfg.MapRelief);
    Cfg.SoundDxcc := Ini.ReadBool('sound', 'new_dxcc', Cfg.SoundDxcc);
    Cfg.MapGrid := Ini.ReadBool('ui', 'map_grid', Cfg.MapGrid);
    Cfg.ShowPills := Ini.ReadBool('ui', 'show_hints', Cfg.ShowPills);
    Cfg.ShowSession := Ini.ReadBool('ui', 'show_session', Cfg.ShowSession);
    Cfg.ShowGrey := Ini.ReadBool('ui', 'show_greyline', Cfg.ShowGrey);
    Cfg.ShowBandMarks := Ini.ReadBool('ui', 'show_band_conditions', Cfg.ShowBandMarks);
    Cfg.CompactTop := Ini.ReadBool('ui', 'compact_on_top', Cfg.CompactTop);
    Cfg.CompactAlpha := Ini.ReadInteger('ui', 'compact_opacity', Cfg.CompactAlpha);
    if (Cfg.CompactAlpha < 50) or (Cfg.CompactAlpha > 100) then Cfg.CompactAlpha := 100;
    Cfg.ClearAfter := Ini.ReadBool('after_qso', 'clear', Cfg.ClearAfter);
    Cfg.ClearCall := Ini.ReadBool('after_qso', 'callsign', Cfg.ClearCall);
    Cfg.ClearName := Ini.ReadBool('after_qso', 'name', Cfg.ClearName);
    Cfg.ClearQth := Ini.ReadBool('after_qso', 'qth', Cfg.ClearQth);
    Cfg.ClearLoc := Ini.ReadBool('after_qso', 'locator', Cfg.ClearLoc);
    Cfg.ClearComment := Ini.ReadBool('after_qso', 'comment', Cfg.ClearComment);
    Cfg.ClearRst := Ini.ReadBool('after_qso', 'rst', Cfg.ClearRst);
    Cfg.MapNames := Ini.ReadBool('ui', 'map_names', Cfg.MapNames);
    Cfg.SoundDupe := Ini.ReadBool('sound', 'dupe', Cfg.SoundDupe);
    Cfg.UpdateUrl := Ini.ReadString('service', 'update_url', Cfg.UpdateUrl);
    Cfg.SkipVersion := Ini.ReadString('service', 'skip_version', '');
    Cfg.Scale := Ini.ReadInteger('ui', 'scale', Cfg.Scale);
    Cfg.Win.L := Ini.ReadInteger('window', 'left', 0);
    Cfg.Win.T := Ini.ReadInteger('window', 'top', 0);
    Cfg.Win.W := Ini.ReadInteger('window', 'width', 0);
    Cfg.Win.H := Ini.ReadInteger('window', 'height', 0);
    Cfg.Win.Max := Ini.ReadBool('window', 'maximized', False);
    Cfg.Win.CL := Ini.ReadInteger('window', 'compact_left', NoPos);
    Cfg.Win.CT := Ini.ReadInteger('window', 'compact_top', NoPos);
    for I := 0 to High(Bands) do
      ReadBand(Bands[I], Ini.ReadString('bands', Bands[I].Name, ''));
    for A := Low(THotAction) to High(THotAction) do
    begin
      S := Trim(Ini.ReadString('keys', HotIni[A], ''));
      if SameText(S, 'none') then HotKeys[A] := 0
      else if S <> '' then HotKeys[A] := TextToKey(S);
    end;
  finally
    Ini.Free;
  end;
  if Cfg.TimeoutSec < 2 then Cfg.TimeoutSec := 2;
  if (Cfg.Scale < 100) or (Cfg.Scale > 200) then Cfg.Scale := 100;
  if Cfg.AutoRefresh < 0 then Cfg.AutoRefresh := 0;
end;

procedure SaveSettings;
var
  Ini: TIniFile;
  Path: string;
  I: Integer;
  A: THotAction;
begin
  Path := SettingsFile;
  ForceDirectories(ExtractFilePath(Path));
  Ini := TIniFile.Create(Path);
  try
    Ini.WriteString('server', 'url', Cfg.ServerUrl);
    Ini.WriteString('server', 'key', Cfg.ApiKey);
    Ini.WriteString('server', 'station', Cfg.StationId);
    Ini.WriteInteger('server', 'timeout', Cfg.TimeoutSec);
    Ini.WriteInteger('server', 'autorefresh', Cfg.AutoRefresh);
    if Cfg.Offline then Ini.WriteString('server', 'mode', 'local')
    else Ini.WriteString('server', 'mode', 'wavelog');
    Ini.WriteString('station', 'power', Cfg.Power);
    Ini.WriteString('station', 'grid', Cfg.MyGrid);
    Ini.WriteString('station', 'local_id', IntToStr(Cfg.LocalStation));
    Ini.WriteString('station', 'freq', Cfg.Freq);
    Ini.WriteString('station', 'mode', Cfg.Mode);
    Ini.WriteString('ui', 'lang', Cfg.Lang);
    Ini.WriteBool('ui', 'dark', Cfg.Dark);
    Ini.WriteBool('ui', 'compact', Cfg.Compact);
    Ini.WriteBool('ui', 'map_relief', Cfg.MapRelief);
    Ini.WriteBool('sound', 'new_dxcc', Cfg.SoundDxcc);
    Ini.WriteBool('ui', 'map_grid', Cfg.MapGrid);
    Ini.WriteBool('ui', 'show_hints', Cfg.ShowPills);
    Ini.WriteBool('ui', 'show_session', Cfg.ShowSession);
    Ini.WriteBool('ui', 'show_greyline', Cfg.ShowGrey);
    Ini.WriteBool('ui', 'show_band_conditions', Cfg.ShowBandMarks);
    Ini.WriteBool('ui', 'compact_on_top', Cfg.CompactTop);
    Ini.WriteInteger('ui', 'compact_opacity', Cfg.CompactAlpha);
    Ini.WriteBool('after_qso', 'clear', Cfg.ClearAfter);
    Ini.WriteBool('after_qso', 'callsign', Cfg.ClearCall);
    Ini.WriteBool('after_qso', 'name', Cfg.ClearName);
    Ini.WriteBool('after_qso', 'qth', Cfg.ClearQth);
    Ini.WriteBool('after_qso', 'locator', Cfg.ClearLoc);
    Ini.WriteBool('after_qso', 'comment', Cfg.ClearComment);
    Ini.WriteBool('after_qso', 'rst', Cfg.ClearRst);
    Ini.WriteBool('ui', 'map_names', Cfg.MapNames);
    Ini.WriteBool('sound', 'dupe', Cfg.SoundDupe);
    Ini.WriteString('service', 'update_url', Cfg.UpdateUrl);
    Ini.WriteString('service', 'skip_version', Cfg.SkipVersion);
    Ini.WriteInteger('ui', 'scale', Cfg.Scale);
    Ini.WriteInteger('window', 'left', Cfg.Win.L);
    Ini.WriteInteger('window', 'top', Cfg.Win.T);
    Ini.WriteInteger('window', 'width', Cfg.Win.W);
    Ini.WriteInteger('window', 'height', Cfg.Win.H);
    Ini.WriteBool('window', 'maximized', Cfg.Win.Max);
    Ini.WriteInteger('window', 'compact_left', Cfg.Win.CL);
    Ini.WriteInteger('window', 'compact_top', Cfg.Win.CT);
    for I := 0 to High(Bands) do
      Ini.WriteString('bands', Bands[I].Name, IntToStr(Ord(Bands[I].Enabled)) + '|' +
        Bands[I].CallSsb + '|' + Bands[I].CallFm + '|' + Bands[I].Favs);
    for A := Low(THotAction) to High(THotAction) do
      if HotKeys[A] = 0 then
        Ini.WriteString('keys', HotIni[A], 'none')
      else
        Ini.WriteString('keys', HotIni[A], KeyText(HotKeys[A]));
  finally
    Ini.Free;
  end;
end;

end.
