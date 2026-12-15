{ Wavelog Desktop - main window, part of uMain.pas (included there):
  the Log tab: table, ADIF / CSV, edit / delete, filters, several rows. }

{ ---------- log page ---------- }

procedure TMainForm.RefreshClick(Sender: TObject);
var
  J: TNetJob;
begin
  if Cfg.Offline then
  begin
    FQuietRefresh := (Sender = FTimer);
    LocalReload;
    FQuietRefresh := False;
    Exit;
  end;
  if FImporting or FRefreshing or not ServerReady then Exit;
  FRefreshing := True;
  FQuietRefresh := (Sender = FTimer);
  if not FQuietRefresh then SetStatus(lblLogInfo, Tr('Loading the log ...'), True);
  J := TNetJob.Create(nkFetch);
  { automatic refresh: only what is new on the server. The whole log: "Refresh"
    by hand, the first load, after an edit / delete, when the QSO count on the
    server is unknown and every 15 minutes (edits made in Wavelog itself) }
  if FQuietRefresh and FLogLoaded and (FLastId > 0) and not FForceFull
    and (FSrvTotal >= 0) and (Now - FFullAt < 15 / MinsPerDay) then
    J.SinceId := FLastId
  else
    FLastId := 0;  { another station / server may have been chosen }
  FForceFull := False;
  J.OnDone := @OnFetch;
  NetPost(J);
end;

procedure TMainForm.OnFetch(AJob: TNetJob);
begin
  FRefreshing := False;
  FAutoSec := 0;
  if AJob.Ok then FLastSync := Now;
  { a failed download is tried again by itself: 15 s, 30 s, 60 s }
  if AJob.Ok then
  begin
    FRetries := 0;
    FRetryIn := 0;
    FNetErr := '';
  end
  else
  begin
    FNetErr := AJob.Msg;
    if UTF8Length(FNetErr) > 60 then FNetErr := UTF8Copy(FNetErr, 1, 57) + '...';
    if FRetries < 3 then
    begin
      Inc(FRetries);
      FRetryIn := 15 shl (FRetries - 1);
    end
    else
      FRetryIn := 0;
  end;
  NetState(AJob.Ok);
  if AJob.Ok then
  begin
    if AJob.SinceId > 0 then
    begin
      { the server count must have grown by exactly what came: otherwise QSOs
        were deleted in Wavelog (or logged to another station) - load it all }
      if (FSrvTotal >= 0) and (AJob.Total >= 0)
        and (AJob.Total <> FSrvTotal + Length(AJob.Qsos)) then
      begin
        FSrvTotal := -1;
        FForceFull := True;
        RefreshClick(FTimer);
        Exit;
      end;
      MergeFetched(AJob.Qsos, AJob.Msg);
      FSrvTotal := AJob.Total;
    end
    else
    begin
      ApplyLog(AJob.Qsos, AJob.Msg);
      FSrvTotal := AJob.Total;
      FFullAt := Now;
    end;
    FLastId := AJob.LastId;
    { the server answers again: send what is waiting }
    if Length(Outbox) > 0 then FlushOutbox;
  end
  else
  begin
    if not FQuietRefresh then
      SetStatus(lblLogInfo, Tr('Error') + ': ' + AJob.Msg, False);
    Grid.Invalidate;
    UpdateHints;
  end;
end;

{ a freshly loaded log (server or local) -> table, hints, statistics, map }
procedure TMainForm.ApplyLog(const AQ: TQsoArray; const AMsg: string);
var
  TopR, I, K: Integer;
  Have: Boolean;
begin
  TopR := Grid.TopRow;
  FQsos := AQ;
  { QSOs still waiting in the queue are part of the log for dupe checks and hints }
  if not Cfg.Offline then
    for I := 0 to High(Outbox) do
    begin
      Have := False;
      for K := 0 to High(FQsos) do
        if SameQso(FQsos[K], Outbox[I]) then
        begin
          Have := True;
          Break;
        end;
      if not Have then
      begin
        SetLength(FQsos, Length(FQsos) + 1);
        for K := High(FQsos) downto 1 do FQsos[K] := FQsos[K - 1];
        FQsos[0] := Outbox[I];
      end;
    end;
  FLogLoaded := True;
  FLastSync := Now;
  FStatsDirty := True;
  FDxDirty := True;
  FillLogFilters;
  RebuildView;
  if Grid.RowCount > 1 then
  begin
    if FQuietRefresh and (TopR < Grid.RowCount) then Grid.TopRow := TopR
    else Grid.TopRow := 1;
  end;
  RebuildSets;
  UpdateScroll;
  SetStatus(lblLogInfo, AMsg + '   ' + FormatDateTime('hh:nn', Now), True);
  if Pages[3].Visible then StatBox.Invalidate;
  FMapDirty := True;
  if Pages[4].Visible then UpdateMap;
  if Pages[3].Visible and DxPanel.Visible then DxFilter(nil);
  FootBox.Invalidate;
  Grid.Invalidate;
  UpdateHints;
end;

procedure TMainForm.UpdateScroll;
var
  P: Integer;
begin
  if (Grid = nil) or (Scroll = nil) or (GridWrap = nil) then Exit;
  P := GridWrap.ClientHeight div Grid.DefaultRowHeight - 1;
  if P < 1 then P := 1;
  Scroll.Total := Grid.RowCount - 1;
  Scroll.Page := P;
  Scroll.Position := Grid.TopRow - 1;
end;

procedure TMainForm.ScrollChange(Sender: TObject);
begin
  if Grid.TopRow <> Scroll.Position + 1 then
    Grid.TopRow := Scroll.Position + 1;
end;

procedure TMainForm.GridTopChanged(Sender: TObject);
begin
  if Scroll.Position <> Grid.TopRow - 1 then
    Scroll.Position := Grid.TopRow - 1;
end;

procedure TMainForm.GridResize(Sender: TObject);
var
  W: Integer;
begin
  if (Grid = nil) or (Scroll = nil) or (GridWrap = nil) then Exit;
  { the last column takes the remaining width }
  W := GridWrap.ClientWidth - Scroll.Width - Scroll.BorderSpacing.Left
    - (Grid.ColWidths[0] + Grid.ColWidths[1] + Grid.ColWidths[2] + Grid.ColWidths[3]
    + Grid.ColWidths[4] + Grid.ColWidths[5] + Grid.ColWidths[6] + Grid.ColWidths[7]);
  if W < Sc(160) then W := Sc(160);
  Grid.ColWidths[8] := W;
  UpdateScroll;
end;

function TMainForm.CellText(ACol, ARow: Integer): string;
var
  Q: TQso;
begin
  Result := '';
  if ARow = 0 then
  begin
    case ACol of
      0: Result := Tr('Date (UTC)');
      1: Result := Tr('Time');
      2: Result := Tr('Callsign');
      3: Result := Tr('Band');
      4: Result := Tr('Mode');
      5: Result := 'RST';
      6: Result := 'QSL';
      7: Result := Tr('Name');
      8: Result := Tr('Country');
    end;
    Exit;
  end;
  if (ARow - 1 > High(FView)) or (FView[ARow - 1] > High(FQsos)) then Exit;
  Q := FQsos[FView[ARow - 1]];
  case ACol of
    0: Result := FmtDate(Q.QDate);
    1: Result := FmtTime(Q.QTime);
    2: Result := Q.Call;
    3: Result := Q.Band;
    4: Result := Q.Mode;
    5: Result := Q.RstS + ' / ' + Q.RstR;
    6: Result := '';  { drawn as marks: QslMarks }
    7: Result := Q.Name;
    8: Result := Q.Country;
  end;
end;


procedure TMainForm.GridDrawCell(Sender: TObject; aCol, aRow: Integer;
  aRect: TRect; aState: TGridDrawState);
var
  S: string;
  AX, AY, A: Integer;
begin
  S := CellText(aCol, aRow);
  with Grid.Canvas do
  begin
    Brush.Style := bsSolid;
    if aRow = 0 then
    begin
      Brush.Color := Theme.Card;
      Font.Color := Theme.Dim;
      Font.Style := [fsBold];
    end
    else
    begin
      if Odd(aRow) then Brush.Color := Theme.Field else Brush.Color := Theme.RowAlt;
      if (gdSelected in aState) or Grid.IsCellSelected[aCol, aRow] then
        Brush.Color := Theme.Hover;
      Font.Color := Theme.Text;
      if aCol = 2 then Font.Style := [fsBold] else Font.Style := [];
    end;
    FillRect(aRect);
    TextRect(aRect, aRect.Left + 10,
      aRect.Top + ((aRect.Bottom - aRect.Top) - TextHeight('Wg')) div 2, S);
    if (aRow > 0) and (aCol = 6) and (aRow - 1 <= High(FView)) and
       (FView[aRow - 1] <= High(FQsos)) then
      DrawQslMarks(Grid.Canvas, aRect, FQsos[FView[aRow - 1]].Qsl);
    { the column the table is sorted by: a small arrow after the title }
    if (aRow = 0) and (aCol = Ord(FSortCol)) then
    begin
      A := Sc(4);
      AX := aRect.Left + 10 + TextWidth(S) + Sc(10);
      AY := aRect.Top + (aRect.Bottom - aRect.Top) div 2;
      if AX + A < aRect.Right then
      begin
        Brush.Color := Theme.Dim;
        Pen.Color := Theme.Dim;
        if FSortDesc then
          Polygon([Point(AX - A, AY - A div 2), Point(AX + A, AY - A div 2), Point(AX, AY + A div 2 + 1)])
        else
          Polygon([Point(AX - A, AY + A div 2), Point(AX + A, AY + A div 2), Point(AX, AY - A div 2 - 1)]);
      end;
    end;
  end;
end;

{ ---------- settings page ---------- }

{ ---------- ADIF export / import ---------- }

procedure TMainForm.ExportClick(Sender: TObject);
var
  Extra, SC: string;
  K: Integer;
  FS: TFileStream;
  I, R: Integer;
  Txt: string;
  Rows: TIdxArray;
begin
  if Length(FQsos) = 0 then
  begin
    SetStatus(lblLogInfo, Tr('The log is empty - press Refresh first'), False);
    Exit;
  end;
  dlgSave.Filter := 'ADIF (*.adi;*.adif)|*.adi;*.adif|*.*|*.*';
  dlgSave.DefaultExt := 'adi';
  { local logbook: who and where - needed when the file goes to Wavelog later }
  Extra := '';
  if Cfg.Offline then
    for K := 0 to High(FLocalSt) do
      if FLocalSt[K].Id = DbCurrentStation then
      begin
        SC := UpperCase(Trim(FLocalSt[K].Callsign));
        if SC <> '' then
          Extra := Extra + '<STATION_CALLSIGN:' + IntToStr(Length(SC)) + '>' + SC + ' ';
        SC := UpperCase(Trim(FLocalSt[K].Grid));
        if SC <> '' then
          Extra := Extra + '<MY_GRIDSQUARE:' + IntToStr(Length(SC)) + '>' + SC + ' ';
      end;
  dlgSave.FileName := 'wavelog_' + FormatDateTime('yyyymmdd', Now) + '.adi';
  if not dlgSave.Execute then Exit;
  try
    FS := TFileStream.Create(dlgSave.FileName, fmCreate);
    try
      Txt := AppName + ' ADIF export' + LineEnding + '<ADIF_VER:5>3.1.4' + LineEnding +
        '<PROGRAMID:15>Wavelog Desktop' + LineEnding + '<EOH>' + LineEnding + LineEnding;
      FS.WriteBuffer(Txt[1], Length(Txt));
      { oldest first }
      { selected rows, or the rows shown, or all - oldest first }
      Rows := ExportRows;
      for R := 0 to High(Rows) do
      begin
        I := Rows[R];
        Txt := BuildAdif(FQsos[I]);
        if Cfg.Offline and (Extra <> '') then
          Txt := StringReplace(Txt, '<EOR>', Extra + '<EOR>', [rfIgnoreCase]);
        Txt := Txt + LineEnding;
        FS.WriteBuffer(Txt[1], Length(Txt));
      end;
    finally
      FS.Free;
    end;
    SetStatus(lblLogInfo, Tr('Exported') + ': ' + IntToStr(Length(Rows)) +
      ' QSO -> ' + dlgSave.FileName, True);
  except
    on E: Exception do
      SetStatus(lblLogInfo, Tr('Error') + ': ' + E.Message, False);
  end;
end;

procedure TMainForm.ImportClick(Sender: TObject);
var
  FS: TFileStream;
  Raw, E: string;
  L: TQsoArray;
  I, NOk, NDup, NSkip: Integer;
  Ok: Boolean;
  Info: TLookupInfo;
begin
  if FImporting then Exit;
  if not Cfg.Offline and ((Trim(Cfg.ServerUrl) = '') or (Trim(Cfg.ApiKey) = '')) then
  begin
    SetStatus(lblLogInfo, Tr('Set the server and key in Settings first'), False);
    Exit;
  end;
  if not dlgOpen.Execute then Exit;
  Raw := '';
  try
    FS := TFileStream.Create(dlgOpen.FileName, fmOpenRead or fmShareDenyNone);
    try
      SetLength(Raw, FS.Size);
      if FS.Size > 0 then FS.ReadBuffer(Raw[1], FS.Size);
    finally
      FS.Free;
    end;
  except
    on E: Exception do
    begin
      SetStatus(lblLogInfo, Tr('Error') + ': ' + E.Message, False);
      Exit;
    end;
  end;
  L := ParseAdif(Raw);
  if Length(L) = 0 then
  begin
    SetStatus(lblLogInfo, Tr('No QSO found in the file'), False);
    Exit;
  end;
  if Cfg.Offline then
  begin
    if MessageDlg(Format(Tr('Add %d QSO from the file to the local logbook?'), [Length(L)]),
      mtConfirmation, [mbYes, mbNo], 0) <> mrYes then Exit;
    { country for QSOs that come without DXCC }
    for I := 0 to High(L) do
      if ((L[I].Dxcc = '') or (L[I].Cqz = '')) and LocalLookup(L[I].Call, L[I].QDate, Info) then
      begin
        if L[I].Dxcc = '' then L[I].Dxcc := IntToStr(Info.DxccId);
        if L[I].Country = '' then L[I].Country := Info.Country;
        if (L[I].Cqz = '') and (Info.Cqz > 0) then L[I].Cqz := IntToStr(Info.Cqz);
      end;
    Screen.Cursor := crHourGlass;
    try
      Ok := DbImport(L, NOk, NDup, NSkip, E);
    finally
      Screen.Cursor := crDefault;
    end;
    if Ok then
      SetStatus(lblLogInfo, Format(Tr('Import done: %d added, %d duplicates, %d skipped, %d errors'),
        [NOk, NDup, NSkip, 0]), True)
    else
      SetStatus(lblLogInfo, Tr('Error') + ': ' + E, False);
    if NOk > 0 then
    begin
      LocalReload;
      SetStatus(lblLogInfo, Format(Tr('Import done: %d added, %d duplicates, %d skipped, %d errors'),
        [NOk, NDup, NSkip, 0]), True);
    end;
    Exit;
  end;
  if MessageDlg(Format(Tr('Send %d QSO from the file to Wavelog?'), [Length(L)]),
    mtConfirmation, [mbYes, mbNo], 0) <> mrYes then Exit;

  FImporting := True;
  FImportJob := TNetJob.Create(nkImport);
  FImportJob.List := L;
  FImportJob.OnProgress := @OnImportProgress;
  FImportJob.OnDone := @OnImported;
  NetPost(FImportJob);
end;

procedure TMainForm.OnImportProgress(AJob: TNetJob);
begin
  SetStatus(lblLogInfo, Format(Tr('Importing %d / %d ... (Esc to stop)'),
    [AJob.Done, Length(AJob.List)]), True);
end;

procedure TMainForm.OnImported(AJob: TNetJob);
var
  Msg: string;
begin
  FImporting := False;
  FImportJob := nil;
  Msg := Format(Tr('Import done: %d added, %d duplicates, %d skipped, %d errors'),
    [AJob.NOk, AJob.NDup, AJob.NSkip, AJob.NErr]);
  if AJob.Msg <> '' then Msg := Msg + ' (' + AJob.Msg + ')';
  SetStatus(lblLogInfo, Msg, AJob.NErr = 0);
  if AJob.NOk > 0 then RefreshClick(nil);
end;

{ ---------- CSV export ---------- }

function CsvQ(const S: string): string;
begin
  Result := '"' + StringReplace(S, '"', '""', [rfReplaceAll]) + '"';
end;

{ UTF-8 with BOM and ";" - opens correctly in Excel (also Russian) and LibreOffice }
procedure TMainForm.CsvClick(Sender: TObject);
var
  FS: TFileStream;
  I, R: Integer;
  Txt: string;
  Q: TQso;
  Rows: TIdxArray;
begin
  if Length(FQsos) = 0 then
  begin
    SetStatus(lblLogInfo, Tr('The log is empty - press Refresh first'), False);
    Exit;
  end;
  dlgSave.Filter := 'CSV (*.csv)|*.csv|*.*|*.*';
  dlgSave.DefaultExt := 'csv';
  dlgSave.FileName := 'wavelog_' + FormatDateTime('yyyymmdd', Now) + '.csv';
  if not dlgSave.Execute then Exit;
  try
    FS := TFileStream.Create(dlgSave.FileName, fmCreate);
    try
      Txt := #$EF#$BB#$BF + 'Date;Time;Call;Band;Freq;Mode;RST sent;RST rcvd;Name;QTH;' +
        'Locator;Power;DXCC;Country;Comment' + #13#10;
      FS.WriteBuffer(Txt[1], Length(Txt));
      Rows := ExportRows;
      for R := 0 to High(Rows) do
      begin
        I := Rows[R];
        Q := FQsos[I];
        Txt := FmtDate(Q.QDate) + ';' + FmtTime(Q.QTime) + ';' + CsvQ(Q.Call) + ';' +
          Q.Band + ';' + Q.Freq + ';' + CsvQ(Q.Mode) + ';' + CsvQ(Q.RstS) + ';' +
          CsvQ(Q.RstR) + ';' + CsvQ(Q.Name) + ';' + CsvQ(Q.Qth) + ';' +
          CsvQ(Q.Locator) + ';' + CsvQ(Q.Power) + ';' + Q.Dxcc + ';' +
          CsvQ(Q.Country) + ';' + CsvQ(Q.Comment) + #13#10;
        FS.WriteBuffer(Txt[1], Length(Txt));
      end;
    finally
      FS.Free;
    end;
    SetStatus(lblLogInfo, Tr('Exported') + ': ' + IntToStr(Length(Rows)) +
      ' QSO -> ' + dlgSave.FileName, True);
  except
    on E: Exception do
      SetStatus(lblLogInfo, Tr('Error') + ': ' + E.Message, False);
  end;
end;

{ ---------- edit / delete ---------- }

function TMainForm.SelectedQso(out AIndex: Integer): Boolean;
begin
  AIndex := -1;
  if (Grid.Row >= 1) and (Grid.Row - 1 <= High(FView)) then AIndex := FView[Grid.Row - 1];
  Result := FLogLoaded and (AIndex >= 0) and (AIndex <= High(FQsos));
  if not Result then
    SetStatus(lblLogInfo, Tr('Select a QSO in the table'), False)
  else if not CanEdit then
  begin
    SetStatus(lblLogInfo, Tr('Editing and deleting need an API v2 token (wl2_...)'), False);
    Result := False;
  end;
end;

procedure TMainForm.EditClick(Sender: TObject);
var
  X: Integer;
begin
  if SelectedQso(X) then EditIndex(X);
end;

procedure TMainForm.EditIndex(X: Integer);
var
  Info: TLookupInfo;
  E: string;
  SI: Integer;
  Old, Q: TQso;
  A: TQsoAction;
  J: TNetJob;
  One: TIdxArray;
begin
  if (X < 0) or (X > High(FQsos)) then Exit;
  Old := FQsos[X];
  Q := Old;
  BeginModal;
  try
    A := EditQso(Self, Q, {$IFDEF WINDOWS}False{$ELSE}Cfg.Compact{$ENDIF});
  finally
    EndModal;
  end;
  { a QSO of this session stays in the session table after editing }
  if A = qaSave then
    for SI := 0 to High(FSessQ) do
      if SameQso(FSessQ[SI], Old) then FSessQ[SI] := Q;
  case A of
    qaSave:
      if Cfg.Offline then
      begin
        Q.Id := Old.Id;
        if (Q.Call <> Old.Call) or (Q.Dxcc = '') then
          if LocalLookup(Q.Call, Q.QDate, Info) then
          begin
            Q.Dxcc := IntToStr(Info.DxccId);
            Q.Country := Info.Country;
          end;
        if DbUpdate(Q, E) then
        begin
          SetStatus(lblLogInfo, Tr('Saved') + ': ' + Q.Call, True);
          FQuietRefresh := True;
          LocalReload;
          FQuietRefresh := False;
        end
        else
          SetStatus(lblLogInfo, Tr('Error') + ': ' + E, False);
      end
      else
      begin
        J := TNetJob.Create(nkUpdate);
        J.Q := Old;
        J.NewQ := Q;
        J.OnDone := @OnEdited;
        SetStatus(lblLogInfo, Tr('Saving') + ' ' + Q.Call + ' ...', True);
        NetPost(J);
      end;
    qaDelete:
      begin
        SetLength(One, 1);
        One[0] := X;
        DeleteRows(One);
      end;
  end;
end;

procedure TMainForm.DeleteClick(Sender: TObject);
var
  X: Integer;
begin
  if not SelectedQso(X) then Exit;  { also checks that deleting is possible }
  DeleteRows(SelectedRows);
end;

procedure TMainForm.DeleteRows(const ARows: TIdxArray);
var
  E, S: string;
  I, NErr: Integer;
  Q: TQso;
  J: TNetJob;
  Ans: Integer;
begin
  if Length(ARows) = 0 then Exit;
  if Length(ARows) > 1 then
  begin
    { several rows (Shift / Ctrl + click) }
    BeginModal;
    try
      if Cfg.Offline then S := Tr('Delete %d QSOs from the local logbook?')
      else S := Tr('Delete %d QSOs from Wavelog?');
      Ans := MessageDlg(Format(S, [Length(ARows)]), mtConfirmation, [mbYes, mbNo], 0, mbNo);
    finally
      EndModal;
    end;
    if Ans <> mrYes then Exit;
    if Cfg.Offline then
    begin
      NErr := 0;
      E := '';
      for I := 0 to High(ARows) do
        if not DbDelete(FQsos[ARows[I]].Id, S) then
        begin
          Inc(NErr);
          E := S;
        end;
      if NErr = 0 then
        SetStatus(lblLogInfo, Format(Tr('Deleted: %d QSO'), [Length(ARows)]), True)
      else
        SetStatus(lblLogInfo, Tr('Error') + ': ' + E, False);
      FQuietRefresh := True;
      LocalReload;
      FQuietRefresh := False;
      Exit;
    end;
    J := TNetJob.Create(nkDeleteMany);
    SetLength(J.List, Length(ARows));
    for I := 0 to High(ARows) do J.List[I] := FQsos[ARows[I]];
    J.OnDone := @OnDeletedMany;
    SetStatus(lblLogInfo, Format(Tr('Deleting %d QSO ...'), [Length(ARows)]), True);
    NetPost(J);
    Exit;
  end;
  Q := FQsos[ARows[0]];
  BeginModal;
  try
    if Cfg.Offline then S := Tr('Delete the QSO with %s (%s %s) from the local logbook?')
    else S := Tr('Delete the QSO with %s (%s %s) from Wavelog?');
    Ans := MessageDlg(Format(S,
      [Q.Call, FmtDate(Q.QDate), FmtTime(Q.QTime)]), mtConfirmation, [mbYes, mbNo], 0, mbNo);
  finally
    EndModal;
  end;
  if Ans <> mrYes then Exit;
  if Cfg.Offline then
  begin
    if DbDelete(Q.Id, E) then
    begin
      SetStatus(lblLogInfo, Tr('Deleted') + ': ' + Q.Call, True);
      FQuietRefresh := True;
      LocalReload;
      FQuietRefresh := False;
    end
    else
      SetStatus(lblLogInfo, Tr('Error') + ': ' + E, False);
    Exit;
  end;
  J := TNetJob.Create(nkDelete);
  J.Q := Q;
  J.OnDone := @OnEdited;
  SetStatus(lblLogInfo, Tr('Deleting') + ' ' + Q.Call + ' ...', True);
  NetPost(J);
end;

procedure TMainForm.OnEdited(AJob: TNetJob);
begin
  if AJob.Ok then
  begin
    if AJob.Kind = nkDelete then
      SetStatus(lblLogInfo, Tr('Deleted') + ': ' + AJob.Q.Call, True)
    else
      SetStatus(lblLogInfo, Tr('Saved') + ': ' + AJob.NewQ.Call, True);
    FLogLoaded := True;
    FForceFull := True;    { the changed QSO is older than the last id: load it all }
    RefreshClick(FTimer);  { quiet reload, keeps the scroll position }
  end
  else
    SetStatus(lblLogInfo, Tr('Error') + ': ' + Tr(AJob.Msg), False);
end;

procedure TMainForm.GridDblClick(Sender: TObject);
begin
  if CanEdit then EditClick(nil);
end;

procedure TMainForm.GridKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (Key = VK_RETURN) and (Shift = []) and CanEdit then
  begin
    Key := 0;
    EditClick(nil);
  end;
end;

{ ---------- log tab: filter, order, several rows ---------- }

procedure TMainForm.RebuildView;
begin
  if Grid = nil then Exit;
  FView := BuildView(FQsos, FFilter, FSortCol, FSortDesc);
  Grid.ClearSelections;
  Grid.RowCount := Length(FView) + 1;
  if FilterActive(FFilter) then
    lblLogCount.Caption := Format(Tr('Shown: %d of %d'), [Length(FView), Length(FQsos)])
  else if Length(FQsos) > 0 then
    lblLogCount.Caption := Format(Tr('QSOs: %d'), [Length(FQsos)])
  else
    lblLogCount.Caption := '';
  UpdateScroll;
  Grid.Invalidate;
end;

{ the band / mode lists of the filter: what occurs in the log }
procedure TMainForm.FillLogFilters;
var
  B, M: TStringList;
  X: Integer;
begin
  if chLogBand = nil then Exit;
  B := TStringList.Create;
  M := TStringList.Create;
  FFilterBusy := True;
  try
    LogBandsModes(FQsos, B, M);
    B.Insert(0, Tr('All'));
    M.Insert(0, Tr('All'));
    chLogBand.Items.Assign(B);
    X := 0;
    if FFilter.Band <> '' then X := chLogBand.Items.IndexOf(FFilter.Band);
    if X < 0 then
    begin
      X := 0;
      FFilter.Band := '';
    end;
    chLogBand.SelectSilent(-1);
    chLogBand.SelectSilent(X);
    chLogMode.Items.Assign(M);
    X := 0;
    if FFilter.Mode <> '' then X := chLogMode.Items.IndexOf(FFilter.Mode);
    if X < 0 then
    begin
      X := 0;
      FFilter.Mode := '';
    end;
    chLogMode.SelectSilent(-1);
    chLogMode.SelectSilent(X);
  finally
    FFilterBusy := False;
    B.Free;
    M.Free;
  end;
  chLogBand.Invalidate;
  chLogMode.Invalidate;
end;

procedure TMainForm.LogFilterChange(Sender: TObject);
begin
  if FFilterBusy then Exit;
  if chLogBand.ItemIndex > 0 then FFilter.Band := chLogBand.Items[chLogBand.ItemIndex]
  else FFilter.Band := '';
  if chLogMode.ItemIndex > 0 then FFilter.Mode := chLogMode.Items[chLogMode.ItemIndex]
  else FFilter.Mode := '';
  if chLogPeriod.ItemIndex > 0 then FFilter.Period := chLogPeriod.ItemIndex
  else FFilter.Period := 0;
  FFilter.Unconfirmed := cbLogUnconf.Checked;
  RebuildView;
  if Grid.RowCount > 1 then Grid.TopRow := 1;
end;

{ typing in the search field: filter after a short pause, not on every key }
procedure TMainForm.LogSearchChange(Sender: TObject);
begin
  FFilterTimer.Enabled := False;
  FFilterTimer.Enabled := True;
end;

procedure TMainForm.FilterTick(Sender: TObject);
begin
  FFilterTimer.Enabled := False;
  FFilter.Text := Trim(fLogSearch.Value);
  RebuildView;
  if Grid.RowCount > 1 then Grid.TopRow := 1;
end;

{ a click on a column title sorts by it; a second click turns the order round }
procedure TMainForm.GridMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState;
  X, Y: Integer);
var
  C, R: Integer;
  Col: TLogCol;
begin
  if Button <> mbLeft then Exit;
  C := -1;
  R := -1;
  Grid.MouseToCell(X, Y, C, R);
  if (R <> 0) or (C < 0) or (C > Ord(High(TLogCol))) then Exit;
  Col := TLogCol(C);
  if Col = lcTime then Col := lcDate;
  if Col = FSortCol then
    FSortDesc := not FSortDesc
  else
  begin
    FSortCol := Col;
    FSortDesc := (Col = lcDate);  { dates: newest first, the rest A..Z }
  end;
  RebuildView;
  if Grid.RowCount > 1 then
  begin
    Grid.TopRow := 1;
    Grid.Row := 1;
  end;
end;

{ the log indexes of the selected rows (at least the current one) }
function TMainForm.SelectedRows: TIdxArray;
var
  R, N: Integer;
begin
  Result := nil;
  N := 0;
  for R := 1 to Grid.RowCount - 1 do
    if (R - 1 <= High(FView)) and Grid.IsCellSelected[0, R] then
    begin
      SetLength(Result, N + 1);
      Result[N] := FView[R - 1];
      Inc(N);
    end;
  if (N = 0) and (Grid.Row >= 1) and (Grid.Row - 1 <= High(FView)) then
  begin
    SetLength(Result, 1);
    Result[0] := FView[Grid.Row - 1];
  end;
end;

{ what an export writes: several selected rows, else the rows shown (filter),
  else the whole log - always oldest first }
function TMainForm.ExportRows: TIdxArray;
var
  Src: TIdxArray;
  Mark: array of Boolean;
  I, N: Integer;
begin
  Src := SelectedRows;
  if Length(Src) <= 1 then
  begin
    if FilterActive(FFilter) then
      Src := FView
    else
    begin
      SetLength(Result, Length(FQsos));
      for I := 0 to High(FQsos) do Result[I] := High(FQsos) - I;
      Exit;
    end;
  end;
  SetLength(Mark, Length(FQsos));
  for I := 0 to High(Mark) do Mark[I] := False;
  for I := 0 to High(Src) do
    if (Src[I] >= 0) and (Src[I] <= High(FQsos)) then Mark[Src[I]] := True;
  SetLength(Result, Length(Src));
  N := 0;
  for I := High(FQsos) downto 0 do
    if Mark[I] then
    begin
      Result[N] := I;
      Inc(N);
    end;
  SetLength(Result, N);
end;

procedure TMainForm.OnDeletedMany(AJob: TNetJob);
begin
  if AJob.NErr = 0 then
    SetStatus(lblLogInfo, Format(Tr('Deleted: %d QSO'), [AJob.NOk]), True)
  else
    SetStatus(lblLogInfo, Format(Tr('Deleted: %d QSO'), [AJob.NOk]) + '. ' + Tr('Error') +
      ': ' + Tr(AJob.Msg), False);
  FLogLoaded := True;
  FForceFull := True;
  RefreshClick(FTimer);
end;
