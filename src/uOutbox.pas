unit uOutbox;

{ The queue of QSOs that could not reach the Wavelog server (no internet, the
  server is down...). They are kept in outbox.adi next to settings.ini, so they
  survive a restart, and are sent again later.
  Also: SameQso - are two QSO records the same contact. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, uApi, uSettings;

var
  { newest last }
  Outbox: TQsoArray;

procedure OutboxLoad;
procedure OutboxSave;
procedure OutboxAdd(const Q: TQso);
{ remove the QSOs that are in AList with AFlags[i] <> 0 (sent, dupe or refused);
  returns how many were removed }
function OutboxRemoveDone(const AList: TQsoArray; const AFlags: array of Integer): Integer;
function OutboxFile: string;
{ refused QSOs are kept here for the operator (they are not sent again) }
procedure SaveRefused(const Q: TQso; const AWhy: string);

{ same contact: callsign, date, time to the minute (the server may store it with
  or without seconds) and band }
function SameQso(const A, B: TQso): Boolean;

implementation

function OutboxFile: string;
begin
  Result := ExtractFilePath(SettingsFile) + 'outbox.adi';
end;

function Digits(const S: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Length(S) do
    if S[I] in ['0'..'9'] then Result := Result + S[I];
end;

function SameQso(const A, B: TQso): Boolean;
begin
  Result := SameText(A.Call, B.Call) and (Digits(A.QDate) = Digits(B.QDate)) and
    (Copy(Digits(A.QTime), 1, 4) = Copy(Digits(B.QTime), 1, 4)) and SameText(A.Band, B.Band);
end;

{ the ADIF of a QSO plus DXCC / country (the queue keeps them for the tables) }
function RecordOf(const Q: TQso): string;
var
  Extra: string;
begin
  Result := BuildAdif(Q);
  Extra := '';
  if Q.Dxcc <> '' then
    Extra := Extra + '<DXCC:' + IntToStr(Length(Q.Dxcc)) + '>' + Q.Dxcc + ' ';
  if Q.Country <> '' then
    Extra := Extra + '<COUNTRY:' + IntToStr(Length(Q.Country)) + '>' + Q.Country + ' ';
  if Extra <> '' then
    Result := StringReplace(Result, '<EOR>', Extra + '<EOR>', [rfIgnoreCase]);
end;

procedure OutboxLoad;
var
  L: TStringList;
begin
  SetLength(Outbox, 0);
  if not FileExists(OutboxFile) then Exit;
  L := TStringList.Create;
  try
    try
      L.LoadFromFile(OutboxFile);
      Outbox := ParseAdif(L.Text);
    except
      SetLength(Outbox, 0);
    end;
  finally
    L.Free;
  end;
end;

procedure OutboxSave;
var
  L: TStringList;
  I: Integer;
begin
  if Length(Outbox) = 0 then
  begin
    if FileExists(OutboxFile) then DeleteFile(OutboxFile);
    Exit;
  end;
  L := TStringList.Create;
  try
    L.Add('Wavelog Desktop: QSOs waiting to be sent to Wavelog');
    L.Add('<ADIF_VER:5>3.1.4 <PROGRAMID:15>Wavelog Desktop <EOH>');
    for I := 0 to High(Outbox) do
      L.Add(RecordOf(Outbox[I]));
    try
      ForceDirectories(ExtractFilePath(OutboxFile));
      L.SaveToFile(OutboxFile);
    except
      on E: Exception do LogError('outbox.adi: ' + E.Message);
    end;
  finally
    L.Free;
  end;
end;

procedure OutboxAdd(const Q: TQso);
var
  I: Integer;
begin
  for I := 0 to High(Outbox) do
    if SameQso(Outbox[I], Q) then Exit;  { already waiting }
  SetLength(Outbox, Length(Outbox) + 1);
  Outbox[High(Outbox)] := Q;
  OutboxSave;
end;

function OutboxRemoveDone(const AList: TQsoArray; const AFlags: array of Integer): Integer;
var
  Keep: TQsoArray;
  I, K, N: Integer;
  Done: Boolean;
begin
  Result := 0;
  SetLength(Keep, 0);
  N := 0;
  for I := 0 to High(Outbox) do
  begin
    Done := False;
    for K := 0 to High(AList) do
      if (K <= High(AFlags)) and (AFlags[K] <> 0) and SameQso(AList[K], Outbox[I]) then
      begin
        Done := True;
        Break;
      end;
    if Done then
      Inc(Result)
    else
    begin
      SetLength(Keep, N + 1);
      Keep[N] := Outbox[I];
      Inc(N);
    end;
  end;
  Outbox := Keep;
  OutboxSave;
end;

procedure SaveRefused(const Q: TQso; const AWhy: string);
var
  F: TextFile;
  Fn: string;
begin
  Fn := ExtractFilePath(SettingsFile) + 'refused.adi';
  try
    AssignFile(F, Fn);
    if FileExists(Fn) then Append(F) else Rewrite(F);
    try
      WriteLn(F, RecordOf(Q));
    finally
      CloseFile(F);
    end;
  except
  end;
  LogError('Wavelog refused a queued QSO (' + Q.Call + ' ' + Q.QDate + ' ' + Q.QTime +
    '): ' + AWhy + ' - saved to refused.adi');
end;

end.
