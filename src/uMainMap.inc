{ Wavelog Desktop - main window, part of uMain.pas (included there):
  the map tab. }

{ ---------- map tab ---------- }

procedure TMainForm.BuildMap;
var
  Bar, Side, Tools: TPanel;
  B: TWButton;
begin
  Bar := MakePanel(Pages[4], 0);
  Bar.Align := alTop;
  Bar.Height := 64;
  chMapBand := MakeChips(Bar, Tr('Band'), Tr('All'), 20, 6, 1060);
  chMapBand.ItemIndex := 0;
  chMapBand.OnChange := @MapBandChange;

  { right: tools + information about the square under the cursor }
  Side := MakeCard(Pages[4], 100);
  Side.Align := alRight;
  Side.Width := 300;
  Side.BorderSpacing.Around := 0;
  Side.BorderSpacing.Right := 20;
  Side.BorderSpacing.Bottom := 20;

  Tools := MakePanel(Side, 2);
  Tools.Align := alTop;
  Tools.Height := 162;
  Tools.BorderSpacing.Around := 8;
  B := MakeButton(Tools, '-', 8, 8, 40, 34, False, @MapZoomOut);
  B.Hint := Tr('Zoom out');
  B.ShowHint := True;
  B := MakeButton(Tools, '+', 54, 8, 40, 34, False, @MapZoomIn);
  B.Hint := Tr('Zoom in');
  B.ShowHint := True;
  MakeButton(Tools, Tr('World'), 100, 8, 70, 34, False, @MapWorld);
  MakeButton(Tools, Tr('My QTH'), 176, 8, 92, 34, False, @MapHome);
  cbMapGrid := TWCheck.Create(Self);
  cbMapGrid.Parent := Tools;
  cbMapGrid.SetBounds(8, 52, 260, 30);
  cbMapGrid.Title := Tr('Locator grid');
  cbMapGrid.Checked := Cfg.MapGrid;
  cbMapGrid.OnChange := @MapOptChange;
  cbMapNames := TWCheck.Create(Self);
  cbMapNames.Parent := Tools;
  cbMapNames.SetBounds(8, 86, 260, 30);
  cbMapNames.Title := Tr('Country names');
  cbMapNames.Checked := Cfg.MapNames;
  cbMapNames.OnChange := @MapOptChange;
  cbMapRelief := TWCheck.Create(Self);
  cbMapRelief.Parent := Tools;
  cbMapRelief.SetBounds(8, 120, 260, 30);
  cbMapRelief.Title := Tr('Satellite relief');
  cbMapRelief.Checked := Cfg.MapRelief;
  cbMapRelief.OnChange := @MapReliefChange;

  InfoBox := TPaintBox.Create(Self);
  InfoBox.Parent := Side;
  InfoBox.Align := alClient;
  InfoBox.BorderSpacing.Left := 16;
  InfoBox.BorderSpacing.Right := 12;
  InfoBox.BorderSpacing.Bottom := 12;
  InfoBox.OnPaint := @MapInfoPaint;

  MapView := TMapView.Create(Self);
  MapView.Parent := Pages[4];
  MapView.Align := alClient;
  MapView.BorderSpacing.Left := 20;
  MapView.BorderSpacing.Right := 12;
  MapView.BorderSpacing.Bottom := 20;
  MapView.OnHover := @MapHover;
  MapView.OnSelect := @MapHover;
  MapView.ShowRelief := Cfg.MapRelief;
  MapView.ShowGrid := Cfg.MapGrid;
  MapView.ShowNames := Cfg.MapNames;
  FMapDirty := True;
  FMapFirst := True;
end;

{ worked squares / band list / home from the current log }
procedure TMainForm.UpdateMap;
var
  L: TStringList;
  I, J: Integer;
  Old, Band: string;
begin
  FMapDirty := False;
  { band filter: "All" + bands that are in the log }
  Old := '';
  if chMapBand.ItemIndex > 0 then Old := chMapBand.Items[chMapBand.ItemIndex];
  L := TStringList.Create;
  try
    L.CommaText := BandNames;
    chMapBand.SelectSilent(-1);
    chMapBand.Items.Clear;
    chMapBand.Items.Add(Tr('All'));
    for I := 0 to L.Count - 1 do
      for J := 0 to High(FQsos) do
        if SameText(FQsos[J].Band, L[I]) then
        begin
          chMapBand.Items.Add(L[I]);
          Break;
        end;
  finally
    L.Free;
  end;
  I := chMapBand.Items.IndexOf(Old);
  if I < 0 then I := 0;
  chMapBand.SelectSilent(I);
  chMapBand.Invalidate;

  Band := '';
  if chMapBand.ItemIndex > 0 then Band := chMapBand.Items[chMapBand.ItemIndex];
  MapView.Home := Cfg.MyGrid;
  MapView.SetQsos(FQsos, Band);
  if FMapFirst and (Geo <> nil) and Geo.Loaded then
  begin
    FMapFirst := False;
    MapView.ShowWorld;
  end;
  InfoBox.Invalidate;
end;

{ map data lives next to settings.ini (downloaded on the first start) }
function TMainForm.MapDataDir: string;
begin
  Result := ExtractFilePath(SettingsFile) + 'mapdata' + PathDelim;
end;

procedure TMainForm.GeoProgress(Sender: TObject);
begin
  if Pages[4].Visible then
  begin
    MapView.Invalidate;
    InfoBox.Invalidate;
  end;
end;

procedure TMainForm.GeoLoaded(Sender: TObject);
begin
  Grey.ResetBase;
  FMapDirty := True;
  if Pages[4].Visible then UpdateMap;
  MapView.Invalidate;
  { a locator typed before the data was ready }
  LocToQth;
end;

procedure TMainForm.MapBandChange(Sender: TObject);
begin
  UpdateMap;
end;

procedure TMainForm.MapOptChange(Sender: TObject);
begin
  Cfg.MapGrid := cbMapGrid.Checked;
  Cfg.MapNames := cbMapNames.Checked;
  SaveSettings;
  MapView.ShowGrid := cbMapGrid.Checked;
  MapView.ShowNames := cbMapNames.Checked;
  MapView.Invalidate;
end;

procedure TMainForm.MapReliefChange(Sender: TObject);
begin
  Cfg.MapRelief := cbMapRelief.Checked;
  SaveSettings;
  MapView.ShowRelief := Cfg.MapRelief;
  if Cfg.MapRelief then
    ReliefStartLoading(MapDataDir, @ReliefLoaded, @GeoProgress)
  else
    ReliefFree;  { give the memory back }
  MapView.Invalidate;
  Grey.ResetBase;
end;

procedure TMainForm.ReliefLoaded(Sender: TObject);
begin
  if not Cfg.MapRelief then ReliefFree;
  MapView.Invalidate;
  Grey.ResetBase;
end;

procedure TMainForm.MapZoomIn(Sender: TObject);
begin
  MapView.ZoomBy(1.6);
end;

procedure TMainForm.MapZoomOut(Sender: TObject);
begin
  MapView.ZoomBy(1 / 1.6);
end;

procedure TMainForm.MapWorld(Sender: TObject);
begin
  MapView.ShowWorld;
end;

procedure TMainForm.MapHome(Sender: TObject);
begin
  if Cfg.MyGrid <> '' then MapView.CenterOn(Cfg.MyGrid);
end;

procedure TMainForm.MapHover(Sender: TObject);
begin
  InfoBox.Invalidate;
end;

function CityText(AIndex: Integer): string;
begin
  Result := '';
  if (Geo = nil) or (AIndex < 0) or (AIndex > High(Geo.Cities)) then Exit;
  Result := Geo.Cities[AIndex].Name;
  if Geo.Cities[AIndex].CC <> '' then Result := Result + ', ' + Geo.Cities[AIndex].CC;
end;

procedure TMainForm.MapInfoPaint(Sender: TObject);
var
  C: TCanvas;
  W, Y, I, N, CI, Cnt, RowH: Integer;
  G, S, Band: string;
  La, Lo, HLa, HLo: Double;
  Ru, HaveHome: Boolean;

  procedure Line(ASize: Integer; AColor: TColor; ABold: Boolean; const AText: string);
  var
    T: string;
  begin
    C.Font.Size := Sc(ASize);
    C.Font.Color := AColor;
    if ABold then C.Font.Style := [fsBold] else C.Font.Style := [];
    T := AText;
    while (Length(T) > 1) and (C.TextWidth(T) > W) do Delete(T, Length(T), 1);
    C.TextOut(0, Y, T);
    Inc(Y, C.TextHeight('Wg') + Sc(3));
  end;

begin
  C := InfoBox.Canvas;
  C.Font.Name := Font.Name;
  C.Brush.Style := bsSolid;
  C.Brush.Color := Theme.Card;
  C.FillRect(Rect(0, 0, InfoBox.Width, InfoBox.Height));
  C.Brush.Style := bsClear;
  W := InfoBox.Width;
  Y := 0;
  Ru := (Cfg.Lang = 'ru');
  HaveHome := GridCenter(Cfg.MyGrid, HLa, HLo);

  if (Geo = nil) or not Geo.Loaded then
  begin
    if GeoBusy then
      Line(9, Theme.Dim, False, MapLoadingText)
    else if (Geo <> nil) and (Geo.Error <> '') then
    begin
      Line(9, Theme.Bad, True, Tr('Map data could not be loaded'));
      Line(8, Theme.Dim, False, Geo.Error);
      Line(8, Theme.Dim, False, Tr('It will be tried again when you open this tab.'));
    end;
    Exit;
  end;

  { under the cursor }
  Line(8, Theme.Dim, False, Tr('Under the cursor'));
  if MapView.HasHover then
  begin
    G := MapView.HoverGrid;
    Line(16, Theme.Text, True, G);
    CI := Geo.CityForGrid(G);
    if CI >= 0 then Line(10, Theme.Text, False, CityText(CI));
    I := Geo.CountryAt(MapView.HoverLat, MapView.HoverLon);
    if I >= 0 then Line(10, Theme.Text, False, Geo.CountryName(I, Ru))
    else Line(10, Theme.Dim, False, Tr('sea / ocean'));
    Line(8, Theme.Dim, False, Format('%.2f, %.2f', [MapView.HoverLat, MapView.HoverLon]));
    if HaveHome then
      Line(9, Theme.Dim, False, Format(Tr('%d km from you, azimuth %d'),
        [Round(DistanceKm(HLa, HLo, MapView.HoverLat, MapView.HoverLon)),
         Round(BearingDeg(HLa, HLo, MapView.HoverLat, MapView.HoverLon))]) + #$C2#$B0);
  end
  else
    Line(9, Theme.Dim, False, Tr('Move the mouse over the map'));

  Inc(Y, Sc(10));
  { selected square: its QSOs }
  if MapView.SelGrid <> '' then
  begin
    G := MapView.SelGrid;
    Band := '';
    if chMapBand.ItemIndex > 0 then Band := chMapBand.Items[chMapBand.ItemIndex];
    Line(8, Theme.Dim, False, Tr('Selected square'));
    S := G;
    CI := Geo.CityForGrid(G);
    if CI >= 0 then S := S + '  ' + CityText(CI);
    Line(11, Theme.Text, True, S);
    Cnt := 0;
    for I := 0 to High(FQsos) do
      if SameText(Copy(FQsos[I].Locator, 1, 4), G) and
         ((Band = '') or SameText(FQsos[I].Band, Band)) then Inc(Cnt);
    Line(9, Theme.Accent, True, Format(Tr('%d QSO in this square'), [Cnt]));
    C.Font.Size := Sc(9);
    RowH := C.TextHeight('Wg') + Sc(3);
    N := 0;
    for I := 0 to High(FQsos) do
    begin
      if Y + RowH > InfoBox.Height - Sc(24) then Break;
      if not SameText(Copy(FQsos[I].Locator, 1, 4), G) then Continue;
      if (Band <> '') and not SameText(FQsos[I].Band, Band) then Continue;
      Line(9, Theme.Text, False, FQsos[I].Call + '   ' + FmtDate(FQsos[I].QDate) + '   ' +
        FQsos[I].Band + ' ' + FQsos[I].Mode);
      Inc(N);
    end;
  end
  else
    Line(9, Theme.Dim, False, Tr('Click a square to see its QSOs'));

  { totals at the bottom }
  Y := InfoBox.Height - Sc(20);
  Line(8, Theme.Dim, False, Format(Tr('Squares: %d, countries on the map: %d'),
    [MapView.SquareCount, MapView.WorkedCountries]));
  C.Brush.Style := bsSolid;
end;

{ QTH from the locator: the town the locator points to (only into an empty QTH
  or over a value that was filled in the same way) }
procedure TMainForm.LocToQth;
var
  G, Town: string;
  CI: Integer;
begin
  if (Geo = nil) or not Geo.Loaded or (fLoc = nil) then Exit;
  G := Trim(fLoc.Value);
  Town := '';
  if Length(G) >= 4 then
  begin
    CI := Geo.CityForGrid(G);
    if CI >= 0 then
    begin
      Town := Geo.Cities[CI].Ascii;  { plain Latin letters suit ADIF best }
      if Town = '' then Town := Geo.Cities[CI].Name;
    end;
  end;
  if (fQth.Value = '') or (fQth.Value = FCityQth) then
  begin
    fQth.Value := Town;
    FCityQth := Town;
  end;
end;

procedure TMainForm.ViewChange(Sender: TObject);
var
  Dx: Boolean;
begin
  Dx := (chView.ItemIndex >= 1);
  { DXCC, CQ / ITU zones, WPX prefixes, VUCC grids: the same table }
  if Dx and (FAward <> chView.ItemIndex - 1) then
  begin
    FAward := chView.ItemIndex - 1;
    FDxDirty := True;
    fDxSearch.Value := '';
  end;
  chPeriod.Visible := not Dx;
  StatBox.Visible := not Dx;
  DxPanel.Visible := Dx;
  if Dx then
  begin
    if FDxDirty then DxRebuild;
    DxFilter(nil);
  end
  else
    StatBox.Invalidate;
end;

{ builds the full country x band table from the loaded log }
procedure TMainForm.DxRebuild;
var
  L, Map: TStringList;
  I, J, B, X, N: Integer;
  K, Nm: string;
  Used: Boolean;
  T: TDxRow;
begin
  FDxDirty := False;
  { band columns: bands chosen in Settings + any band that is in the log }
  FDxBands.Clear;
  L := TStringList.Create;
  Map := TStringList.Create;
  try
    L.CommaText := BandNames;
    for I := 0 to L.Count - 1 do
    begin
      { VUCC: 6m and up only }
      if (FAward = 4) and not IsVhfBand(L[I]) then Continue;
      J := BandIndex(L[I]);
      Used := (J >= 0) and Bands[J].Enabled;
      if not Used then
        for X := 0 to High(FQsos) do
          if SameText(FQsos[X].Band, L[I]) then
          begin
            Used := True;
            Break;
          end;
      if Used then FDxBands.Add(L[I]);
    end;
    { VUCC counts satellite grids apart }
    if FAward = 4 then
      for X := 0 to High(FQsos) do
        if FQsos[X].PropMode = 'SAT' then
        begin
          FDxBands.Add('sat');
          Break;
        end;

    SetLength(FDxAll, 0);
    N := 0;
    Map.Sorted := True;
    for I := 0 to High(FQsos) do
    begin
      K := AwardKey(FQsos[I], Nm);
      if K = '' then Continue;
      X := Map.IndexOf(K);
      if X < 0 then
      begin
        SetLength(FDxAll, N + 1);
        FDxAll[N].Name := Nm;
        SetLength(FDxAll[N].Marks, FDxBands.Count);
        for J := 0 to FDxBands.Count - 1 do FDxAll[N].Marks[J] := 0;
        Map.AddObject(K, TObject(PtrInt(N)));
        X := N;
        Inc(N);
      end
      else
        X := PtrInt(Map.Objects[X]);
      if (FAward = 4) and (FQsos[I].PropMode = 'SAT') then
        B := FDxBands.IndexOf('sat')
      else
        B := FDxBands.IndexOf(LowerCase(FQsos[I].Band));
      if B >= 0 then
      begin
        if FQsos[I].Confirmed then FDxAll[X].Marks[B] := 2
        else if FDxAll[X].Marks[B] = 0 then FDxAll[X].Marks[B] := 1;
      end;
    end;
  finally
    L.Free;
    Map.Free;
  end;

  FDxConf := 0;
  for I := 0 to High(FDxAll) do
  begin
    FDxAll[I].NW := 0;
    FDxAll[I].NC := 0;
    for J := 0 to High(FDxAll[I].Marks) do
    begin
      if FDxAll[I].Marks[J] > 0 then Inc(FDxAll[I].NW);
      if FDxAll[I].Marks[J] = 2 then Inc(FDxAll[I].NC);
    end;
    if FDxAll[I].NC > 0 then Inc(FDxConf);
  end;
  { alphabetical (insertion sort - a few hundred rows at most) }
  for I := 1 to High(FDxAll) do
  begin
    T := FDxAll[I];
    J := I - 1;
    while (J >= 0) and (CompareText(FDxAll[J].Name, T.Name) > 0) do
    begin
      FDxAll[J + 1] := FDxAll[J];
      Dec(J);
    end;
    FDxAll[J + 1] := T;
  end;

  DxGrid.ColCount := FDxBands.Count + 3;
  for I := 1 to FDxBands.Count do DxGrid.ColWidths[I] := Sc(56);
  DxGrid.ColWidths[FDxBands.Count + 1] := Sc(64);
  DxGrid.ColWidths[FDxBands.Count + 2] := Sc(70);
  DxResize(nil);
end;

procedure TMainForm.DxFilter(Sender: TObject);
var
  I, N: Integer;
  F: string;
begin
  if not DxPanel.Visible then Exit;
  if FDxDirty then DxRebuild;
  F := UpperCase(Trim(fDxSearch.Value));
  SetLength(FDxRows, Length(FDxAll));
  N := 0;
  for I := 0 to High(FDxAll) do
  begin
    if (F <> '') and (Pos(F, UpperCase(FDxAll[I].Name)) = 0) then Continue;
    if cbDxUnconf.Checked and (FDxAll[I].NC > 0) then Continue;
    FDxRows[N] := FDxAll[I];
    Inc(N);
  end;
  SetLength(FDxRows, N);
  DxGrid.RowCount := N + 1;
  if not FLogLoaded then
    lblDxInfo.Caption := Tr('Load the log on the Log tab')
  else
    case FAward of
      1: lblDxInfo.Caption := Format(Tr('CQ zones: %d of 40, confirmed: %d  -  W - worked, C - confirmed'),
           [Length(FDxAll), FDxConf]);
      2: lblDxInfo.Caption := Format(Tr('ITU zones: %d, confirmed: %d (the zones come from Wavelog)'),
           [Length(FDxAll), FDxConf]);
      3: lblDxInfo.Caption := Format(Tr('WPX prefixes: %d, confirmed: %d  -  shown %d'),
           [Length(FDxAll), FDxConf, N]);
      4: lblDxInfo.Caption := Format(Tr('VUCC grids (6m and up): %d, confirmed: %d  -  shown %d'),
           [Length(FDxAll), FDxConf, N]);
    else
      lblDxInfo.Caption := Format(Tr('DXCC: %d, confirmed: %d  -  shown %d  -  W - worked, C - confirmed'),
        [Length(FDxAll), FDxConf, N]);
    end;
  DxUpdateScroll;
  DxGrid.Invalidate;
end;

procedure TMainForm.DxDrawCell(Sender: TObject; aCol, aRow: Integer; aRect: TRect;
  aState: TGridDrawState);
var
  S: string;
  M, NB: Integer;
  Center: Boolean;
begin
  NB := FDxBands.Count;
  S := '';
  Center := aCol > 0;
  with DxGrid.Canvas do
  begin
    Brush.Style := bsSolid;
    Font.Style := [];
    Font.Color := Theme.Text;
    if aRow = 0 then
    begin
      Brush.Color := Theme.Card;
      Font.Color := Theme.Dim;
      Font.Style := [fsBold];
      if aCol = 0 then
        case FAward of
          1: S := Tr('CQ zone');
          2: S := Tr('ITU zone');
          3: S := Tr('Prefix');
          4: S := Tr('Locator');
        else
          S := Tr('Country');
        end
      else if aCol <= NB then S := FDxBands[aCol - 1]
      else if aCol = NB + 1 then S := Tr('Wkd')
      else S := Tr('Cfm');
    end
    else
    begin
      if Odd(aRow) then Brush.Color := Theme.Field else Brush.Color := Theme.RowAlt;
      if gdSelected in aState then Brush.Color := Theme.Hover;
      if aRow - 1 <= High(FDxRows) then
      begin
        if aCol = 0 then
          S := FDxRows[aRow - 1].Name
        else if aCol <= NB then
        begin
          M := FDxRows[aRow - 1].Marks[aCol - 1];
          Font.Style := [fsBold];
          if M = 2 then
          begin
            S := 'C';
            Font.Color := Theme.Good;
          end
          else if M = 1 then
          begin
            S := 'W';
            Font.Color := Theme.Warn;
          end;
        end
        else if aCol = NB + 1 then
          S := IntToStr(FDxRows[aRow - 1].NW)
        else
          S := IntToStr(FDxRows[aRow - 1].NC);
      end;
    end;
    FillRect(aRect);
    if Center then
      TextRect(aRect, aRect.Left + ((aRect.Right - aRect.Left) - TextWidth(S)) div 2,
        aRect.Top + ((aRect.Bottom - aRect.Top) - TextHeight('Wg')) div 2, S)
    else
      TextRect(aRect, aRect.Left + Sc(10),
        aRect.Top + ((aRect.Bottom - aRect.Top) - TextHeight('Wg')) div 2, S);
  end;
end;

{ the country column takes the remaining width }
procedure TMainForm.DxResize(Sender: TObject);
var
  I, W: Integer;
begin
  if (DxGrid = nil) or (DxScroll = nil) or (DxWrap = nil) then Exit;
  W := DxWrap.ClientWidth - DxScroll.Width - DxScroll.BorderSpacing.Left;
  for I := 1 to DxGrid.ColCount - 1 do Dec(W, DxGrid.ColWidths[I]);
  if W < Sc(160) then W := Sc(160);
  DxGrid.ColWidths[0] := W;
  DxUpdateScroll;
end;

procedure TMainForm.DxUpdateScroll;
var
  P: Integer;
begin
  if (DxGrid = nil) or (DxScroll = nil) or (DxWrap = nil) then Exit;
  P := DxWrap.ClientHeight div DxGrid.DefaultRowHeight - 1;
  if P < 1 then P := 1;
  DxScroll.Total := DxGrid.RowCount - 1;
  DxScroll.Page := P;
  DxScroll.Position := DxGrid.TopRow - 1;
end;

procedure TMainForm.DxScrollChange(Sender: TObject);
begin
  if DxGrid.TopRow <> DxScroll.Position + 1 then
    DxGrid.TopRow := DxScroll.Position + 1;
end;

procedure TMainForm.DxTopChanged(Sender: TObject);
begin
  if DxScroll.Position <> DxGrid.TopRow - 1 then
    DxScroll.Position := DxGrid.TopRow - 1;
end;

procedure TMainForm.PeriodChange(Sender: TObject);
begin
  FStatsDirty := True;
  FDxDirty := True;
  StatBox.Invalidate;
end;

procedure TMainForm.StatPaint(Sender: TObject);
var
  C: TCanvas;
  W, H, Gap, TileH, TileW, I, Y1, Y2, RowH: Integer;
  R: TRect;
  S, Sub: string;
  HourL: TStringList;

  procedure SetF(ASize: Integer; AColor: TColor; ABold: Boolean);
  begin
    C.Font.Name := Font.Name;
    C.Font.Size := Sc(ASize);
    C.Font.Color := AColor;
    if ABold then C.Font.Style := [fsBold] else C.Font.Style := [];
  end;

  procedure Txt(AX, AY: Integer; const AText: string);
  begin
    C.Brush.Style := bsClear;
    C.TextOut(AX, AY, AText);
    C.Brush.Style := bsSolid;
  end;

  { cuts the text so that it fits into AW pixels }
  function FitText(const AText: string; AW: Integer): string;
  begin
    Result := AText;
    if C.TextWidth(Result) <= AW then Exit;
    while (Length(Result) > 1) and (C.TextWidth(Result + '...') > AW) do
      Delete(Result, Length(Result), 1);
    Result := Result + '...';
  end;

  { rounded card with a title; returns the inner area }
  function DrawCard(const AR: TRect; const ATitle: string): TRect;
  begin
    C.Brush.Style := bsSolid;
    C.Brush.Color := Theme.Card;
    C.Pen.Color := Theme.Border;
    C.RoundRect(AR.Left, AR.Top, AR.Right, AR.Bottom, Sc(20), Sc(20));
    Result := Rect(AR.Left + Sc(16), AR.Top + Sc(12), AR.Right - Sc(16), AR.Bottom - Sc(12));
    if ATitle <> '' then
    begin
      SetF(10, Theme.Text, True);
      Txt(Result.Left, Result.Top, ATitle);
      Result.Top := Result.Top + Sc(30);
    end;
  end;

  procedure DrawTile(const AR: TRect; const ACaption, AValue, ASub: string);
  var
    In_: TRect;
  begin
    In_ := DrawCard(AR, '');
    SetF(8, Theme.Dim, False);
    Txt(In_.Left, In_.Top, FitText(ACaption, In_.Right - In_.Left));
    SetF(17, Theme.Text, True);
    Txt(In_.Left, In_.Top + Sc(16), AValue);
    if ASub <> '' then
    begin
      SetF(8, Theme.Dim, False);
      Txt(In_.Left, In_.Bottom - Sc(14), FitText(ASub, In_.Right - In_.Left));
    end;
  end;

  { vertical columns; labels are thinned out when they do not fit }
  procedure DrawCols(const AR: TRect; L: TStringList);
  var
    N, J, MaxV, ColW, BarW, BH, X, X0, LabH, Every, Cnt: Integer;
    T: string;
  begin
    N := L.Count;
    if N = 0 then
    begin
      SetF(9, Theme.Dim, False);
      Txt(AR.Left, AR.Top, Tr('No data'));
      Exit;
    end;
    MaxV := 1;
    for J := 0 to N - 1 do
      if CountOf(L, J) > MaxV then MaxV := CountOf(L, J);
    ColW := (AR.Right - AR.Left) div N;
    if ColW > Sc(70) then ColW := Sc(70);
    if ColW < 2 then ColW := 2;
    { few columns: keep them in the middle instead of at the left edge }
    X0 := AR.Left + ((AR.Right - AR.Left) - N * ColW) div 2;
    BarW := ColW * 65 div 100;
    if BarW < 2 then BarW := 2;
    SetF(8, Theme.Dim, False);
    LabH := C.TextHeight('0') + Sc(4);
    Every := 1;
    while (Every < N) and (C.TextWidth(L[0] + '  ') > ColW * Every) do Inc(Every);
    for J := 0 to N - 1 do
    begin
      Cnt := CountOf(L, J);
      X := X0 + J * ColW;
      BH := Round((AR.Bottom - AR.Top - 2 * LabH) * Cnt / MaxV);
      if (Cnt > 0) and (BH < 2) then BH := 2;
      if BH > 0 then
      begin
        C.Brush.Color := Theme.Accent;
        C.Pen.Color := Theme.Accent;
        if BarW >= Sc(8) then
          C.RoundRect(X + (ColW - BarW) div 2, AR.Bottom - LabH - BH,
            X + (ColW - BarW) div 2 + BarW, AR.Bottom - LabH, Sc(5), Sc(5))
        else
          C.Rectangle(X + (ColW - BarW) div 2, AR.Bottom - LabH - BH,
            X + (ColW - BarW) div 2 + BarW, AR.Bottom - LabH);
      end;
      SetF(8, Theme.Dim, False);
      T := IntToStr(Cnt);
      { a number only when it does not touch its neighbours }
      if (Cnt > 0) and (C.TextWidth(T) + Sc(6) <= ColW) then
        Txt(X + (ColW - C.TextWidth(T)) div 2, AR.Bottom - LabH - BH - LabH + Sc(2), T);
      if J mod Every = 0 then
      begin
        SetF(8, Theme.Text, False);
        T := L[J];
        Txt(X + (ColW - C.TextWidth(T)) div 2, AR.Bottom - LabH + Sc(3), T);
      end;
    end;
  end;

  { horizontal bars: name, bar, count }
  procedure DrawHBars(const AR: TRect; L: TStringList);
  var
    J, N, MaxV, NameW, BarMax, Y, BW, Cnt: Integer;
  begin
    if L.Count = 0 then
    begin
      SetF(9, Theme.Dim, False);
      Txt(AR.Left, AR.Top, Tr('No data'));
      Exit;
    end;
    N := (AR.Bottom - AR.Top) div RowH;
    if N > L.Count then N := L.Count;
    MaxV := 1;
    for J := 0 to L.Count - 1 do
      if CountOf(L, J) > MaxV then MaxV := CountOf(L, J);
    NameW := (AR.Right - AR.Left) * 42 div 100;
    if NameW > Sc(190) then NameW := Sc(190);
    BarMax := AR.Right - AR.Left - NameW - Sc(48);
    if BarMax < Sc(10) then BarMax := Sc(10);
    for J := 0 to N - 1 do
    begin
      Cnt := CountOf(L, J);
      Y := AR.Top + J * RowH;
      SetF(9, Theme.Text, False);
      Txt(AR.Left, Y + Sc(2), FitText(L[J], NameW - Sc(8)));
      BW := Round(BarMax * Cnt / MaxV);
      if BW < Sc(3) then BW := Sc(3);
      C.Brush.Color := Theme.Accent;
      C.Pen.Color := Theme.Accent;
      C.RoundRect(AR.Left + NameW, Y + Sc(4), AR.Left + NameW + BW, Y + RowH - Sc(5), Sc(5), Sc(5));
      SetF(8, Theme.Dim, False);
      Txt(AR.Left + NameW + BW + Sc(6), Y + Sc(3), IntToStr(Cnt));
    end;
  end;

begin
  C := StatBox.Canvas;
  if FStatsDirty then
  begin
    FStats.Compute(FQsos, chPeriod.ItemIndex, LocalTimeToUniversal(Now));
    FStatsDirty := False;
  end;
  W := StatBox.Width;
  H := StatBox.Height;
  Gap := Sc(12);
  RowH := Sc(24);

  if not FLogLoaded then
  begin
    R := DrawCard(Rect(0, 0, W, Sc(80)), '');
    SetF(10, Theme.Warn, False);
    Txt(R.Left, R.Top + Sc(14), Tr('Load the log on the Log tab'));
    Exit;
  end;

  { row 1: six number tiles }
  TileH := Sc(86);
  TileW := (W - 5 * Gap) div 6;
  for I := 0 to 5 do
  begin
    R := Rect(I * (TileW + Gap), 0, I * (TileW + Gap) + TileW, TileH);
    Sub := '';
    case I of
      0:
        begin
          S := IntToStr(FStats.Total);
          if FStats.FirstDate <> '' then Sub := FmtDate(FStats.FirstDate) + ' - ' + FmtDate(FStats.LastDate);
          DrawTile(R, Tr('QSOs'), S, Sub);
        end;
      1: DrawTile(R, Tr('Unique callsigns'), IntToStr(FStats.Calls), '');
      2: DrawTile(R, Tr('DXCC entities'), IntToStr(FStats.Dxccs), '');
      3: DrawTile(R, Tr('Locator squares (4 chars)'), IntToStr(FStats.Grids), '');
      4: DrawTile(R, Tr('Days on the air'), IntToStr(FStats.Days), '');
      5:
        begin
          if FStats.BestDay > 0 then Sub := FmtDate(FStats.BestDate);
          DrawTile(R, Tr('Best day'), IntToStr(FStats.BestDay), Sub);
        end;
    end;
  end;

  { row 2: activity + bands;  row 3: countries, modes, hours }
  Y1 := TileH + Gap;
  Y2 := Y1 + (H - Y1 - Gap) div 2 + Gap div 2;
  if FStats.ActTitle <> '' then
  begin
    R := DrawCard(Rect(0, Y1, W * 58 div 100, Y2 - Gap div 2), Tr(FStats.ActTitle));
    DrawCols(R, FStats.Act);
    R := DrawCard(Rect(W * 58 div 100 + Gap, Y1, W, Y2 - Gap div 2), Tr('By band'));
    DrawCols(R, FStats.Bands);
  end
  else
  begin
    R := DrawCard(Rect(0, Y1, W, Y2 - Gap div 2), Tr('By band'));
    DrawCols(R, FStats.Bands);
  end;

  R := DrawCard(Rect(0, Y2 + Gap div 2, W * 40 div 100, H), Tr('Top countries'));
  DrawHBars(R, FStats.Countries);
  R := DrawCard(Rect(W * 40 div 100 + Gap, Y2 + Gap div 2, W * 66 div 100, H), Tr('By mode'));
  DrawHBars(R, FStats.Modes);
  R := DrawCard(Rect(W * 66 div 100 + Gap, Y2 + Gap div 2, W, H), Tr('By hour (UTC)'));
  HourL := TStringList.Create;
  try
    for I := 0 to 23 do
      HourL.AddObject(Format('%.2d', [I]), TObject(PtrInt(FStats.Hours[I])));
    DrawCols(R, HourL);
  finally
    HourL.Free;
  end;
end;
