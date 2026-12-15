unit uNet;

{ All talking to the Wavelog server happens in background threads, so the
  window never freezes. Two lanes, each with its own thread:
  - quick jobs (check, stations, lookup, post, edit, delete, sending the queue);
  - long jobs (downloading the log, ADIF import),
  so a callsign lookup or a new QSO never waits for a log download.
  In each lane jobs are done one after another; OnDone runs in the main thread. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, SyncObjs, uApi;

type
  TNetKind = (nkCheck, nkStations, nkFetch, nkLookup, nkPost, nkUpdate,
    nkDelete, nkImport, nkFlush, nkUpload, nkDeleteMany, nkRadio);

  TNetJob = class;
  TNetDone = procedure(AJob: TNetJob) of object;

  TNetJob = class
  public
    Kind: TNetKind;
    { input }
    Q, NewQ: TQso;              { post / update / delete }
    Call, Band, Mode: string;   { lookup }
    List: TQsoArray;            { import / flush (the queue) }
    Abort: Boolean;             { import: set by the main thread to stop }
    SinceId: Int64;             { fetch: 0 = the whole log }
    { output }
    Ok, IsDupe: Boolean;
    Msg: string;
    Status: Integer;            { post: HTTP status (0 = no answer) }
    LastId: Int64;              { fetch: pass as SinceId next time }
    Total: Int64;               { fetch: QSOs on the server (-1 = unknown) }
    Hz: Int64;                  { radio: the rig's frequency }
    Source: Integer;            { post: 0 = the form, 1 = WSJT-X }
    Flags: array of Integer;    { flush: per QSO 1 = sent, 2 = dupe, 3 = rejected, 0 = not sent }
    Qsos: TQsoArray;
    Ids, Names, Grids: TStringList;
    Info: TLookupInfo;
    NOk, NDup, NSkip, NErr, Done: Integer;
    { called in the main thread }
    OnDone: TNetDone;
    OnProgress: TNetDone;       { import only }
    constructor Create(AKind: TNetKind);
    destructor Destroy; override;
  end;

{ queue a job; the queue owns it and frees it after OnDone }
procedure NetPost(AJob: TNetJob);
{ number of queued + running jobs (main thread only) }
function NetPending: Integer;
{ call when the main window closes: no more callbacks after this }
procedure NetShutdown;

implementation

type
  TNetWorker = class(TThread)
  private
    FLane: Integer;
    FJob: TNetJob;
    procedure CallDone;
    procedure CallProgress;
    procedure RunJob(J: TNetJob);
  protected
    procedure Execute; override;
  end;

var
  GLock: TCriticalSection;
  GWake: array[0..1] of TEvent;
  GQueue: array[0..1] of TList;
  GWorker: array[0..1] of TNetWorker;
  GPending: Integer;
  GStopped: Boolean;

{ 1 = the slow lane (whole log, import), 0 = everything else }
function LaneOf(AKind: TNetKind): Integer;
begin
  if AKind in [nkFetch, nkImport, nkUpload, nkDeleteMany] then Result := 1 else Result := 0;
end;

constructor TNetJob.Create(AKind: TNetKind);
begin
  inherited Create;
  Kind := AKind;
  Ids := TStringList.Create;
  Names := TStringList.Create;
  Grids := TStringList.Create;
end;

destructor TNetJob.Destroy;
begin
  Ids.Free;
  Names.Free;
  Grids.Free;
  inherited Destroy;
end;

procedure NetPost(AJob: TNetJob);
var
  L: Integer;
begin
  if GStopped then
  begin
    AJob.Free;
    Exit;
  end;
  L := LaneOf(AJob.Kind);
  if GWorker[L] = nil then
  begin
    GWorker[L] := TNetWorker.Create(True);
    GWorker[L].FLane := L;
    GWorker[L].FreeOnTerminate := True;
    GWorker[L].Start;
  end;
  Inc(GPending);
  GLock.Enter;
  try
    GQueue[L].Add(AJob);
  finally
    GLock.Leave;
  end;
  GWake[L].SetEvent;
end;

function NetPending: Integer;
begin
  Result := GPending;
end;

procedure NetShutdown;
var
  L: Integer;
begin
  GStopped := True;
  for L := 0 to 1 do
    if GWorker[L] <> nil then
    begin
      GWorker[L].Terminate;
      GWake[L].SetEvent;
    end;
end;

{ TNetWorker }

procedure TNetWorker.CallDone;
begin
  { runs in the main thread }
  Dec(GPending);
  if GStopped then Exit;
  if Assigned(FJob.OnDone) then FJob.OnDone(FJob);
end;

procedure TNetWorker.CallProgress;
begin
  if GStopped then Exit;
  if Assigned(FJob.OnProgress) then FJob.OnProgress(FJob);
end;

procedure TNetWorker.RunJob(J: TNetJob);
var
  I: Integer;
  Q: TQso;
  Ok, Dup, Consec: Integer;
  M: string;
  F: Double;
  FS: TFormatSettings;
  IsD: Boolean;
begin
  case J.Kind of
    nkCheck: J.Ok := ApiCheck(J.Msg);
    nkStations: J.Ok := ApiStations(J.Ids, J.Names, J.Grids);
    nkFetch:
      begin
        J.Ok := ApiFetchLog(J.SinceId, J.Qsos, J.LastId, J.Msg);
        { the number of QSOs on the server: tells a deletion in Wavelog }
        J.Total := -1;
        if J.Ok and not Terminated then ApiCountQsos(J.Total);
      end;
    nkLookup: J.Ok := ApiLookup(J.Call, J.Band, J.Mode, J.Info);
    nkPost:
      begin
        J.Ok := ApiPostQso(J.Q, J.Msg, J.IsDupe);
        J.Status := ApiLastStatus;
      end;
    nkFlush, nkUpload:
      begin
        { the queue / the local logbook to the server: stop at the first QSO that
          gets no answer (still offline) }
        SetLength(J.Flags, Length(J.List));
        for I := 0 to High(J.List) do
          J.Flags[I] := 0;
        for I := 0 to High(J.List) do
        begin
          if Terminated or J.Abort then Break;
          if (J.Kind = nkUpload) and (I mod 3 = 0) then
          begin
            J.Done := I;
            FJob := J;
            Synchronize(@CallProgress);
          end;
          if ApiPostQso(J.List[I], M, IsD) then
            J.Flags[I] := 1
          else if IsD then
            J.Flags[I] := 2
          else if (ApiLastStatus >= 400) and (ApiLastStatus < 500) and
            (ApiLastStatus <> 401) and (ApiLastStatus <> 403) and (ApiLastStatus <> 429) then
          begin
            J.Flags[I] := 3;  { the server refuses this QSO: do not send it again and again }
            J.Msg := M;
          end
          else
          begin
            J.Msg := M;
            Break;
          end;
        end;
        J.Ok := True;
      end;
    nkUpdate: J.Ok := ApiUpdateQso(J.Q, J.NewQ, J.Msg);
    nkDelete: J.Ok := ApiDeleteQso(J.Q, J.Msg);
    nkRadio:
      begin
        J.Ok := ApiRadio(J.Call, J.Hz, J.Mode, J.Q.Power, J.Msg);
        J.Status := ApiLastStatus;
      end;
    nkDeleteMany:
      begin
        { several rows of the log table, one request each }
        for I := 0 to High(J.List) do
        begin
          if J.Abort or Terminated then Break;
          if ApiDeleteQso(J.List[I], M) then
            Inc(J.NOk)
          else
          begin
            Inc(J.NErr);
            J.Msg := M;
          end;
        end;
        J.Ok := J.NErr = 0;
      end;
    nkImport:
      begin
        FS := DefaultFormatSettings;
        FS.DecimalSeparator := '.';
        Consec := 0;
        Ok := 0;
        Dup := 0;
        for I := 0 to High(J.List) do
        begin
          if J.Abort or Terminated then Break;
          Q := J.List[I];
          if Length(Q.QTime) = 4 then Q.QTime := Q.QTime + '00';
          F := StrToFloatDef(Q.Freq, 0, FS);
          if (Q.Band = '') and (F > 0) then Q.Band := BandFromFreq(F);
          if (Q.Call = '') or (Length(Q.QDate) <> 8) or (Q.Mode = '') or
             ((F <= 0) and (Q.Band = '')) then
            Inc(J.NSkip)
          else if ApiPostQso(Q, M, IsD) then
          begin
            Inc(Ok);
            Consec := 0;
          end
          else if IsD then
          begin
            Inc(Dup);
            Consec := 0;
          end
          else
          begin
            Inc(J.NErr);
            Inc(Consec);
            J.Msg := M;
            if Consec >= 5 then Break;  { the server is probably unreachable }
          end;
          J.NOk := Ok;
          J.NDup := Dup;
          J.Done := I + 1;
          if (I mod 3 = 0) and not Terminated then
          begin
            FJob := J;
            Synchronize(@CallProgress);
          end;
        end;
        J.Ok := (J.NErr = 0);
      end;
  end;
end;

procedure TNetWorker.Execute;
var
  J: TNetJob;
begin
  while not Terminated do
  begin
    GWake[FLane].WaitFor(500);
    repeat
      J := nil;
      GLock.Enter;
      try
        if GQueue[FLane].Count > 0 then
        begin
          J := TNetJob(GQueue[FLane][0]);
          GQueue[FLane].Delete(0);
        end;
      finally
        GLock.Leave;
      end;
      if J = nil then Break;
      try
        if not Terminated then RunJob(J);
      except
        on E: Exception do
        begin
          J.Ok := False;
          J.Msg := E.Message;
        end;
      end;
      if not Terminated then
      begin
        FJob := J;
        Synchronize(@CallDone);
      end;
      J.Free;
    until Terminated;
  end;
end;

initialization
  GLock := TCriticalSection.Create;
  GWake[0] := TEvent.Create(nil, False, False, '');
  GWake[1] := TEvent.Create(nil, False, False, '');
  GQueue[0] := TList.Create;
  GQueue[1] := TList.Create;

finalization
  { a worker may still be blocked in a network call; the process exits anyway }
  if (GWorker[0] = nil) and (GWorker[1] = nil) then
  begin
    GQueue[0].Free;
    GQueue[1].Free;
    GWake[0].Free;
    GWake[1].Free;
    GLock.Free;
  end;

end.
