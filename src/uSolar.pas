unit uSolar;

{ Band conditions from hamqsl.com (Paul Herrman, N0NBH):
  solar flux, A and K index, HF bands day / night (Good / Fair / Poor)
  and VHF E-skip. Downloaded in a background thread, every 30 minutes. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils;

type
  { 0 = unknown, 1 = poor, 2 = fair, 3 = good }
  TCond = 0..3;

  TSolarData = record
    Ok: Boolean;
    Sfi, AIdx, KIdx, Updated: string;
    { 80m-40m, 30m-20m, 17m-15m, 12m-10m; [group, False = day / True = night] }
    Hf: array[0..3, Boolean] of TCond;
    Es6m, Es2m: Boolean;  { E-skip open in Europe on 6 m / 2 m }
  end;

var
  Solar: TSolarData;
  SolarBusy: Boolean;

{ AOnDone runs in the main thread when new data has arrived }
procedure SolarStart(AOnDone: TNotifyEvent);
{ condition for a band name ("40m"); for 6 m / 2 m: 3 when E-skip is open, else 0 }
function BandCond(const ABand: string; ANight: Boolean): TCond;

const
  HfGroups: array[0..3] of string = ('80m-40m', '30m-20m', '17m-15m', '12m-10m');

implementation

uses
  StrUtils, fphttpclient, opensslsockets, uSettings;

type
  TSolarThread = class(TThread)
  private
    FDone: TNotifyEvent;
    FData: TSolarData;
    procedure Deliver;
  protected
    procedure Execute; override;
  public
    constructor Create(ADone: TNotifyEvent);
  end;

function Tag(const S, AName: string): string;
var
  P, Q: Integer;
begin
  Result := '';
  P := Pos('<' + AName + '>', S);
  if P = 0 then Exit;
  Inc(P, Length(AName) + 2);
  Q := Pos('</' + AName + '>', S);
  if Q > P then Result := Trim(Copy(S, P, Q - P));
end;

function CondOf(const AText: string): TCond;
begin
  if SameText(AText, 'Good') then Result := 3
  else if SameText(AText, 'Fair') then Result := 2
  else if SameText(AText, 'Poor') then Result := 1
  else Result := 0;
end;

{ <band name="80m-40m" time="day">Fair</band> }
procedure ParseBands(const S: string; var D: TSolarData);
var
  P, Q, G: Integer;
  T, Head, Val: string;
begin
  P := 1;
  while True do
  begin
    P := PosEx('<band ', S, P);
    if P = 0 then Break;
    Q := PosEx('</band>', S, P);
    if Q = 0 then Break;
    T := Copy(S, P, Q - P);
    P := Q + 7;
    Head := Copy(T, 1, Pos('>', T));
    Val := Trim(Copy(T, Pos('>', T) + 1, MaxInt));
    for G := 0 to High(HfGroups) do
      if Pos('"' + HfGroups[G] + '"', Head) > 0 then
        D.Hf[G, Pos('"night"', Head) > 0] := CondOf(Val);
  end;
end;

{ <phenomenon name="E-Skip" location="europe_6m">50MHz ES</phenomenon> }
function EsOpen(const S, ALocation: string): Boolean;
var
  P, Q: Integer;
  T: string;
begin
  Result := False;
  P := Pos('location="' + ALocation + '"', S);
  if P = 0 then Exit;
  T := Copy(S, P, 200);
  Q := Pos('>', T);
  T := Copy(T, Q + 1, Pos('<', T) - Q - 1);
  Result := (Trim(T) <> '') and (Pos('closed', LowerCase(T)) = 0);
end;

procedure Parse(const S: string; var D: TSolarData);
begin
  D := Default(TSolarData);
  D.Sfi := Tag(S, 'solarflux');
  D.AIdx := Tag(S, 'aindex');
  D.KIdx := Tag(S, 'kindex');
  D.Updated := Tag(S, 'updated');
  ParseBands(S, D);
  D.Es6m := EsOpen(S, 'europe_6m');
  D.Es2m := EsOpen(S, 'europe');
  D.Ok := D.Sfi <> '';
end;

function CacheFile: string;
begin
  Result := ExtractFilePath(SettingsFile) + 'solar.xml';
end;

constructor TSolarThread.Create(ADone: TNotifyEvent);
begin
  FDone := ADone;
  FreeOnTerminate := True;
  inherited Create(False);
end;

procedure TSolarThread.Execute;
var
  H: TFPHTTPClient;
  S: string;
begin
  FData := Default(TSolarData);
  try
    H := TFPHTTPClient.Create(nil);
    try
      H.AllowRedirect := True;
      H.IOTimeout := 20000;
      H.AddHeader('User-Agent', 'WavelogDesktop');
      { https first; plain http as a fallback for old systems (Windows XP
        cannot always agree on TLS with this server) }
      try
        S := H.Get('https://www.hamqsl.com/solarxml.php');
      except
        S := '';
      end;
      if Pos('<solarflux>', S) = 0 then
        S := H.Get('http://www.hamqsl.com/solarxml.php');
    finally
      H.Free;
    end;
    { kept for the next start: the bars show at once, before the download }
    if Pos('<solarflux>', S) > 0 then
    try
      with TStringList.Create do
      try
        Text := S;
        SaveToFile(CacheFile);
      finally
        Free;
      end;
    except
    end;
    Parse(S, FData);
  except
    FData.Ok := False;
  end;
  Synchronize(@Deliver);
end;

procedure TSolarThread.Deliver;
begin
  SolarBusy := False;
  if FData.Ok then Solar := FData;
  if FData.Ok and Assigned(FDone) then FDone(nil);
end;

procedure SolarStart(AOnDone: TNotifyEvent);
var
  L: TStringList;
begin
  if SolarBusy then Exit;
  { the first time: what was downloaded last time (if not older than 6 hours) }
  if (not Solar.Ok) and FileExists(CacheFile) and
    (Now - FileDateToDateTime(FileAge(CacheFile)) < 6 / 24) then
  begin
    L := TStringList.Create;
    try
      try
        L.LoadFromFile(CacheFile);
        Parse(L.Text, Solar);
        if Solar.Ok and Assigned(AOnDone) then AOnDone(nil);
      except
      end;
    finally
      L.Free;
    end;
  end;
  SolarBusy := True;
  TSolarThread.Create(AOnDone);
end;

function BandCond(const ABand: string; ANight: Boolean): TCond;
var
  B: string;
begin
  Result := 0;
  if not Solar.Ok then Exit;
  B := LowerCase(ABand);
  if (B = '80m') or (B = '60m') or (B = '40m') then Result := Solar.Hf[0, ANight]
  else if (B = '30m') or (B = '20m') then Result := Solar.Hf[1, ANight]
  else if (B = '17m') or (B = '15m') then Result := Solar.Hf[2, ANight]
  else if (B = '12m') or (B = '10m') then Result := Solar.Hf[3, ANight]
  else if (B = '6m') and Solar.Es6m then Result := 3
  else if (B = '2m') and Solar.Es2m then Result := 3;
end;

end.
