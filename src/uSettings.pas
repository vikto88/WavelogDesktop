unit uSettings;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, IniFiles, LCLType, uKeys, uSecret;

const
  NoPos = -32000;
  { every band the program knows, in frequency order }
  BandNames = '160m,80m,60m,40m,30m,20m,17m,15m,12m,10m,6m,2m,70cm,23cm,13cm,3cm';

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

  { a mode of the main window: shown?, RST put in by default, only 6m and up }
  TModeCfg = record
    Name: string;
    Enabled: Boolean;
    Rst: string;
    VhfOnly: Boolean;
  end;
  TModeCfgArray = array of TModeCfg;

  { a template: a key puts RST and a comment into the form (empty = left alone) }
  TTplCfg = record
    Key: Word;
    Title, RstS, RstR, Comment: string;
  end;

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
    { CAT: 0 = off, 1 = hamlib rigctld, 2 = OmniRig, 3 = CI-V on a COM port }
    CatKind: Integer;
    CivPort: string;
    CivBaud, CivAddr: Integer;
    { the DTR / RTS lines of the CI-V port: power for some cables, or PTT (RTS) }
    CivDtr, CivRts: Boolean;
    CatHost: string;
    CatPort, CatRig, CatPollMs: Integer;
    CatTune: Boolean;      { band / frequency buttons tune the rig }
    CatSetMode: Boolean;   { mode buttons switch the rig's mode (SSB, CW, AM, FM) }
    CatRadio: Boolean;     { the rig's frequency also goes to Wavelog (api/radio) }
    CatRadioName: string;
    { WSJT-X / JTDX / MSHV over UDP }
    WsjtOn: Boolean;
    WsjtAddr: string;
    WsjtPort: Integer;
    WsjtAutoLog: Boolean;  { a QSO logged there is logged here at once }
    WsjtTakeCall: Boolean; { the DX call goes into the callsign field }
    WsjtFollow: Boolean;   { without CAT: frequency and mode follow WSJT-X }
    { propagation of the next QSO (SAT, ES, TR ...) and the satellite }
    PropMode, SatName: string;
    { contest: on / ADIF id / fixed exchange (empty = serial number) / next serial }
    ContestOn: Boolean;
    ContestId, ContestSent: string;
    ContestNext: Integer;
    { DX cluster (telnet) }
    ClusterOn: Boolean;
    ClusterHost: string;
    ClusterPort: Integer;
    ClusterCall: string;   { login; empty = the station callsign }
    ClusterCmd: string;    { sent after the login, e.g. sh/dx 30 }
    SkipVersion: string;   { "skip this version" in the update window }
    Win: TWinPos;
  end;

const
  ModeSlots = 24;   { places on the "Modes" tab }
  TplCount = 8;

var
  Cfg: TAppSettings;
  Bands: TBandCfgArray;
  Modes: TModeCfgArray;
  Tpls: array[0..TplCount - 1] of TTplCfg;

function BandIndex(const AName: string): Integer;
{ 6m, 2m, 70cm: FM and AM are offered only there }
function IsVhfBand(const AName: string): Boolean;
{ errors.log next to settings.ini }
function ErrorLogFile: string;
procedure LogError(const AMsg: string);
function SettingsFile: string;
{ settings.ini lies next to the exe (a flash drive): the key must work on any PC }
function IsPortable: Boolean;
{ modes shown on the main window for a band ('' = HF) }
function ModeList(const ABand: string): string;
{ default RST of a mode ('' when unknown) }
function ModeRst(const AName: string): string;
procedure DefaultModes;
procedure DefaultBands;
procedure LoadSettings;
procedure SaveSettings;

implementation

const
  DefSsb: array[0..15] of string = ('1.850', '3.700', '5.357', '7.150', '',
    '14.200', '18.130', '21.300', '24.950', '28.500', '50.150', '144.300', '432.200',
    '1296.200', '2320.200', '10368.200');
  DefFm: array[0..15] of string = ('', '', '', '', '',
    '', '', '', '', '29.600', '51.000', '145.500', '433.500', '1297.500', '', '');

procedure DefaultModes;
const
  { name|shown|RST|only 6m and up }
  Def: array[0..23] of string = ('SSB|1|59|0', 'CW|1|599|0', 'FT8|1|-10|0', 'FT4|1|-10|0',
    'FM|1|59|1', 'AM|1|59|1', 'RTTY|1|599|0', 'PSK31|1|599|0', 'JS8|0|-10|0', 'Q65|0|-10|0',
    'FST4|0|-10|0', 'MSK144|0|-10|1', 'JT65|0|-10|0', 'JT9|0|-10|0', 'OLIVIA|0|599|0',
    'MFSK16|0|599|0', 'PSK63|0|599|0', 'SSTV|0|595|0', 'DMR|0|59|1', 'C4FM|0|59|1',
    'DSTAR|0|59|1', 'FREEDV|0|59|0', 'HELL|0|599|0', 'CONTESTI|0|599|0');
var
  I: Integer;
  L: TStringList;
begin
  SetLength(Modes, Length(Def));
  L := TStringList.Create;
  try
    L.Delimiter := '|';
    L.StrictDelimiter := True;
    for I := 0 to High(Def) do
    begin
      L.DelimitedText := Def[I];
      Modes[I].Name := L[0];
      Modes[I].Enabled := (L[1] = '1');
      Modes[I].Rst := L[2];
      Modes[I].VhfOnly := (L[3] = '1');
    end;
  finally
    L.Free;
  end;
end;

function ModeList(const ABand: string): string;
var
  I: Integer;
  Vhf: Boolean;
begin
  Result := '';
  Vhf := IsVhfBand(ABand);
  for I := 0 to High(Modes) do
    if Modes[I].Enabled and (Modes[I].Name <> '') and (Vhf or not Modes[I].VhfOnly) then
    begin
      if Result <> '' then Result := Result + ',';
      Result := Result + Modes[I].Name;
    end;
  if Result = '' then Result := 'SSB';  { never an empty row }
end;

function ModeRst(const AName: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to High(Modes) do
    if SameText(Modes[I].Name, AName) then
    begin
      Result := Modes[I].Rst;
      Exit;
    end;
end;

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
  Result := (AName = '6m') or (AName = '2m') or (AName = '70cm') or (AName = '23cm') or
    (AName = '13cm') or (AName = '3cm');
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
      { 60m and the microwave bands (13cm, 3cm: QO-100) only when asked for }
      Bands[I].Enabled := (L[I] <> '60m') and (L[I] <> '13cm') and (L[I] <> '3cm');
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

function IsPortable: Boolean;
begin
  Result := FileExists(ExtractFilePath(ParamStr(0)) + 'settings.ini');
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
  KeyOk: Boolean;
  I, N: Integer;
  A: THotAction;
  L: TStringList;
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
  Cfg.CatKind := 0;
  {$IFDEF WINDOWS}
  Cfg.CivPort := 'COM3';
  {$ELSE}
  Cfg.CivPort := '/dev/ttyUSB0';
  {$ENDIF}
  Cfg.CivBaud := 19200;
  Cfg.CivAddr := $94;  { IC-7300 }
  { RTS is PTT on many interfaces: off unless asked; DTR feeds some cables }
  Cfg.CivDtr := True;
  Cfg.CivRts := False;
  Cfg.CatHost := '127.0.0.1';
  Cfg.CatPort := 4532;
  Cfg.CatRig := 1;
  Cfg.CatPollMs := 1000;
  Cfg.CatTune := True;
  Cfg.CatSetMode := True;
  Cfg.CatRadio := True;
  Cfg.CatRadioName := 'Wavelog Desktop';
  Cfg.WsjtOn := False;
  Cfg.WsjtAddr := '127.0.0.1';
  Cfg.WsjtPort := 2237;
  Cfg.WsjtAutoLog := True;
  Cfg.WsjtTakeCall := True;
  Cfg.WsjtFollow := True;
  Cfg.PropMode := '';
  Cfg.SatName := 'QO-100';
  Cfg.ContestOn := False;
  Cfg.ContestId := '';
  Cfg.ContestSent := '';
  Cfg.ContestNext := 1;
  Cfg.ClusterOn := False;
  { a DXSpider node on 7300: port 23 (telnet) is closed by some providers }
  Cfg.ClusterHost := 'dxc.n2ki.com';
  Cfg.ClusterPort := 7300;
  Cfg.ClusterCall := '';
  Cfg.ClusterCmd := '';
  Cfg.Win.L := 0;
  Cfg.Win.T := 0;
  Cfg.Win.W := 0;
  Cfg.Win.H := 0;
  Cfg.Win.Max := False;
  Cfg.Win.CL := NoPos;
  Cfg.Win.CT := NoPos;
  DefaultBands;
  DefaultHotKeys;
  DefaultModes;
  for I := 0 to TplCount - 1 do
  begin
    Tpls[I].Key := KShift or (VK_F1 + I);
    Tpls[I].Title := '';
    Tpls[I].RstS := '';
    Tpls[I].RstR := '';
    Tpls[I].Comment := '';
  end;
  if not FileExists(Path) then Exit;
  Ini := TIniFile.Create(Path);
  try
    Cfg.ServerUrl := Ini.ReadString('server', 'url', Cfg.ServerUrl);
    { the key: protected (Windows DPAPI, installed program), hidden (portable,
      Linux) or plain (versions up to 0.8.x); a protected key of another
      Windows user / PC cannot be read: then it has to be entered again }
    KeyOk := False;
    S := Ini.ReadString('server', 'key_protected', '');
    if S <> '' then
    begin
      S := UnprotectText(S, KeyOk);
      if KeyOk then Cfg.ApiKey := S;
    end;
    if not KeyOk then
    begin
      S := Ini.ReadString('server', 'key_hidden', '');
      if S <> '' then
      begin
        S := UnhideText(S, KeyOk);
        if KeyOk then Cfg.ApiKey := S;
      end;
    end;
    if not KeyOk then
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
    S := LowerCase(Ini.ReadString('cat', 'kind', 'off'));
    if S = 'rigctld' then Cfg.CatKind := 1
    else if S = 'omnirig' then Cfg.CatKind := 2
    else if S = 'civ' then Cfg.CatKind := 3
    else Cfg.CatKind := 0;
    Cfg.CatHost := Ini.ReadString('cat', 'host', Cfg.CatHost);
    Cfg.CivPort := Ini.ReadString('cat', 'civ_port', Cfg.CivPort);
    Cfg.CivBaud := Ini.ReadInteger('cat', 'civ_baud', Cfg.CivBaud);
    Cfg.CivAddr := StrToIntDef('$' + Trim(Ini.ReadString('cat', 'civ_address', '94')), $94);
    Cfg.CivDtr := Ini.ReadBool('cat', 'civ_dtr', Cfg.CivDtr);
    Cfg.CivRts := Ini.ReadBool('cat', 'civ_rts', Cfg.CivRts);
    Cfg.CatPort := Ini.ReadInteger('cat', 'port', Cfg.CatPort);
    Cfg.CatRig := Ini.ReadInteger('cat', 'omnirig_rig', Cfg.CatRig);
    Cfg.CatPollMs := Ini.ReadInteger('cat', 'poll_ms', Cfg.CatPollMs);
    Cfg.CatTune := Ini.ReadBool('cat', 'tune', Cfg.CatTune);
    Cfg.CatSetMode := Ini.ReadBool('cat', 'set_mode', Cfg.CatSetMode);
    Cfg.CatRadio := Ini.ReadBool('cat', 'wavelog_radio', Cfg.CatRadio);
    Cfg.CatRadioName := Ini.ReadString('cat', 'radio_name', Cfg.CatRadioName);
    Cfg.WsjtOn := Ini.ReadBool('wsjtx', 'enabled', Cfg.WsjtOn);
    Cfg.WsjtAddr := Ini.ReadString('wsjtx', 'address', Cfg.WsjtAddr);
    Cfg.WsjtPort := Ini.ReadInteger('wsjtx', 'port', Cfg.WsjtPort);
    Cfg.WsjtAutoLog := Ini.ReadBool('wsjtx', 'auto_log', Cfg.WsjtAutoLog);
    Cfg.WsjtTakeCall := Ini.ReadBool('wsjtx', 'take_call', Cfg.WsjtTakeCall);
    Cfg.WsjtFollow := Ini.ReadBool('wsjtx', 'follow', Cfg.WsjtFollow);
    Cfg.PropMode := Ini.ReadString('station', 'prop_mode', Cfg.PropMode);
    Cfg.SatName := Ini.ReadString('station', 'sat_name', Cfg.SatName);
    Cfg.ContestOn := Ini.ReadBool('contest', 'enabled', Cfg.ContestOn);
    Cfg.ContestId := Ini.ReadString('contest', 'id', Cfg.ContestId);
    Cfg.ContestSent := Ini.ReadString('contest', 'sent', Cfg.ContestSent);
    Cfg.ContestNext := Ini.ReadInteger('contest', 'next_serial', Cfg.ContestNext);
    Cfg.ClusterOn := Ini.ReadBool('cluster', 'enabled', Cfg.ClusterOn);
    Cfg.ClusterHost := Ini.ReadString('cluster', 'host', Cfg.ClusterHost);
    Cfg.ClusterPort := Ini.ReadInteger('cluster', 'port', Cfg.ClusterPort);
    Cfg.ClusterCall := Ini.ReadString('cluster', 'callsign', Cfg.ClusterCall);
    Cfg.ClusterCmd := Ini.ReadString('cluster', 'commands', Cfg.ClusterCmd);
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
    { [modes] count=N, m1=SSB|1|59|0 ... in the order of the buttons }
    N := Ini.ReadInteger('modes', 'count', -1);
    if N >= 0 then
    begin
      if N > ModeSlots then N := ModeSlots;
      SetLength(Modes, 0);
      L := TStringList.Create;
      try
        L.Delimiter := '|';
        L.StrictDelimiter := True;
        for I := 1 to N do
        begin
          L.DelimitedText := Ini.ReadString('modes', 'm' + IntToStr(I), '');
          if (L.Count < 1) or (Trim(L[0]) = '') then Continue;
          SetLength(Modes, Length(Modes) + 1);
          with Modes[High(Modes)] do
          begin
            Name := UpperCase(Trim(L[0]));
            Enabled := (L.Count < 2) or (Trim(L[1]) = '1');
            if L.Count >= 3 then Rst := Trim(L[2]) else Rst := '59';
            VhfOnly := (L.Count >= 4) and (Trim(L[3]) = '1');
          end;
        end;
      finally
        L.Free;
      end;
      if Length(Modes) = 0 then DefaultModes;
    end;
    for I := 0 to TplCount - 1 do
    begin
      S := Trim(Ini.ReadString('templates', 'key' + IntToStr(I + 1), ''));
      if SameText(S, 'none') then Tpls[I].Key := 0
      else if S <> '' then Tpls[I].Key := TextToKey(S);
      Tpls[I].Title := Ini.ReadString('templates', 'title' + IntToStr(I + 1), '');
      Tpls[I].RstS := Ini.ReadString('templates', 'rst_sent' + IntToStr(I + 1), '');
      Tpls[I].RstR := Ini.ReadString('templates', 'rst_rcvd' + IntToStr(I + 1), '');
      Tpls[I].Comment := Ini.ReadString('templates', 'comment' + IntToStr(I + 1), '');
    end;
  finally
    Ini.Free;
  end;
  if Cfg.TimeoutSec < 2 then Cfg.TimeoutSec := 2;
  if (Cfg.Scale < 100) or (Cfg.Scale > 200) then Cfg.Scale := 100;
  if Cfg.AutoRefresh < 0 then Cfg.AutoRefresh := 0;
  if (Cfg.CatPort <= 0) or (Cfg.CatPort > 65535) then Cfg.CatPort := 4532;
  if (Cfg.CatRig < 1) or (Cfg.CatRig > 2) then Cfg.CatRig := 1;
  if (Cfg.CivAddr < 1) or (Cfg.CivAddr > $FF) then Cfg.CivAddr := $94;
  if Cfg.CivBaud < 1200 then Cfg.CivBaud := 19200;
  if Cfg.CatPollMs < 200 then Cfg.CatPollMs := 200;
  if (Cfg.WsjtPort <= 0) or (Cfg.WsjtPort > 65535) then Cfg.WsjtPort := 2237;
  if Trim(Cfg.CatRadioName) = '' then Cfg.CatRadioName := 'Wavelog Desktop';
  if Cfg.ContestNext < 1 then Cfg.ContestNext := 1;
  if (Cfg.ClusterPort <= 0) or (Cfg.ClusterPort > 65535) then Cfg.ClusterPort := 23;
end;

procedure SaveSettings;
var
  Ini: TIniFile;
  Path, S: string;
  I: Integer;
  A: THotAction;
begin
  Path := SettingsFile;
  ForceDirectories(ExtractFilePath(Path));
  Ini := TIniFile.Create(Path);
  try
    Ini.WriteString('server', 'url', Cfg.ServerUrl);
    { the key is never written as plain text: the installed Windows program
      protects it with DPAPI (this Windows user only); a portable copy (flash
      drive) and Linux hide it, so it works on any PC }
    if IsPortable then S := '' else S := ProtectText(Cfg.ApiKey);
    if S <> '' then
    begin
      Ini.WriteString('server', 'key_protected', S);
      Ini.DeleteKey('server', 'key_hidden');
    end
    else
    begin
      Ini.WriteString('server', 'key_hidden', HideText(Cfg.ApiKey));
      Ini.DeleteKey('server', 'key_protected');
    end;
    Ini.DeleteKey('server', 'key');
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
    case Cfg.CatKind of
      1: Ini.WriteString('cat', 'kind', 'rigctld');
      2: Ini.WriteString('cat', 'kind', 'omnirig');
      3: Ini.WriteString('cat', 'kind', 'civ');
    else
      Ini.WriteString('cat', 'kind', 'off');
    end;
    Ini.WriteString('cat', 'host', Cfg.CatHost);
    Ini.WriteString('cat', 'civ_port', Cfg.CivPort);
    Ini.WriteInteger('cat', 'civ_baud', Cfg.CivBaud);
    Ini.WriteString('cat', 'civ_address', IntToHex(Cfg.CivAddr, 2));
    Ini.WriteBool('cat', 'civ_dtr', Cfg.CivDtr);
    Ini.WriteBool('cat', 'civ_rts', Cfg.CivRts);
    Ini.WriteInteger('cat', 'port', Cfg.CatPort);
    Ini.WriteInteger('cat', 'omnirig_rig', Cfg.CatRig);
    Ini.WriteInteger('cat', 'poll_ms', Cfg.CatPollMs);
    Ini.WriteBool('cat', 'tune', Cfg.CatTune);
    Ini.WriteBool('cat', 'set_mode', Cfg.CatSetMode);
    Ini.WriteBool('cat', 'wavelog_radio', Cfg.CatRadio);
    Ini.WriteString('cat', 'radio_name', Cfg.CatRadioName);
    Ini.WriteBool('wsjtx', 'enabled', Cfg.WsjtOn);
    Ini.WriteString('wsjtx', 'address', Cfg.WsjtAddr);
    Ini.WriteInteger('wsjtx', 'port', Cfg.WsjtPort);
    Ini.WriteBool('wsjtx', 'auto_log', Cfg.WsjtAutoLog);
    Ini.WriteBool('wsjtx', 'take_call', Cfg.WsjtTakeCall);
    Ini.WriteBool('wsjtx', 'follow', Cfg.WsjtFollow);
    Ini.WriteString('station', 'prop_mode', Cfg.PropMode);
    Ini.WriteString('station', 'sat_name', Cfg.SatName);
    Ini.WriteBool('contest', 'enabled', Cfg.ContestOn);
    Ini.WriteString('contest', 'id', Cfg.ContestId);
    Ini.WriteString('contest', 'sent', Cfg.ContestSent);
    Ini.WriteInteger('contest', 'next_serial', Cfg.ContestNext);
    Ini.WriteBool('cluster', 'enabled', Cfg.ClusterOn);
    Ini.WriteString('cluster', 'host', Cfg.ClusterHost);
    Ini.WriteInteger('cluster', 'port', Cfg.ClusterPort);
    Ini.WriteString('cluster', 'callsign', Cfg.ClusterCall);
    Ini.WriteString('cluster', 'commands', Cfg.ClusterCmd);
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
    Ini.EraseSection('modes');
    Ini.WriteInteger('modes', 'count', Length(Modes));
    for I := 0 to High(Modes) do
      Ini.WriteString('modes', 'm' + IntToStr(I + 1), Modes[I].Name + '|' +
        IntToStr(Ord(Modes[I].Enabled)) + '|' + Modes[I].Rst + '|' +
        IntToStr(Ord(Modes[I].VhfOnly)));
    for I := 0 to TplCount - 1 do
    begin
      if Tpls[I].Key = 0 then Ini.WriteString('templates', 'key' + IntToStr(I + 1), 'none')
      else Ini.WriteString('templates', 'key' + IntToStr(I + 1), KeyText(Tpls[I].Key));
      Ini.WriteString('templates', 'title' + IntToStr(I + 1), Tpls[I].Title);
      Ini.WriteString('templates', 'rst_sent' + IntToStr(I + 1), Tpls[I].RstS);
      Ini.WriteString('templates', 'rst_rcvd' + IntToStr(I + 1), Tpls[I].RstR);
      Ini.WriteString('templates', 'comment' + IntToStr(I + 1), Tpls[I].Comment);
    end;
  finally
    Ini.Free;
  end;
  { Linux: settings.ini (with the key) for its owner only }
  PrivateFile(Path);
end;

end.
