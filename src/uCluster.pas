unit uCluster;

{ DX cluster over telnet (DXSpider, CC Cluster, AR-Cluster, the Reverse Beacon
  Network). A thread keeps the connection, logs in with the callsign, sends the
  commands of the settings and hands every spot to the main thread.

  A live spot:
    DX de UA9XXX:    14025.0  RK3ABC       CW 599                        1234Z
  a line of "sh/dx" (DXSpider):
     14025.0  RK3ABC      15-Dec-2026 1234Z CW 599                  <UA9XXX> }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, StrUtils, SyncObjs, ssockets;

type
  TSpot = record
    At: TDateTime;       { local time it came }
    Utc: string;         { HHMM of the spot }
    FreqKHz: Double;
    Call, Spotter, Comment: string;
  end;
  TSpotArray = array of TSpot;

  TSpotEvent = procedure(const ASpots: TSpotArray) of object;

var
  { main thread: new spots, the state changed }
  ClusterOnSpots: TSpotEvent = nil;
  ClusterOnState: TNotifyEvent = nil;
  { main thread copies }
  ClusterOnline: Boolean = False;
  ClusterMsg: string = '';

procedure ClusterStart(const AHost: string; APort: Integer; const ACall, ACmds: string);
procedure ClusterStop;
function ClusterRunning: Boolean;
{ a cluster line -> spot }
function ClusterParse(const ALine: string; out ASpot: TSpot): Boolean;

implementation

type
  TClusterThread = class(TThread)
  private
    FGen: Integer;
    FHost, FCall, FCmds: string;
    FPort: Integer;
    FSock: TInetSocket;
    FBuf: string;
    FPending: TSpotArray;     { under Lock }
    FState: string;
    FOnline: Boolean;
    procedure Disconnect;
    function SendLine(const S: string): Boolean;
    { False = the connection is gone; ALine = '' when nothing complete came }
    function ReadLine(out ALine: string; out AGotAny: Boolean): Boolean;
    procedure SetStateMsg(AOnline: Boolean; const AMsg: string);
    procedure DeliverState;
    procedure DeliverSpots;
  protected
    procedure Execute; override;
  public
    constructor Create(const AHost: string; APort: Integer; const ACall, ACmds: string);
  end;

var
  Lock: TCriticalSection;
  Gen: Integer = 0;
  Worker: TClusterThread = nil;
  DotFS: TFormatSettings;

{ ---------- parsing ---------- }

function IsTimeTok(const S: string): Boolean;
begin
  Result := (Length(S) = 5) and (UpCase(S[5]) = 'Z') and (S[1] in ['0'..'2']) and
    (S[2] in ['0'..'9']) and (S[3] in ['0'..'5']) and (S[4] in ['0'..'9']);
end;

function ClusterParse(const ALine: string; out ASpot: TSpot): Boolean;
var
  S, T, Rest: string;
  P, I, TPos: Integer;
  F: Double;
  Toks: TStringList;
begin
  Result := False;
  ASpot.At := Now;
  ASpot.Utc := '';
  ASpot.FreqKHz := 0;
  ASpot.Call := '';
  ASpot.Spotter := '';
  ASpot.Comment := '';
  S := Trim(ALine);
  if S = '' then Exit;
  Toks := TStringList.Create;
  try
    if SameText(Copy(S, 1, 6), 'DX de ') then
    begin
      { live spot }
      P := Pos(':', S);
      if P = 0 then Exit;
      ASpot.Spotter := UpperCase(Trim(Copy(S, 7, P - 7)));
      Rest := Trim(Copy(S, P + 1, MaxInt));
      Toks.Delimiter := ' ';
      Toks.StrictDelimiter := True;
      Toks.DelimitedText := Rest;
      for I := Toks.Count - 1 downto 0 do
        if Toks[I] = '' then Toks.Delete(I);
      if Toks.Count < 2 then Exit;
      F := StrToFloatDef(Toks[0], 0, DotFS);
      ASpot.Call := UpperCase(Toks[1]);
      TPos := -1;
      for I := Toks.Count - 1 downto 2 do
        if IsTimeTok(Toks[I]) then
        begin
          TPos := I;
          Break;
        end;
      if TPos > 0 then
        ASpot.Utc := Copy(Toks[TPos], 1, 4)
      else
        TPos := Toks.Count;
      T := '';
      for I := 2 to TPos - 1 do
      begin
        if T <> '' then T := T + ' ';
        T := T + Toks[I];
      end;
      ASpot.Comment := T;
    end
    else
    begin
      { "sh/dx": freq call date time comment <spotter> }
      if not (S[1] in ['0'..'9']) then Exit;
      P := RPos('<', S);
      if (P = 0) or (S[Length(S)] <> '>') then Exit;
      ASpot.Spotter := UpperCase(Copy(S, P + 1, Length(S) - P - 1));
      Rest := Trim(Copy(S, 1, P - 1));
      Toks.Delimiter := ' ';
      Toks.StrictDelimiter := True;
      Toks.DelimitedText := Rest;
      for I := Toks.Count - 1 downto 0 do
        if Toks[I] = '' then Toks.Delete(I);
      if Toks.Count < 4 then Exit;
      F := StrToFloatDef(Toks[0], 0, DotFS);
      ASpot.Call := UpperCase(Toks[1]);
      TPos := -1;
      for I := 2 to Toks.Count - 1 do
        if IsTimeTok(Toks[I]) then
        begin
          TPos := I;
          Break;
        end;
      if TPos < 0 then Exit;
      ASpot.Utc := Copy(Toks[TPos], 1, 4);
      T := '';
      for I := TPos + 1 to Toks.Count - 1 do
      begin
        if T <> '' then T := T + ' ';
        T := T + Toks[I];
      end;
      ASpot.Comment := T;
    end;
  finally
    Toks.Free;
  end;
  { a frequency in kHz and something that looks like a callsign }
  if (F < 100) or (Length(ASpot.Call) < 3) or (Length(ASpot.Call) > 15) then Exit;
  for I := 1 to Length(ASpot.Call) do
    if not (ASpot.Call[I] in ['A'..'Z', '0'..'9', '/']) then Exit;
  ASpot.FreqKHz := F;
  Result := True;
end;

{ ---------- the thread ---------- }

constructor TClusterThread.Create(const AHost: string; APort: Integer; const ACall, ACmds: string);
begin
  FHost := AHost;
  FPort := APort;
  FCall := ACall;
  FCmds := ACmds;
  FGen := Gen;
  FreeOnTerminate := True;
  inherited Create(False);
end;

procedure TClusterThread.Disconnect;
begin
  FreeAndNil(FSock);
  FBuf := '';
end;

function TClusterThread.SendLine(const S: string): Boolean;
var
  T: string;
begin
  Result := False;
  if FSock = nil then Exit;
  T := S + #13#10;
  try
    Result := FSock.Write(T[1], Length(T)) = Length(T);
  except
    Result := False;
  end;
  if not Result then Disconnect;
end;

function TClusterThread.ReadLine(out ALine: string; out AGotAny: Boolean): Boolean;
var
  Buf: array[0..2047] of Char;
  N, I, P: Integer;
  S: string;
begin
  ALine := '';
  AGotAny := False;
  Result := FSock <> nil;
  if not Result then Exit;
  P := Pos(#10, FBuf);
  if P = 0 then
  begin
    try
      N := FSock.Read(Buf, SizeOf(Buf));
    except
      N := -1;
    end;
    if N = 0 then
    begin
      { closed by the cluster }
      Disconnect;
      Result := False;
      Exit;
    end;
    if N > 0 then
    begin
      AGotAny := True;
      SetLength(S, N);
      Move(Buf[0], S[1], N);
      { telnet negotiation (IAC + 2 bytes) is dropped }
      I := 1;
      while I <= Length(S) do
      begin
        if S[I] = #255 then
          Delete(S, I, 3)
        else if S[I] in [#0, #7] then
          Delete(S, I, 1)
        else
          Inc(I);
      end;
      FBuf := FBuf + S;
      if Length(FBuf) > 65536 then FBuf := Copy(FBuf, Length(FBuf) - 4095, 4096);
    end;
    { N < 0: the read timed out (IOTimeout) - nothing new }
    P := Pos(#10, FBuf);
  end;
  if P > 0 then
  begin
    ALine := TrimRight(Copy(FBuf, 1, P - 1));
    Delete(FBuf, 1, P);
  end;
end;

procedure TClusterThread.SetStateMsg(AOnline: Boolean; const AMsg: string);
begin
  if (FOnline = AOnline) and (FState = AMsg) then Exit;
  FOnline := AOnline;
  FState := AMsg;
  Synchronize(@DeliverState);
end;

procedure TClusterThread.DeliverState;
begin
  if FGen <> Gen then Exit;
  ClusterOnline := FOnline;
  ClusterMsg := FState;
  if Assigned(ClusterOnState) then ClusterOnState(nil);
end;

procedure TClusterThread.DeliverSpots;
var
  L: TSpotArray;
begin
  Lock.Enter;
  try
    L := FPending;
    FPending := nil;
  finally
    Lock.Leave;
  end;
  if FGen <> Gen then Exit;
  if (Length(L) > 0) and Assigned(ClusterOnSpots) then ClusterOnSpots(L);
end;

procedure TClusterThread.Execute;
var
  Line, LowTxt: string;
  Got, LoggedIn, Prompted: Boolean;
  Wait, I, N: Integer;
  T0, LastIn, LastOut: QWord;
  Sp: TSpot;
  Cmds: TStringList;
begin
  Wait := 0;
  while not Terminated do
  begin
    if Wait > 0 then
    begin
      Dec(Wait);
      Sleep(100);
      Continue;
    end;
    SetStateMsg(False, 'connecting to ' + FHost + ':' + IntToStr(FPort));
    try
      FSock := TInetSocket.Create(FHost, FPort);
      FSock.IOTimeout := 500;
    except
      on E: Exception do
      begin
        FSock := nil;
        SetStateMsg(False, FHost + ':' + IntToStr(FPort) + ' - ' + E.Message);
        Wait := 300;  { again in 30 s }
        Continue;
      end;
    end;
    { login: the callsign after the prompt (or after 3 s without one) }
    LoggedIn := False;
    Prompted := False;
    T0 := SysUtils.GetTickCount64;
    LastIn := T0;
    LastOut := T0;
    while (FSock <> nil) and not Terminated do
    begin
      if not ReadLine(Line, Got) then Break;
      if Got then LastIn := SysUtils.GetTickCount64;
      if not LoggedIn then
      begin
        LowTxt := LowerCase(FBuf + Line);
        if (Pos('login', LowTxt) > 0) or (Pos('call', LowTxt) > 0) then Prompted := True;
        if Prompted or (SysUtils.GetTickCount64 - T0 > 3000) then
        begin
          LoggedIn := True;
          FBuf := '';
          if not SendLine(FCall) then Break;
          SetStateMsg(True, FHost);
          { the commands of the settings, a moment after the login }
          Sleep(1500);
          Cmds := TStringList.Create;
          try
            Cmds.Delimiter := ';';
            Cmds.StrictDelimiter := True;
            Cmds.DelimitedText := FCmds;
            for I := 0 to Cmds.Count - 1 do
              if Trim(Cmds[I]) <> '' then SendLine(Trim(Cmds[I]));
          finally
            Cmds.Free;
          end;
          LastOut := SysUtils.GetTickCount64;
        end;
        Continue;
      end;
      if (Line <> '') and ClusterParse(Line, Sp) then
      begin
        Lock.Enter;
        try
          N := Length(FPending);
          SetLength(FPending, N + 1);
          FPending[N] := Sp;
        finally
          Lock.Leave;
        end;
        if N = 0 then Queue(@DeliverSpots);
      end;
      { quiet for 5 minutes: an empty line keeps the connection alive }
      if (SysUtils.GetTickCount64 - LastIn > 300000) and
         (SysUtils.GetTickCount64 - LastOut > 300000) then
      begin
        SendLine('');
        LastOut := SysUtils.GetTickCount64;
      end;
    end;
    Disconnect;
    if Terminated then Break;
    SetStateMsg(False, FHost + ': ' + 'the connection was closed');
    Wait := 300;
  end;
  Disconnect;
end;

{ ---------- control ---------- }

procedure ClusterStop;
begin
  Inc(Gen);
  ClusterOnline := False;
  ClusterMsg := '';
  if Worker = nil then Exit;
  Worker.Terminate;
  Worker := nil;
end;

procedure ClusterStart(const AHost: string; APort: Integer; const ACall, ACmds: string);
begin
  ClusterStop;
  if (Trim(AHost) = '') or (Trim(ACall) = '') then Exit;
  Worker := TClusterThread.Create(Trim(AHost), APort, UpperCase(Trim(ACall)), ACmds);
end;

function ClusterRunning: Boolean;
begin
  Result := Worker <> nil;
end;

initialization
  Lock := TCriticalSection.Create;
  DotFS := DefaultFormatSettings;
  DotFS.DecimalSeparator := '.';

finalization
  ClusterOnSpots := nil;
  ClusterOnState := nil;
end.
