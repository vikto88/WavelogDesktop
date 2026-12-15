{ Wavelog Desktop - main window, part of uMain.pas (included there):
  the hints under the form: dupes, new DXCC / band / locator. }

{ ---------- dupes / new DXCC hints ---------- }

procedure TMainForm.RebuildSets;
var
  I: Integer;
  B, G: string;
begin
  FSeenDxcc.Clear;
  FSeenDxccBand.Clear;
  FSeenGrid.Clear;
  FSeenGridBand.Clear;
  FConfDxcc.Clear;
  FConfDxccBand.Clear;
  { callsign -> rows: hints and dupe checks must not walk the whole log on every key }
  FCallIdx.BeginUpdate;
  try
    FCallIdx.Clear;
    FCallIdx.Sorted := False;
    for I := 0 to High(FQsos) do
      FCallIdx.AddObject(FQsos[I].Call, TObject(PtrInt(I)));
    FCallIdx.Sorted := True;
  finally
    FCallIdx.EndUpdate;
  end;
  for I := 0 to High(FQsos) do
  begin
    B := LowerCase(FQsos[I].Band);
    if (FQsos[I].Dxcc <> '') and (FQsos[I].Dxcc <> '0') then
    begin
      FSeenDxcc.Add(FQsos[I].Dxcc);
      FSeenDxccBand.Add(FQsos[I].Dxcc + '|' + B);
      if FQsos[I].Confirmed then
      begin
        FConfDxcc.Add(FQsos[I].Dxcc);
        FConfDxccBand.Add(FQsos[I].Dxcc + '|' + B);
      end;
    end;
    G := UpperCase(Copy(FQsos[I].Locator, 1, 4));
    if Length(G) = 4 then
    begin
      FSeenGrid.Add(G);
      FSeenGridBand.Add(G + '|' + B);
    end;
  end;
  RecentFill;
  SpotRecheck;
end;

procedure TMainForm.HintChange(Sender: TObject);
begin
  SyncBandChip;
  UpdateHints;
end;

procedure TMainForm.LayoutFixChange(Sender: TObject);
begin
  { Russian layout -> Latin and the allowed characters are handled by the
    field itself (NumMode nmCall / nmLoc) }
  if (Sender = fCall.Edit) and (FLookupTimer <> nil) then
  begin
    FLookupTimer.Enabled := False;
    FLookupTimer.Enabled := True;
  end;
  if Sender = fCall.Edit then
  begin
    if not FHistSetting then FHistPos := -1;  { typed: the history starts again }
    if not FSuggSetting then UpdateSugg;
  end;
  if Sender = fLoc.Edit then LocToQth;
  UpdateHints;
end;

procedure TMainForm.LookupTick(Sender: TObject);
begin
  FLookupTimer.Enabled := False;
  CallExit(nil);
end;

procedure TMainForm.PowerExit(Sender: TObject);
begin
  RememberEntry;
  SaveSettings;
end;

procedure TMainForm.FormCloseEv(Sender: TObject; var CloseAction: TCloseAction);
begin
  RememberEntry;
  SaveWindow;
  SaveSettings;
  CatOnChange := nil;
  WsjtOnMessage := nil;
  ClusterOnSpots := nil;
  ClusterOnState := nil;
  CatStop;
  WsjtStop;
  ClusterStop;
  NetShutdown;
end;
