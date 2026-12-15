{ Wavelog Desktop - main window, part of uMain.pas (included there):
  the QSO form: lookups, bands, modes, logging a QSO, the timer. }

{ ---------- events ---------- }

procedure TMainForm.NavClick(Sender: TObject);
begin
  ShowPage((Sender as TWButton).Tag);
end;

{ startup check: only a newer version is worth a message }
procedure TMainForm.UpdChecked(const R: TUpdResult);
begin
  if not (R.Ok and R.Newer) then Exit;
  FUpd := R;
  { in the footer for good: "Wavelog Desktop 0.8.4  ->  new version 0.8.5", click = the window }
  lblVer.Caption := AppName + ' ' + AppVersion + '   ' + #$E2#$86#$92 + '   ' +
    Format(Tr('new version %s'), [R.Version]);
  lblVer.Font.Color := Theme.Accent;
  lblVer.Font.Style := [fsBold];
  lblVer.Cursor := crHandPoint;
  { the window once per version, unless "skip this version" was chosen }
  if R.Version <> Cfg.SkipVersion then FUpdPending := True;
end;

{ "A new version is available": download / later / skip this version }
procedure TMainForm.ShowUpdate;
var
  Msg, Notes: string;
  R: TModalResult;
begin
  if not FUpd.Newer then Exit;
  Notes := Trim(FUpd.Notes);
  if UTF8Length(Notes) > 600 then Notes := UTF8Copy(Notes, 1, 600) + ' ...';
  Msg := Format(Tr('A new version is available: %s'), [FUpd.Version]) + LineEnding +
    Format(Tr('You have: %s'), [AppVersion]);
  if Notes <> '' then Msg := Msg + LineEnding + LineEnding + Notes;
  BeginModal;
  try
    R := QuestionDlg(AppName, Msg, mtInformation,
      [mrYes, Tr('Download'), 'IsDefault', mrNo, Tr('Later'), mrIgnore, Tr('Skip this version')], 0);
  finally
    EndModal;
  end;
  case R of
    mrYes:
      if FUpd.Url <> '' then OpenURL(FUpd.Url)
      else OpenURL('https://github.com/vikto88/WavelogDesktop/releases');
    mrIgnore:
      begin
        Cfg.SkipVersion := FUpd.Version;
        SaveSettings;
      end;
  end;
end;

procedure TMainForm.VerClick(Sender: TObject);
begin
  if FUpd.Newer then ShowUpdate;
end;

{ unexpected errors go to errors.log as well (Settings - Service) }
procedure TMainForm.AppException(Sender: TObject; E: Exception);
var
  S: string;
  I: Integer;
  Frames: PCodePointer;
begin
  { where it happened: with line info in the build these are unit names and lines }
  S := E.ClassName + ': ' + E.Message + LineEnding + '  ' + BackTraceStrFunc(ExceptAddr);
  Frames := ExceptFrames;
  for I := 0 to ExceptFrameCount - 1 do
    S := S + LineEnding + '  ' + BackTraceStrFunc(Frames[I]);
  LogError(S);
  { one error often repeats on every repaint: one window, the rest only to the log }
  if (FLastExc > 0) and (Now - FLastExc < 5 / 86400) then Exit;
  FLastExc := Now;
  Application.ShowException(E);
  FLastExc := Now;
end;

procedure TMainForm.ClockPaint(Sender: TObject);
var
  C: TCanvas;
  X, TW, TH, GH, Y0, XDiv, WD: Integer;

  { big time + small tag on the same baseline + date below; returns the width }
  function Block(AX: Integer; const ATime, ATag, ADate: string; ATimeColor: TColor): Integer;
  var
    W: Integer;
  begin
    C.Font.Name := MonoFontName;
    C.Font.Size := Sc(22);
    C.Font.Style := [fsBold];
    C.Font.Color := ATimeColor;
    TW := C.TextWidth(ATime);
    TH := C.TextHeight('0');
    C.TextOut(AX, Y0, ATime);
    W := TW;
    C.Font.Name := UIFontName;
    C.Font.Size := Sc(10);
    C.Font.Style := [];
    C.Font.Color := Theme.HeadDim;
    GH := C.TextHeight('W');
    { baselines: about 80 % of the text height from the top }
    C.TextOut(AX + TW + Sc(8), Y0 + (TH * 4) div 5 - (GH * 4) div 5, ATag);
    Inc(W, Sc(8) + C.TextWidth(ATag));
    C.Font.Size := Sc(9);
    C.TextOut(AX, Y0 + TH + Sc(1), ADate);
    WD := C.TextWidth(ADate);
    if WD > W then W := WD;
    Result := W;
  end;

begin
  C := ClockBox.Canvas;
  C.Brush.Color := pnlHeader.Color;
  C.FillRect(ClockBox.ClientRect);
  C.Brush.Style := bsClear;
  Y0 := Sc(8);
  X := Sc(20);
  X := X + Block(X, FUtcT, 'UTC', FUtcD, Theme.HeadText);
  XDiv := X + Sc(20);
  C.Pen.Color := Theme.HeadBorder;
  C.Line(XDiv, Sc(14), XDiv, Sc(62));
  X := XDiv + Sc(22) + Block(XDiv + Sc(22), FLocT, Tr('Local'), FLocD, RGBToColor(176, 196, 240));
  C.Brush.Style := bsSolid;
  PlaceNav(X);
end;

{ page buttons right after the clocks: fonts differ (Linux fonts are wider),
  so the place is measured, not fixed }
procedure TMainForm.PlaceNav(AClockEnd: Integer);
var
  L, D, I: Integer;
begin
  L := Max(Sc(456), AClockEnd + Sc(28));
  D := L - NavBtn[0].Left;
  if D = 0 then Exit;
  for I := 0 to High(NavBtn) do
    if (I <> 2) and (NavBtn[I] <> nil) then  { 2 = Settings, on the right }
      NavBtn[I].Left := NavBtn[I].Left + D;
  ClockBox.Width := L;
  FNavShift := L - Sc(456);
  if not Cfg.Compact then FitWindow;
end;

procedure TMainForm.TimerTick(Sender: TObject);
var
  U, L: TDateTime;
begin
  L := Now;
  U := LocalTimeToUniversal(L);
  FUtcT := FormatDateTime('hh:nn:ss', U);
  FUtcD := DateLine(U, True);
  FLocT := FormatDateTime('hh:nn:ss', L);
  FLocD := DateLine(L, False) + ', ' + TzText;
  ClockBox.Invalidate;
  { updates: the window when nothing else is open; a new check once a day }
  if FUpdPending and FReady and not FModal and Visible then
  begin
    FUpdPending := False;
    ShowUpdate;
  end;
  Inc(FUpdSec);
  if (FUpdSec >= 86400) and (Trim(Cfg.UpdateUrl) <> '') then
  begin
    FUpdSec := 0;
    UpdStartCheck(Cfg.UpdateUrl, AppVersion, @UpdChecked);
  end;
  { the queue: try again every minute while something is waiting }
  Inc(FFlushSec);
  if (FFlushSec >= 60) and (Length(Outbox) > 0) and FReady then FlushOutbox;
  { the PC clock against the server's (FT8 decodes need it within ~2 s) }
  if (not FClockWarned) and (ServerClockAt > 0) and (Abs(ServerClockDiff) > 2.5) then
  begin
    FClockWarned := True;
    SetStatus(lblStatus, Format(Tr('The PC clock differs from the server by %d s - ' +
      'check the time synchronisation (FT8 needs it within 1-2 s)'),
      [Round(ServerClockDiff)]), False);
    FootBox.Invalidate;
  end;
  { the rig frequency for Wavelog }
  SendRadio;
  { the cluster waits for the callsign (station profiles come from the server) }
  if Cfg.ClusterOn and not ClusterRunning and (SecondOf(L) mod 10 = 0) and
     ((Trim(Cfg.ClusterCall) <> '') or (MyCallsign <> '')) then
    StartCluster;
  { old spots fade from the grey line map }
  if (Length(FSpots) > 0) and (SecondOf(L) = 30) then SpotsToGrey;
  { WSJT-X went quiet: the footer and the frequency title }
  if Cfg.WsjtOn and (SecondOf(L) mod 5 = 0) then
  begin
    UpdateFreqTitle;
    FootBox.Invalidate;
  end;
  { the daily copy of the local logbook: looked at every hour }
  Inc(FBackupSec);
  if FBackupSec >= 3600 then DoBackup;
  { band conditions: new data every 30 minutes }
  Inc(FSolarSec);
  if FSolarSec >= 1800 then
  begin
    FSolarSec := 0;
    SolarStart(@SolarLoaded);
  end;
  if (Grey <> nil) and (MinuteOf(U) <> FGreyMin) then
  begin
    FGreyMin := MinuteOf(U);
    UpdateBandMarks;  { day / night may have changed }
    Grey.Title := Tr('Grey line') + '  ' + FormatDateTime('hh:nn', U) + ' UTC';
    Grey.UpdateNight;
  end;
  if chTime.ItemIndex = 0 then
  begin
    fDate.Value := FormatDateTime('yyyy-mm-dd', U);
    fTime.Value := FormatDateTime('hh:nn:ss', U);
  end;
  lblStatus.Tick;
  { automatic retry of a failed log download }
  if FRetryIn > 0 then
  begin
    Dec(FRetryIn);
    if FRetryIn = 0 then RefreshClick(FTimer) else FootBox.Invalidate;
  end;
  {$IFDEF WINDOWS}
  { Windows may drop "topmost" when another program is activated - restore it }
  if OnTop and not FModal and HandleAllocated then SetTopMost(Handle, True);
  {$ENDIF}
  { log auto-refresh }
  if (Cfg.AutoRefresh > 0) and FLogLoaded and not FImporting then
  begin
    Inc(FAutoSec);
    if FAutoSec >= Cfg.AutoRefresh * 60 then
    begin
      FAutoSec := 0;
      if NetPending = 0 then RefreshClick(FTimer);
    end;
  end;
end;

procedure TMainForm.ThemeClick(Sender: TObject);
begin
  Cfg.Dark := not Cfg.Dark;
  ApplyTheme(Cfg.Dark);
  SaveSettings;
  ApplyAll;
  UpdateHints;
end;

procedure TMainForm.AuthorEnter(Sender: TObject);
begin
  lblAuthor.Font.Style := [fsUnderline];
end;

procedure TMainForm.AuthorLeave(Sender: TObject);
begin
  lblAuthor.Font.Style := [];
end;

procedure TMainForm.AuthorClick(Sender: TObject);
begin
  OpenURL('https://www.qrz.ru/db/UK8APK');
end;

{ a value nobody typed: empty or the default RST of some mode }
function LooksDefaultRst(const V: string): Boolean;
var
  I: Integer;
begin
  Result := (V = '') or (V = '59') or (V = '599') or (V = '-10');
  if not Result then
    for I := 0 to High(Modes) do
      if (Modes[I].Rst <> '') and (Modes[I].Rst = V) then
      begin
        Result := True;
        Exit;
      end;
end;

procedure TMainForm.ApplyRstDefaults;
var
  M, Def: string;
begin
  if (chMode.ItemIndex < 0) or (chMode.ItemIndex >= chMode.Items.Count) then Exit;
  M := chMode.Items[chMode.ItemIndex];
  { the RST of the mode from Settings - Modes }
  Def := ModeRst(M);
  if Def = '' then
  begin
    if (M = 'CW') or (M = 'RTTY') or (M = 'PSK31') then
      Def := '599'
    else if (M = 'FT8') or (M = 'FT4') then
      Def := '-10'
    else
      Def := '59';
  end;
  { only overwrite values that still look like defaults }
  if LooksDefaultRst(Trim(fRstS.Value)) then fRstS.Value := Def;
  if LooksDefaultRst(Trim(fRstR.Value)) then fRstR.Value := Def;
end;

procedure TMainForm.ModeChange(Sender: TObject);
var
  M, NewF: string;
begin
  ApplyRstDefaults;
  M := chMode.Items[chMode.ItemIndex];
  Cfg.Mode := M;
  { a band preset follows the mode (SSB 14.200 -> FT8 14.074), but a frequency
    typed by hand is left alone; a mode that came from the rig leaves it too }
  if not FCatSetting and (FLastPreset <> '') and (chBand.ItemIndex >= 0) and
     (Trim(fFreq.Value) = FLastPreset) then
  begin
    NewF := BandFreq(chBand.Items[chBand.ItemIndex], M);
    if NewF <> '' then
    begin
      FLastPreset := NewF;
      fFreq.Value := NewF;
      TuneRig;
    end;
  end;
  { the rig follows SSB / CW / AM / FM }
  if not FCatSetting and Cfg.CatSetMode and CatActive and FCatOnline then
    CatSetMode(M, Round(ParseFreq * 1000000));
  UpdateHints;
end;

procedure TMainForm.BandChange(Sender: TObject);
var
  F: string;
begin
  if chBand.ItemIndex < 0 then Exit;
  UpdateModeChips(chBand.Items[chBand.ItemIndex]);
  F := BandFreq(chBand.Items[chBand.ItemIndex], chMode.Items[chMode.ItemIndex]);
  if F = '' then Exit;
  FLastPreset := F;
  fFreq.Value := F;
  TuneRig;
  if fCall.Edit.CanFocus then fCall.Edit.SetFocus;
end;

function TMainForm.BandFreq(const ABand, AMode: string): string;
var
  X: Integer;
begin
  Result := '';
  X := BandIndex(ABand);
  if X >= 0 then
  begin
    if (AMode = 'SSB') or (AMode = 'AM') then Result := Bands[X].CallSsb
    else if AMode = 'FM' then Result := Bands[X].CallFm;
  end;
  { CW, digital modes, or no calling frequency set: the standard one }
  if Result = '' then Result := PresetFreq(ABand, AMode);
end;

{ items for the favourites row: calling frequency first, then the user's list }
procedure FavItems(const ABand: string; AList: TStrings);
var
  X, I: Integer;
  L: TStringList;
begin
  AList.Clear;
  X := BandIndex(ABand);
  if X < 0 then Exit;
  if Bands[X].CallSsb <> '' then AList.Add(Bands[X].CallSsb);
  if (Bands[X].CallFm <> '') and (AList.IndexOf(Bands[X].CallFm) < 0) then
    AList.Add(Bands[X].CallFm);
  L := TStringList.Create;
  try
    L.CommaText := Bands[X].Favs;
    for I := 0 to L.Count - 1 do
      if (Trim(L[I]) <> '') and (AList.IndexOf(Trim(L[I])) < 0) then
        AList.Add(Trim(L[I]));
  finally
    L.Free;
  end;
end;

procedure TMainForm.SyncBandChip;
var
  F, V: Double;
  X, I: Integer;
  B: string;
begin
  B := '';
  X := -1;
  F := ParseFreq;
  if F > 0 then B := BandFromFreq(F);
  if B <> '' then
  begin
    X := chBand.Items.IndexOf(B);
    UpdateModeChips(B);
  end;
  chBand.SelectSilent(X);

  if B <> FFavBand then
  begin
    FFavBand := B;
    chFav.SelectSilent(-1);
    FavItems(B, chFav.Items);
    if chFav.Items.Count > 0 then
      chFav.Title := Tr('Frequencies') + ' ' + B
    else
      chFav.Title := '';
    chFav.Invalidate;
  end;
  X := -1;
  for I := 0 to chFav.Items.Count - 1 do
  begin
    V := StrToFloatDef(chFav.Items[I], 0, FFS);
    if (F > 0) and (Abs(V - F) < 0.0000005) then X := I;
  end;
  chFav.SelectSilent(X);
end;

{ the modes ticked in Settings; "6m and up" modes (FM, AM ...) only there -
  on HF such a mode becomes the first one of the list }
procedure TMainForm.UpdateModeChips(const ABand: string);
var
  Want, M, Cur: string;
  X: Integer;
begin
  { no frequency yet: every ticked mode (like on 6m and up) }
  if ABand = '' then Want := ModeList('2m') else Want := ModeList(ABand);
  Cur := '';
  for X := 0 to chMode.Items.Count - 1 do
  begin
    if X > 0 then Cur := Cur + ',';
    Cur := Cur + chMode.Items[X];
  end;
  if Cur = Want then Exit;
  M := '';
  if (chMode.ItemIndex >= 0) and (chMode.ItemIndex < chMode.Items.Count) then
    M := chMode.Items[chMode.ItemIndex];
  chMode.Items.DelimitedText := Want;
  X := chMode.Items.IndexOf(M);
  if X < 0 then X := chMode.Items.IndexOf(Cfg.Mode);
  if X < 0 then X := 0;
  chMode.SelectSilent(-1);
  chMode.SelectSilent(X);
  if chMode.Items[X] <> M then
  begin
    Cfg.Mode := chMode.Items[X];
    ApplyRstDefaults;
  end;
  chMode.Invalidate;
end;

procedure TMainForm.FavChange(Sender: TObject);
begin
  if chFav.ItemIndex < 0 then Exit;
  FLastPreset := '';
  fFreq.Value := chFav.Items[chFav.ItemIndex];
  TuneRig;
  if fCall.Edit.CanFocus then fCall.Edit.SetFocus;
end;

{ band buttons = bands enabled in Settings; the favourites row gets a fixed
  place (wide enough for the longest list) so the form does not jump around }
procedure TMainForm.RebuildBandChips;
var
  I, W: Integer;
  Tmp: TWChips;
begin
  chBand.SelectSilent(-1);
  chBand.Items.Clear;
  for I := 0 to High(Bands) do
    if Bands[I].Enabled then chBand.Items.Add(Bands[I].Name);

  FFavW := 0;
  Tmp := TWChips.Create(nil);
  try
    Tmp.Font.Assign(chFav.Font);
    for I := 0 to High(Bands) do
    begin
      FavItems(Bands[I].Name, Tmp.Items);
      if Tmp.Items.Count = 0 then Continue;
      Tmp.Title := Tr('Frequencies') + ' ' + Bands[I].Name;
      W := Tmp.ContentWidth;
      if W > FFavW then FFavW := W;
    end;
  finally
    Tmp.Free;
  end;
  FFavBand := '#';  { force a refill }
  SyncBandChip;
  LayoutEntry;
  UpdateBandMarks;
end;

{ places the rows of the entry card; compact mode skips QTH..time rows }
procedure TMainForm.LayoutEntry;
var
  Y, BW, FW, RowW, X0: Integer;
  Full, Sat: Boolean;
begin
  if (FEntryCard = nil) or (chProp = nil) or (fStx = nil) then Exit;
  Full := not Cfg.Compact;
  Sat := (chProp.ItemIndex > 0) and (chProp.Items[chProp.ItemIndex] = 'SAT');
  fSat.Visible := Sat;
  ContestFields(False);
  RowW := Sc(816);
  X0 := Sc(20);
  Y := Sc(158);
  BW := 0;
  if chBand.Items.Count > 0 then
  begin
    { the band row may be wider than the other rows (14 bands with 23cm) }
    BW := chBand.ContentWidth;
    if Full then
    begin
      if BW > Max(Sc(860), FEntryCard.ClientWidth - 2 * X0) then
        BW := Max(Sc(860), FEntryCard.ClientWidth - 2 * X0);
    end
    else if BW > Sc(860) then
      BW := Sc(860);
    chBand.SetBounds(X0, Y, BW, Sc(54));
  end;
  chBand.Visible := (chBand.Items.Count > 0);

  FW := FFavW;
  if FW > RowW then FW := RowW;
  if FW > 0 then
  begin
    if (BW > 0) and (BW + Sc(28) + FW <= RowW) then
      chFav.SetBounds(X0 + BW + Sc(28), Y, FW, Sc(54))   { same row as the bands }
    else
    begin
      if BW > 0 then Inc(Y, Sc(70));
      chFav.SetBounds(X0, Y, FW, Sc(54));
    end;
  end;
  chFav.Visible := (FW > 0);
  if (BW > 0) or (FW > 0) then Inc(Y, Sc(70));

  if Full then
  begin
    fQth.Top := Y;
    fLoc.Top := Y;
    fPower.Top := Y;
    { comment, [satellite], propagation }
    if Sat then
    begin
      fComment.SetBounds(Sc(466), Y, Sc(140), Sc(54));
      fSat.SetBounds(Sc(618), Y, Sc(98), Sc(54));
    end
    else
      fComment.SetBounds(Sc(466), Y, Sc(250), Sc(54));
    chProp.SetBounds(Sc(728), Y, Sc(108), Sc(54));
    Inc(Y, Sc(70));
    { one station = nothing to choose: the time / date move to the left }
    chStation.Visible := chStation.Items.Count > 1;
    chStation.Top := Y;
    if chStation.Visible then
    begin
      chTime.SetBounds(Sc(420), Y, Sc(190), Sc(54));
      fDate.Left := Sc(622);
      fTime.Left := Sc(784);
    end
    else
    begin
      chTime.SetBounds(X0, Y, Sc(190), Sc(54));
      fDate.Left := X0 + Sc(202);
      fTime.Left := X0 + Sc(364);
    end;
    fDate.Top := Y;
    fTime.Top := Y;
    Inc(Y, Sc(78));
  end;
  if not Full then
  begin
    { compact: the comment gets its own full-width row (with satellite / propagation) }
    if Sat then
    begin
      fComment.SetBounds(X0, Y, RowW - Sc(240), Sc(54));
      fSat.SetBounds(X0 + RowW - Sc(228), Y, Sc(108), Sc(54));
    end
    else
      fComment.SetBounds(X0, Y, RowW - Sc(120), Sc(54));
    chProp.SetBounds(X0 + RowW - Sc(108), Y, Sc(108), Sc(54));
    Inc(Y, Sc(70));
  end;
  { QRZ / HamQTH / eQSL / Club Log: right of "Name", normal window only }
  for BW := 0 to 3 do
  begin
    ProfBtn[BW].Visible := Full;
    { in one row, level with the boxes of the fields (under their titles) }
    ProfBtn[BW].SetBounds(fName.Left + fName.Width + Sc(12) + BW * Sc(40),
      fName.Top + Sc(20), Sc(34), Sc(34));
  end;
  { information strip: as wide as the card (two rows of pills); can be switched off }
  Pills.Visible := Cfg.ShowPills;
  if Full then
    Pills.SetBounds(X0, Y, Max(RowW, FEntryCard.ClientWidth - 2 * X0), Sc(74))
  else
    Pills.SetBounds(X0, Y, RowW, Sc(74));
  if Cfg.ShowPills then Inc(Y, Sc(88));
  btnSave.SetBounds(X0, Y, Sc(170), Sc(44));
  btnClear.SetBounds(Sc(202), Y, Sc(100), Sc(44));
  btnQueue.SetBounds(Sc(314), Y, Sc(230), Sc(44));
  UpdateQueueButton;
  FEntryCard.Height := Y + Sc(66);
  RecentWrap.Visible := Full and Cfg.ShowSession;
  PlaceGrey;
  FitWindow;
end;

{ window size: compact = exactly the card, normal = at least the card }
{ maximized -> normal: the window must not stay smaller than the form }
procedure TMainForm.WinStateChange(Sender: TObject);
begin
  if WindowState = wsNormal then FitWindow;
end;

procedure TMainForm.FitWindow;
var
  Need, CW, FullMinW: Integer;
begin
  if (not FReady) or (pnlHeader = nil) or (lblStatus = nil) or (FEntryCard = nil) then Exit;
  CW := Sc(940);  { compact: room for all 14 band buttons }
  FullMinW := Sc(1100) + FNavShift;
  { header + card with its margins + status line + footer }
  Need := pnlHeader.Height + 2 * FEntryCard.BorderSpacing.Around + FEntryCard.Height +
    lblStatus.Height + pnlFooter.Height + Sc(12);
  if WindowState <> wsNormal then
  begin
    { maximized: only the limits, so they are there when the window is restored }
    if not Cfg.Compact then
    begin
      Constraints.MaxHeight := 0;
      Constraints.MaxWidth := 0;
      Constraints.MinWidth := FullMinW;
      Constraints.MinHeight := Need;
    end;
    Exit;
  end;
  Constraints.MaxHeight := 0;
  Constraints.MaxWidth := 0;
  Constraints.MinHeight := 0;
  Constraints.MinWidth := 0;
  if Cfg.Compact then
  begin
    if not FWasCompact then
    begin
      { leaving the normal window: remember it, jump to the compact place }
      FFullW := Width;
      FFullH := Height;
      FNormL := Left;
      FNormT := Top;
      if Cfg.Win.CL <> NoPos then
      begin
        Left := Cfg.Win.CL;
        Top := Cfg.Win.CT;
      end;
    end;
    ClientWidth := CW;
    ClientHeight := Need;
    { fixed size: no resizing, no maximizing }
    Constraints.MinWidth := Width;
    Constraints.MaxWidth := Width;
    Constraints.MinHeight := Height;
    Constraints.MaxHeight := Height;
  end
  else
  begin
    if FWasCompact then
    begin
      Cfg.Win.CL := Left;
      Cfg.Win.CT := Top;
      Width := FFullW;
      Height := FFullH;
      if FNormL <> NoPos then
      begin
        Left := FNormL;
        Top := FNormT;
      end;
    end;
    if ClientWidth < FullMinW then ClientWidth := FullMinW;
    if ClientHeight < Need then ClientHeight := Need;
    Constraints.MinWidth := FullMinW;
    Constraints.MinHeight := Need;
  end;
  FWasCompact := Cfg.Compact;
end;

procedure TMainForm.SettingsClick(Sender: TObject);
var
  LangCh, SrvCh, ScaleCh, Ok: Boolean;
begin
  BeginModal;
  try
    Ok := RunSettings(Self, Cfg.Compact, LangCh, SrvCh, ScaleCh);
  finally
    EndModal;
  end;
  if not Ok then Exit;
  { compact window: on top / opacity may have changed }
  if HandleAllocated then SetTopMost(Handle, OnTop);
  AlphaBlendValue := Round(Cfg.CompactAlpha * 255 / 100);
  AlphaBlend := Cfg.Compact and (Cfg.CompactAlpha < 100);
  ApplyTheme(Cfg.Dark);
  ApplyAll;
  UpdateApiLabel;
  RebuildBandChips;
  { Settings - Modes may have changed: the row of mode buttons }
  UpdateModeChips(BandFromFreq(ParseFreq));
  chMode.Invalidate;
  StartRig;  { CAT / WSJT-X settings }
  StartCluster;
  ContestFields(True);
  LayoutEntry;
  FDxDirty := True;
  if DxPanel.Visible then DxFilter(nil);
  if Cfg.MyGrid = '' then StationGridToCfg(-1, FStationIds.IndexOf(Cfg.StationId));
  if Cfg.Offline and not SrvCh then
  begin
    OpenLocal;    { stations may have been added / renamed }
    LocalReload;
  end;
  StatBox.Invalidate;
  FMapDirty := True;
  if Pages[4].Visible then UpdateMap;
  FAutoSec := 0;
  if LangCh or ScaleCh then
    SetStatus(lblStatus, Tr('Saved. Language and scale change after restart.'), True);
  if SrvCh then
  begin
    FLogLoaded := False;
    FLookupCall := '';
    SetLength(FQsos, 0);
    RebuildView;
    if Cfg.Offline then
    begin
      OpenLocal;
      LocalReload;
    end
    else
    begin
      DbClose;
      if ServerReady then
      begin
        LoadStations;
        RefreshClick(nil);
      end;
    end;
    UpdateApiLabel;
  end;
  UpdateHints;
end;

{ a modal window must not hide behind an "always on top" main window }
procedure TMainForm.BeginModal;
begin
  FModal := True;
  if OnTop then SetTopMost(Handle, False);
end;

procedure TMainForm.EndModal;
begin
  FModal := False;
  if OnTop then SetTopMost(Handle, True);
end;

procedure TMainForm.RememberEntry;
begin
  Cfg.Power := Trim(fPower.Value);
  Cfg.Freq := Trim(fFreq.Value);
  if chMode.ItemIndex >= 0 then Cfg.Mode := chMode.Items[chMode.ItemIndex];
end;

{ compact mode: callsign / frequency / RST / name, mode and bands only;
  narrow window, always on top of other windows }
procedure TMainForm.ApplyCompact;
var
  Full: Boolean;
begin
  Full := not Cfg.Compact;
  fQth.Visible := Full;
  fLoc.Visible := Full;
  fPower.Visible := Full;
  chStation.Visible := Full and (chStation.Items.Count > 1);
  chTime.Visible := Full;
  fDate.Visible := Full;
  fTime.Visible := Full;
  NavBtn[0].Visible := Full;
  NavBtn[1].Visible := Full;
  NavBtn[3].Visible := Full;
  NavBtn[4].Visible := Full;
  NavBtn[5].Visible := Full;
  if not Full then
  begin
    { the hidden manual date/time must not be used silently }
    chTime.SelectSilent(0);
    TimeModeChange(nil);
    ShowPage(0);
  end;
  btnCompact.Primary := Cfg.Compact;
  btnCompact.Invalidate;
  if Cfg.Compact then
  begin
    if WindowState <> wsNormal then WindowState := wsNormal;
    BorderIcons := [biSystemMenu, biMinimize];
  end
  else
    BorderIcons := [biSystemMenu, biMinimize, biMaximize];
  LayoutEntry;
  { always on top: WinAPI on Windows (LCL's fsStayOnTop is unreliable there and
    is dropped when the program loses focus), fsStayOnTop elsewhere }
  if HandleAllocated then SetTopMost(Handle, OnTop);
  { see-through compact window (layered window on Windows, opacity on Linux) }
  AlphaBlendValue := Round(Cfg.CompactAlpha * 255 / 100);
  AlphaBlend := Cfg.Compact and (Cfg.CompactAlpha < 100);
end;

procedure TMainForm.CompactClick(Sender: TObject);
begin
  Cfg.Compact := not Cfg.Compact;
  ApplyCompact;
  SaveSettings;
end;

procedure TMainForm.FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
var
  A: THotAction;
  OnEntry, OnGrid: Boolean;
  C: Word;
  I: Integer;
begin
  if (Key = VK_ESCAPE) and FImporting then
  begin
    if FImportJob <> nil then FImportJob.Abort := True;
    Key := 0;
    Exit;
  end;
  { the callsign field: the list of calls from the log, then the history }
  if (FSugg <> nil) and FSugg.Visible and fCall.Edit.Focused and (Shift = []) then
    case Key of
      VK_DOWN:
        begin
          if FSugg.ItemIndex < FSugg.Items.Count - 1 then FSugg.ItemIndex := FSugg.ItemIndex + 1;
          Key := 0;
          Exit;
        end;
      VK_UP:
        begin
          if FSugg.ItemIndex >= 0 then FSugg.ItemIndex := FSugg.ItemIndex - 1;
          Key := 0;
          Exit;
        end;
      VK_RETURN:
        if FSugg.ItemIndex >= 0 then
        begin
          AcceptSugg;
          Key := 0;
          Exit;
        end
        else
          HideSugg;  { Enter logs the QSO as usual }
      VK_ESCAPE:
        begin
          HideSugg;
          Key := 0;
          Exit;
        end;
    end;
  if Pages[0].Visible and fCall.Edit.Focused and (Shift = []) and
     ((Key = VK_UP) or (Key = VK_DOWN)) then
  begin
    if Key = VK_UP then HistoryStep(1) else HistoryStep(-1);
    Key := 0;
    Exit;
  end;
  C := KeyCode(Key, Shift);
  if not FindHotAction(C, A) then
  begin
    { Ctrl+F on the Log tab: the search field }
    if Pages[1].Visible and (Key = VK_F) and (Shift = [ssCtrl]) and fLogSearch.Edit.CanFocus then
    begin
      fLogSearch.Edit.SetFocus;
      Key := 0;
      Exit;
    end;
    { template keys (Settings - Templates) }
    if (C <> 0) and Pages[0].Visible then
      for I := 0 to TplCount - 1 do
        if (Tpls[I].Key = C) and ((Tpls[I].RstS <> '') or (Tpls[I].RstR <> '') or
          (Tpls[I].Comment <> '')) then
        begin
          ApplyTemplate(I);
          Key := 0;
          Exit;
        end;
    Exit;
  end;
  OnEntry := Pages[0].Visible;
  OnGrid := Pages[1].Visible and Grid.Focused;
  case A of
    haLog: if OnEntry then SaveQsoClick(nil) else Exit;
    haClear: if OnEntry then ClearClick(nil) else Exit;
    haHelp:
      begin
        BeginModal;
        try
          ShowMessage(Tr('Hot keys') + LineEnding + LineEnding +
            StringReplace(HotkeyText, #9, '  -  ', [rfReplaceAll]));
        finally
          EndModal;
        end;
      end;
    haCall:
      begin
        ShowPage(0);
        if fCall.Edit.CanFocus then fCall.Edit.SetFocus;
      end;
    haFreq:
      begin
        ShowPage(0);
        if fFreq.Edit.CanFocus then fFreq.Edit.SetFocus;
      end;
    haRefresh: RefreshClick(nil);
    haCompact: CompactClick(nil);
    haTheme: ThemeClick(nil);
    haSettings: SettingsClick(nil);
    haPageQso: ShowPage(0);
    haPageLog: if not Cfg.Compact then ShowPage(1) else Exit;
    haPageStat: if not Cfg.Compact then ShowPage(3) else Exit;
    haPageMap: if not Cfg.Compact then ShowPage(4) else Exit;
    haBandPrev: if OnEntry then StepBand(-1) else Exit;
    haBandNext: if OnEntry then StepBand(1) else Exit;
    haModePrev: if OnEntry then StepMode(-1) else Exit;
    haModeNext: if OnEntry then StepMode(1) else Exit;
    haEdit: if Pages[1].Visible and CanEdit then EditClick(nil) else Exit;
    haDelete: if OnGrid and CanEdit then DeleteClick(nil) else Exit;
  end;
  Key := 0;
end;

procedure TMainForm.StepBand(ADelta: Integer);
var
  X: Integer;
begin
  if chBand.Items.Count = 0 then Exit;
  X := chBand.ItemIndex + ADelta;
  if chBand.ItemIndex < 0 then
  begin
    if ADelta > 0 then X := 0 else X := chBand.Items.Count - 1;
  end;
  if X < 0 then X := chBand.Items.Count - 1;
  if X >= chBand.Items.Count then X := 0;
  chBand.ItemIndex := X;  { fires BandChange (FireSame) }
end;

procedure TMainForm.StepMode(ADelta: Integer);
var
  X: Integer;
begin
  X := chMode.ItemIndex + ADelta;
  if X < 0 then X := chMode.Items.Count - 1;
  if X >= chMode.Items.Count then X := 0;
  chMode.ItemIndex := X;
end;

procedure TMainForm.TimeModeChange(Sender: TObject);
var
  Manual: Boolean;
begin
  Manual := (chTime.ItemIndex = 1);
  fDate.Edit.ReadOnly := not Manual;
  fTime.Edit.ReadOnly := not Manual;
  if Manual then fDate.Edit.SetFocus;
end;

procedure TMainForm.EntryKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  { Enter / Esc are hot keys now (FormKeyDown, configurable in Settings) }
end;

procedure TMainForm.ClearEntry;
begin
  AddHistory(fCall.Value);  { Up brings it back }
  HideSugg;
  fCall.Value := '';
  fSrx.Value := '';
  fName.Value := '';
  fQth.Value := '';
  fLoc.Value := '';
  fComment.Value := '';
  FLookupCall := '';
  FAutoName := '';
  FAutoQth := '';
  FAutoLoc := '';
  FCityQth := '';
  UpdateHints;
end;

{ after a QSO: only the fields chosen in Settings }
procedure TMainForm.ClearAfterQso;
begin
  HideSugg;
  if Cfg.ContestOn then fSrx.Value := '';
  if Cfg.ClearCall then fCall.Value := '';
  if Cfg.ClearName then fName.Value := '';
  if Cfg.ClearQth then fQth.Value := '';
  if Cfg.ClearLoc then fLoc.Value := '';
  if Cfg.ClearComment then fComment.Value := '';
  if Cfg.ClearRst then
  begin
    fRstS.Value := '';
    fRstR.Value := '';
    ApplyRstDefaults;
  end;
  FLookupCall := '';
  FAutoName := '';
  FAutoQth := '';
  FAutoLoc := '';
  FCityQth := '';
  UpdateHints;
end;

{ compact window above the others (if that is switched on in Settings) }
function TMainForm.OnTop: Boolean;
begin
  Result := Cfg.Compact and Cfg.CompactTop;
end;

{ fills name / QTH / locator, but never overwrites what the operator typed:
  a field is replaced only if it is empty or still holds an earlier auto value }
procedure TMainForm.AutoFill(const AName, AQth, AGrid: string);
begin
  if (AName <> '') and ((fName.Value = '') or (fName.Value = FAutoName)) then
  begin
    fName.Value := AName;
    FAutoName := AName;
  end;
  if (AQth <> '') and ((fQth.Value = '') or (fQth.Value = FAutoQth) or (fQth.Value = FCityQth)) then
  begin
    fQth.Value := AQth;
    FAutoQth := AQth;
  end;
  if (AGrid <> '') and ((fLoc.Value = '') or (fLoc.Value = FAutoLoc)) then
  begin
    fLoc.Value := AGrid;
    FAutoLoc := fLoc.Value;  { the field may have cleaned it }
  end;
end;

{ the newest QSO with this call in the loaded log that has the data }
procedure TMainForm.FillFromLog(const ACall: string);
var
  I: Integer;
  N, Q, G: string;
begin
  N := '';
  Q := '';
  G := '';
  for I := 0 to High(FQsos) do
    if SameText(FQsos[I].Call, ACall) then
    begin
      if N = '' then N := FQsos[I].Name;
      if Q = '' then Q := FQsos[I].Qth;
      if G = '' then G := UpperCase(FQsos[I].Locator);
      if (N <> '') and (Q <> '') and (G <> '') then Break;
    end;
  { a different call than before: drop the old automatic values }
  if fName.Value = FAutoName then begin fName.Value := ''; FAutoName := ''; end;
  if fQth.Value = FAutoQth then begin fQth.Value := ''; FAutoQth := ''; end;
  if fLoc.Value = FAutoLoc then begin fLoc.Value := ''; FAutoLoc := ''; end;
  AutoFill(N, Q, G);
end;

procedure TMainForm.ClearClick(Sender: TObject);
begin
  ClearEntry;
  lblStatus.Text := '';
  fCall.Edit.SetFocus;
end;

function TMainForm.ParseFreq: Double;
begin
  Result := StrToFloatDef(StringReplace(Trim(fFreq.Value), ',', '.', [rfReplaceAll]), 0, FFS);
end;

function TMainForm.ParseManual(out AD, AT: string): Boolean;
var
  Y, M, D, HH, MM, SS: Integer;
  Dt: TDateTime;
  T: string;
begin
  Result := False;
  AD := StringReplace(Trim(fDate.Value), '-', '', [rfReplaceAll]);
  T := StringReplace(Trim(fTime.Value), ':', '', [rfReplaceAll]);
  if Length(T) = 4 then T := T + '00';
  if (Length(AD) <> 8) or (Length(T) <> 6) then Exit;
  Y := StrToIntDef(Copy(AD, 1, 4), -1);
  M := StrToIntDef(Copy(AD, 5, 2), -1);
  D := StrToIntDef(Copy(AD, 7, 2), -1);
  if (Y < 1) or (M < 1) or (D < 1) then Exit;
  if not TryEncodeDate(Y, M, D, Dt) then Exit;
  HH := StrToIntDef(Copy(T, 1, 2), -1);
  MM := StrToIntDef(Copy(T, 3, 2), -1);
  SS := StrToIntDef(Copy(T, 5, 2), -1);
  if (HH < 0) or (HH > 23) or (MM < 0) or (MM > 59) or (SS < 0) or (SS > 59) then Exit;
  AT := T;
  Result := True;
end;

procedure TMainForm.SaveQsoClick(Sender: TObject);
var
  Q: TQso;
  F: Double;
  U: TDateTime;
  MD, MT: string;
begin
  if Trim(fCall.Value) = '' then
  begin
    SetStatus(lblStatus, Tr('Enter a callsign'), False);
    Exit;
  end;
  F := ParseFreq;
  if F <= 0 then
  begin
    SetStatus(lblStatus, Tr('Enter the frequency in MHz'), False);
    Exit;
  end;

  Q.Call := UpperCase(Trim(fCall.Value));
  Q.Confirmed := False;
  if chTime.ItemIndex = 1 then
  begin
    if not ParseManual(MD, MT) then
    begin
      SetStatus(lblStatus, Tr('Invalid date or time'), False);
      Exit;
    end;
    Q.QDate := MD;
    Q.QTime := MT;
  end
  else
  begin
    U := LocalTimeToUniversal(Now);
    Q.QDate := FormatDateTime('yyyymmdd', U);
    Q.QTime := FormatDateTime('hhnnss', U);
  end;
  Q.Freq := FormatFloat('0.000000', F, FFS);
  Q.Band := BandFromFreq(F);
  Q.Mode := chMode.Items[chMode.ItemIndex];
  Q.RstS := Trim(fRstS.Value);
  Q.RstR := Trim(fRstR.Value);
  Q.Name := Trim(fName.Value);
  Q.Qth := Trim(fQth.Value);
  Q.Locator := UpperCase(Trim(fLoc.Value));
  Q.Power := Trim(fPower.Value);
  Q.Comment := Trim(fComment.Value);
  Q.Dxcc := '';
  Q.Country := '';
  { propagation; a satellite QSO via QO-100 gets both frequencies: the uplink
    (13cm) and the downlink (3cm, 8089.5 MHz higher), whichever was typed }
  Q.PropMode := Cfg.PropMode;
  if Q.PropMode = 'SAT' then
  begin
    Q.SatName := UpperCase(Trim(fSat.Value));
    if Q.SatName <> '' then Cfg.SatName := Q.SatName;
    if Pos('QO-100', Q.SatName) > 0 then
    begin
      if (F >= 10489.0) and (F <= 10500.0) then
      begin
        Q.FreqRx := Q.Freq;
        Q.BandRx := '3cm';
        Q.Freq := FormatFloat('0.000000', F - 8089.5, FFS);
        Q.Band := '13cm';
      end
      else if (F >= 2400.0) and (F <= 2410.5) then
      begin
        Q.FreqRx := FormatFloat('0.000000', F + 8089.5, FFS);
        Q.BandRx := '3cm';
      end;
    end;
  end;
  { contest exchange }
  if Cfg.ContestOn then
  begin
    Q.ContestId := Cfg.ContestId;
    Q.Stx := Trim(fStx.Value);
    Q.Srx := UpperCase(Trim(fSrx.Value));
  end;
  if (FLookupCall = Q.Call) and FLookup.Ok and (FLookup.DxccId > 0) then
  begin
    Q.Dxcc := IntToStr(FLookup.DxccId);
    Q.Country := FLookup.Country;
  end;

  if FPosting then Exit;  { the previous QSO is still on its way }
  LogQso(Q, 0);
end;

{ to the local logbook or to Wavelog; ASource: 0 = the form, 1 = WSJT-X }
procedure TMainForm.LogQso(const AQ: TQso; ASource: Integer);
var
  Info: TLookupInfo;
  Q: TQso;
  J: TNetJob;
begin
  Q := AQ;
  if Cfg.Offline then
  begin
    { local logbook: the same result handling as a server answer }
    if LocalLookup(Q.Call, Q.QDate, Info) then
    begin
      Q.Dxcc := IntToStr(Info.DxccId);
      Q.Country := Info.Country;
      if Info.Cqz > 0 then Q.Cqz := IntToStr(Info.Cqz);
    end;
    J := TNetJob.Create(nkPost);
    try
      J.Q := Q;
      J.Source := ASource;
      if not DbReady then
        J.Msg := Tr('Local logbook not available')
      else if DbIsDupe(Q) then
      begin
        J.IsDupe := True;
        J.Msg := Q.Call + ', ' + Q.Band + ' ' + Q.Mode + ', ' + FmtDate(Q.QDate) + ' ' + FmtTime(Q.QTime);
      end
      else
        J.Ok := DbAdd(J.Q, J.Msg);
      if ASource = 0 then FPosting := True;
      OnPosted(J);
    finally
      J.Free;
    end;
    Exit;
  end;
  if ASource = 0 then
  begin
    FPosting := True;
    btnSave.Enabled := False;
    lblStatus.ShowMsg(Tr('Sending') + ' ' + Q.Call + ' ...', 0);
  end
  else
    lblStatus.ShowMsg(WsjtLastId + ': ' + Tr('Sending') + ' ' + Q.Call + ' ...', 0);
  J := TNetJob.Create(nkPost);
  J.Q := Q;
  J.Source := ASource;
  J.OnDone := @OnPosted;
  NetPost(J);
end;

procedure TMainForm.OnPosted(AJob: TNetJob);
var
  I: Integer;
  Q: TQso;
  Queued: Boolean;
begin
  if AJob.Source = 0 then
  begin
    FPosting := False;
    btnSave.Enabled := True;
  end;
  Q := AJob.Q;
  { no answer from the server (or it is down / busy): the QSO goes to the queue
    and is sent later by itself - it must not be lost }
  Queued := (not AJob.Ok) and (not AJob.IsDupe) and (not Cfg.Offline) and
    ((AJob.Status = 0) or (AJob.Status >= 500) or (AJob.Status = 429));
  if Queued then
  begin
    OutboxAdd(Q);
    UpdateQueueButton;
  end;
  NetState(AJob.Ok or AJob.IsDupe);
  { the server answers again: send what is waiting }
  if AJob.Ok and (Length(Outbox) > 0) then FlushOutbox;
  if AJob.Ok or Queued then
  begin
    if Queued then
      SetStatus(lblStatus, Format(Tr('No answer from Wavelog - the QSO with %s is kept in the ' +
        'queue (%d) and will be sent later'), [Q.Call, Length(Outbox)]), False)
    else if AJob.Source = 1 then
      SetStatus(lblStatus, WsjtLastId + ': ' + Tr('QSO added') + ': ' + Q.Call + ' (' + Q.Band +
        ' ' + Q.Mode + ')', True)
    else
      SetStatus(lblStatus, Tr('QSO added') + ': ' + Q.Call, True);
    { contest: the next serial number }
    if (AJob.Source = 0) and Cfg.ContestOn and (Trim(Cfg.ContestSent) = '') and (Q.Stx <> '') then
    begin
      Cfg.ContestNext := StrToIntDef(Q.Stx, Cfg.ContestNext) + 1;
      ContestFields(True);
    end;
    { a WSJT-X QSO put into the form had its own time: back to "now" }
    if (AJob.Source = 0) and FWsjtTime then
    begin
      FWsjtTime := False;
      chTime.SelectSilent(0);
      fDate.Edit.ReadOnly := True;
      fTime.Edit.ReadOnly := True;
    end;
    RememberEntry;
    SaveSettings;
    FStatsDirty := True;
    FDxDirty := True;
    if FLogLoaded then
    begin
      { put the new QSO on top of the local copy, so dupe checks see it at once }
      SetLength(FQsos, Length(FQsos) + 1);
      for I := High(FQsos) downto 1 do
        FQsos[I] := FQsos[I - 1];
      FQsos[0] := Q;
      FillLogFilters;
      RebuildView;
    end;
    AddHistory(Q.Call);
    { this session's QSOs: the table under the form }
    SetLength(FSessQ, Length(FSessQ) + 1);
    for I := High(FSessQ) downto 1 do
      FSessQ[I] := FSessQ[I - 1];
    FSessQ[0] := Q;
    RecentFill;
    if FLogLoaded then
    begin
      RebuildSets;
      UpdateScroll;
      FMapDirty := True;
    end;
    { local logbook: read it back, so the counter, statistics and map are exact }
    if Cfg.Offline then
    begin
      FQuietRefresh := True;
      LocalReload;
      FQuietRefresh := False;
    end;
    { clear only if the operator has not started typing the next one;
      which fields - Settings, Interface }
    if Cfg.ClearAfter and (UpperCase(Trim(fCall.Value)) = Q.Call) then
    begin
      ClearAfterQso;
      if fCall.Edit.CanFocus then fCall.Edit.SetFocus;
    end;
  end
  else if AJob.IsDupe and Cfg.Offline then
    SetStatus(lblStatus, Tr('Already in the local logbook') + ': ' + AJob.Msg, False)
  else if AJob.IsDupe then
    SetStatus(lblStatus, Tr('Rejected by Wavelog as a duplicate') + ': ' + AJob.Msg, False)
  else
    SetStatus(lblStatus, Tr('Error') + ': ' + AJob.Msg, False);
end;
