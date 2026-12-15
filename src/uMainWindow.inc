{ Wavelog Desktop - main window, part of uMain.pas (included there):
  window position, compact mode, grey line, band conditions. }

{ ---------- window position ---------- }

{ the saved rectangle is used only if a part of it is visible on some monitor }
procedure TMainForm.RestoreWindow;
var
  R: TRect;

  function OnScreen(AL, AT, AW: Integer): Boolean;
  begin
    Result := (AL + 100 <= R.Right) and (AT + 50 <= R.Bottom) and
      (AL + AW >= R.Left + 100) and (AT >= R.Top - 20);
  end;

begin
  { the program places the window itself (also the compact one) }
  Position := poDesigned;
  R := Screen.DesktopRect;
  if (Cfg.Win.W > 0) and OnScreen(Cfg.Win.L, Cfg.Win.T, Cfg.Win.W) then
  begin
    SetBounds(Cfg.Win.L, Cfg.Win.T, Cfg.Win.W, Cfg.Win.H);
    FFullW := Width;
    FFullH := Height;
    if Cfg.Win.Max and not Cfg.Compact then WindowState := wsMaximized;
  end
  else
  begin
    Left := (Screen.Width - Width) div 2;
    Top := (Screen.Height - Height) div 2;
    if Top < 0 then Top := 0;
  end;
  if (Cfg.Win.CL <> NoPos) and not OnScreen(Cfg.Win.CL, Cfg.Win.CT, Sc(900)) then
    Cfg.Win.CL := NoPos;
end;

procedure TMainForm.SaveWindow;
begin
  if Cfg.Compact then
  begin
    Cfg.Win.CL := Left;
    Cfg.Win.CT := Top;
    { the normal window: as it was before compact mode }
    if FNormL <> NoPos then
    begin
      Cfg.Win.L := FNormL;
      Cfg.Win.T := FNormT;
    end;
    Cfg.Win.W := FFullW;
    Cfg.Win.H := FFullH;
  end
  else if WindowState = wsMaximized then
  begin
    Cfg.Win.Max := True;
    Cfg.Win.L := RestoredLeft;
    Cfg.Win.T := RestoredTop;
    Cfg.Win.W := RestoredWidth;
    Cfg.Win.H := RestoredHeight;
  end
  else
  begin
    Cfg.Win.Max := False;
    Cfg.Win.L := Left;
    Cfg.Win.T := Top;
    Cfg.Win.W := Width;
    Cfg.Win.H := Height;
  end;
end;

procedure TMainForm.CallExit(Sender: TObject);
var
  CallS: string;
  F: Double;
  J: TNetJob;
begin
  CallS := UpperCase(Trim(fCall.Value));
  if (Length(CallS) < 3) or (CallS = FLookupCall) then Exit;
  FillFromLog(CallS);  { instant, from the loaded log }
  if Cfg.Offline then
  begin
    { no server: the country from the Club Log country file }
    FLookupCall := CallS;
    FLookupBusy := False;
    LocalLookup(CallS, '', FLookup);
    UpdateHints;
    Exit;
  end;
  if not ServerReady then Exit;
  FLookupCall := CallS;
  FLookup.Ok := False;
  FLookupBusy := True;
  UpdateHints;
  J := TNetJob.Create(nkLookup);
  J.Call := CallS;
  F := ParseFreq;
  if F > 0 then J.Band := BandFromFreq(F);
  J.Mode := chMode.Items[chMode.ItemIndex];
  J.OnDone := @OnLookup;
  NetPost(J);
end;

procedure TMainForm.OnLookup(AJob: TNetJob);
begin
  { the operator may already be on the next call - only use a matching answer }
  if AJob.Call <> FLookupCall then Exit;
  FLookupBusy := False;
  FLookup := AJob.Info;
  AutoFill(AJob.Info.Name, AJob.Info.Qth, AJob.Info.Grid);
  UpdateHints;
end;

{ sun height above the horizon, degrees (simple formula, good to ~1 degree) }
function SunElevation(ALat, ALon: Double; AUtc: TDateTime): Double;
var
  N, Decl, H, HA, LatR, DeclR: Double;
begin
  N := DayOfTheYear(AUtc);
  Decl := -23.44 * Cos(2 * Pi / 365 * (N + 10));
  H := Frac(AUtc) * 24;
  HA := (H * 15 + ALon - 180) * Pi / 180;
  LatR := ALat * Pi / 180;
  DeclR := Decl * Pi / 180;
  Result := ArcSin(Sin(LatR) * Sin(DeclR) + Cos(LatR) * Cos(DeclR) * Cos(HA)) * 180 / Pi;
end;

function DayPart(AElev: Double): string;
begin
  if AElev > -0.833 then Result := Tr('day')
  else if AElev > -12 then Result := Tr('twilight')
  else Result := Tr('night');
end;

{ 4470 -> "4 470" }
function KmText(AKm: Double): string;
var
  T: string;
  I: Integer;
begin
  T := IntToStr(Round(AKm));
  Result := '';
  for I := Length(T) downto 1 do
  begin
    Result := T[I] + Result;
    if ((Length(T) - I + 1) mod 3 = 0) and (I > 1) then Result := ' ' + Result;
  end;
end;

{ the strip of pills under the form: worked before / dupe, direction and distance,
  his local time, day or night, town, country, "new" flags }
procedure TMainForm.UpdateHints;
var
  CallS, Band, Mode, Key, Nm, G, G4, Combos, Town: string;
  I, K, N, CI: Integer;
  F, MyLat, MyLon, HisLat, HisLon, Km, Az, U, Lat2, Lon2: Double;
  Dup: TQso;
  HaveBand, HaveDup, NewCty, HaveMy, HaveHis, CDup: Boolean;
  L: TStringList;
  Rows: TIdxArray;
begin
  Pills.Clear;
  { the grey line map: you always, him when his locator is known }
  if (Length(Cfg.MyGrid) >= 4) and GridCenter(Cfg.MyGrid, MyLat, MyLon) then
    Grey.SetMy(True, MyLat, MyLon)
  else
    Grey.SetMy(False, 0, 0);
  Grey.SetHis(False, 0, 0);
  Grey.SetHisCall('');
  Grey.ClearWorked;
  try
    CallS := UpperCase(Trim(fCall.Value));
    if CallS <> FRecentCall then
    begin
      FRecentCall := CallS;
      RecentFill;
    end;
    if Length(CallS) < 3 then
    begin
      FBeepKey := '';
      Exit;
    end;
    NewCty := False;

    F := ParseFreq;
    Band := '';
    if F > 0 then Band := BandFromFreq(F);
    Mode := chMode.Items[chMode.ItemIndex];

    { 1. have we worked this callsign before? }
    N := 0;
    HaveBand := False;
    HaveDup := False;
    CDup := False;
    Rows := CallRows(CallS);
    L := TStringList.Create;
    try
      for K := 0 to High(Rows) do
      begin
        I := Rows[K];
        Inc(N);
        if L.IndexOf(FQsos[I].Band + ' ' + FQsos[I].Mode) < 0 then
          L.Add(FQsos[I].Band + ' ' + FQsos[I].Mode);
        if Cfg.ContestOn and (Cfg.ContestId <> '') and (Band <> '') and
           SameText(FQsos[I].ContestId, Cfg.ContestId) and SameText(FQsos[I].Band, Band) and
           SameText(FQsos[I].Mode, Mode) then
          CDup := True;
        if (Band <> '') and SameText(FQsos[I].Band, Band) then
        begin
          HaveBand := True;
          if (not HaveDup) and SameText(FQsos[I].Mode, Mode) then
          begin
            Dup := FQsos[I];
            HaveDup := True;
          end;
        end;
      end;
      Combos := '';
      for I := 0 to L.Count - 1 do
        if I < 4 then
        begin
          if Combos <> '' then Combos := Combos + ', ';
          Combos := Combos + L[I];
        end;
      if L.Count > 4 then Combos := Combos + ' ...';
    finally
      L.Free;
    end;

    if CDup then
    begin
      Pills.Add(Format(Tr('CONTEST DUPE (%s)'), [Cfg.ContestId]), pkBad);
      HaveDup := True;  { the dupe sound }
    end
    else if HaveDup then
      Pills.Add(Tr('DUPE') + ': ' + Band + ' ' + Mode + ', ' + FmtDate(Dup.QDate) + ' ' +
        FmtTime(Dup.QTime), pkBad);
    if N > 0 then
    begin
      Pills.Add(Format(Tr('Worked before (%d): %s'), [N, Combos]), pkInfo);
      if (Band <> '') and not HaveBand then
        Pills.Add(Tr('In the log, but not on this band'), pkInfo);
    end
    else if FLogLoaded then
      Pills.Add(Tr('First QSO with this callsign'), pkGood);

    { 2. where he is: direction, distance, his time, day / night, town }
    G := UpperCase(Trim(fLoc.Value));
    HaveHis := (Length(G) >= 4) and GridCenter(G, HisLat, HisLon);
    HaveMy := (Length(Cfg.MyGrid) >= 4) and GridCenter(Cfg.MyGrid, MyLat, MyLon);
    { the grey line map: where you worked him before (locators from the log);
      without a locator in the field - the newest of them is his place }
    if N > 0 then
    begin
      L := TStringList.Create;
      try
        for K := 0 to High(Rows) do
        begin
          I := Rows[K];
          if (Length(FQsos[I].Locator) >= 4) and
            (L.IndexOf(UpperCase(FQsos[I].Locator)) < 0) and (L.Count < 20) then
          begin
            L.Add(UpperCase(FQsos[I].Locator));
            if GridCenter(L[L.Count - 1], Lat2, Lon2) then
            begin
              Grey.AddWorked(Lat2, Lon2);
              if not HaveHis then
              begin
                HaveHis := True;
                HisLat := Lat2;
                HisLon := Lon2;
                if G = '' then G := L[L.Count - 1];
              end;
            end;
          end;
        end;
      finally
        L.Free;
      end;
    end;
    Grey.SetHis(HaveHis, HisLat, HisLon);
    if HaveHis then Grey.SetHisCall(CallS);
    U := LocalTimeToUniversal(Now);
    if HaveHis then
    begin
      if HaveMy then
      begin
        Km := DistanceKm(MyLat, MyLon, HisLat, HisLon);
        Az := BearingDeg(MyLat, MyLon, HisLat, HisLon);
        Pills.Add(Format('%d'#$C2#$B0'  '#$C2#$B7'  %s %s', [Round(Az) mod 360, KmText(Km),
          Tr('km')]), pkInfo);
      end;
      Pills.Add(Tr('his time') + ' ' + #$E2#$89#$88 +
        FormatDateTime('hh:nn', U + Round(HisLon / 15) / 24), pkNeutral);
      Pills.Add(Tr('at his place') + ': ' + DayPart(SunElevation(HisLat, HisLon, U)), pkNeutral);
      if HaveMy then
        Pills.Add(Tr('at yours') + ': ' + DayPart(SunElevation(MyLat, MyLon, U)), pkNeutral);
      if (Geo <> nil) and Geo.Loaded then
      begin
        CI := Geo.CityForGrid(G);
        if CI >= 0 then
        begin
          Town := Geo.Cities[CI].Name;
          Km := DistanceKm(HisLat, HisLon, Geo.Cities[CI].Lat, Geo.Cities[CI].Lon);
          Pills.Add(Format(Tr('%s - about %s km from the centre of %s'),
            [Town, KmText(Km), G]), pkNeutral);
        end;
      end;
    end;

    { 3. country and "new" flags. Flags only with the log loaded,
      otherwise everything would look new. }
    if (FLookupCall = CallS) and FLookupBusy then
      Pills.Add(Tr('Looking up the country ...'), pkNeutral)
    else if (FLookupCall = CallS) and FLookup.Ok then
    begin
      Nm := FLookup.Country;
      if Nm = '' then Nm := 'DXCC ' + IntToStr(FLookup.DxccId);
      Pills.Add(UTF8UpperCase(Nm), pkNeutral);
      if FLogLoaded and (FLookup.DxccId > 0) then
      begin
        Key := IntToStr(FLookup.DxccId);
        if FSeenDxcc.IndexOf(Key) < 0 then
        begin
          Pills.Add(Tr('NEW COUNTRY'), pkNew);
          NewCty := True;
        end
        else if (Band <> '') and (FSeenDxccBand.IndexOf(Key + '|' + LowerCase(Band)) < 0) then
          Pills.Add(Format(Tr('New DXCC on %s'), [Band]), pkNew)
        { worked there: is it confirmed? }
        else if (Band <> '') and (FConfDxccBand.IndexOf(Key + '|' + LowerCase(Band)) >= 0) then
          Pills.Add(Format(Tr('Confirmed on %s'), [Band]), pkGood)
        else if Band <> '' then
          Pills.Add(Format(Tr('Not confirmed on %s yet'), [Band]), pkInfo);
      end;
    end;

    G4 := Copy(G, 1, 4);
    if FLogLoaded and (Length(G4) = 4) then
    begin
      if FSeenGrid.IndexOf(G4) < 0 then
        Pills.Add(Tr('New locator') + ' ' + G4, pkNew)
      else if (Band <> '') and (FSeenGridBand.IndexOf(G4 + '|' + LowerCase(Band)) < 0) then
        Pills.Add(Format(Tr('Locator %s is new on %s'), [G4, Band]), pkNew);
    end;

    { sound: once per callsign and state }
    if HaveDup then
    begin
      if Cfg.SoundDupe then DoBeep(bpDupe, 'D|' + CallS + '|' + Band + '|' + Mode);
    end
    else if NewCty then
    begin
      if Cfg.SoundDxcc then DoBeep(bpNewDxcc, 'N|' + CallS);
    end;
  finally
    Pills.Invalidate;
  end;
end;

{ ---------- band conditions ---------- }

procedure TMainForm.SolarLoaded(Sender: TObject);
begin
  UpdateBandMarks;
end;

{ green / yellow / red bar under the band buttons. Day or night: the sun at
  your locator (without a locator: 6 to 18 by the clock). }
procedure TMainForm.UpdateBandMarks;
const
  CondCol: array[1..3] of TColor = ($2626DC, $08B3EA, $4AA316);  { red, amber, green (BGR) }
var
  Night: Boolean;
  Lat, Lon: Double;
  I: Integer;
  C: TCond;
  H: Word;
begin
  if chBand = nil then Exit;
  if not Cfg.ShowBandMarks then
  begin
    chBand.ClearMarks;
    chBand.ShowHint := False;
  end;
  if not Solar.Ok then Exit;
  if (Length(Cfg.MyGrid) >= 4) and GridCenter(Cfg.MyGrid, Lat, Lon) then
    Night := SunElevation(Lat, Lon, LocalTimeToUniversal(Now)) < -0.833
  else
  begin
    H := HourOf(Now);
    Night := (H < 6) or (H >= 18);
  end;
  for I := 0 to chBand.Items.Count - 1 do
  begin
    if not Cfg.ShowBandMarks then Break;
    C := BandCond(chBand.Items[I], Night);
    if C = 0 then chBand.SetMark(chBand.Items[I], clNone)
    else chBand.SetMark(chBand.Items[I], CondCol[C]);
  end;
  if Night then
    chBand.Hint := Tr('night')
  else
    chBand.Hint := Tr('day');
  chBand.Hint := Format(Tr('Band conditions (%s): SFI %s, A %s, K %s'),
    [chBand.Hint, Solar.Sfi, Solar.AIdx, Solar.KIdx]) + LineEnding +
    Tr('green - good, yellow - fair, red - poor') + LineEnding +
    'hamqsl.com (N0NBH)';
  chBand.ShowHint := Cfg.ShowBandMarks;
  for I := 0 to 3 do
    if Solar.Hf[I, Night] = 0 then Grey.CondColors[I] := clNone
    else Grey.CondColors[I] := CondCol[Solar.Hf[I, Night]];
  Grey.SolarText := Format('SFI %s   A %s   K %s', [Solar.Sfi, Solar.AIdx, Solar.KIdx]);
  Grey.Invalidate;
end;
