{ Wavelog Desktop - main window, part of uMain.pas (included there):
  the callsign field: history, calls from the log; templates; logbook copies. }

{ ---------- callsign field: history and calls from the log ---------- }

procedure TMainForm.AddHistory(const ACall: string);
var
  C: string;
  X: Integer;
begin
  C := UpperCase(Trim(ACall));
  if Length(C) < 3 then Exit;
  X := FCallHist.IndexOf(C);
  if X >= 0 then FCallHist.Delete(X);
  FCallHist.Insert(0, C);
  while FCallHist.Count > 50 do FCallHist.Delete(FCallHist.Count - 1);
  FHistPos := -1;
end;

{ Up = an older callsign, Down = a newer one, back to what was typed }
procedure TMainForm.HistoryStep(ADelta: Integer);
var
  P, I: Integer;
  S, Cur: string;
begin
  if FCallHist.Count = 0 then
    for I := 0 to High(FQsos) do
    begin
      if FCallHist.Count >= 30 then Break;
      if (FQsos[I].Call <> '') and (FCallHist.IndexOf(FQsos[I].Call) < 0) then
        FCallHist.Add(FQsos[I].Call);
    end;
  if FCallHist.Count = 0 then Exit;
  Cur := UpperCase(Trim(fCall.Value));
  if FHistPos < 0 then FHistTyped := fCall.Value;
  P := FHistPos + ADelta;
  { the callsign that is in the field already is skipped }
  if (P >= 0) and (P < FCallHist.Count) and (FCallHist[P] = Cur) then P := P + ADelta;
  if (P < -1) or (P >= FCallHist.Count) then Exit;
  FHistPos := P;
  if P = -1 then S := FHistTyped else S := FCallHist[P];
  HideSugg;
  FHistSetting := True;
  FSuggSetting := True;
  try
    fCall.Value := S;
  finally
    FHistSetting := False;
    FSuggSetting := False;
  end;
  fCall.Edit.SelStart := Length(S);
end;

procedure TMainForm.HideSugg;
begin
  if (FSugg <> nil) and FSugg.Visible then FSugg.Visible := False;
end;

{ calls from the log: first the ones that begin with the text, then the ones
  that contain it (9AB -> R9ABC); at most 8 }
procedure TMainForm.UpdateSugg;
var
  T, C, Last: string;
  I: Integer;
  L: TStringList;
begin
  if FSugg = nil then Exit;
  T := UpperCase(Trim(fCall.Value));
  if (Length(T) < 2) or (FCallIdx.Count = 0) or not fCall.Edit.Focused then
  begin
    HideSugg;
    Exit;
  end;
  L := TStringList.Create;
  try
    I := 0;
    FCallIdx.Find(T, I);
    Last := '';
    while (I < FCallIdx.Count) and (L.Count < 8) do
    begin
      C := FCallIdx[I];
      if Copy(C, 1, Length(T)) <> T then Break;
      if (C <> Last) and (C <> T) then L.Add(C);
      Last := C;
      Inc(I);
    end;
    Last := '';
    I := 0;
    while (I < FCallIdx.Count) and (L.Count < 8) do
    begin
      C := FCallIdx[I];
      if (C <> Last) and (Pos(T, C) > 1) then L.Add(C);
      Last := C;
      Inc(I);
    end;
    if L.Count = 0 then
    begin
      HideSugg;
      Exit;
    end;
    FSugg.Items.Assign(L);
  finally
    L.Free;
  end;
  FSugg.ItemIndex := -1;
  FSugg.SetBounds(fCall.Left, fCall.Top + fCall.Height + 2, fCall.Width + Sc(60),
    FSugg.Items.Count * FSugg.ItemHeight + 4);
  FSugg.Visible := True;
  FSugg.BringToFront;
end;

procedure TMainForm.AcceptSugg;
var
  S: string;
begin
  if (FSugg.ItemIndex < 0) or (FSugg.ItemIndex >= FSugg.Items.Count) then Exit;
  S := FSugg.Items[FSugg.ItemIndex];
  HideSugg;
  FSuggSetting := True;
  try
    fCall.Value := S;
  finally
    FSuggSetting := False;
  end;
  if fCall.Edit.CanFocus then fCall.Edit.SetFocus;
  fCall.Edit.SelStart := Length(S);
end;

procedure TMainForm.SuggDraw(Control: TWinControl; Index: Integer; ARect: TRect;
  State: TOwnerDrawState);
var
  Cv: TCanvas;
  S, N: string;
  Ty: Integer;
begin
  if (Index < 0) or (Index >= FSugg.Items.Count) then Exit;
  Cv := FSugg.Canvas;
  if odSelected in State then
  begin
    Cv.Brush.Color := Theme.Accent;
    Cv.Font.Color := Theme.AccentText;
  end
  else
  begin
    Cv.Brush.Color := Theme.Field;
    Cv.Font.Color := Theme.Text;
  end;
  Cv.Brush.Style := bsSolid;
  Cv.FillRect(ARect);
  S := FSugg.Items[Index];
  Ty := ARect.Top + (ARect.Bottom - ARect.Top - Cv.TextHeight('Wg')) div 2;
  Cv.Font.Style := [fsBold];
  Cv.TextOut(ARect.Left + Sc(8), Ty, S);
  { how many QSOs with it, on the right }
  N := IntToStr(Length(CallRows(S))) + ' QSO';
  Cv.Font.Style := [];
  if not (odSelected in State) then Cv.Font.Color := Theme.Dim;
  Cv.TextOut(ARect.Right - Sc(8) - Cv.TextWidth(N), Ty, N);
end;

procedure TMainForm.SuggMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState;
  X, Y: Integer);
var
  I: Integer;
begin
  if Button <> mbLeft then Exit;
  I := FSugg.ItemAtPos(Point(X, Y), True);
  if I < 0 then Exit;
  FSugg.ItemIndex := I;
  AcceptSugg;
end;

{ leaving the callsign field: the list goes away (unless it is being clicked) }
procedure TMainForm.CallLeave(Sender: TObject);
var
  P: TPoint;
begin
  if (FSugg <> nil) and FSugg.Visible then
  begin
    P := FSugg.ScreenToClient(Mouse.CursorPos);
    if not PtInRect(FSugg.ClientRect, P) then HideSugg;
  end;
  CallExit(Sender);
end;

{ a template key: RST and comment into the form (empty parts are left alone) }
procedure TMainForm.ApplyTemplate(AIndex: Integer);
var
  T: TTplCfg;
  Nm: string;
begin
  T := Tpls[AIndex];
  if T.RstS <> '' then fRstS.Value := T.RstS;
  if T.RstR <> '' then fRstR.Value := T.RstR;
  if T.Comment <> '' then fComment.Value := T.Comment;
  Nm := T.Title;
  if Nm = '' then Nm := KeyText(T.Key);
  SetStatus(lblStatus, Tr('Template') + ': ' + Nm, True);
end;

{ the local logbook is copied once a day (Settings - Service) }
procedure TMainForm.DoBackup;
var
  F, E: string;
begin
  FBackupSec := 0;
  if not DbReady then Exit;
  if not DbBackup(False, F, E) then LogError('Logbook copy: ' + E);
end;
