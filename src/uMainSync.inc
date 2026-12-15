{ Wavelog Desktop - main window, part of uMain.pas (included there):
  the local logbook -> Wavelog, the queue of unsent QSOs. }

{ ---------- local logbook -> Wavelog ---------- }

procedure TMainForm.UploadClick(Sender: TObject);
var
  L: TQsoArray;
  E, St: string;
  J: TNetJob;
begin
  if FImporting then Exit;
  if (Trim(Cfg.ServerUrl) = '') or (Trim(Cfg.ApiKey) = '') or (Trim(Cfg.StationId) = '') then
  begin
    BeginModal;
    try
      MessageDlg(Tr('To send the local logbook to Wavelog the server address, the API key ' +
        'and the station profile ID are needed. Open Settings - Connection, choose ' +
        '"Wavelog server", fill them in, then choose "Local" again: they are kept.'),
        mtInformation, [mbOk], 0);
    finally
      EndModal;
    end;
    Exit;
  end;
  if not DbUnsent(L, E) then
  begin
    SetStatus(lblLogInfo, Tr('Error') + ': ' + E, False);
    Exit;
  end;
  if Length(L) = 0 then
  begin
    SetStatus(lblLogInfo, Tr('All QSOs of this station have been sent to Wavelog already'), True);
    Exit;
  end;
  St := '';
  if (chStation.ItemIndex >= 0) and (chStation.ItemIndex < chStation.Items.Count) then
    St := chStation.Items[chStation.ItemIndex];
  BeginModal;
  try
    if MessageDlg(Format(Tr('Send %d QSO of the station "%s" to Wavelog (%s, station profile ID %s)? ' +
      'QSOs sent before are not sent again; Wavelog skips its own duplicates.'),
      [Length(L), St, Trim(Cfg.ServerUrl), Trim(Cfg.StationId)]),
      mtConfirmation, [mbYes, mbNo], 0, mbNo) <> mrYes then Exit;
  finally
    EndModal;
  end;
  FImporting := True;
  J := TNetJob.Create(nkUpload);
  J.List := L;
  J.OnProgress := @OnUploadProgress;
  J.OnDone := @OnUploaded;
  FImportJob := J;
  SetStatus(lblLogInfo, Format(Tr('Sending %d / %d ... (Esc to stop)'), [0, Length(L)]), True);
  NetPost(J);
end;

procedure TMainForm.OnUploadProgress(AJob: TNetJob);
begin
  SetStatus(lblLogInfo, Format(Tr('Sending %d / %d ... (Esc to stop)'),
    [AJob.Done, Length(AJob.List)]), True);
end;

procedure TMainForm.OnUploaded(AJob: TNetJob);
var
  Ids: array of Int64;
  I, N, Sent, Dup, Refused, NotSent: Integer;
begin
  FImporting := False;
  FImportJob := nil;
  SetLength(Ids, 0);
  N := 0;
  Sent := 0;
  Dup := 0;
  Refused := 0;
  for I := 0 to High(AJob.Flags) do
  begin
    if AJob.Flags[I] in [1, 2] then
    begin
      SetLength(Ids, N + 1);
      Ids[N] := AJob.List[I].Id;
      Inc(N);
    end;
    case AJob.Flags[I] of
      1: Inc(Sent);
      2: Inc(Dup);
      3:
        begin
          Inc(Refused);
          SaveRefused(AJob.List[I], AJob.Msg);
        end;
    end;
  end;
  DbMarkSent(Ids);
  NotSent := Length(AJob.List) - Sent - Dup - Refused;
  SetStatus(lblLogInfo, Format(Tr('Sent to Wavelog: %d, already there: %d, refused: %d, not sent: %d'),
    [Sent, Dup, Refused, NotSent]), (Refused = 0) and (NotSent = 0));
  if (NotSent > 0) and (AJob.Msg <> '') then
    SetStatus(lblStatus, Tr('Error') + ': ' + AJob.Msg, False);
end;

{ ---------- the queue: QSOs that did not reach the server ---------- }

procedure TMainForm.UpdateQueueButton;
begin
  if btnQueue = nil then Exit;
  btnQueue.Visible := (not Cfg.Offline) and (Length(Outbox) > 0);
  btnQueue.Title := Format(Tr('Send the queue (%d)'), [Length(Outbox)]);
  btnQueue.Enabled := not FFlushing;
  FootBox.Invalidate;
end;

procedure TMainForm.FlushOutbox;
var
  J: TNetJob;
begin
  FFlushSec := 0;
  if FFlushing or (Length(Outbox) = 0) or Cfg.Offline or not ServerReady then Exit;
  FFlushing := True;
  UpdateQueueButton;
  J := TNetJob.Create(nkFlush);
  J.List := Copy(Outbox, 0, Length(Outbox));
  J.OnDone := @OnFlushed;
  NetPost(J);
end;

procedure TMainForm.OnFlushed(AJob: TNetJob);
var
  I, Sent, Refused: Integer;
begin
  FFlushing := False;
  Sent := 0;
  Refused := 0;
  for I := 0 to High(AJob.Flags) do
    case AJob.Flags[I] of
      1, 2: Inc(Sent);
      3:
        begin
          Inc(Refused);
          SaveRefused(AJob.List[I], AJob.Msg);
        end;
    end;
  OutboxRemoveDone(AJob.List, AJob.Flags);
  if Sent > 0 then
  begin
    NetState(True);
    SetStatus(lblStatus, Format(Tr('Sent from the queue: %d QSO'), [Sent]), True);
    { pick up the server's copies (ids, countries) }
    if FLogLoaded and not FRefreshing then RefreshClick(FTimer);
  end;
  if Refused > 0 then
    SetStatus(lblStatus, Format(Tr('Wavelog refused %d QSO from the queue - see refused.adi ' +
      'and errors.log (Settings - Service)'), [Refused]), False);
  UpdateQueueButton;
end;

procedure TMainForm.QueueClick(Sender: TObject);
begin
  if not ServerReady then
  begin
    SetStatus(lblStatus, Tr('Server not set up - open Settings'), False);
    Exit;
  end;
  lblStatus.ShowMsg(Format(Tr('Sending the queue (%d) ...'), [Length(Outbox)]), 0);
  FlushOutbox;
end;

{ the table under the form: the QSOs with the typed callsign (whole log), otherwise
  the QSOs of this session. A session QSO that was deleted from the log disappears. }
procedure TMainForm.RecentFill;
var
  I, K, N, X: Integer;
  Rows: TIdxArray;
begin
  if RecentGrid = nil then Exit;
  N := 0;
  SetLength(FRecent, 0);
  SetLength(FRecentQ, 0);
  if Length(FRecentCall) >= 3 then
  begin
    Rows := CallRows(FRecentCall);
    for K := 0 to High(Rows) do
    begin
      I := Rows[K];
      SetLength(FRecent, N + 1);
      SetLength(FRecentQ, N + 1);
      FRecent[N] := I;
      FRecentQ[N] := FQsos[I];
      Inc(N);
    end;
  end;
  if N > 0 then
    lblRecent.Caption := Format(Tr('QSOs with %s: %d'), [FRecentCall, N])
  else
  begin
    for K := 0 to High(FSessQ) do
    begin
      X := -1;
      if FLogLoaded then
      begin
        for I := 0 to High(FQsos) do
          if SameQso(FQsos[I], FSessQ[K]) then
          begin
            X := I;
            Break;
          end;
        if X < 0 then Continue;  { deleted }
      end;
      SetLength(FRecent, N + 1);
      SetLength(FRecentQ, N + 1);
      FRecent[N] := X;
      if X >= 0 then FRecentQ[N] := FQsos[X] else FRecentQ[N] := FSessQ[K];
      Inc(N);
    end;
    lblRecent.Caption := Format(Tr('This session: %d QSO'), [N]);
  end;
  RecentGrid.RowCount := Length(FRecent) + 1;
  if RecentGrid.RowCount > 1 then RecentGrid.TopRow := 1;
  RecentGrid.Invalidate;
end;

procedure TMainForm.RecentDrawCell(Sender: TObject; aCol, aRow: Integer; aRect: TRect;
  aState: TGridDrawState);
var
  S: string;
begin
  S := '';
  if aRow = 0 then
    S := CellText(aCol, 0)
  else if aRow - 1 <= High(FRecentQ) then
    with FRecentQ[aRow - 1] do
      case aCol of
        0: S := FmtDate(QDate);
        1: S := FmtTime(QTime);
        2: S := Call;
        3: S := Band;
        4: S := Mode;
        5: S := RstS + ' / ' + RstR;
        7: S := Name;
        8: S := Country;
      end;
  with RecentGrid.Canvas do
  begin
    Brush.Style := bsSolid;
    if aRow = 0 then
    begin
      Brush.Color := Theme.Bg;
      Font.Color := Theme.Dim;
      Font.Style := [fsBold];
    end
    else
    begin
      if Odd(aRow) then Brush.Color := Theme.Field else Brush.Color := Theme.RowAlt;
      if gdSelected in aState then Brush.Color := Theme.Hover;
      Font.Color := Theme.Text;
      if aCol = 2 then Font.Style := [fsBold] else Font.Style := [];
    end;
    FillRect(aRect);
    TextRect(aRect, aRect.Left + 10,
      aRect.Top + ((aRect.Bottom - aRect.Top) - TextHeight('Wg')) div 2, S);
    if (aRow > 0) and (aCol = 6) and (aRow - 1 <= High(FRecentQ)) then
      DrawQslMarks(RecentGrid.Canvas, aRect, FRecentQ[aRow - 1].Qsl);
  end;
end;

{ double click: edit that QSO (same dialog as on the Log tab) }
procedure TMainForm.RecentDblClick(Sender: TObject);
var
  R: Integer;
begin
  R := RecentGrid.Row - 1;
  if (R < 0) or (R > High(FRecent)) or not CanEdit then Exit;
  if (FRecent[R] < 0) or (FRecent[R] > High(FQsos)) then Exit;
  EditIndex(FRecent[R]);
end;

{ the last column takes the rest of the width }
procedure TMainForm.RecentResize(Sender: TObject);
var
  I, W: Integer;
begin
  W := 0;
  for I := 0 to RecentGrid.ColCount - 2 do Inc(W, RecentGrid.ColWidths[I]);
  W := RecentGrid.ClientWidth - W - Sc(4);
  if W < Sc(220) then W := Sc(220);
  RecentGrid.ColWidths[RecentGrid.ColCount - 1] := W;
end;

procedure TMainForm.DoBeep(AKind: TBeep; const AKey: string);
begin
  if AKey = FBeepKey then Exit;
  FBeepKey := AKey;
  PlayBeep(AKind);
end;
