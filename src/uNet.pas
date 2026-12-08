unit uNet;

{ All talking to the Wavelog server happens in ONE background thread, so the
  window never freezes. Jobs are done one after another (in order); when a job
  is finished its OnDone handler is called in the main (GUI) thread. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, SyncObjs, uApi;

type
  TNetKind = (nkCheck, nkStations, nkFetch, nkLookup, nkPost, nkUpdate,
    nkDelete, nkImport);

  TNetJob = class;
  TNetDone = procedure(AJob: TNetJob) of object;

  TNetJob = class
  public
    Kind: TNetKind;
    { input }
    Q, NewQ: TQso;              { post / update / delete }
    Call, Band, Mode: string;   { lookup }
    List: TQsoArray;            { import }
    Abort: Boolean;             { import: set by the main thread to stop }
    { output }
    Ok, IsDupe: Boolean;
    Msg: string;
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
    FJob: TNetJob;
    procedure CallDone;
    procedure CallProgress;
    procedure RunJob(J: TNetJob);
  protected
    procedure Execute; override;
  end;

var
  GLock: TCriticalSection;
  GWake: TEvent;
  GQueue: TList;
  GWorker: TNetWorker;
  GPending: Integer;
  GStopped: Boolean;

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
begin
  if GStopped then
  begin
    AJob.Free;
    Exit;
  end;
  if GWorker = nil then
  begin
    GWorker := TNetWorker.Create(True);
    GWorker.FreeOnTerminate := True;
    GWorker.Start;
  end;
  Inc(GPending);
  GLock.Enter;
  try
    GQueue.Add(AJob);
  finally
    GLock.Leave;
  end;
  GWake.SetEvent;
end;

function NetPending: Integer;
begin
  Result := GPending;
end;

procedure NetShutdown;
begin
  GStopped := True;
  if GWorker <> nil then
  begin
    GWorker.Terminate;
    GWake.SetEvent;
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
    nkFetch: J.Ok := ApiFetchLog(J.Qsos, J.Msg);
    nkLookup: J.Ok := ApiLookup(J.Call, J.Band, J.Mode, J.Info);
    nkPost: J.Ok := ApiPostQso(J.Q, J.Msg, J.IsDupe);
    nkUpdate: J.Ok := ApiUpdateQso(J.Q, J.NewQ, J.Msg);
    nkDelete: J.Ok := ApiDeleteQso(J.Q, J.Msg);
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
    GWake.WaitFor(500);
    repeat
      J := nil;
      GLock.Enter;
      try
        if GQueue.Count > 0 then
        begin
          J := TNetJob(GQueue[0]);
          GQueue.Delete(0);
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
  GWake := TEvent.Create(nil, False, False, '');
  GQueue := TList.Create;

finalization
  { the worker may still be blocked in a network call; the process exits anyway }
  if GWorker = nil then
  begin
    GQueue.Free;
    GWake.Free;
    GLock.Free;
  end;

end.
