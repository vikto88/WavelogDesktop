unit uWsjt;

{ WSJT-X, JTDX and MSHV send UDP messages (by default to 127.0.0.1:2237):
  "Status" (dial frequency, mode, the DX call) and "QSO Logged" when a QSO is
  logged there. The messages are Qt QDataStream: big-endian numbers, strings as
  32-bit length + UTF-8 bytes (length $FFFFFFFF = empty).

  The listener is a thread; every useful message is handed to the main thread
  (WsjtOnMessage). With a multicast address (224.0.0.1, as GridTracker and
  JTAlert use) several programs can listen at the same time. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, DateUtils,
  { WinSock2 before Sockets: the socket constants that Sockets does not repeat
    come from WinSock2, everything else from Sockets }
  {$IFDEF WINDOWS}WinSock2, {$ENDIF}Sockets, uApi
  {$IFDEF UNIX}, BaseUnix{$ENDIF};

type
  TWsjtMsg = record
    Kind: Integer;           { 0 heartbeat, 1 status, 5 QSO logged, 6 closed }
    Id: string;              { the program: "WSJT-X", "JTDX" ... }
    DialHz: Int64;
    Mode, DxCall, DxGrid: string;
    Transmitting: Boolean;
    Q: TQso;                 { QSO logged }
  end;

  TWsjtEvent = procedure(const AMsg: TWsjtMsg) of object;

var
  WsjtOnMessage: TWsjtEvent = nil;
  { main thread: when the last message came, why listening failed }
  WsjtLastSeen: TDateTime = 0;
  WsjtLastId: string = '';
  WsjtErr: string = '';

procedure WsjtStart(const AAddr: string; APort: Integer);
procedure WsjtStop;
function WsjtRunning: Boolean;

implementation

const
  Magic = $ADBCCBDA;
  {$IFDEF WINDOWS}
  OptIpProto = 0;          { IPPROTO_IP }
  OptAddMember = 12;       { IP_ADD_MEMBERSHIP, winsock2 }
  {$ELSE}
  OptIpProto = 0;
  OptAddMember = 35;       { IP_ADD_MEMBERSHIP, Linux }
  {$ENDIF}

type
  TIpMreq = record
    MultiAddr: in_addr;
    Iface: in_addr;
  end;

  TWsjtThread = class(TThread)
  private
    FGen: Integer;      { a stopped listener ends on its own; its messages are dropped }
    FSock: LongInt;
    FMsg: TWsjtMsg;
    FErr: string;
    procedure Deliver;
    procedure ReportErr;
    procedure Parse(const B: array of Byte; ALen: Integer);
  protected
    procedure Execute; override;
  public
    Addr: string;
    Port: Integer;
    constructor Create(const AAddr: string; APort: Integer);
  end;

var
  Worker: TWsjtThread = nil;
  Gen: Integer = 0;   { main thread only }

{ ---------- reading a QDataStream ---------- }

type
  TReader = record
    P, Len: Integer;
    Ok: Boolean;
  end;

function RdU8(const B: array of Byte; var R: TReader): Byte;
begin
  Result := 0;
  if R.P + 1 > R.Len then
  begin
    R.Ok := False;
    Exit;
  end;
  Result := B[R.P];
  Inc(R.P);
end;

function RdU32(const B: array of Byte; var R: TReader): LongWord;
begin
  Result := 0;
  if R.P + 4 > R.Len then
  begin
    R.Ok := False;
    Exit;
  end;
  Result := (LongWord(B[R.P]) shl 24) or (LongWord(B[R.P + 1]) shl 16) or
    (LongWord(B[R.P + 2]) shl 8) or LongWord(B[R.P + 3]);
  Inc(R.P, 4);
end;

function RdU64(const B: array of Byte; var R: TReader): QWord;
var
  Hi, Lo: LongWord;
begin
  Hi := RdU32(B, R);
  Lo := RdU32(B, R);
  Result := (QWord(Hi) shl 32) or Lo;
end;

function RdUtf8(const B: array of Byte; var R: TReader): string;
var
  N: LongWord;
begin
  Result := '';
  N := RdU32(B, R);
  if not R.Ok or (N = $FFFFFFFF) or (N = 0) then Exit;
  if (N > 4096) or (R.P + Integer(N) > R.Len) then
  begin
    R.Ok := False;
    Exit;
  end;
  SetLength(Result, N);
  Move(B[R.P], Result[1], N);
  Inc(R.P, N);
end;

{ QDateTime: Julian day, milliseconds of the day, time spec (+ offset) }
function RdDateTime(const B: array of Byte; var R: TReader): TDateTime;
var
  Jd: Int64;
  Ms: LongWord;
  Spec: Byte;
begin
  Result := 0;
  Jd := Int64(RdU64(B, R));
  Ms := RdU32(B, R);
  Spec := RdU8(B, R);
  if Spec = 2 then RdU32(B, R)            { offset from UTC, s }
  else if Spec = 3 then RdUtf8(B, R);     { time zone id }
  if not R.Ok or (Jd <= 0) then Exit;
  { Julian day 2440588 = 1970-01-01 = TDateTime 25569 }
  Result := (Jd - 2415019) + Ms / MSecsPerDay;
end;

{ ---------- the thread ---------- }

constructor TWsjtThread.Create(const AAddr: string; APort: Integer);
begin
  Addr := AAddr;
  Port := APort;
  FSock := -1;
  FGen := Gen;
  FreeOnTerminate := True;
  inherited Create(False);
end;

procedure TWsjtThread.Deliver;
begin
  if FGen <> Gen then Exit;
  WsjtLastSeen := Now;
  WsjtLastId := FMsg.Id;
  WsjtErr := '';
  if Assigned(WsjtOnMessage) then WsjtOnMessage(FMsg);
end;

procedure TWsjtThread.ReportErr;
begin
  if FGen <> Gen then Exit;
  WsjtErr := FErr;
  if Assigned(WsjtOnMessage) then
  begin
    FMsg.Kind := -1;
    WsjtOnMessage(FMsg);
  end;
end;

procedure TWsjtThread.Parse(const B: array of Byte; ALen: Integer);
var
  R: TReader;
  Kind: LongWord;
  TOff, TOn: TDateTime;
  TxHz: QWord;
  FS: TFormatSettings;
  Q: TQso;
begin
  R.P := 0;
  R.Len := ALen;
  R.Ok := True;
  if RdU32(B, R) <> Magic then Exit;
  RdU32(B, R);  { schema }
  Kind := RdU32(B, R);
  FMsg.Id := RdUtf8(B, R);
  FMsg.Kind := Integer(Kind);
  FMsg.DialHz := 0;
  FMsg.Mode := '';
  FMsg.DxCall := '';
  FMsg.DxGrid := '';
  FMsg.Transmitting := False;
  if not R.Ok then Exit;
  case Kind of
    0, 6: Synchronize(@Deliver);
    1:
      begin
        FMsg.DialHz := Int64(RdU64(B, R));
        FMsg.Mode := UpperCase(RdUtf8(B, R));
        FMsg.DxCall := UpperCase(Trim(RdUtf8(B, R)));
        RdUtf8(B, R);  { report }
        RdUtf8(B, R);  { Tx mode }
        RdU8(B, R);    { Tx enabled }
        FMsg.Transmitting := RdU8(B, R) <> 0;
        RdU8(B, R);    { decoding }
        RdU32(B, R);   { Rx DF }
        RdU32(B, R);   { Tx DF }
        RdUtf8(B, R);  { DE call }
        RdUtf8(B, R);  { DE grid }
        FMsg.DxGrid := UpperCase(Trim(RdUtf8(B, R)));
        if R.Ok or (FMsg.DialHz > 0) then Synchronize(@Deliver);
      end;
    5:
      begin
        Q.Dxcc := '';
        Q.Country := '';
        TOff := RdDateTime(B, R);
        Q.Call := UpperCase(Trim(RdUtf8(B, R)));
        Q.Locator := UpperCase(Trim(RdUtf8(B, R)));
        TxHz := RdU64(B, R);
        Q.Mode := UpperCase(Trim(RdUtf8(B, R)));
        Q.RstS := Trim(RdUtf8(B, R));
        Q.RstR := Trim(RdUtf8(B, R));
        Q.Power := Trim(RdUtf8(B, R));
        Q.Comment := Trim(RdUtf8(B, R));
        Q.Name := Trim(RdUtf8(B, R));
        TOn := RdDateTime(B, R);
        if not R.Ok and (TOn = 0) then TOn := TOff;
        if TOn = 0 then TOn := TOff;
        if (Q.Call = '') or (TOn = 0) then Exit;
        Q.QDate := FormatDateTime('yyyymmdd', TOn);
        Q.QTime := FormatDateTime('hhnnss', TOn);
        FS := DefaultFormatSettings;
        FS.DecimalSeparator := '.';
        if TxHz > 0 then
        begin
          Q.Freq := FormatFloat('0.000000', TxHz / 1000000, FS);
          Q.Band := BandFromFreq(TxHz / 1000000);
        end;
        { WSJT-X writes the power as "100" or "100W" }
        Q.Power := StringReplace(UpperCase(Q.Power), 'W', '', [rfReplaceAll]);
        Q.Confirmed := False;
        Q.Id := 0;
        FMsg.Q := Q;
        FMsg.DxCall := Q.Call;
        FMsg.DialHz := Int64(TxHz);
        FMsg.Mode := Q.Mode;
        Synchronize(@Deliver);
      end;
  end;
end;

procedure TWsjtThread.Execute;
var
  SA, From: TInetSockAddr;
  FromLen: TSockLen;
  Opt: LongInt;
  Mreq: TIpMreq;
  Buf: array[0..8191] of Byte;
  N: LongInt;
  A: in_addr;
  {$IFDEF UNIX}
  Tv: TTimeVal;
  {$ELSE}
  Ms: LongInt;
  {$ENDIF}
begin
  FSock := fpSocket(AF_INET, SOCK_DGRAM, 0);
  if FSock < 0 then
  begin
    FErr := 'UDP socket: error ' + IntToStr(SocketError);
    Synchronize(@ReportErr);
    Exit;
  end;
  try
    { other programs may listen to the same multicast group }
    Opt := 1;
    fpSetSockOpt(FSock, SOL_SOCKET, SO_REUSEADDR, @Opt, SizeOf(Opt));
    FillChar(SA, SizeOf(SA), 0);
    SA.sin_family := AF_INET;
    SA.sin_port := htons(Port);
    SA.sin_addr.s_addr := 0;  { any address }
    if fpBind(FSock, @SA, SizeOf(SA)) <> 0 then
    begin
      FErr := Format('UDP port %d is busy (another program listens to it)', [Port]);
      Synchronize(@ReportErr);
      Exit;
    end;
    A := StrToNetAddr(Addr);
    { 224.0.0.0 - 239.255.255.255: join the multicast group }
    if (A.s_bytes[1] >= 224) and (A.s_bytes[1] <= 239) then
    begin
      Mreq.MultiAddr := A;
      Mreq.Iface.s_addr := 0;
      if fpSetSockOpt(FSock, OptIpProto, OptAddMember, @Mreq, SizeOf(Mreq)) <> 0 then
      begin
        FErr := 'UDP: cannot join the multicast group ' + Addr;
        Synchronize(@ReportErr);
      end;
    end;
    { wake up twice a second to see whether we must stop }
    {$IFDEF UNIX}
    Tv.tv_sec := 0;
    Tv.tv_usec := 500000;
    fpSetSockOpt(FSock, SOL_SOCKET, SO_RCVTIMEO, @Tv, SizeOf(Tv));
    {$ELSE}
    Ms := 500;
    fpSetSockOpt(FSock, SOL_SOCKET, SO_RCVTIMEO, @Ms, SizeOf(Ms));
    {$ENDIF}
    while not Terminated do
    begin
      FromLen := SizeOf(From);
      N := fpRecvFrom(FSock, @Buf[0], SizeOf(Buf), 0, @From, @FromLen);
      if Terminated then Break;
      if N >= 12 then
      try
        Parse(Buf, N);
      except
        { a message we do not understand is skipped }
      end;
    end;
  finally
    CloseSocket(FSock);
    FSock := -1;
  end;
end;

{ ---------- control ---------- }

procedure WsjtStop;
begin
  { not waited for: the thread wakes up within half a second and frees itself }
  Inc(Gen);
  if Worker = nil then Exit;
  Worker.Terminate;
  Worker := nil;
end;

procedure WsjtStart(const AAddr: string; APort: Integer);
var
  A: string;
begin
  WsjtStop;
  WsjtErr := '';
  A := Trim(AAddr);
  if A = '' then A := '127.0.0.1';
  if (APort <= 0) or (APort > 65535) then APort := 2237;
  Worker := TWsjtThread.Create(A, APort);
end;

function WsjtRunning: Boolean;
begin
  Result := Worker <> nil;
end;

finalization
  WsjtOnMessage := nil;
end.
