{ Wavelog Desktop - main window, part of uMain.pas (included there):
  the local logbook (SQLite): open, stations, reload. }

{ ---------- local logbook ---------- }

procedure TMainForm.OpenLocal;
var
  E: string;
  I, Sel: Integer;
begin
  if not DbReady then
    if not DbOpen(ExtractFilePath(SettingsFile) + 'logbook.sqlite', E) then
      SetStatus(lblStatus, Tr('Local logbook not available') + ': ' + E, False);
  { stations of the local logbook (places you work from) }
  DbStations(FLocalSt);
  FLoadingStations := True;
  try
    chStation.Title := Tr('Station');
    chStation.Items.Clear;
    Sel := 0;
    for I := 0 to High(FLocalSt) do
    begin
      if FLocalSt[I].Callsign <> '' then
        chStation.Items.Add(FLocalSt[I].Name + ' - ' + FLocalSt[I].Callsign)
      else
        chStation.Items.Add(FLocalSt[I].Name);
      if FLocalSt[I].Id = Cfg.LocalStation then Sel := I;
    end;
    if chStation.Items.Count = 0 then chStation.Items.Add(Tr('Local logbook'));
    chStation.SelectSilent(-1);
    chStation.SelectSilent(Sel);
    chStation.Invalidate;
  finally
    FLoadingStations := False;
  end;
  LayoutEntry;
  SelectLocalStation(Sel);
  { countries for callsigns without a server }
  if Cty = nil then CtyStartLoading(MapDataDir, @CtyLoaded);
  FNetState := 1;
  FootBox.Invalidate;
  DoBackup;  { the daily copy of logbook.sqlite }
end;

{ new QSOs go to this station; "my locator" follows the station's locator
  unless it was typed by hand (same rule as with Wavelog profiles) }
procedure TMainForm.SelectLocalStation(AIndex: Integer);
var
  OldG: string;
  I: Integer;
begin
  if (AIndex < 0) or (AIndex > High(FLocalSt)) then Exit;
  OldG := '';
  for I := 0 to High(FLocalSt) do
    if FLocalSt[I].Id = DbCurrentStation then OldG := UpperCase(FLocalSt[I].Grid);
  DbCurrentStation := FLocalSt[AIndex].Id;
  Cfg.LocalStation := DbCurrentStation;
  { without a server "my locator" is set per station (Settings - Stations) }
  if FLocalSt[AIndex].Grid <> '' then
    Cfg.MyGrid := UpperCase(FLocalSt[AIndex].Grid)
  else if Cfg.MyGrid = OldG then
    Cfg.MyGrid := '';
  SaveSettings;
  FMapDirty := True;
end;

procedure TMainForm.LocalReload;
var
  Q: TQsoArray;
  E: string;
begin
  if not DbReady then
  begin
    FootBox.Invalidate;
    Exit;
  end;
  if DbLoadAll(Q, E) then
    ApplyLog(Q, Format(Tr('Local logbook: %d QSO'), [Length(Q)]))
  else
    SetStatus(lblLogInfo, Tr('Error') + ': ' + E, False);
end;

procedure TMainForm.CtyLoaded(Sender: TObject);
begin
  { a callsign typed while the country file was loading }
  FLookupCall := '';
  if Cfg.Offline then CallExit(nil);
end;

function TMainForm.LocalLookup(const ACall, ADate: string; out AInfo: TLookupInfo): Boolean;
var
  CI: TCtyInfo;
begin
  AInfo.Ok := False;
  AInfo.Country := '';
  AInfo.DxccId := 0;
  AInfo.Name := '';
  AInfo.Grid := '';
  AInfo.Qth := '';
  AInfo.Cqz := 0;
  Result := (Cty <> nil) and Cty.LookupEx(ACall, ADate, CI);
  if Result then
  begin
    AInfo.Ok := True;
    AInfo.Country := CI.Name;
    AInfo.DxccId := CI.Adif;
    AInfo.Cqz := CI.Cqz;
  end;
end;

procedure TMainForm.LoadStations;
var
  J: TNetJob;
begin
  if not ServerReady then Exit;
  J := TNetJob.Create(nkStations);
  J.OnDone := @OnStations;
  NetPost(J);
end;

procedure TMainForm.OnStations(AJob: TNetJob);
var
  I, Sel: Integer;
begin
  if AJob.Ok then NetState(True);
  if (not AJob.Ok) or (AJob.Ids.Count = 0) then Exit;
  FStationIds.Assign(AJob.Ids);
  FStationNames.Assign(AJob.Names);
  FStationGrids.Assign(AJob.Grids);
  FLoadingStations := True;
  try
    chStation.Title := Tr('Station profile');
    chStation.Items.Clear;
    Sel := 0;
    for I := 0 to FStationIds.Count - 1 do
    begin
      chStation.Items.Add(FStationNames[I]);
      if FStationIds[I] = Trim(Cfg.StationId) then Sel := I;
    end;
    Cfg.StationId := FStationIds[Sel];
    chStation.ItemIndex := Sel;
    chStation.Invalidate;
    LayoutEntry;
  finally
    FLoadingStations := False;
  end;
  FootBox.Invalidate;
  StationGridToCfg(-1, Sel);
end;

{ "my locator" comes from the Wavelog station profile, unless it was typed by
  hand in Settings (then it differs from the previous profile's locator) }
procedure TMainForm.StationGridToCfg(AOldIndex, ANewIndex: Integer);
var
  OldG, NewG: string;
begin
  if (ANewIndex < 0) or (ANewIndex >= FStationGrids.Count) then Exit;
  NewG := FStationGrids[ANewIndex];
  if NewG = '' then Exit;
  OldG := '';
  if (AOldIndex >= 0) and (AOldIndex < FStationGrids.Count) then OldG := FStationGrids[AOldIndex];
  if (Cfg.MyGrid = '') or ((OldG <> '') and (Cfg.MyGrid = OldG)) then
  begin
    if Cfg.MyGrid <> NewG then
    begin
      Cfg.MyGrid := NewG;
      SaveSettings;
      StatBox.Invalidate;
    end;
  end;
end;

procedure TMainForm.StationChange(Sender: TObject);
var
  OldI: Integer;
begin
  if FLoadingStations then Exit;
  if Cfg.Offline then
  begin
    SelectLocalStation(chStation.ItemIndex);
    FLookupCall := '';
    LocalReload;
    Exit;
  end;
  if (chStation.ItemIndex < 0) or (chStation.ItemIndex >= FStationIds.Count) then Exit;
  OldI := FStationIds.IndexOf(Cfg.StationId);
  Cfg.StationId := FStationIds[chStation.ItemIndex];
  StationGridToCfg(OldI, chStation.ItemIndex);
  SaveSettings;
  FLookupCall := '';
  RefreshClick(nil);
end;
