unit uCat;

{ CAT: the frequency and mode of the transceiver.

  - hamlib rigctld (Windows XP...11, Linux): a TCP server, by default
    127.0.0.1:4532. Started by the user, e.g.  rigctld -m 3073 -r COM3 -s 19200
    Asked in a thread every PollMs with the extended protocol ("+f", "+m"):
    every answer ends with a "RPRT n" line, so it is easy to tell where it ends.
  - OmniRig (Windows): the COM server of OmniRig, asked from the main thread by a
    timer (one call takes about a millisecond).
  - CI-V (Icom, and the rigs that speak CI-V): straight to the COM port, in a
    thread. The port belongs to one program only.

  The main window reads CatState and is told by CatOnChange when the frequency,
  the mode or the connection changed. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, StrUtils, SyncObjs, ExtCtrls, ssockets
  {$IFDEF WINDOWS}, Windows, Registry, ActiveX, ComObj, Variants{$ELSE}, BaseUnix, termio{$ENDIF};

type
  TCatKind = (ckOff, ckRigctld, ckOmniRig, ckCiv);

  TCatParams = record
    Kind: TCatKind;
    Host: string;              { rigctld }
    Port, Rig, PollMs: Integer;
    CivPort: string;           { COM3, /dev/ttyUSB0 }
    CivBaud, CivAddr: Integer; { 19200, $94 (IC-7300) }
    CivDtr, CivRts: Boolean;   { the port lines: on / off (RTS is often PTT) }
  end;

  TCatState = record
    Online: Boolean;
    FreqHz: Int64;
    Mode: string;    { as the rig says it: USB, LSB, CW, CWR, AM, FM, PKTUSB ... }
    Err: string;     { why it is not online }
  end;

var
  { called in the main thread when the state changed }
  CatOnChange: TNotifyEvent = nil;

{ (re)start with the settings }
procedure CatStart(const P: TCatParams);
{ COM ports found on this computer, comma separated }
function CatListPorts: string;
procedure CatStop;
function CatState: TCatState;
function CatActive: Boolean;
{ tune the rig; the mode is the program's mode (SSB, CW, FM ...), digital modes
  are left to the program that runs them }
procedure CatSetFreq(AHz: Int64);
procedure CatSetMode(const AAppMode: string; AHz: Int64);
{ rig mode -> mode of the program; ACurrent is kept for data modes (FT8 ...) }
function CatModeToApp(const ARigMode, ACurrent: string): string;
{ 14074000 -> '14.074', 7150500 -> '7.1505' }
function HzToMHzText(AHz: Int64): string;

implementation

type
  TRigctldThread = class(TThread)
  private
    FGen: Integer;     { a stopped thread runs out on its own; its state is ignored }
    FHost: string;
    FPort, FPollMs: Integer;
    FSock: TInetSocket;
    FBuf: string;
    function Cmd(const ACmd: string; out AReply: string): Boolean;
    procedure Disconnect;
  protected
    procedure Execute; override;
  public
    constructor Create(const AHost: string; APort, APollMs: Integer);
  end;

  TCivThread = class(TThread)
  private
    FGen, FBaud, FAddr, FPollMs: Integer;
    FPort: string;
    {$IFDEF WINDOWS}
    FH: THandle;
    {$ELSE}
    FH: LongInt;
    {$ENDIF}
    FOpen: Boolean;
    FDtr, FRts: Boolean;
    FRx: string;
    FHz: Int64;
    FMode: string;
    function OpenPort(out AErr: string): Boolean;
    procedure SetLines;
    procedure ClosePort;
    function WriteFrame(ACmd: Byte; const AData: array of Byte): Boolean;
    function ReadSome: Boolean;
    procedure TakeFrames(out ALastCmd: Integer);
    function Ask(ACmd: Byte; const AData: array of Byte; AWant: Integer): Boolean;
  protected
    procedure Execute; override;
  public
    constructor Create(const APort: string; ABaud, AAddr, APollMs: Integer;
      ADtr, ARts: Boolean);
  end;

  { the main thread side: the OmniRig timer and the "changed" notification }
  TCatHelper = class
  public
    procedure Notify;
    procedure OmniTick(Sender: TObject);
  end;

var
  Lock: SyncObjs.TCriticalSection;  { SyncObjs: Windows has a record of the same name }
  Gen: Integer = 0;
  State: TCatState;
  Kind: TCatKind = ckOff;
  Worker: TRigctldThread = nil;
  CivWorker: TCivThread = nil;
  Helper: TCatHelper = nil;
  OmniTimer: TTimer = nil;
  OmniRigNo: Integer = 1;
  {$IFDEF WINDOWS}
  Omni: OleVariant;
  OmniOk: Boolean = False;
  {$ENDIF}
  { requests of the main thread for the worker: 0 / '' = none }
  WantHz: Int64 = 0;
  WantMode: string = '';

const
  { OmniRig mode flags }
  PM_CW_U = $00800000;
  PM_CW_L = $01000000;
  PM_SSB_U = $02000000;
  PM_SSB_L = $04000000;
  PM_DIG_U = $08000000;
  PM_DIG_L = $10000000;
  PM_AM = $20000000;
  PM_FM = $40000000;
  ST_ONLINE = 4;

function HzToMHzText(AHz: Int64): string;
var
  FS: TFormatSettings;
begin
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  Result := FormatFloat('0.000###', AHz / 1000000, FS);
end;

function CatModeToApp(const ARigMode, ACurrent: string): string;
var
  M, C: string;
begin
  M := UpperCase(Trim(ARigMode));
  C := UpperCase(Trim(ACurrent));
  if ((M = 'USB') or (M = 'LSB')) and (C <> '') and (C <> 'SSB') and (C <> 'CW') and
     (C <> 'AM') and (C <> 'FM') and (C <> 'RTTY') then
    Result := C  { FT8 and the other digital modes run in USB }
  else if (M = 'USB') or (M = 'LSB') then Result := 'SSB'
  else if M = 'DV' then Result := 'DSTAR'
  else if (M = 'CW') or (M = 'CWR') then Result := 'CW'
  else if (M = 'AM') or (M = 'SAM') or (M = 'AMS') then Result := 'AM'
  else if (M = 'FM') or (M = 'WFM') or (M = 'FMN') then Result := 'FM'
  else if (M = 'RTTY') or (M = 'RTTYR') then Result := 'RTTY'
  else if (Pos('PKT', M) = 1) or (Pos('DATA', M) = 1) or (Pos('DIG', M) = 1) then
  begin
    { the rig says "data": which data mode only the program knows }
    if (C <> '') and (C <> 'SSB') and (C <> 'CW') and (C <> 'AM') and (C <> 'FM') and
       (C <> 'RTTY') then
      Result := C
    else
      Result := 'FT8';
  end
  else
    Result := '';
end;

{ the program's mode -> rig mode ('' = do not touch the rig) }
function AppModeToRig(const AMode: string; AHz: Int64): string;
var
  M: string;
begin
  M := UpperCase(AMode);
  Result := '';
  if M = 'SSB' then
  begin
    { LSB below 10 MHz, but 60 m is USB }
    if (AHz > 0) and (AHz < 10000000) and not ((AHz >= 5000000) and (AHz < 5500000)) then
      Result := 'LSB'
    else
      Result := 'USB';
  end
  else if M = 'CW' then Result := 'CW'
  else if M = 'AM' then Result := 'AM'
  else if M = 'FM' then Result := 'FM'
  else if M = 'RTTY' then Result := 'RTTY';
end;

procedure SetState(AGen: Integer; AOnline: Boolean; AHz: Int64; const AMode, AErr: string;
  out AChanged: Boolean);
begin
  AChanged := False;
  Lock.Enter;
  try
    if AGen <> Gen then Exit;  { an old, stopped connection }
    AChanged := (State.Online <> AOnline) or (AOnline and ((State.FreqHz <> AHz) or
      (State.Mode <> AMode))) or (not AOnline and (State.Err <> AErr));
    State.Online := AOnline;
    if AOnline then
    begin
      State.FreqHz := AHz;
      State.Mode := AMode;
      State.Err := '';
    end
    else
      State.Err := AErr;
  finally
    Lock.Leave;
  end;
end;

function CatState: TCatState;
begin
  Lock.Enter;
  try
    Result := State;
  finally
    Lock.Leave;
  end;
end;

function CatActive: Boolean;
begin
  Result := Kind <> ckOff;
end;

{ ---------- rigctld ---------- }

constructor TRigctldThread.Create(const AHost: string; APort, APollMs: Integer);
begin
  FHost := AHost;
  FPort := APort;
  FPollMs := APollMs;
  FGen := Gen;
  FreeOnTerminate := True;
  inherited Create(False);
end;

procedure TRigctldThread.Disconnect;
begin
  FreeAndNil(FSock);
  FBuf := '';
end;

{ one command; the extended answer ends with "RPRT n" }
function TRigctldThread.Cmd(const ACmd: string; out AReply: string): Boolean;
var
  S: string;
  Buf: array[0..1023] of Char;
  N, P: Integer;
begin
  Result := False;
  AReply := '';
  if FSock = nil then Exit;
  try
    S := '+' + ACmd + #10;
    if FSock.Write(S[1], Length(S)) <> Length(S) then
    begin
      Disconnect;
      Exit;
    end;
    while not Terminated do
    begin
      P := Pos('RPRT ', FBuf);
      if (P > 0) and (PosEx(#10, FBuf, P) > 0) then
      begin
        N := PosEx(#10, FBuf, P);
        AReply := Copy(FBuf, 1, N);
        Delete(FBuf, 1, N);
        Result := Pos('RPRT 0', AReply) > 0;
        Exit;
      end;
      N := FSock.Read(Buf, SizeOf(Buf));
      if N <= 0 then
      begin
        { no answer in IOTimeout, or rigctld went away: connect again }
        Disconnect;
        Exit;
      end;
      SetString(S, PChar(@Buf[0]), N);
      FBuf := FBuf + S;
      if Length(FBuf) > 65536 then FBuf := '';
    end;
  except
    Disconnect;
  end;
end;

{ "Frequency: 14074000" -> 14074000 }
function ValueOf(const AReply, AName: string): string;
var
  L: TStringList;
  I, P: Integer;
begin
  Result := '';
  L := TStringList.Create;
  try
    L.Text := AReply;
    for I := 0 to L.Count - 1 do
    begin
      P := Pos(':', L[I]);
      if (P > 0) and SameText(Trim(Copy(L[I], 1, P - 1)), AName) then
      begin
        Result := Trim(Copy(L[I], P + 1, MaxInt));
        Exit;
      end;
    end;
  finally
    L.Free;
  end;
end;

procedure TRigctldThread.Execute;
var
  R, M, E: string;
  Hz, H: Int64;
  Mode: string;
  Ch: Boolean;
  Wait, I: Integer;
begin
  Wait := 0;
  while not Terminated do
  begin
    if FSock = nil then
    begin
      if Wait > 0 then
      begin
        Dec(Wait);
        Sleep(100);
        Continue;
      end;
      try
        FSock := TInetSocket.Create(FHost, FPort);
        FSock.IOTimeout := 1500;
        FBuf := '';
      except
        on Ex: Exception do
        begin
          FSock := nil;
          E := Ex.Message;
          SetState(FGen, False, 0, '', 'rigctld ' + FHost + ':' + IntToStr(FPort) + ' - ' + E, Ch);
          if Ch then TThread.Queue(nil, @Helper.Notify);
          Wait := 30;  { again in 3 s }
          Continue;
        end;
      end;
    end;
    { what the main thread asked for }
    H := 0;
    M := '';
    Lock.Enter;
    try
      if FGen = Gen then
      begin
        H := WantHz;
        M := WantMode;
        WantHz := 0;
        WantMode := '';
      end;
    finally
      Lock.Leave;
    end;
    if H > 0 then Cmd('F ' + IntToStr(H), R);
    if M <> '' then Cmd('M ' + M + ' 0', R);
    Hz := 0;
    Mode := '';
    if Cmd('f', R) then Hz := StrToInt64Def(ValueOf(R, 'Frequency'), 0);
    if (FSock <> nil) and Cmd('m', R) then Mode := UpperCase(ValueOf(R, 'Mode'));
    if FSock = nil then
    begin
      SetState(FGen, False, 0, '', 'rigctld: no answer', Ch);
      if Ch then TThread.Queue(nil, @Helper.Notify);
      Wait := 30;
      Continue;
    end;
    if Hz > 0 then
      SetState(FGen, True, Hz, Mode, '', Ch)
    else
      SetState(FGen, False, 0, '', 'rigctld: the rig does not answer', Ch);
    if Ch then TThread.Queue(nil, @Helper.Notify);
    for I := 1 to FPollMs div 50 do
    begin
      if Terminated then Break;
      { a request of the main thread does not wait for the whole interval }
      Lock.Enter;
      try
        if ((WantHz <> 0) or (WantMode <> '')) and (FGen = Gen) then Break;
      finally
        Lock.Leave;
      end;
      Sleep(50);
    end;
  end;
  Disconnect;
end;

{ ---------- CI-V (Icom and rigs that speak it): straight to the COM port ---------- }

{ a frame: FE FE <to> <from> <cmd> [data] FD; we are E0 }
const
  CivMe = $E0;

constructor TCivThread.Create(const APort: string; ABaud, AAddr, APollMs: Integer;
  ADtr, ARts: Boolean);
begin
  FPort := APort;
  FDtr := ADtr;
  FRts := ARts;
  FBaud := ABaud;
  FAddr := AAddr;
  FPollMs := APollMs;
  FGen := Gen;
  FOpen := False;
  FreeOnTerminate := True;
  inherited Create(False);
end;

function TCivThread.OpenPort(out AErr: string): Boolean;
{$IFDEF WINDOWS}
var
  D: TDCB;
  T: TCommTimeouts;
  E: DWORD;
{$ELSE}
var
  T: Termios;
  Sp: Cardinal;
{$ENDIF}
begin
  Result := False;
  AErr := '';
  {$IFDEF WINDOWS}
  { \\.\COM12 works for COM1 too }
  FH := CreateFile(PChar('\\.\' + FPort), GENERIC_READ or GENERIC_WRITE, 0, nil,
    OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, 0);
  if FH = INVALID_HANDLE_VALUE then
  begin
    E := GetLastError;
    if E = ERROR_ACCESS_DENIED then
      AErr := FPort + ' is busy (another program uses it)'
    else
      AErr := FPort + ': cannot open (error ' + IntToStr(E) + ')';
    Exit;
  end;
  FillChar(D, SizeOf(D), 0);
  D.DCBlength := SizeOf(D);
  GetCommState(FH, D);
  D.BaudRate := FBaud;
  D.ByteSize := 8;
  D.Parity := NOPARITY;
  D.StopBits := ONESTOPBIT;
  { binary; DTR / RTS as set (fDtrControl bits 4-5, fRtsControl bits 12-13:
    0 = off, 1 = on); RTS is PTT on many interfaces, so it is off by default }
  D.Flags := $0001;
  if FDtr then D.Flags := D.Flags or ($1 shl 4);
  if FRts then D.Flags := D.Flags or ($1 shl 12);
  if not SetCommState(FH, D) then
  begin
    AErr := FPort + ': the port does not take ' + IntToStr(FBaud) + ' baud';
    CloseHandle(FH);
    Exit;
  end;
  { ReadFile returns at once with what has come }
  FillChar(T, SizeOf(T), 0);
  T.ReadIntervalTimeout := MAXDWORD;
  T.WriteTotalTimeoutConstant := 500;
  SetCommTimeouts(FH, T);
  PurgeComm(FH, PURGE_RXCLEAR or PURGE_TXCLEAR);
  SetLines;
  {$ELSE}
  FH := fpOpen(PChar(FPort), O_RDWR or O_NOCTTY or O_NONBLOCK);
  if FH < 0 then
  begin
    if fpgeterrno = ESysEACCES then
      AErr := FPort + ': no access (add yourself to the uucp / dialout group)'
    else if fpgeterrno = ESysEBUSY then
      AErr := FPort + ' is busy (another program uses it)'
    else
      AErr := FPort + ': cannot open (error ' + IntToStr(fpgeterrno) + ')';
    Exit;
  end;
  TCGetAttr(FH, T);
  CFMakeRaw(T);
  case FBaud of
    4800: Sp := B4800;
    9600: Sp := B9600;
    38400: Sp := B38400;
    57600: Sp := B57600;
    115200: Sp := B115200;
  else
    Sp := B19200;
  end;
  CFSetISpeed(T, Sp);
  CFSetOSpeed(T, Sp);
  T.c_cflag := T.c_cflag or CLOCAL or CREAD;
  T.c_cc[VMIN] := 0;
  T.c_cc[VTIME] := 0;
  TCSetAttr(FH, TCSANOW, T);
  TCFlush(FH, TCIOFLUSH);
  { Linux raises DTR and RTS when the port opens: set them as asked at once }
  SetLines;
  {$ENDIF}
  FOpen := True;
  FRx := '';
  Result := True;
end;

{$IFDEF LINUX}
const
  { linux/asm-generic/ioctls.h, termios.h }
  CivTiocmBis = $5416;
  CivTiocmBic = $5417;
  CivTiocmDtr = $002;
  CivTiocmRts = $004;
{$ENDIF}

{ DTR / RTS on or off, again after SetCommState: some USB drivers want both }
procedure TCivThread.SetLines;
{$IFDEF LINUX}
var
  Bits: LongInt;
{$ENDIF}
begin
  {$IFDEF WINDOWS}
  if FDtr then EscapeCommFunction(FH, SETDTR) else EscapeCommFunction(FH, CLRDTR);
  if FRts then EscapeCommFunction(FH, SETRTS) else EscapeCommFunction(FH, CLRRTS);
  {$ENDIF}
  {$IFDEF LINUX}
  Bits := CivTiocmDtr;
  if FDtr then fpIOCtl(FH, CivTiocmBis, @Bits) else fpIOCtl(FH, CivTiocmBic, @Bits);
  Bits := CivTiocmRts;
  if FRts then fpIOCtl(FH, CivTiocmBis, @Bits) else fpIOCtl(FH, CivTiocmBic, @Bits);
  {$ENDIF}
end;

procedure TCivThread.ClosePort;
begin
  if not FOpen then Exit;
  {$IFDEF WINDOWS}
  CloseHandle(FH);
  {$ELSE}
  fpClose(FH);
  {$ENDIF}
  FOpen := False;
end;

function TCivThread.WriteFrame(ACmd: Byte; const AData: array of Byte): Boolean;
var
  B: array[0..31] of Byte;
  I, N: Integer;
  {$IFDEF WINDOWS}
  W: DWORD;
  {$ENDIF}
begin
  Result := False;
  if not FOpen or (Length(AData) > 20) then Exit;
  B[0] := $FE;
  B[1] := $FE;
  B[2] := Byte(FAddr);
  B[3] := CivMe;
  B[4] := ACmd;
  N := 5;
  for I := 0 to High(AData) do
  begin
    B[N] := AData[I];
    Inc(N);
  end;
  B[N] := $FD;
  Inc(N);
  {$IFDEF WINDOWS}
  W := 0;
  Result := WriteFile(FH, B[0], N, W, nil) and (Integer(W) = N);
  {$ELSE}
  Result := fpWrite(FH, B[0], N) = N;
  {$ENDIF}
end;

{ what has come so far (does not wait); False = the port is gone }
function TCivThread.ReadSome: Boolean;
var
  Buf: array[0..255] of Byte;
  S: string;
  {$IFDEF WINDOWS}
  N: DWORD;
  {$ELSE}
  N: TsSize;
  {$ENDIF}
begin
  Result := True;
  {$IFDEF WINDOWS}
  N := 0;
  if not ReadFile(FH, Buf[0], SizeOf(Buf), N, nil) then
  begin
    Result := False;
    Exit;
  end;
  {$ELSE}
  N := fpRead(FH, Buf[0], SizeOf(Buf));
  if N < 0 then
  begin
    Result := fpgeterrno = ESysEAGAIN;
    Exit;
  end;
  {$ENDIF}
  if N > 0 then
  begin
    SetLength(S, N);
    Move(Buf[0], S[1], N);
    FRx := FRx + S;
    if Length(FRx) > 4096 then FRx := Copy(FRx, Length(FRx) - 1023, 1024);
  end;
end;

{ BCD, the lowest two digits first: 00 40 07 14 00 -> 14074000 Hz }
function CivBcd(const S: string; AFrom, ALen: Integer): Int64;
var
  I: Integer;
  B: Byte;
  M: Int64;
begin
  Result := 0;
  M := 1;
  for I := 0 to ALen - 1 do
  begin
    B := Ord(S[AFrom + I]);
    Result := Result + ((B and $0F) + (B shr 4) * 10) * M;
    M := M * 100;
  end;
end;

function CivModeName(B: Byte): string;
begin
  case B of
    $00: Result := 'LSB';
    $01: Result := 'USB';
    $02: Result := 'AM';
    $03: Result := 'CW';
    $04: Result := 'RTTY';
    $05: Result := 'FM';
    $06: Result := 'WFM';
    $07: Result := 'CWR';
    $08: Result := 'RTTYR';
    $17: Result := 'DV';
  else
    Result := '';
  end;
end;

{ every whole frame in FRx; the last command seen from the rig in ALastCmd }
procedure TCivThread.TakeFrames(out ALastCmd: Integer);
var
  P, E, N: Integer;
  F: string;
  Cmd: Byte;
begin
  ALastCmd := -1;
  repeat
    P := Pos(#$FE#$FE, FRx);
    if P = 0 then
    begin
      FRx := '';
      Exit;
    end;
    if P > 1 then Delete(FRx, 1, P - 1);
    E := Pos(#$FD, FRx);
    if E = 0 then Exit;  { not complete yet }
    F := Copy(FRx, 1, E);
    Delete(FRx, 1, E);
    { FE FE to from cmd ... FD; our own echo (from = E0) and other devices are skipped }
    while (Length(F) > 2) and (F[3] = #$FE) do Delete(F, 1, 1);
    N := Length(F);
    if N < 6 then Continue;
    if (Ord(F[4]) <> FAddr) or ((Ord(F[3]) <> CivMe) and (Ord(F[3]) <> 0)) then Continue;
    Cmd := Ord(F[5]);
    ALastCmd := Cmd;
    case Cmd of
      $00, $03:
        if N >= 10 then FHz := CivBcd(F, 6, N - 6);  { 4 or 5 data bytes }
      $01, $04:
        if N >= 7 then FMode := CivModeName(Ord(F[6]));
    end;
  until FRx = '';
end;

{ send and wait for the answer AWant (FB = OK, FA = refused) }
function TCivThread.Ask(ACmd: Byte; const AData: array of Byte; AWant: Integer): Boolean;
var
  T: QWord;
  Last: Integer;
begin
  Result := False;
  if not WriteFrame(ACmd, AData) then
  begin
    ClosePort;
    Exit;
  end;
  T := SysUtils.GetTickCount64;  { SysUtils: also on XP (no GetTickCount64 in kernel32) }
  while (SysUtils.GetTickCount64 - T < 400) and not Terminated do
  begin
    if not ReadSome then
    begin
      ClosePort;
      Exit;
    end;
    TakeFrames(Last);
    if (Last = AWant) or ((AWant = $FB) and (Last = $FA)) then
    begin
      Result := Last = AWant;
      Exit;
    end;
    Sleep(10);
  end;
end;

procedure TCivThread.Execute;
var
  E, M: string;
  Ch, GotF: Boolean;
  Wait, I, Last: Integer;
  H, X: Int64;
  D: array[0..4] of Byte;
  Md: Byte;
begin
  Wait := 0;
  while not Terminated do
  begin
    if not FOpen then
    begin
      if Wait > 0 then
      begin
        Dec(Wait);
        Sleep(100);
        Continue;
      end;
      if not OpenPort(E) then
      begin
        SetState(FGen, False, 0, '', 'CI-V: ' + E, Ch);
        if Ch then TThread.Queue(nil, @Helper.Notify);
        Wait := 30;
        Continue;
      end;
    end;
    { what the main thread asked for }
    H := 0;
    M := '';
    Lock.Enter;
    try
      if FGen = Gen then
      begin
        H := WantHz;
        M := WantMode;
        WantHz := 0;
        WantMode := '';
      end;
    finally
      Lock.Leave;
    end;
    if H > 0 then
    begin
      X := H;
      for I := 0 to 4 do
      begin
        D[I] := Byte(((X mod 100) div 10) shl 4) or Byte(X mod 10);
        X := X div 100;
      end;
      Ask($05, D, $FB);
    end;
    if (M <> '') and FOpen then
    begin
      Md := $FF;
      if M = 'LSB' then Md := $00
      else if M = 'USB' then Md := $01
      else if M = 'AM' then Md := $02
      else if M = 'CW' then Md := $03
      else if M = 'RTTY' then Md := $04
      else if M = 'FM' then Md := $05;
      if Md <> $FF then Ask($06, [Md], $FB);
    end;
    { the frequency and the mode; with "CI-V Transceive" on the rig also
      reports changes by itself, they are read in between }
    GotF := FOpen and Ask($03, [], $03);
    if FOpen then Ask($04, [], $04);
    if not FOpen then
    begin
      SetState(FGen, False, 0, '', 'CI-V: ' + FPort + ' closed', Ch);
      if Ch then TThread.Queue(nil, @Helper.Notify);
      Wait := 30;
      Continue;
    end;
    if GotF and (FHz > 0) then
      SetState(FGen, True, FHz, FMode, '', Ch)
    else
      SetState(FGen, False, 0, '', Format('CI-V: the rig does not answer (%s, %d baud, ' +
        'address %.2Xh)', [FPort, FBaud, FAddr]), Ch);
    if Ch then TThread.Queue(nil, @Helper.Notify);
    for I := 1 to FPollMs div 50 do
    begin
      if Terminated then Break;
      Lock.Enter;
      try
        if ((WantHz <> 0) or (WantMode <> '')) and (FGen = Gen) then Break;
      finally
        Lock.Leave;
      end;
      { changes the rig reports by itself (transceive) }
      if not ReadSome then
      begin
        ClosePort;
        Break;
      end;
      TakeFrames(Last);
      if (Last = $00) or (Last = $01) then
      begin
        SetState(FGen, True, FHz, FMode, '', Ch);
        if Ch then TThread.Queue(nil, @Helper.Notify);
      end;
      Sleep(50);
    end;
  end;
  ClosePort;
end;

{ COM ports of this computer: COM3,COM4 / /dev/ttyUSB0,/dev/ttyACM0 }
function CatListPorts: string;
var
  L, V: TStringList;
  I: Integer;
  {$IFDEF WINDOWS}
  R: TRegistry;
  {$ELSE}
  SR: TSearchRec;
  K: Integer;
const
  Masks: array[0..1] of string = ('/dev/ttyUSB*', '/dev/ttyACM*');
  {$ENDIF}
begin
  Result := '';
  L := TStringList.Create;
  V := TStringList.Create;
  try
    {$IFDEF WINDOWS}
    R := TRegistry.Create(KEY_READ);
    try
      R.RootKey := HKEY_LOCAL_MACHINE;
      if R.OpenKeyReadOnly('HARDWARE\DEVICEMAP\SERIALCOMM') then
      begin
        R.GetValueNames(V);
        for I := 0 to V.Count - 1 do
          L.Add(R.ReadString(V[I]));
      end;
    finally
      R.Free;
    end;
    {$ELSE}
    for K := 0 to High(Masks) do
      if FindFirst(Masks[K], faAnyFile and not faDirectory, SR) = 0 then
      try
        repeat
          L.Add('/dev/' + SR.Name);
        until FindNext(SR) <> 0;
      finally
        FindClose(SR);
      end;
    {$ENDIF}
    L.Sort;
    for I := 0 to L.Count - 1 do
    begin
      if Result <> '' then Result := Result + ', ';
      Result := Result + L[I];
    end;
  finally
    L.Free;
    V.Free;
  end;
end;

{ ---------- OmniRig ---------- }

procedure TCatHelper.Notify;
begin
  if Assigned(CatOnChange) then CatOnChange(nil);
end;

procedure TCatHelper.OmniTick(Sender: TObject);
{$IFDEF WINDOWS}
var
  Rig: OleVariant;
  St, Md: Integer;
  Hz: Int64;
  M: string;
  Ch: Boolean;
{$ENDIF}
begin
  {$IFDEF WINDOWS}
  Ch := False;
  try
    if not OmniOk then
    begin
      CoInitialize(nil);
      Omni := CreateOleObject('OmniRig.OmniRigX');
      OmniOk := True;
    end;
    if OmniRigNo = 2 then Rig := Omni.Rig2 else Rig := Omni.Rig1;
    St := Rig.Status;
    if St <> ST_ONLINE then
    begin
      SetState(Gen, False, 0, '', 'OmniRig: ' + VarToStr(Rig.StatusStr), Ch);
    end
    else
    begin
      { a request of the main window first }
      Lock.Enter;
      try
        Hz := WantHz;
        M := WantMode;
        WantHz := 0;
        WantMode := '';
      finally
        Lock.Leave;
      end;
      if Hz > 0 then Rig.Freq := Integer(Hz);
      if M <> '' then
      begin
        Md := 0;
        if M = 'USB' then Md := PM_SSB_U
        else if M = 'LSB' then Md := PM_SSB_L
        else if M = 'CW' then Md := PM_CW_U
        else if M = 'AM' then Md := PM_AM
        else if M = 'FM' then Md := PM_FM
        else if M = 'RTTY' then Md := PM_DIG_L;
        if Md <> 0 then Rig.Mode := Md;
      end;
      Hz := Rig.Freq;
      Md := Rig.Mode;
      if Md = PM_SSB_U then M := 'USB'
      else if Md = PM_SSB_L then M := 'LSB'
      else if Md = PM_CW_U then M := 'CW'
      else if Md = PM_CW_L then M := 'CWR'
      else if Md = PM_DIG_U then M := 'PKTUSB'
      else if Md = PM_DIG_L then M := 'PKTLSB'
      else if Md = PM_AM then M := 'AM'
      else if Md = PM_FM then M := 'FM'
      else M := '';
      if Hz > 0 then SetState(Gen, True, Hz, M, '', Ch)
      else SetState(Gen, False, 0, '', 'OmniRig: no frequency', Ch);
    end;
  except
    on E: Exception do
    begin
      OmniOk := False;
      SetState(Gen, False, 0, '', 'OmniRig: ' + E.Message, Ch);
    end;
  end;
  if Ch then Notify;
  {$ENDIF}
end;

{ ---------- control ---------- }

procedure CatStop;
begin
  { a connection to a host that is down may hang in connect() for a while:
    the thread is not waited for, it ends (and frees itself) on its own }
  Lock.Enter;
  try
    Inc(Gen);
  finally
    Lock.Leave;
  end;
  if Worker <> nil then
  begin
    Worker.Terminate;
    Worker := nil;
  end;
  if CivWorker <> nil then
  begin
    CivWorker.Terminate;
    CivWorker := nil;
  end;
  if OmniTimer <> nil then
  begin
    OmniTimer.Enabled := False;
    FreeAndNil(OmniTimer);
  end;
  {$IFDEF WINDOWS}
  if OmniOk then
  begin
    Omni := Unassigned;
    OmniOk := False;
  end;
  {$ENDIF}
  Kind := ckOff;
  Lock.Enter;
  try
    State.Online := False;
    State.FreqHz := 0;
    State.Mode := '';
    State.Err := '';
    WantHz := 0;
    WantMode := '';
  finally
    Lock.Leave;
  end;
end;

procedure CatStart(const P: TCatParams);
var
  PollMs: Integer;
begin
  CatStop;
  PollMs := P.PollMs;
  if PollMs < 200 then PollMs := 200;
  if Helper = nil then Helper := TCatHelper.Create;
  Kind := P.Kind;
  case P.Kind of
    ckRigctld:
      begin
        if Trim(P.Host) = '' then
          Worker := TRigctldThread.Create('127.0.0.1', P.Port, PollMs)
        else
          Worker := TRigctldThread.Create(Trim(P.Host), P.Port, PollMs);
      end;
    ckCiv:
      CivWorker := TCivThread.Create(Trim(P.CivPort), P.CivBaud, P.CivAddr, PollMs,
        P.CivDtr, P.CivRts);
    ckOmniRig:
      begin
        {$IFDEF WINDOWS}
        OmniRigNo := P.Rig;
        OmniTimer := TTimer.Create(nil);
        OmniTimer.Interval := PollMs;
        OmniTimer.OnTimer := @Helper.OmniTick;
        OmniTimer.Enabled := True;
        {$ELSE}
        Lock.Enter;
        State.Err := 'OmniRig: Windows only';
        Lock.Leave;
        {$ENDIF}
      end;
  end;
end;

procedure CatSetFreq(AHz: Int64);
begin
  if (Kind = ckOff) or (AHz <= 0) then Exit;
  Lock.Enter;
  try
    WantHz := AHz;
  finally
    Lock.Leave;
  end;
end;

procedure CatSetMode(const AAppMode: string; AHz: Int64);
var
  M: string;
begin
  if Kind = ckOff then Exit;
  M := AppModeToRig(AAppMode, AHz);
  if M = '' then Exit;
  Lock.Enter;
  try
    WantMode := M;
  finally
    Lock.Leave;
  end;
end;

initialization
  Lock := SyncObjs.TCriticalSection.Create;
  State.Online := False;
finalization
  { Lock and Helper stay: a stopped rigctld thread may still be ending }
  CatOnChange := nil;
  if OmniTimer <> nil then OmniTimer.Enabled := False;
end.
