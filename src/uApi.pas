unit uApi;

{ Wavelog REST API (v1 keys and v2 tokens) + ADIF helpers.

  Which API is used is decided by the key: a token that starts with "wl2_" is an
  API v2 token (Wavelog 3.1+, sent as "Authorization: Bearer"), anything else is a
  legacy v1 key.

  HTTPS goes through OpenSSL (opensslsockets), NOT through the OS, so it also works
  on Windows XP as long as the OpenSSL DLLs lie next to the exe (see BUILD.md). }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, StrUtils, fphttpclient, opensslsockets, httpprotocol,
  fpjson, jsonparser, LazUTF8, DateUtils, uSettings, uVersion;

type
  TQso = record
    Call, QDate, QTime, Band, Mode, RstS, RstR: string;
    Name, Qth, Freq, Comment, Locator, Power, Dxcc, Country: string;
    { propagation (SAT, ES, TR ...), satellite; receive frequency / band (QO-100) }
    PropMode, SatName, FreqRx, BandRx: string;
    { confirmations received: P = paper QSL, L = LoTW, E = eQSL }
    Qsl: string;
    { zones (Wavelog sends them; locally the CQ zone comes from the country file) }
    Cqz, Ituz: string;
    { contest: ADIF contest id, exchange sent / received }
    ContestId, Stx, Srx: string;
    { paper QSL, LoTW or eQSL received }
    Confirmed: Boolean;
    { row id in the local logbook (mode without a server), 0 otherwise }
    Id: Int64;
  end;
  TQsoArray = array of TQso;

  TLookupInfo = record
    Ok: Boolean;
    Country: string;
    DxccId: Integer;
    { from earlier QSOs in your log (or the callbook, API v2) }
    Name, Grid, Qth: string;
    Cqz: Integer;   { from the country file (local logbook), 0 = unknown }
  end;

function UseV2: Boolean;
function BandFromFreq(AMHz: Double): string;
function BuildAdif(const Q: TQso): string;
function ParseAdif(const S: string): TQsoArray;
{ ADIF keeps some modes as a submode of a family: FT4 = MODE MFSK + SUBMODE FT4,
  PSK31 = PSK / PSK31, DMR = DIGITALVOICE / DMR. AMain = '' for an unknown name. }
procedure AdifModeOf(const AName: string; out AMain, ASub: string);

function ApiCheck(out Msg: string): Boolean;
function ApiPostQso(const Q: TQso; out Msg: string; out IsDupe: Boolean): Boolean;
{ ASinceId = 0: the whole log; otherwise only QSOs added on the server after that
  id (the server's own counter). ALastId: what to pass next time. }
function ApiFetchLog(ASinceId: Int64; out Qsos: TQsoArray; out ALastId: Int64;
  out Msg: string): Boolean;
{ newest first (by date and time) }
{ how many QSOs the server has: v2 - this station, v1 - the active logbook
  (the statistics call). -1 when unknown. Used to notice QSOs deleted in Wavelog. }
function ApiCountQsos(out ATotal: Int64): Boolean;
{ the rig's frequency / mode for Wavelog's CAT box and bandmap (api/radio) }
function ApiRadio(const AName: string; AHz: Int64; const AMode, APower: string;
  out Msg: string): Boolean;
procedure SortNewestFirst(const AAll: TQsoArray; out AOut: TQsoArray);
{ HTTP status of the last request in THIS thread (0 = no answer at all) }
function ApiLastStatus: Integer;
function ApiStations(AIds, ANames, AGrids: TStrings): Boolean;

var
  { station callsigns, in the order of the last ApiStations call }
  StationCalls: TStringList;
  { PC clock check: server time minus PC time in seconds (from the HTTP "Date"
    header of the last answer) and when that was measured (0 = never) }
  ServerClockDiff: Double = 0;
  ServerClockAt: TDateTime = 0;
function ApiLookup(const ACall, ABand, AMode: string; out Info: TLookupInfo): Boolean;
{ edit / delete need API v2: the QSO is found on the server by call + date + time }
function ApiUpdateQso(const AOld, ANew: TQso; out Msg: string): Boolean;
function ApiDeleteQso(const Q: TQso; out Msg: string): Boolean;

implementation

threadvar
  { set while the whole log is downloaded (in that worker thread only) }
  LongRequest: Boolean;
  LastStatus: Integer;

function ApiLastStatus: Integer;
begin
  Result := LastStatus;
end;

{ "Tue, 15 Dec 2026 05:30:00 GMT" -> UTC time; 0 when it cannot be read }
function ParseHttpDate(const S: string): TDateTime;
const
  Mon: array[1..12] of string = ('Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul',
    'Aug', 'Sep', 'Oct', 'Nov', 'Dec');
var
  L: TStringList;
  M, D, Y, H, N, Sec: Integer;
  T: string;
begin
  Result := 0;
  L := TStringList.Create;
  try
    L.Delimiter := ' ';
    L.StrictDelimiter := True;
    L.DelimitedText := Trim(S);
    if L.Count < 5 then Exit;
    D := StrToIntDef(L[1], 0);
    M := 0;
    for N := 1 to 12 do
      if SameText(L[2], Mon[N]) then M := N;
    Y := StrToIntDef(L[3], 0);
    T := L[4];
    H := StrToIntDef(Copy(T, 1, 2), -1);
    N := StrToIntDef(Copy(T, 4, 2), -1);
    Sec := StrToIntDef(Copy(T, 7, 2), -1);
    if (M = 0) or (D < 1) or (Y < 2000) or (H < 0) or (N < 0) or (Sec < 0) then Exit;
    if not TryEncodeDateTime(Y, M, D, H, N, Sec, 0, Result) then Result := 0;
  finally
    L.Free;
  end;
end;


function UseV2: Boolean;
begin
  Result := SameText(Copy(Trim(Cfg.ApiKey), 1, 4), 'wl2_');
end;

{ ---------- band ---------- }

function BandFromFreq(AMHz: Double): string;
begin
  Result := '';
  if (AMHz >= 1.8) and (AMHz <= 2.0) then Result := '160m'
  else if (AMHz >= 3.5) and (AMHz <= 4.0) then Result := '80m'
  else if (AMHz >= 5.06) and (AMHz <= 5.45) then Result := '60m'
  else if (AMHz >= 7.0) and (AMHz <= 7.3) then Result := '40m'
  else if (AMHz >= 10.1) and (AMHz <= 10.15) then Result := '30m'
  else if (AMHz >= 14.0) and (AMHz <= 14.35) then Result := '20m'
  else if (AMHz >= 18.068) and (AMHz <= 18.168) then Result := '17m'
  else if (AMHz >= 21.0) and (AMHz <= 21.45) then Result := '15m'
  else if (AMHz >= 24.89) and (AMHz <= 24.99) then Result := '12m'
  else if (AMHz >= 28.0) and (AMHz <= 29.7) then Result := '10m'
  else if (AMHz >= 50.0) and (AMHz <= 54.0) then Result := '6m'
  else if (AMHz >= 144.0) and (AMHz <= 148.0) then Result := '2m'
  else if (AMHz >= 430.0) and (AMHz <= 440.0) then Result := '70cm'
  else if (AMHz >= 1240.0) and (AMHz <= 1300.0) then Result := '23cm'
  else if (AMHz >= 2300.0) and (AMHz <= 2450.0) then Result := '13cm'
  else if (AMHz >= 10000.0) and (AMHz <= 10500.0) then Result := '3cm';
end;

{ ---------- ADIF ---------- }

function IsAscii(const S: string): Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 1 to Length(S) do
    if Ord(S[I]) > 127 then
    begin
      Result := False;
      Exit;
    end;
end;

function AF(const AName, AValue: string): string;
begin
  if AValue = '' then
    Result := ''
  else
    Result := '<' + AName + ':' + IntToStr(Length(AValue)) + '>' + AValue;
end;

{ For text fields that may hold Cyrillic: non-ASCII goes to NAME_INTL etc.
  The length of *_INTL fields is counted in characters (ADIF 3 spec). }
function AFI(const AName, AValue: string): string;
begin
  if AValue = '' then
    Result := ''
  else if IsAscii(AValue) then
    Result := AF(AName, AValue)
  else
    Result := '<' + AName + '_INTL:' + IntToStr(UTF8Length(AValue)) + '>' + AValue;
end;

const
  { submode=family (ADIF 3.1 mode table); the others are modes of their own }
  SubModes: array[0..29] of string = (
    'FT4=MFSK', 'JS8=MFSK', 'Q65=MFSK', 'FST4=MFSK', 'FST4W=MFSK', 'MFSK4=MFSK',
    'MFSK8=MFSK', 'MFSK11=MFSK', 'MFSK16=MFSK', 'MFSK22=MFSK', 'MFSK31=MFSK',
    'MFSK32=MFSK', 'MFSK64=MFSK', 'FSQCALL=MFSK',
    'PSK31=PSK', 'PSK63=PSK', 'PSK125=PSK', 'PSK250=PSK', 'BPSK31=PSK', 'QPSK31=PSK',
    'QPSK63=PSK', 'PSK10=PSK',
    'C4FM=DIGITALVOICE', 'DMR=DIGITALVOICE', 'DSTAR=DIGITALVOICE', 'FREEDV=DIGITALVOICE',
    'M17=DIGITALVOICE', 'USB=SSB', 'LSB=SSB', 'VARA HF=DYNAMIC');

procedure AdifModeOf(const AName: string; out AMain, ASub: string);
var
  I, P: Integer;
  U: string;
begin
  AMain := '';
  ASub := '';
  U := UpperCase(Trim(AName));
  for I := Low(SubModes) to High(SubModes) do
  begin
    P := Pos('=', SubModes[I]);
    if Copy(SubModes[I], 1, P - 1) = U then
    begin
      AMain := Copy(SubModes[I], P + 1, MaxInt);
      ASub := U;
      Exit;
    end;
  end;
end;

{ a family whose submode is the name people use (MFSK + FT4 -> "FT4");
  SSB + USB stays "SSB" }
function ShowSubMode(const AMain: string): Boolean;
var
  U: string;
begin
  U := UpperCase(AMain);
  Result := (U = 'MFSK') or (U = 'PSK') or (U = 'DIGITALVOICE') or (U = 'DYNAMIC');
end;

{ a contest exchange: a number goes to STX / SRX, anything else to STX_STRING / SRX_STRING }
function Exch(const AName, AValue: string): string;
var
  I: Integer;
  Num: Boolean;
begin
  Result := '';
  if AValue = '' then Exit;
  Num := Length(AValue) <= 6;
  for I := 1 to Length(AValue) do
    if not (AValue[I] in ['0'..'9']) then Num := False;
  if Num then Result := AF(AName, IntToStr(StrToIntDef(AValue, 0)))
  else Result := AF(AName + '_STRING', AValue);
end;

function YesIf(const AName: string; AYes: Boolean): string;
begin
  if AYes then Result := AF(AName, 'Y') else Result := '';
end;

function BuildAdif(const Q: TQso): string;
var
  M, Sub: string;
begin
  AdifModeOf(Q.Mode, M, Sub);
  if M = '' then
  begin
    M := Q.Mode;
    Sub := '';
  end;
  Result := AF('CALL', Q.Call) + AF('QSO_DATE', Q.QDate) + AF('TIME_ON', Q.QTime)
    + AF('BAND', Q.Band) + AF('FREQ', Q.Freq) + AF('MODE', M) + AF('SUBMODE', Sub)
    + AF('RST_SENT', Q.RstS) + AF('RST_RCVD', Q.RstR)
    + AF('GRIDSQUARE', Q.Locator) + AF('TX_PWR', Q.Power)
    + AFI('NAME', Q.Name) + AFI('QTH', Q.Qth) + AFI('COMMENT', Q.Comment)
    + AF('PROP_MODE', Q.PropMode) + AF('SAT_NAME', Q.SatName)
    + AF('FREQ_RX', Q.FreqRx) + AF('BAND_RX', Q.BandRx)
    + AF('CQZ', Q.Cqz) + AF('ITUZ', Q.Ituz) + AF('CONTEST_ID', Q.ContestId)
    + Exch('STX', Q.Stx) + Exch('SRX', Q.Srx)
    + YesIf('QSL_RCVD', Pos('P', Q.Qsl) > 0) + YesIf('LOTW_QSL_RCVD', Pos('L', Q.Qsl) > 0)
    + YesIf('EQSL_QSL_RCVD', Pos('E', Q.Qsl) > 0)
    + '<EOR>';
end;

procedure ClearQso(var Q: TQso);
begin
  Q.Call := '';
  Q.QDate := '';
  Q.QTime := '';
  Q.Band := '';
  Q.Mode := '';
  Q.RstS := '';
  Q.RstR := '';
  Q.Name := '';
  Q.Qth := '';
  Q.Freq := '';
  Q.Comment := '';
  Q.Locator := '';
  Q.Power := '';
  Q.Dxcc := '';
  Q.Country := '';
  Q.PropMode := '';
  Q.SatName := '';
  Q.FreqRx := '';
  Q.BandRx := '';
  Q.Qsl := '';
  Q.Cqz := '';
  Q.Ituz := '';
  Q.ContestId := '';
  Q.Stx := '';
  Q.Srx := '';
  Q.Confirmed := False;
  Q.Id := 0;
end;

{ number of bytes occupied by ACount UTF-8 characters starting at byte APos }
function CharsToBytes(const S: string; APos, ACount: Integer): Integer;
var
  I, Cnt: Integer;
begin
  I := APos;
  Cnt := 0;
  while (Cnt < ACount) and (I <= Length(S)) do
  begin
    Inc(I, UTF8CodepointSize(@S[I]));
    Inc(Cnt);
  end;
  Result := I - APos;
  if Result > Length(S) - APos + 1 then
    Result := Length(S) - APos + 1;
end;

procedure AssignField(var Q: TQso; const AName, AValue: string);
begin
  if AName = 'CALL' then Q.Call := AValue
  else if AName = 'QSO_DATE' then Q.QDate := AValue
  else if AName = 'TIME_ON' then Q.QTime := AValue
  else if AName = 'BAND' then Q.Band := AValue
  else if AName = 'MODE' then Q.Mode := AValue
  else if AName = 'RST_SENT' then Q.RstS := AValue
  else if AName = 'RST_RCVD' then Q.RstR := AValue
  else if AName = 'FREQ' then Q.Freq := AValue
  else if AName = 'GRIDSQUARE' then Q.Locator := AValue
  else if AName = 'TX_PWR' then Q.Power := AValue
  else if AName = 'DXCC' then Q.Dxcc := AValue
  else if (AName = 'QSL_RCVD') or (AName = 'LOTW_QSL_RCVD') or (AName = 'EQSL_QSL_RCVD') then
  begin
    if UpperCase(Trim(AValue)) = 'Y' then
    begin
      Q.Confirmed := True;
      if AName = 'QSL_RCVD' then Q.Qsl := Q.Qsl + 'P'
      else if AName = 'LOTW_QSL_RCVD' then Q.Qsl := Q.Qsl + 'L'
      else Q.Qsl := Q.Qsl + 'E';
    end;
  end
  else if AName = 'PROP_MODE' then Q.PropMode := UpperCase(Trim(AValue))
  else if AName = 'SAT_NAME' then Q.SatName := Trim(AValue)
  else if AName = 'FREQ_RX' then Q.FreqRx := AValue
  else if AName = 'BAND_RX' then Q.BandRx := LowerCase(AValue)
  else if AName = 'CQZ' then Q.Cqz := Trim(AValue)
  else if AName = 'ITUZ' then Q.Ituz := Trim(AValue)
  else if AName = 'CONTEST_ID' then Q.ContestId := Trim(AValue)
  else if (AName = 'STX') or (AName = 'STX_STRING') then
  begin
    if Q.Stx = '' then Q.Stx := Trim(AValue);
  end
  else if (AName = 'SRX') or (AName = 'SRX_STRING') then
  begin
    if Q.Srx = '' then Q.Srx := Trim(AValue);
  end
  else if (AName = 'COUNTRY') or (AName = 'COUNTRY_INTL') then
  begin
    if (AName = 'COUNTRY_INTL') or (Q.Country = '') then Q.Country := AValue;
  end
  else if (AName = 'NAME') or (AName = 'NAME_INTL') then
  begin
    if (AName = 'NAME_INTL') or (Q.Name = '') then Q.Name := AValue;
  end
  else if (AName = 'QTH') or (AName = 'QTH_INTL') then
  begin
    if (AName = 'QTH_INTL') or (Q.Qth = '') then Q.Qth := AValue;
  end
  else if (AName = 'COMMENT') or (AName = 'COMMENT_INTL') then
  begin
    if (AName = 'COMMENT_INTL') or (Q.Comment = '') then Q.Comment := AValue;
  end;
end;

function ParseAdif(const S: string): TQsoArray;
var
  P, N, Gt, Colon, C2, Len, Bytes, Cnt: Integer;
  Tag, Nm, Rest, Val, Sub: string;
  Q: TQso;
begin
  Result := nil;
  Cnt := 0;
  Sub := '';
  ClearQso(Q);
  P := 1;
  N := Length(S);
  while P <= N do
  begin
    if S[P] <> '<' then
    begin
      Inc(P);
      Continue;
    end;
    Gt := PosEx('>', S, P);
    if Gt = 0 then Break;
    Tag := Copy(S, P + 1, Gt - P - 1);
    P := Gt + 1;
    Len := 0;
    Colon := Pos(':', Tag);
    if Colon = 0 then
      Nm := UpperCase(Tag)
    else
    begin
      Nm := UpperCase(Copy(Tag, 1, Colon - 1));
      Rest := Copy(Tag, Colon + 1, MaxInt);
      C2 := Pos(':', Rest);
      if C2 > 0 then Rest := Copy(Rest, 1, C2 - 1);
      Len := StrToIntDef(Rest, 0);
    end;
    if Nm = 'EOH' then
    begin
      ClearQso(Q);
      Sub := '';
      Continue;
    end;
    if Nm = 'EOR' then
    begin
      { Wavelog sends FT4 as MODE MFSK + SUBMODE FT4 }
      if (Sub <> '') and ShowSubMode(Q.Mode) then Q.Mode := UpperCase(Sub);
      Sub := '';
      if Q.Call <> '' then
      begin
        SetLength(Result, Cnt + 1);
        Result[Cnt] := Q;
        Inc(Cnt);
      end;
      ClearQso(Q);
      Continue;
    end;
    if Len > 0 then
    begin
      if (Length(Nm) > 5) and (RightStr(Nm, 5) = '_INTL') then
        Bytes := CharsToBytes(S, P, Len)
      else
        Bytes := Len;
      Val := Copy(S, P, Bytes);
      Inc(P, Bytes);
      if Nm = 'SUBMODE' then Sub := Trim(Val)
      else AssignField(Q, Nm, Val);
    end;
  end;
end;

{ ---------- HTTP ---------- }

function BaseUrl: string;
begin
  Result := Trim(Cfg.ServerUrl);
  while (Result <> '') and (Result[Length(Result)] = '/') do
    Delete(Result, Length(Result), 1);
  if EndsText('/index.php', Result) then
    Delete(Result, Length(Result) - 9, 10);
  if (Result <> '') and (Pos('://', Result) = 0) then
    Result := 'https://' + Result;
end;

{ APath is the resource name ("qso", "lookup?callsign=..." ...), the same for v1 and v2.
  v1 key goes into the JSON body (or the path for auth/station_info), v2 token into a header. }
function ApiUrl(const APath: string): string;
begin
  if UseV2 then
    Result := BaseUrl + '/index.php/api/v2/' + APath
  else
    Result := BaseUrl + '/index.php/api/' + APath;
end;

function HttpDo(const AMethod, AUrl, ABody: string; out AResp, AMsg: string;
  out AStatus: Integer): Boolean;
var
  C: TFPHTTPClient;
  Resp, Req: TStringStream;
  SrvT, T0, Mid: TDateTime;
begin
  Result := False;
  AResp := '';
  AMsg := '';
  AStatus := 0;
  Req := nil;
  C := TFPHTTPClient.Create(nil);
  Resp := TStringStream.Create('');
  try
    try
      C.IOTimeout := Cfg.TimeoutSec * 1000;
      { the whole log: the server may need much longer than for one QSO }
      if LongRequest and (C.IOTimeout < 60000) then C.IOTimeout := 60000;
      C.AllowRedirect := True;
      C.AddHeader('User-Agent', 'WavelogDesktop/' + AppVersion);
      C.AddHeader('Accept', 'application/json');
      if UseV2 then
        C.AddHeader('Authorization', 'Bearer ' + Trim(Cfg.ApiKey));
      if ABody <> '' then
      begin
        C.AddHeader('Content-Type', 'application/json');
        Req := TStringStream.Create(ABody);
        C.RequestBody := Req;
      end;
      T0 := Now;
      C.HTTPMethod(AMethod, AUrl, Resp,
        [200, 201, 202, 204, 400, 401, 403, 404, 405, 409, 422, 429, 500]);
      AResp := Resp.DataString;
      AStatus := C.ResponseStatusCode;
      Result := True;
      { the server's clock: is the PC clock right? (FT8 needs it within a second or two) }
      { only quick answers: in a long download the header is old by the time it ends;
        the header has whole seconds, so the middle of the request is compared }
      SrvT := ParseHttpDate(C.GetHeader(C.ResponseHeaders, 'Date'));
      if (SrvT > 0) and (MilliSecondsBetween(Now, T0) < 1500) then
      begin
        Mid := LocalTimeToUniversal(T0 + (Now - T0) / 2);
        ServerClockDiff := SecondSpan(SrvT + 0.5 / 86400, Mid);
        if SrvT + 0.5 / 86400 < Mid then ServerClockDiff := -ServerClockDiff;
        ServerClockAt := Now;
      end;
    except
      on E: Exception do
        AMsg := E.Message;
    end;
    LastStatus := AStatus;
  finally
    Req.Free;
    Resp.Free;
    C.Free;
  end;
end;

function TryParseJson(const S: string): TJSONData;
begin
  try
    Result := GetJSON(S);
  except
    Result := nil;
  end;
end;

function JStr(AData: TJSONData; const AName: string): string;
var
  D: TJSONData;
begin
  Result := '';
  if AData is TJSONObject then
  begin
    D := TJSONObject(AData).Find(AName);
    if (D <> nil) and (D.JSONType in [jtString, jtNumber, jtBoolean]) then
      Result := D.AsString;
  end;
end;

{ the "data" member of a v2 answer (nil if absent) }
function JData(AData: TJSONData): TJSONData;
begin
  Result := nil;
  if AData is TJSONObject then
    Result := TJSONObject(AData).Find('data');
end;

function Shorten(const S: string): string;
begin
  Result := Trim(S);
  if Length(Result) > 200 then
    Result := Copy(Result, 1, 200) + '...';
end;

{ removes <br> and other HTML tags that Wavelog puts into its messages }
function StripHtml(const S: string): string;
var
  I: Integer;
  InTag: Boolean;
begin
  Result := '';
  InTag := False;
  for I := 1 to Length(S) do
  begin
    if S[I] = '<' then
      InTag := True
    else if S[I] = '>' then
    begin
      InTag := False;
      Result := Result + ' ';
    end
    else if not InTag then
      Result := Result + S[I];
  end;
  Result := Trim(Result);
end;

{ v2 error object: "error" with "code" and "message" inside }
function V2Error(AData: TJSONData; const ARaw: string): string;
var
  E: TJSONData;
begin
  Result := '';
  if AData is TJSONObject then
  begin
    E := TJSONObject(AData).Find('error');
    if E is TJSONObject then
    begin
      Result := JStr(E, 'message');
      if JStr(E, 'code') <> '' then
        Result := JStr(E, 'code') + ': ' + Result;
    end;
  end;
  if Result = '' then Result := Shorten(ARaw);
end;

function CheckConfigured(out Msg: string): Boolean;
begin
  Result := False;
  if BaseUrl = '' then
    Msg := 'Server URL is empty'
  else if Trim(Cfg.ApiKey) = '' then
    Msg := 'API key is empty'
  else
    Result := True;
end;

procedure SaveDebug(const AFileName, AText: string);
var
  L: TStringList;
begin
  try
    L := TStringList.Create;
    try
      L.Text := AText;
      ForceDirectories(ExtractFilePath(SettingsFile));
      L.SaveToFile(ExtractFilePath(SettingsFile) + AFileName);
    finally
      L.Free;
    end;
  except
    { debug output must never break the program }
  end;
end;

{ ---------- stations ---------- }

function ApiStations(AIds, ANames, AGrids: TStrings): Boolean;
var
  R, Err, Nm: string;
  D, Arr, Item: TJSONData;
  I, St: Integer;
begin
  Result := False;
  AIds.Clear;
  ANames.Clear;
  AGrids.Clear;
  StationCalls.Clear;
  if not CheckConfigured(Err) then Exit;
  if UseV2 then
  begin
    if not HttpDo('GET', ApiUrl('station'), '', R, Err, St) then Exit;
    D := TryParseJson(R);
    try
      Arr := JData(D);
      if (St = 200) and (Arr is TJSONArray) then
        for I := 0 to TJSONArray(Arr).Count - 1 do
        begin
          Item := TJSONArray(Arr).Items[I];
          if JStr(Item, 'id') = '' then Continue;
          Nm := JStr(Item, 'name');
          if Nm = '' then Nm := JStr(Item, 'callsign');
          AIds.Add(JStr(Item, 'id'));
          ANames.Add(Nm);
          StationCalls.Add(UpperCase(JStr(Item, 'callsign')));
          AGrids.Add(UpperCase(JStr(Item, 'gridsquare')));
        end;
    finally
      D.Free;
    end;
  end
  else
  begin
    if not HttpDo('GET', ApiUrl('station_info/' + Trim(Cfg.ApiKey)), '', R, Err, St) then Exit;
    D := TryParseJson(R);
    try
      if D is TJSONArray then
        for I := 0 to TJSONArray(D).Count - 1 do
        begin
          Item := TJSONArray(D).Items[I];
          if JStr(Item, 'station_id') = '' then Continue;
          Nm := JStr(Item, 'station_profile_name');
          if Nm = '' then Nm := JStr(Item, 'station_callsign');
          AIds.Add(JStr(Item, 'station_id'));
          ANames.Add(Nm);
          StationCalls.Add(UpperCase(JStr(Item, 'station_callsign')));
          AGrids.Add(UpperCase(JStr(Item, 'station_gridsquare')));
        end;
    finally
      D.Free;
    end;
  end;
  Result := AIds.Count > 0;
end;

{ ---------- connection test ---------- }

function ApiCheck(out Msg: string): Boolean;
var
  R, Err, Info: string;
  D: TJSONData;
  St, I: Integer;
  Ids, Names, Grids: TStringList;
begin
  Result := False;
  if not CheckConfigured(Msg) then Exit;

  if UseV2 then
  begin
    { GET /api/v2/token tells who the token belongs to; it needs no scope }
    if not HttpDo('GET', ApiUrl('token'), '', R, Err, St) then
    begin
      Msg := Err;
      Exit;
    end;
    D := TryParseJson(R);
    try
      if St <> 200 then
      begin
        Msg := V2Error(D, R);
        if St = 404 then Msg := Msg + ' (API v2 needs Wavelog 3.1 or newer)';
        Exit;
      end;
    finally
      D.Free;
    end;
    Msg := 'OK (API v2)';
  end
  else
  begin
    if not HttpDo('GET', ApiUrl('auth/' + Trim(Cfg.ApiKey)), '', R, Err, St) then
    begin
      Msg := Err;
      Exit;
    end;
    if Pos('<status>Valid</status>', R) = 0 then
    begin
      Msg := 'API key rejected: ' + Shorten(R);
      Exit;
    end;
    Msg := 'OK (API v1)';
    if Pos('<rights>r</rights>', R) > 0 then
      Msg := Msg + ' - read-only key: logging will not work';
  end;
  Result := True;

  { best effort: list station profiles so the user can pick the right ID }
  Ids := TStringList.Create;
  Names := TStringList.Create;
  Grids := TStringList.Create;
  try
    if ApiStations(Ids, Names, Grids) then
    begin
      Info := '';
      for I := 0 to Ids.Count - 1 do
        Info := Info + '  [' + Ids[I] + '] ' + Names[I];
      Msg := Msg + '. Stations:' + Info;
    end;
  finally
    Grids.Free;
    Ids.Free;
    Names.Free;
  end;
end;

{ ---------- logging a QSO ---------- }

function PostQsoV1(const Q: TQso; out Msg: string; out IsDupe: Boolean): Boolean;
var
  O: TJSONObject;
  Body, R, Err, Joined, One: string;
  D, M: TJSONData;
  I, St: Integer;
begin
  Result := False;
  IsDupe := False;
  O := TJSONObject.Create;
  try
    O.Add('key', Trim(Cfg.ApiKey));
    O.Add('station_profile_id', Trim(Cfg.StationId));
    O.Add('type', 'adif');
    O.Add('string', BuildAdif(Q));
    Body := O.AsJSON;
  finally
    O.Free;
  end;
  if not HttpDo('POST', ApiUrl('qso'), Body, R, Err, St) then
  begin
    Msg := Err;
    Exit;
  end;
  D := TryParseJson(R);
  try
    if JStr(D, 'status') = 'created' then
    begin
      Result := True;
      Msg := 'Logged';
      Exit;
    end;
    { rejected: Wavelog explains why in "messages", e.g.
      "Date/Time: ... Callsign: ... Band: 2m Duplicate for ...<br>" }
    Joined := '';
    if D is TJSONObject then
    begin
      M := TJSONObject(D).Find('messages');
      if M is TJSONArray then
        for I := 0 to TJSONArray(M).Count - 1 do
          if TJSONArray(M).Items[I].JSONType = jtString then
          begin
            One := StripHtml(TJSONArray(M).Items[I].AsString);
            if One <> '' then
            begin
              if Joined <> '' then Joined := Joined + '; ';
              Joined := Joined + One;
            end;
          end;
    end;
    IsDupe := Pos('duplicate', LowerCase(Joined)) > 0;
    if Joined <> '' then
      Msg := Joined
    else
    begin
      Msg := JStr(D, 'reason');
      if Msg = '' then Msg := Shorten(R);
    end;
  finally
    D.Free;
  end;
end;

procedure AddExch(O: TJSONObject; const AName, AValue: string);
var
  I: Integer;
  Num: Boolean;
begin
  if AValue = '' then Exit;
  Num := Length(AValue) <= 6;
  for I := 1 to Length(AValue) do
    if not (AValue[I] in ['0'..'9']) then Num := False;
  if Num then O.Add(AName, StrToIntDef(AValue, 0))
  else O.Add(AName + '_string', AValue);
end;

function PostQsoV2(const Q: TQso; out Msg: string; out IsDupe: Boolean): Boolean;
var
  O: TJSONObject;
  Body, R, Err: string;
  D: TJSONData;
  F: Double;
  Hz: Int64;
  St: Integer;
  FS: TFormatSettings;
begin
  Result := False;
  IsDupe := False;
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  F := StrToFloatDef(Q.Freq, 0, FS);
  Hz := Round(F * 1000000);
  O := TJSONObject.Create;
  try
    O.Add('station_profile_id', StrToIntDef(Trim(Cfg.StationId), 1));
    O.Add('call', Q.Call);
    O.Add('band', Q.Band);
    O.Add('mode', Q.Mode);
    if Hz > 0 then O.Add('freq', Hz);  { v2 JSON wants Hz }
    O.Add('qso_date', Copy(Q.QDate, 1, 4) + '-' + Copy(Q.QDate, 5, 2) + '-' + Copy(Q.QDate, 7, 2));
    O.Add('time_on', Q.QTime);
    if Q.RstS <> '' then O.Add('rst_sent', Q.RstS);
    if Q.RstR <> '' then O.Add('rst_rcvd', Q.RstR);
    if Q.Locator <> '' then O.Add('gridsquare', Q.Locator);
    if Q.Name <> '' then O.Add('name', Q.Name);
    if Q.Qth <> '' then O.Add('qth', Q.Qth);
    if Q.Comment <> '' then O.Add('comment', Q.Comment);
    if Q.Power <> '' then O.Add('tx_pwr', Q.Power);
    { satellite / propagation, contest (any ADIF field is taken by v2) }
    if Q.PropMode <> '' then O.Add('prop_mode', Q.PropMode);
    if Q.SatName <> '' then O.Add('sat_name', Q.SatName);
    if Q.BandRx <> '' then O.Add('band_rx', Q.BandRx);
    F := StrToFloatDef(Q.FreqRx, 0, FS);
    if F > 0 then O.Add('freq_rx', Int64(Round(F * 1000000)));
    if Q.ContestId <> '' then O.Add('contest_id', Q.ContestId);
    AddExch(O, 'stx', Q.Stx);
    AddExch(O, 'srx', Q.Srx);
    Body := O.AsJSON;
  finally
    O.Free;
  end;
  if not HttpDo('POST', ApiUrl('qso'), Body, R, Err, St) then
  begin
    Msg := Err;
    Exit;
  end;
  D := TryParseJson(R);
  try
    if (St = 201) or (St = 200) then
    begin
      Result := True;
      Msg := 'Logged';
    end
    else
    begin
      Msg := V2Error(D, R);
      IsDupe := (St = 409) or (Pos('duplicate', LowerCase(Msg)) > 0);
    end;
  finally
    D.Free;
  end;
end;

function ApiPostQso(const Q: TQso; out Msg: string; out IsDupe: Boolean): Boolean;
begin
  IsDupe := False;
  if not CheckConfigured(Msg) then
  begin
    Result := False;
    Exit;
  end;
  if UseV2 then
    Result := PostQsoV2(Q, Msg, IsDupe)
  else
    Result := PostQsoV1(Q, Msg, IsDupe);
end;

{ ---------- reading the log ---------- }

procedure AppendQsos(var AAll: TQsoArray; const AMore: TQsoArray);
var
  I, N: Integer;
begin
  N := Length(AAll);
  SetLength(AAll, N + Length(AMore));
  for I := 0 to High(AMore) do
    AAll[N + I] := AMore[I];
end;

{ newest first }
procedure SortNewestFirst(const AAll: TQsoArray; out AOut: TQsoArray);
var
  L: TStringList;
  I, K, Idx: Integer;
begin
  SetLength(AOut, 0);
  L := TStringList.Create;
  try
    for I := 0 to High(AAll) do
      L.Add(AAll[I].QDate + Copy(AAll[I].QTime + '000000', 1, 6) + '#' + Format('%.7d', [I]));
    L.Sort;
    SetLength(AOut, L.Count);
    for K := L.Count - 1 downto 0 do
    begin
      Idx := StrToIntDef(Copy(L[K], Pos('#', L[K]) + 1, 10), 0);
      AOut[L.Count - 1 - K] := AAll[Idx];
    end;
  finally
    L.Free;
  end;
end;

{ v1: POST get_contacts_adif with fetchfromid; the server gives up to 20000 QSOs
  with an id above it and the last id it sent; we ask again until nothing new comes }
function FetchV1(ASinceId: Int64; out AAll: TQsoArray; out ALastId: Int64;
  out Msg: string): Boolean;
var
  O: TJSONObject;
  Body, R, Err, Adif: string;
  D: TJSONData;
  St, Loops, Exported: Integer;
  NewId: Int64;
begin
  Result := False;
  SetLength(AAll, 0);
  ALastId := ASinceId;
  Loops := 0;
  repeat
    Inc(Loops);
    O := TJSONObject.Create;
    try
      O.Add('key', Trim(Cfg.ApiKey));
      O.Add('station_id', Trim(Cfg.StationId));
      O.Add('fetchfromid', ALastId);
      Body := O.AsJSON;
    finally
      O.Free;
    end;
    if not HttpDo('POST', ApiUrl('get_contacts_adif'), Body, R, Err, St) then
    begin
      Msg := Err;
      Exit;
    end;
    D := TryParseJson(R);
    try
      if (D = nil) or (St <> 200) or (JStr(D, 'status') = 'failed') then
      begin
        Msg := JStr(D, 'reason');
        if Msg = '' then Msg := Shorten(R);
        Exit;
      end;
      Adif := JStr(D, 'adif');
      Exported := StrToIntDef(JStr(D, 'exported_qsos'), 0);
      NewId := StrToInt64Def(JStr(D, 'lastfetchedid'), ALastId);
    finally
      D.Free;
    end;
    { "No new QSOs available": adif is null, that is not an error }
    if Adif <> '' then
      AppendQsos(AAll, ParseAdif(Adif));
    if (Exported <= 0) or (Adif = '') or (NewId <= ALastId) then Break;
    ALastId := NewId;
  until Loops >= 30;
  Result := True;
end;

{ v2: GET /qso?format=adif&since_id=N returns up to per_page QSOs in ascending id order
  together with lastfetchedid; we keep asking until nothing new comes. }
function FetchV2(ASinceId: Int64; out AAll: TQsoArray; out ALastId: Int64;
  out Msg: string): Boolean;
var
  R, Err, Adif, Url: string;
  D, Data: TJSONData;
  Exported, Loops, St: Integer;
  NewId: Int64;
begin
  Result := False;
  SetLength(AAll, 0);
  ALastId := ASinceId;
  Loops := 0;
  repeat
    Inc(Loops);
    Url := ApiUrl('qso?format=adif&per_page=5000&since_id=' + IntToStr(ALastId)
      + '&station_id=' + HTTPEncode(Trim(Cfg.StationId)));
    if not HttpDo('GET', Url, '', R, Err, St) then
    begin
      Msg := Err;
      Exit;
    end;
    D := TryParseJson(R);
    try
      if St <> 200 then
      begin
        Msg := V2Error(D, R);
        Exit;
      end;
      Data := JData(D);
      Adif := JStr(Data, 'adif');
      Exported := StrToIntDef(JStr(Data, 'exported'), 0);
      NewId := StrToInt64Def(JStr(Data, 'lastfetchedid'), ALastId);
    finally
      D.Free;
    end;
    if (Adif <> '') and (Exported > 0) then
      AppendQsos(AAll, ParseAdif(Adif));
    if (Exported <= 0) or (NewId <= ALastId) then Break;
    ALastId := NewId;
  until Loops >= 60;
  Result := True;
end;

function ApiFetchLog(ASinceId: Int64; out Qsos: TQsoArray; out ALastId: Int64;
  out Msg: string): Boolean;
var
  All: TQsoArray;
begin
  SetLength(Qsos, 0);
  ALastId := ASinceId;
  if not CheckConfigured(Msg) then
  begin
    Result := False;
    Exit;
  end;
  LongRequest := True;
  try
    if UseV2 then
      Result := FetchV2(ASinceId, All, ALastId, Msg)
    else
      Result := FetchV1(ASinceId, All, ALastId, Msg);
  finally
    LongRequest := False;
  end;
  if not Result then Exit;
  SortNewestFirst(All, Qsos);
  Msg := IntToStr(Length(Qsos)) + ' QSO';
end;

function ApiCountQsos(out ATotal: Int64): Boolean;
var
  R, Err: string;
  D, M: TJSONData;
  St: Integer;
begin
  Result := False;
  ATotal := -1;
  if (Trim(Cfg.ServerUrl) = '') or (Trim(Cfg.ApiKey) = '') then Exit;
  if UseV2 then
  begin
    { the list call gives meta.total for the filter; one row is enough }
    if not HttpDo('GET', ApiUrl('qso?limit=1&station_id=' + HTTPEncode(Trim(Cfg.StationId))),
      '', R, Err, St) then Exit;
    if St <> 200 then Exit;
    D := TryParseJson(R);
    try
      if not (D is TJSONObject) then Exit;
      M := TJSONObject(D).Find('meta');
      ATotal := StrToInt64Def(JStr(M, 'total'), -1);
    finally
      D.Free;
    end;
  end
  else
  begin
    if not HttpDo('GET', ApiUrl('statistics/' + HTTPEncode(Trim(Cfg.ApiKey))), '', R, Err, St) then Exit;
    if (St <> 200) and (St <> 201) then Exit;
    D := TryParseJson(R);
    try
      ATotal := StrToInt64Def(JStr(D, 'total_qsos'), -1);
    finally
      D.Free;
    end;
  end;
  Result := ATotal >= 0;
end;

function ApiRadio(const AName: string; AHz: Int64; const AMode, APower: string;
  out Msg: string): Boolean;
var
  O: TJSONObject;
  D: TJSONData;
  Body, R, Err: string;
  St: Integer;
  P: Double;
  FS: TFormatSettings;
begin
  Result := False;
  if not CheckConfigured(Msg) then Exit;
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  O := TJSONObject.Create;
  try
    if not UseV2 then O.Add('key', Trim(Cfg.ApiKey));
    O.Add('radio', AName);
    O.Add('frequency', AHz);
    if AMode <> '' then O.Add('mode', Copy(AMode, 1, 10));
    P := StrToFloatDef(Trim(APower), 0, FS);
    if P > 0 then O.Add('power', P);
    Body := O.AsJSON;
  finally
    O.Free;
  end;
  if not HttpDo('POST', ApiUrl('radio'), Body, R, Err, St) then
  begin
    Msg := Err;
    Exit;
  end;
  Result := (St = 200) or (St = 201);
  if Result then Exit;
  D := TryParseJson(R);
  try
    if UseV2 then
      Msg := V2Error(D, R)
    else
    begin
      Msg := JStr(D, 'reason');
      if Msg = '' then Msg := Shorten(R);
    end;
  finally
    D.Free;
  end;
  Msg := 'HTTP ' + IntToStr(St) + ': ' + Msg;
end;

{ ---------- callsign lookup ---------- }

{ Server-side lookup (Wavelog knows the DXCC list, we do not ship cty.dat).
  The raw answer is saved to lookup_last.json next to settings.ini for diagnostics. }
function ApiLookup(const ACall, ABand, AMode: string; out Info: TLookupInfo): Boolean;
var
  O: TJSONObject;
  Body, R, Err, Url: string;
  D, Data, Cb: TJSONData;
  St: Integer;
begin
  Result := False;
  Info.Ok := False;
  Info.Country := '';
  Info.DxccId := 0;
  Info.Name := '';
  Info.Grid := '';
  Info.Qth := '';
  Info.Cqz := 0;
  if not CheckConfigured(Err) then Exit;

  if UseV2 then
  begin
    { callbook=true also asks the callbook configured in Wavelog (QRZ / HamQTH) }
    { the callbook block exists only in detail=full; basic is the fallback }
    Url := ApiUrl('lookup?callsign=' + HTTPEncode(ACall)
      + '&station_ids=' + HTTPEncode(Trim(Cfg.StationId)));
    if ABand <> '' then Url := Url + '&band=' + HTTPEncode(ABand);
    if AMode <> '' then Url := Url + '&mode=' + HTTPEncode(AMode);
    if not HttpDo('GET', Url + '&detail=full&callbook=true', '', R, Err, St) then Exit;
    if St <> 200 then
      if not HttpDo('GET', Url + '&detail=basic', '', R, Err, St) then Exit;
  end
  else
  begin
    O := TJSONObject.Create;
    try
      O.Add('key', Trim(Cfg.ApiKey));
      O.Add('callsign', ACall);
      O.Add('station_ids', Trim(Cfg.StationId));
      if ABand <> '' then O.Add('band', ABand);
      if AMode <> '' then O.Add('mode', AMode);
      O.Add('callbook', 'true');
      Body := O.AsJSON;
    finally
      O.Free;
    end;
    { private_lookup also asks the callbook set up in Wavelog (QRZ / HamQTH ...);
      older servers without it: the plain lookup }
    if not HttpDo('POST', ApiUrl('private_lookup'), Body, R, Err, St) then Exit;
    if St <> 200 then
      if not HttpDo('POST', ApiUrl('lookup'), Body, R, Err, St) then Exit;
  end;

  SaveDebug('lookup_last.json', R);
  D := TryParseJson(R);
  try
    if UseV2 then Data := JData(D) else Data := D;
    Info.Country := JStr(Data, 'dxcc');
    Info.DxccId := StrToIntDef(JStr(Data, 'dxcc_id'), 0);
    { name / gridsquare / location: from your earlier QSOs with this call,
      otherwise from the callbook block below }
    Info.Name := JStr(Data, 'name');
    Info.Grid := UpperCase(JStr(Data, 'gridsquare'));
    Info.Qth := JStr(Data, 'location');
    if Info.Qth = '' then Info.Qth := JStr(Data, 'qth');
    if Data is TJSONObject then
    begin
      Cb := TJSONObject(Data).Find('callbook');
      if Cb is TJSONObject then
      begin
        if Info.Name = '' then Info.Name := JStr(Cb, 'name');
        if Info.Name = '' then Info.Name := JStr(Cb, 'fname');
        if Info.Grid = '' then Info.Grid := UpperCase(JStr(Cb, 'gridsquare'));
        if Info.Grid = '' then Info.Grid := UpperCase(JStr(Cb, 'grid'));
        if Info.Qth = '' then Info.Qth := JStr(Cb, 'qth');
        if Info.Qth = '' then Info.Qth := JStr(Cb, 'city');
        if Info.Qth = '' then Info.Qth := JStr(Cb, 'location');
      end;
    end;
    Info.Ok := (Info.Country <> '') or (Info.DxccId > 0);
    Result := Info.Ok;
  finally
    D.Free;
  end;
end;

{ ---------- edit / delete (API v2) ---------- }

function DashDate(const D: string): string;
begin
  if Length(D) = 8 then
    Result := Copy(D, 1, 4) + '-' + Copy(D, 5, 2) + '-' + Copy(D, 7, 2)
  else
    Result := D;
end;

function NeedV2(out Msg: string): Boolean;
begin
  Result := UseV2;
  if not Result then
    Msg := 'Editing and deleting need an API v2 token (wl2_...)';
end;

{ finds the server id of a QSO: same call, same date, same hh:mm (and band) }
function FindId(const Q: TQso; out AId, Msg: string): Boolean;
var
  Url, R, Err, Dt, Tm, Want, B: string;
  D, Data, Item: TJSONData;
  St, I: Integer;
begin
  Result := False;
  AId := '';
  Dt := DashDate(Q.QDate);
  Url := ApiUrl('qso?format=json&per_page=200&callsign=' + HTTPEncode(Q.Call) +
    '&qso_since=' + Dt + '&qso_until=' + Dt);
  if not HttpDo('GET', Url, '', R, Err, St) then
  begin
    Msg := Err;
    Exit;
  end;
  D := TryParseJson(R);
  try
    if St <> 200 then
    begin
      Msg := V2Error(D, R);
      Exit;
    end;
    Data := nil;
    if D is TJSONObject then Data := TJSONObject(D).Find('data');
    if not (Data is TJSONArray) then
    begin
      Msg := 'Unexpected answer: ' + Shorten(R);
      Exit;
    end;
    { "2026-06-16 17:06:00" -> compare "2026-06-16 17:06" }
    Want := Dt + ' ' + Copy(Q.QTime, 1, 2) + ':' + Copy(Q.QTime, 3, 2);
    for I := 0 to TJSONArray(Data).Count - 1 do
    begin
      Item := TJSONArray(Data).Items[I];
      if not SameText(JStr(Item, 'call'), Q.Call) then Continue;
      Tm := JStr(Item, 'qso_date');
      if Copy(Tm, 1, 16) <> Want then Continue;
      B := JStr(Item, 'band');
      if (B <> '') and (Q.Band <> '') and not SameText(B, Q.Band) then Continue;
      AId := JStr(Item, 'id');
      Break;
    end;
  finally
    D.Free;
  end;
  if AId = '' then
    Msg := 'QSO not found on the server'
  else
    Result := True;
end;

function ApiUpdateQso(const AOld, ANew: TQso; out Msg: string): Boolean;
var
  Id, Body, R, Err: string;
  O: TJSONObject;
  D: TJSONData;
  St: Integer;
  F: Double;
  FS: TFormatSettings;

  procedure Put(const AName, AOldV, ANewV: string);
  begin
    if AOldV <> ANewV then O.Add(AName, ANewV);
  end;

begin
  Result := False;
  if not NeedV2(Msg) then Exit;
  if not FindId(AOld, Id, Msg) then Exit;
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  O := TJSONObject.Create;
  try
    Put('call', AOld.Call, ANew.Call);
    Put('band', AOld.Band, ANew.Band);
    Put('mode', AOld.Mode, ANew.Mode);
    Put('rst_sent', AOld.RstS, ANew.RstS);
    Put('rst_rcvd', AOld.RstR, ANew.RstR);
    Put('gridsquare', AOld.Locator, ANew.Locator);
    Put('name', AOld.Name, ANew.Name);
    Put('qth', AOld.Qth, ANew.Qth);
    Put('comment', AOld.Comment, ANew.Comment);
    Put('tx_pwr', AOld.Power, ANew.Power);
    if AOld.Freq <> ANew.Freq then
    begin
      F := StrToFloatDef(ANew.Freq, 0, FS);
      if F > 0 then O.Add('freq', Int64(Round(F * 1000000)));
    end;
    { date and time must be sent together }
    if (AOld.QDate <> ANew.QDate) or (AOld.QTime <> ANew.QTime) then
    begin
      O.Add('qso_date', DashDate(ANew.QDate));
      O.Add('time_on', ANew.QTime);
    end;
    if O.Count = 0 then
    begin
      Msg := 'Nothing changed';
      Result := True;
      Exit;
    end;
    Body := O.AsJSON;
  finally
    O.Free;
  end;
  if not HttpDo('PATCH', ApiUrl('qso/' + Id), Body, R, Err, St) then
  begin
    Msg := Err;
    Exit;
  end;
  if (St = 200) or (St = 204) then
  begin
    Msg := 'Saved';
    Result := True;
    Exit;
  end;
  D := TryParseJson(R);
  try
    Msg := V2Error(D, R);
  finally
    D.Free;
  end;
end;

function ApiDeleteQso(const Q: TQso; out Msg: string): Boolean;
var
  Id, R, Err: string;
  D: TJSONData;
  St: Integer;
begin
  Result := False;
  if not NeedV2(Msg) then Exit;
  if not FindId(Q, Id, Msg) then Exit;
  if not HttpDo('DELETE', ApiUrl('qso/' + Id), '', R, Err, St) then
  begin
    Msg := Err;
    Exit;
  end;
  if (St = 204) or (St = 200) then
  begin
    Msg := 'Deleted';
    Result := True;
    Exit;
  end;
  D := TryParseJson(R);
  try
    Msg := V2Error(D, R);
  finally
    D.Free;
  end;
end;

initialization
  StationCalls := TStringList.Create;

finalization
  StationCalls.Free;

end.
