unit uLocalDb;

{ Local logbook in SQLite (mode "without a Wavelog server").
  The SQLite library is loaded at run time: sqlite3.dll next to the program on
  Windows, the system libsqlite3 on Linux. One file: logbook.sqlite next to
  settings.ini. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, sqlite3dyn, uApi, uSettings;

type
  { a place you work from (local logbook) }
  TDbStation = record
    Id: Int64;
    Name, Callsign, Grid: string;
  end;
  TDbStations = array of TDbStation;

var
  { new QSOs go to this station; the log shows only its QSOs }
  DbCurrentStation: Int64 = 0;

function DbOpen(const AFile: string; out AErr: string): Boolean;
procedure DbClose;
function DbReady: Boolean;
function DbFileName: string;
{ newest first }
function DbLoadAll(out Q: TQsoArray; out AErr: string): Boolean;
{ same call, band, mode, date and minute already in the log }
function DbIsDupe(const Q: TQso): Boolean;
function DbAdd(var Q: TQso; out AErr: string): Boolean;
function DbUpdate(const Q: TQso; out AErr: string): Boolean;
function DbDelete(AId: Int64; out AErr: string): Boolean;
function DbStations(out L: TDbStations): Boolean;
function DbSaveStation(var St: TDbStation; out AErr: string): Boolean;
{ refused while the station still has QSOs }
function DbDeleteStation(AId: Int64; out AErr: string): Boolean;
function DbStationQsos(AId: Int64): Integer;
{ QSOs of the current station not yet sent to a Wavelog server, oldest first }
function DbUnsent(out Q: TQsoArray; out AErr: string): Boolean;
{ mark QSOs (by row id) as sent to Wavelog }
function DbMarkSent(const AIds: array of Int64): Boolean;
{ ADIF import in one transaction; duplicates are skipped }
function DbImport(const L: TQsoArray; out NOk, NDup, NSkip: Integer; out AErr: string): Boolean;

const
  BackupKeep = 10;   { copies of logbook.sqlite that are kept }

{ the folder of the copies: "backup" next to settings.ini }
function DbBackupDir: string;
{ a copy of the open logbook: once a day (AForce = now, even if there is one for
  today). AFile = '' when nothing had to be done. The oldest copies are deleted. }
function DbBackup(AForce: Boolean; out AFile, AErr: string): Boolean;

implementation

var
  Db: psqlite3 = nil;
  LibLoaded: Boolean = False;
  FileNm: string = '';

const
  QsoCols = 'call, qso_date, time_on, band, mode, freq, rst_sent, rst_rcvd, name, qth, ' +
    'gridsquare, comment, tx_pwr, dxcc, country, confirmed, ' +
    'prop_mode, sat_name, freq_rx, band_rx, qsl, cqz, ituz, contest_id, stx, srx';
  { the columns added in 0.9.0 (satellite, QSL, zones, contest) }
  NewCols: array[0..9] of string = ('prop_mode', 'sat_name', 'freq_rx', 'band_rx', 'qsl',
    'cqz', 'ituz', 'contest_id', 'stx', 'srx');

function LastErr: string;
begin
  if Db <> nil then Result := sqlite3_errmsg(Db) else Result := 'database not open';
end;

function Exec(const ASql: string; out AErr: string): Boolean;
var
  E: PChar;
begin
  E := nil;
  Result := sqlite3_exec(Db, PChar(ASql), nil, nil, @E) = SQLITE_OK;
  AErr := '';
  if not Result then
  begin
    if E <> nil then
    begin
      AErr := E;
      sqlite3_free(E);
    end
    else
      AErr := LastErr;
  end;
end;

function Prepare(const ASql: string; out S: psqlite3_stmt; out AErr: string): Boolean;
begin
  S := nil;
  Result := sqlite3_prepare_v2(Db, PChar(ASql), -1, @S, nil) = SQLITE_OK;
  if Result then AErr := '' else AErr := LastErr;
end;

{ the string must stay alive until sqlite3_step - it always does here }
procedure BindS(S: psqlite3_stmt; AIdx: Integer; const V: string);
begin
  sqlite3_bind_text(S, AIdx, PChar(V), Length(V), nil);
end;

function ColS(S: psqlite3_stmt; AIdx: Integer): string;
var
  P: PChar;
begin
  P := PChar(sqlite3_column_text(S, AIdx));
  if P = nil then Result := '' else Result := P;
end;

procedure EnsureStation; forward;

function LoadLib(out AErr: string): Boolean;
const
  {$IFDEF WINDOWS}
  Names: array[0..1] of string = ('sqlite3.dll', 'sqlite3.dll');
  {$ELSE}
  Names: array[0..2] of string = ('libsqlite3.so', 'libsqlite3.so.0', 'libsqlite3.so.3');
  {$ENDIF}
var
  I: Integer;
begin
  Result := LibLoaded;
  AErr := '';
  if Result then Exit;
  for I := Low(Names) to High(Names) do
  begin
    try
      {$IFDEF WINDOWS}
      { first next to the program, then wherever Windows finds it }
      if I = 0 then
        InitializeSqlite(UnicodeString(ExtractFilePath(ParamStr(0)) + Names[I]))
      else
        InitializeSqlite(UnicodeString(Names[I]));
      {$ELSE}
      InitializeSqlite(UnicodeString(Names[I]));
      {$ENDIF}
      LibLoaded := True;
      Result := True;
      Exit;
    except
      on E: Exception do AErr := E.Message;
    end;
  end;
  {$IFDEF WINDOWS}
  AErr := 'sqlite3.dll not found next to the program';
  {$ELSE}
  AErr := 'libsqlite3 not found (install the sqlite package)';
  {$ENDIF}
end;

function DbOpen(const AFile: string; out AErr: string): Boolean;
var
  I: Integer;
begin
  Result := False;
  DbClose;
  if not LoadLib(AErr) then Exit;
  ForceDirectories(ExtractFilePath(AFile));
  if sqlite3_open(PChar(AFile), @Db) <> SQLITE_OK then
  begin
    AErr := LastErr;
    DbClose;
    Exit;
  end;
  FileNm := AFile;
  if not Exec('CREATE TABLE IF NOT EXISTS qso (' +
    'id INTEGER PRIMARY KEY AUTOINCREMENT, call TEXT NOT NULL, qso_date TEXT, time_on TEXT, ' +
    'band TEXT, mode TEXT, freq TEXT, rst_sent TEXT, rst_rcvd TEXT, name TEXT, qth TEXT, ' +
    'gridsquare TEXT, comment TEXT, tx_pwr TEXT, dxcc TEXT, country TEXT, ' +
    'confirmed INTEGER DEFAULT 0, created TEXT DEFAULT CURRENT_TIMESTAMP)', AErr) then
  begin
    DbClose;
    Exit;
  end;
  Exec('CREATE INDEX IF NOT EXISTS qso_call ON qso(call)', AErr);
  Exec('CREATE INDEX IF NOT EXISTS qso_when ON qso(qso_date, time_on)', AErr);
  { stations (0.7.2+). The column add fails harmlessly when it is already there. }
  Exec('CREATE TABLE IF NOT EXISTS station (id INTEGER PRIMARY KEY AUTOINCREMENT, ' +
    'name TEXT, callsign TEXT, gridsquare TEXT)', AErr);
  Exec('ALTER TABLE qso ADD COLUMN station_id INTEGER DEFAULT 0', AErr);
  Exec('CREATE INDEX IF NOT EXISTS qso_station ON qso(station_id)', AErr);
  { 0.9.0: sent to Wavelog ("Send to Wavelog" on the Log tab) }
  Exec('ALTER TABLE qso ADD COLUMN wl_sent INTEGER DEFAULT 0', AErr);
  for I := Low(NewCols) to High(NewCols) do
    Exec('ALTER TABLE qso ADD COLUMN ' + NewCols[I] + ' TEXT DEFAULT ''''', AErr);
  EnsureStation;
  AErr := '';
  Result := True;
end;

{ there is always at least one station; QSOs without one go to the first }
procedure EnsureStation;
var
  S: psqlite3_stmt;
  E: string;
  Id: Int64;
begin
  Id := 0;
  if Prepare('SELECT id FROM station ORDER BY id LIMIT 1', S, E) then
  try
    if sqlite3_step(S) = SQLITE_ROW then Id := sqlite3_column_int64(S, 0);
  finally
    sqlite3_finalize(S);
  end;
  if Id = 0 then
  begin
    Exec('INSERT INTO station (name, callsign, gridsquare) VALUES (''Home'', '''', '''')', E);
    Id := sqlite3_last_insert_rowid(Db);
  end;
  Exec('UPDATE qso SET station_id = ' + IntToStr(Id) +
    ' WHERE station_id IS NULL OR station_id = 0', E);
end;

procedure DbClose;
begin
  if Db <> nil then sqlite3_close(Db);
  Db := nil;
end;

function DbReady: Boolean;
begin
  Result := Db <> nil;
end;

function DbFileName: string;
begin
  Result := FileNm;
end;

function DbBackupDir: string;
begin
  if FileNm <> '' then
    Result := ExtractFilePath(FileNm) + 'backup' + PathDelim
  else
    Result := ExtractFilePath(SettingsFile) + 'backup' + PathDelim;
end;

function CopyFileTo(const ASrc, ADst: string): Boolean;
var
  A, B: TFileStream;
begin
  Result := False;
  try
    A := TFileStream.Create(ASrc, fmOpenRead or fmShareDenyNone);
    try
      B := TFileStream.Create(ADst, fmCreate);
      try
        B.CopyFrom(A, 0);
      finally
        B.Free;
      end;
    finally
      A.Free;
    end;
    Result := True;
  except
    Result := False;
  end;
end;

function DbBackup(AForce: Boolean; out AFile, AErr: string): Boolean;
var
  Dir, Day, Nm: string;
  L: TStringList;
  SR: TSearchRec;
  S: psqlite3_stmt;
  Cnt: Int64;
  I: Integer;
begin
  Result := False;
  AFile := '';
  AErr := '';
  if Db = nil then
  begin
    AErr := 'database not open';
    Exit;
  end;
  Dir := DbBackupDir;
  Day := FormatDateTime('yyyy-mm-dd', Now);
  Nm := Dir + 'logbook_' + Day + '.sqlite';
  if FileExists(Nm) then
  begin
    if not AForce then
    begin
      Result := True;  { today's copy is there }
      Exit;
    end;
    Nm := Dir + 'logbook_' + Day + '_' + FormatDateTime('hhnnss', Now) + '.sqlite';
  end;
  if not AForce then
  begin
    { an empty logbook is not worth a copy }
    Cnt := 0;
    if Prepare('SELECT COUNT(*) FROM qso', S, AErr) then
    try
      if sqlite3_step(S) = SQLITE_ROW then Cnt := sqlite3_column_int64(S, 0);
    finally
      sqlite3_finalize(S);
    end;
    if Cnt = 0 then
    begin
      Result := True;
      Exit;
    end;
  end;
  if not ForceDirectories(Dir) then
  begin
    AErr := 'cannot create ' + Dir;
    Exit;
  end;
  { VACUUM INTO writes a clean, consistent copy (SQLite 3.27+); a plain file
    copy is the fallback }
  if not Exec('VACUUM INTO ''' + StringReplace(Nm, '''', '''''', [rfReplaceAll]) + '''', AErr) then
  begin
    if FileExists(Nm) then DeleteFile(Nm);
    if not CopyFileTo(FileNm, Nm) then
    begin
      AErr := 'copy failed: ' + AErr;
      Exit;
    end;
    AErr := '';
  end;
  AFile := Nm;
  Result := True;
  { keep the newest BackupKeep copies (the names sort by date) }
  L := TStringList.Create;
  try
    if FindFirst(Dir + 'logbook_*.sqlite', faAnyFile, SR) = 0 then
    try
      repeat
        if (SR.Attr and faDirectory) = 0 then L.Add(SR.Name);
      until FindNext(SR) <> 0;
    finally
      FindClose(SR);
    end;
    L.Sort;
    for I := 0 to L.Count - 1 - BackupKeep do
      DeleteFile(Dir + L[I]);
  finally
    L.Free;
  end;
end;

{ the QSOs of the current station that match AWhere (extra SQL condition), in AOrder }
function LoadWhere(const AWhere, AOrder: string; out Q: TQsoArray; out AErr: string): Boolean;
var
  S: psqlite3_stmt;
  N: Integer;
begin
  Result := False;
  SetLength(Q, 0);
  if Db = nil then
  begin
    AErr := LastErr;
    Exit;
  end;
  if not Prepare('SELECT id, ' + QsoCols + ' FROM qso WHERE station_id = ? ' + AWhere +
    ' ORDER BY ' + AOrder, S, AErr) then Exit;
  try
    sqlite3_bind_int64(S, 1, DbCurrentStation);
    N := 0;
    while sqlite3_step(S) = SQLITE_ROW do
    begin
      if N >= Length(Q) then SetLength(Q, N + 1024);
      Q[N].Id := sqlite3_column_int64(S, 0);
      Q[N].Call := ColS(S, 1);
      Q[N].QDate := ColS(S, 2);
      Q[N].QTime := ColS(S, 3);
      Q[N].Band := ColS(S, 4);
      Q[N].Mode := ColS(S, 5);
      Q[N].Freq := ColS(S, 6);
      Q[N].RstS := ColS(S, 7);
      Q[N].RstR := ColS(S, 8);
      Q[N].Name := ColS(S, 9);
      Q[N].Qth := ColS(S, 10);
      Q[N].Locator := ColS(S, 11);
      Q[N].Comment := ColS(S, 12);
      Q[N].Power := ColS(S, 13);
      Q[N].Dxcc := ColS(S, 14);
      Q[N].Country := ColS(S, 15);
      Q[N].Confirmed := sqlite3_column_int64(S, 16) <> 0;
      Q[N].PropMode := ColS(S, 17);
      Q[N].SatName := ColS(S, 18);
      Q[N].FreqRx := ColS(S, 19);
      Q[N].BandRx := ColS(S, 20);
      Q[N].Qsl := ColS(S, 21);
      Q[N].Cqz := ColS(S, 22);
      Q[N].Ituz := ColS(S, 23);
      Q[N].ContestId := ColS(S, 24);
      Q[N].Stx := ColS(S, 25);
      Q[N].Srx := ColS(S, 26);
      Inc(N);
    end;
    SetLength(Q, N);
    Result := True;
  finally
    sqlite3_finalize(S);
  end;
end;

function DbLoadAll(out Q: TQsoArray; out AErr: string): Boolean;
begin
  Result := LoadWhere('', 'qso_date DESC, time_on DESC, id DESC', Q, AErr);
end;

function DbUnsent(out Q: TQsoArray; out AErr: string): Boolean;
begin
  Result := LoadWhere('AND (wl_sent IS NULL OR wl_sent = 0)', 'qso_date, time_on, id', Q, AErr);
end;

function DbMarkSent(const AIds: array of Int64): Boolean;
var
  S: psqlite3_stmt;
  E: string;
  I: Integer;
begin
  Result := False;
  if (Db = nil) or (Length(AIds) = 0) then Exit;
  Exec('BEGIN', E);
  try
    if not Prepare('UPDATE qso SET wl_sent = 1 WHERE id = ?', S, E) then Exit;
    try
      for I := 0 to High(AIds) do
      begin
        sqlite3_reset(S);
        sqlite3_bind_int64(S, 1, AIds[I]);
        sqlite3_step(S);
      end;
      Result := True;
    finally
      sqlite3_finalize(S);
    end;
  finally
    if Result then Exec('COMMIT', E) else Exec('ROLLBACK', E);
  end;
end;

function DbIsDupe(const Q: TQso): Boolean;
var
  S: psqlite3_stmt;
  Err, T4: string;
begin
  Result := False;
  if Db = nil then Exit;
  if not Prepare('SELECT 1 FROM qso WHERE call = ? AND band = ? AND mode = ? AND ' +
    'qso_date = ? AND substr(time_on, 1, 4) = ? AND station_id = ? LIMIT 1', S, Err) then Exit;
  try
    T4 := Copy(Q.QTime, 1, 4);
    BindS(S, 1, Q.Call);
    BindS(S, 2, Q.Band);
    BindS(S, 3, Q.Mode);
    BindS(S, 4, Q.QDate);
    BindS(S, 5, T4);
    sqlite3_bind_int64(S, 6, DbCurrentStation);
    Result := sqlite3_step(S) = SQLITE_ROW;
  finally
    sqlite3_finalize(S);
  end;
end;

procedure BindQso(S: psqlite3_stmt; const Q: TQso);
begin
  BindS(S, 1, Q.Call);
  BindS(S, 2, Q.QDate);
  BindS(S, 3, Q.QTime);
  BindS(S, 4, Q.Band);
  BindS(S, 5, Q.Mode);
  BindS(S, 6, Q.Freq);
  BindS(S, 7, Q.RstS);
  BindS(S, 8, Q.RstR);
  BindS(S, 9, Q.Name);
  BindS(S, 10, Q.Qth);
  BindS(S, 11, Q.Locator);
  BindS(S, 12, Q.Comment);
  BindS(S, 13, Q.Power);
  BindS(S, 14, Q.Dxcc);
  BindS(S, 15, Q.Country);
  sqlite3_bind_int64(S, 16, Ord(Q.Confirmed));
  BindS(S, 17, Q.PropMode);
  BindS(S, 18, Q.SatName);
  BindS(S, 19, Q.FreqRx);
  BindS(S, 20, Q.BandRx);
  BindS(S, 21, Q.Qsl);
  BindS(S, 22, Q.Cqz);
  BindS(S, 23, Q.Ituz);
  BindS(S, 24, Q.ContestId);
  BindS(S, 25, Q.Stx);
  BindS(S, 26, Q.Srx);
end;

function InsertOne(var Q: TQso; out AErr: string): Boolean;
var
  S: psqlite3_stmt;
begin
  Result := False;
  if not Prepare('INSERT INTO qso (' + QsoCols + ', station_id) VALUES ' +
    '(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)', S, AErr) then Exit;
  try
    BindQso(S, Q);
    sqlite3_bind_int64(S, 27, DbCurrentStation);
    if sqlite3_step(S) <> SQLITE_DONE then
    begin
      AErr := LastErr;
      Exit;
    end;
    Q.Id := sqlite3_last_insert_rowid(Db);
    Result := True;
  finally
    sqlite3_finalize(S);
  end;
end;

function DbAdd(var Q: TQso; out AErr: string): Boolean;
begin
  Result := False;
  if Db = nil then
  begin
    AErr := LastErr;
    Exit;
  end;
  Result := InsertOne(Q, AErr);
end;

function DbUpdate(const Q: TQso; out AErr: string): Boolean;
var
  S: psqlite3_stmt;
begin
  Result := False;
  if Db = nil then
  begin
    AErr := LastErr;
    Exit;
  end;
  if not Prepare('UPDATE qso SET call=?, qso_date=?, time_on=?, band=?, mode=?, freq=?, ' +
    'rst_sent=?, rst_rcvd=?, name=?, qth=?, gridsquare=?, comment=?, tx_pwr=?, dxcc=?, ' +
    'country=?, confirmed=?, prop_mode=?, sat_name=?, freq_rx=?, band_rx=?, qsl=?, cqz=?, ' +
    'ituz=?, contest_id=?, stx=?, srx=? WHERE id=?', S, AErr) then Exit;
  try
    BindQso(S, Q);
    sqlite3_bind_int64(S, 27, Q.Id);
    Result := sqlite3_step(S) = SQLITE_DONE;
    if not Result then AErr := LastErr;
  finally
    sqlite3_finalize(S);
  end;
end;

function DbDelete(AId: Int64; out AErr: string): Boolean;
var
  S: psqlite3_stmt;
begin
  Result := False;
  if Db = nil then
  begin
    AErr := LastErr;
    Exit;
  end;
  if not Prepare('DELETE FROM qso WHERE id = ?', S, AErr) then Exit;
  try
    sqlite3_bind_int64(S, 1, AId);
    Result := sqlite3_step(S) = SQLITE_DONE;
    if not Result then AErr := LastErr;
  finally
    sqlite3_finalize(S);
  end;
end;

function DbStations(out L: TDbStations): Boolean;
var
  S: psqlite3_stmt;
  E: string;
  N: Integer;
begin
  Result := False;
  SetLength(L, 0);
  if Db = nil then Exit;
  if not Prepare('SELECT id, name, callsign, gridsquare FROM station ORDER BY id', S, E) then Exit;
  try
    N := 0;
    while sqlite3_step(S) = SQLITE_ROW do
    begin
      SetLength(L, N + 1);
      L[N].Id := sqlite3_column_int64(S, 0);
      L[N].Name := ColS(S, 1);
      L[N].Callsign := ColS(S, 2);
      L[N].Grid := ColS(S, 3);
      Inc(N);
    end;
    Result := True;
  finally
    sqlite3_finalize(S);
  end;
end;

function DbSaveStation(var St: TDbStation; out AErr: string): Boolean;
var
  S: psqlite3_stmt;
begin
  Result := False;
  if Db = nil then
  begin
    AErr := LastErr;
    Exit;
  end;
  if St.Id = 0 then
  begin
    if not Prepare('INSERT INTO station (name, callsign, gridsquare) VALUES (?, ?, ?)', S, AErr) then Exit;
  end
  else if not Prepare('UPDATE station SET name = ?, callsign = ?, gridsquare = ? WHERE id = ?', S, AErr) then
    Exit;
  try
    BindS(S, 1, St.Name);
    BindS(S, 2, St.Callsign);
    BindS(S, 3, St.Grid);
    if St.Id <> 0 then sqlite3_bind_int64(S, 4, St.Id);
    Result := sqlite3_step(S) = SQLITE_DONE;
    if not Result then AErr := LastErr
    else if St.Id = 0 then St.Id := sqlite3_last_insert_rowid(Db);
  finally
    sqlite3_finalize(S);
  end;
end;

function DbStationQsos(AId: Int64): Integer;
var
  S: psqlite3_stmt;
  E: string;
begin
  Result := 0;
  if Db = nil then Exit;
  if not Prepare('SELECT COUNT(*) FROM qso WHERE station_id = ?', S, E) then Exit;
  try
    sqlite3_bind_int64(S, 1, AId);
    if sqlite3_step(S) = SQLITE_ROW then Result := sqlite3_column_int64(S, 0);
  finally
    sqlite3_finalize(S);
  end;
end;

function DbDeleteStation(AId: Int64; out AErr: string): Boolean;
var
  S: psqlite3_stmt;
begin
  Result := False;
  AErr := '';
  if Db = nil then
  begin
    AErr := LastErr;
    Exit;
  end;
  if DbStationQsos(AId) > 0 then
  begin
    AErr := 'station has QSOs';
    Exit;
  end;
  if not Prepare('DELETE FROM station WHERE id = ?', S, AErr) then Exit;
  try
    sqlite3_bind_int64(S, 1, AId);
    Result := sqlite3_step(S) = SQLITE_DONE;
    if not Result then AErr := LastErr;
  finally
    sqlite3_finalize(S);
  end;
end;

function DbImport(const L: TQsoArray; out NOk, NDup, NSkip: Integer; out AErr: string): Boolean;
var
  I: Integer;
  Q: TQso;
  E: string;
begin
  NOk := 0;
  NDup := 0;
  NSkip := 0;
  Result := False;
  if Db = nil then
  begin
    AErr := LastErr;
    Exit;
  end;
  if not Exec('BEGIN', AErr) then Exit;
  for I := 0 to High(L) do
  begin
    Q := L[I];
    if Length(Q.QTime) = 4 then Q.QTime := Q.QTime + '00';
    Q.Call := UpperCase(Trim(Q.Call));
    if (Q.Call = '') or (Length(Q.QDate) <> 8) then
    begin
      Inc(NSkip);
      Continue;
    end;
    if DbIsDupe(Q) then
    begin
      Inc(NDup);
      Continue;
    end;
    if InsertOne(Q, E) then Inc(NOk) else Inc(NSkip);
  end;
  Result := Exec('COMMIT', AErr);
end;

finalization
  DbClose;
  if LibLoaded then ReleaseSqlite;

end.
