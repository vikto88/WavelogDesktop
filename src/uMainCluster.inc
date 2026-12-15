{ Wavelog Desktop - main window, part of uMain.pas (included there):
  the DX cluster tab. }

{ ---------- DX cluster ---------- }

procedure TMainForm.BuildCluster;
var
  Bar, Wrap: TPanel;
begin
  Bar := MakePanel(Pages[5], 0);
  Bar.Align := alTop;
  Bar.Height := 84;
  btnCluster := MakeButton(Bar, Tr('Connect'), 20, 26, 150, 34, True, @ClusterClick);
  chSpotBand := MakeChips(Bar, Tr('Band'), Tr('All'), 186, 6, 130);
  chSpotBand.DropDown := True;
  chSpotBand.OnChange := @SpotFilter;
  cbSpotNew := TWCheck.Create(Self);
  cbSpotNew.Parent := Bar;
  cbSpotNew.SetBounds(332, 28, 300, 30);
  cbSpotNew.Title := Tr('Only new countries and bands');
  cbSpotNew.OnChange := @SpotFilter;
  lblSpotInfo := MakeLabel(Bar, '', 1);
  lblSpotInfo.AutoSize := False;
  lblSpotInfo.SetBounds(640, 8, 460, 70);  { up to three lines in a narrow window }
  lblSpotInfo.WordWrap := True;
  lblSpotInfo.Layout := tlCenter;
  Bar.OnResize := @SpotBarResize;  { the text takes the rest of the width }

  Wrap := MakePanel(Pages[5], 0);
  Wrap.Align := alClient;
  Wrap.BorderSpacing.Left := 20;
  Wrap.BorderSpacing.Right := 20;
  Wrap.BorderSpacing.Bottom := 20;
  SpotGrid := TDrawGrid.Create(Self);
  SpotGrid.Parent := Wrap;
  SpotGrid.Align := alClient;
  SpotGrid.BorderStyle := bsNone;
  SpotGrid.FixedCols := 0;
  SpotGrid.FixedRows := 1;
  SpotGrid.ColCount := 8;
  SpotGrid.RowCount := 1;
  SpotGrid.DefaultRowHeight := 30;
  SpotGrid.GridLineWidth := 0;
  SpotGrid.Options := [goRowSelect, goThumbTracking];
  SpotGrid.ScrollBars := ssAutoVertical;
  SpotGrid.DefaultDrawing := False;
  SpotGrid.ColWidths[0] := Sc(64);
  SpotGrid.ColWidths[1] := Sc(96);
  SpotGrid.ColWidths[2] := Sc(120);
  SpotGrid.ColWidths[3] := Sc(240);
  SpotGrid.ColWidths[4] := Sc(86);
  SpotGrid.ColWidths[5] := Sc(72);
  SpotGrid.ColWidths[6] := Sc(260);
  SpotGrid.ColWidths[7] := Sc(110);
  SpotGrid.OnDrawCell := @SpotDrawCell;
  SpotGrid.OnDblClick := @SpotDblClick;
  SpotGrid.OnResize := @SpotResize;
end;

procedure TMainForm.StartCluster;
var
  C: string;
begin
  C := Trim(Cfg.ClusterCall);
  if C = '' then C := MyCallsign;
  if Cfg.ClusterOn and (C <> '') then
  begin
    { the country of a spot comes from the country file }
    if (Cty = nil) and not CtyBusy then CtyStartLoading(MapDataDir, @CtyLoaded);
    ClusterStart(Cfg.ClusterHost, Cfg.ClusterPort, C, Cfg.ClusterCmd);
  end
  else
    ClusterStop;
  ClusterState(nil);
end;

procedure TMainForm.ClusterClick(Sender: TObject);
begin
  if ClusterRunning then
  begin
    Cfg.ClusterOn := False;
    ClusterStop;
    ClusterState(nil);
  end
  else
  begin
    Cfg.ClusterOn := True;
    StartCluster;
  end;
  SaveSettings;
end;

procedure TMainForm.ClusterState(Sender: TObject);
var
  C: string;
begin
  if btnCluster = nil then Exit;
  if ClusterRunning then btnCluster.Title := Tr('Disconnect')
  else btnCluster.Title := Tr('Connect');
  btnCluster.Primary := not ClusterRunning;
  C := Trim(Cfg.ClusterCall);
  if C = '' then C := MyCallsign;
  if not ClusterRunning then
  begin
    if C = '' then
      lblSpotInfo.Caption := Tr('The cluster needs your callsign: Settings - DX cluster')
    else
      lblSpotInfo.Caption := Format(Tr('DX cluster %s:%d - not connected'),
        [Cfg.ClusterHost, Cfg.ClusterPort]);
  end
  else if ClusterOnline then
    lblSpotInfo.Caption := Format(Tr('%s as %s, double click - into the form'),
      [Cfg.ClusterHost, C]) + LineEnding +
      Tr('red - new country, orange - new band, grey - worked')
  else
    lblSpotInfo.Caption := ClusterMsg;
  FootBox.Invalidate;
end;

{ the program's mode for a spot: from the comment, else from the band plan }
function GuessMode(AKHz: Double; const AComment: string): string;
const
  Ft8: array[0..10] of Double = (1840, 3573, 5357, 7074, 10136, 14074, 18100, 21074, 24915,
    28074, 50313);
  Ft4: array[0..7] of Double = (7047.5, 10140, 14080, 18104, 21140, 24919, 28180, 50318);
var
  C: string;
  I: Integer;
begin
  C := ' ' + UpperCase(AComment) + ' ';
  if Pos('FT8', C) > 0 then Exit('FT8');
  if Pos('FT4', C) > 0 then Exit('FT4');
  if Pos(' CW', C) > 0 then Exit('CW');
  if Pos('RTTY', C) > 0 then Exit('RTTY');
  if (Pos('SSB', C) > 0) or (Pos('USB', C) > 0) or (Pos('LSB', C) > 0) then Exit('SSB');
  if Pos(' FM', C) > 0 then Exit('FM');
  for I := Low(Ft8) to High(Ft8) do
    if Abs(AKHz - Ft8[I]) <= 3 then Exit('FT8');
  for I := Low(Ft4) to High(Ft4) do
    if Abs(AKHz - Ft4[I]) <= 3 then Exit('FT4');
  { the lower part of the HF bands is CW }
  if (AKHz < 30000) and ((Round(AKHz) mod 1000 < 70) or ((AKHz >= 1800) and (AKHz < 1840)) or
    ((AKHz >= 3500) and (AKHz < 3570)) or ((AKHz >= 7000) and (AKHz < 7040)) or
    ((AKHz >= 10100) and (AKHz < 10130))) then
    Exit('CW');
  Result := 'SSB';
  if AKHz >= 144000 then
  begin
    if Round(AKHz) mod 1000 >= 500 then Result := 'FM';
  end;
end;

{ worked / new band / new country, from the log (new spots and after a refresh) }
procedure SpotKind(var R: TSpotRow; ADxcc, ADxccBand, ACallIdx: TStringList);
var
  K, X: Integer;
begin
  R.Kind := 0;
  if R.Adif > 0 then
  begin
    K := 0;
    if ADxcc.IndexOf(IntToStr(R.Adif)) < 0 then K := 3
    else if (R.Band <> '') and (ADxccBand.IndexOf(IntToStr(R.Adif) + '|' + R.Band) < 0) then K := 2;
    R.Kind := K;
  end;
  if (R.Kind = 0) and ACallIdx.Find(R.S.Call, X) then R.Kind := 1;
end;

procedure TMainForm.ClusterSpots(const ASpots: TSpotArray);
var
  I, K, N: Integer;
  R: TSpotRow;
  CI: TCtyInfo;
  Old: TSpotRows;
begin
  for I := 0 to High(ASpots) do
  begin
    R.S := ASpots[I];
    R.Band := LowerCase(BandFromFreq(R.S.FreqKHz / 1000));
    R.Mode := GuessMode(R.S.FreqKHz, R.S.Comment);
    R.Country := '';
    R.Adif := 0;
    R.HasPos := False;
    R.Lat := 0;
    R.Lon := 0;
    if (Cty <> nil) and Cty.LookupEx(R.S.Call, '', CI) then
    begin
      R.Country := CI.Name;
      R.Adif := CI.Adif;
      R.HasPos := CI.HasPos;
      R.Lat := CI.Lat;
      R.Lon := CI.Lon;
    end;
    SpotKind(R, FSeenDxcc, FSeenDxccBand, FCallIdx);
    { the same station on the same band again: the old line goes }
    Old := FSpots;
    N := 0;
    SetLength(FSpots, Length(Old) + 1);
    FSpots[0] := R;
    N := 1;
    for K := 0 to High(Old) do
    begin
      if SameText(Old[K].S.Call, R.S.Call) and (Old[K].Band = R.Band) then Continue;
      if N >= 500 then Break;
      FSpots[N] := Old[K];
      Inc(N);
    end;
    SetLength(FSpots, N);
  end;
  SpotFilter(nil);
  SpotsToGrey;
  FootBox.Invalidate;
end;

{ after the log changed (new QSO, refresh): the colours of the spots }
procedure TMainForm.SpotRecheck;
var
  I: Integer;
begin
  if Length(FSpots) = 0 then Exit;
  for I := 0 to High(FSpots) do
    SpotKind(FSpots[I], FSeenDxcc, FSeenDxccBand, FCallIdx);
  SpotFilter(nil);
  SpotsToGrey;
end;

procedure TMainForm.SpotFilter(Sender: TObject);
var
  I, N: Integer;
  B: string;
  L: TStringList;
begin
  if SpotGrid = nil then Exit;
  { the band list: the bands that are in the spots }
  L := TStringList.Create;
  try
    L.Add(Tr('All'));
    for I := 0 to High(Bands) do
      if Bands[I].Enabled then L.Add(Bands[I].Name);
    if chSpotBand.Items.Text <> L.Text then
    begin
      B := '';
      if chSpotBand.ItemIndex > 0 then B := chSpotBand.Items[chSpotBand.ItemIndex];
      chSpotBand.Items.Assign(L);
      N := chSpotBand.Items.IndexOf(B);
      if N < 0 then N := 0;
      chSpotBand.SelectSilent(-1);
      chSpotBand.SelectSilent(N);
      chSpotBand.Invalidate;
    end;
  finally
    L.Free;
  end;
  B := '';
  if chSpotBand.ItemIndex > 0 then B := LowerCase(chSpotBand.Items[chSpotBand.ItemIndex]);
  SetLength(FSpotView, Length(FSpots));
  N := 0;
  for I := 0 to High(FSpots) do
  begin
    if (B <> '') and (FSpots[I].Band <> B) then Continue;
    if cbSpotNew.Checked and (FSpots[I].Kind < 2) then Continue;
    FSpotView[N] := I;
    Inc(N);
  end;
  SetLength(FSpotView, N);
  SpotGrid.RowCount := N + 1;
  SpotGrid.Invalidate;
end;

procedure TMainForm.SpotDrawCell(Sender: TObject; aCol, aRow: Integer; aRect: TRect;
  aState: TGridDrawState);
var
  S: string;
  R: TSpotRow;
begin
  S := '';
  with SpotGrid.Canvas do
  begin
    Brush.Style := bsSolid;
    Font.Style := [];
    Font.Color := Theme.Text;
    if aRow = 0 then
    begin
      Brush.Color := Theme.Card;
      Font.Color := Theme.Dim;
      Font.Style := [fsBold];
      case aCol of
        0: S := 'UTC';
        1: S := Tr('kHz');
        2: S := 'DX';
        3: S := Tr('Country');
        4: S := Tr('Band');
        5: S := Tr('Mode');
        6: S := Tr('Comment');
        7: S := Tr('Spotter');
      end;
    end
    else
    begin
      if Odd(aRow) then Brush.Color := Theme.Field else Brush.Color := Theme.RowAlt;
      if gdSelected in aState then Brush.Color := Theme.Hover;
      if (aRow - 1 <= High(FSpotView)) and (FSpotView[aRow - 1] <= High(FSpots)) then
      begin
        R := FSpots[FSpotView[aRow - 1]];
        case aCol of
          0: S := R.S.Utc;
          1: S := FormatFloat('0.0', R.S.FreqKHz, FFS);
          2: S := R.S.Call;
          3: S := R.Country;
          4: S := R.Band;
          5: S := R.Mode;
          6: S := R.S.Comment;
          7: S := R.S.Spotter;
        end;
        if aCol in [2, 3] then
        begin
          Font.Style := [fsBold];
          case R.Kind of
            3: Font.Color := Theme.Bad;
            2: Font.Color := Theme.Warn;
            1: Font.Color := Theme.Dim;
          end;
        end
        else if R.Kind = 1 then
          Font.Color := Theme.Dim;
      end;
    end;
    FillRect(aRect);
    TextRect(aRect, aRect.Left + Sc(8),
      aRect.Top + ((aRect.Bottom - aRect.Top) - TextHeight('Wg')) div 2, S);
  end;
end;

{ double click: the spot goes into the form (and the rig, with CAT) }
procedure TMainForm.SpotDblClick(Sender: TObject);
var
  X: Integer;
  R: TSpotRow;
begin
  X := SpotGrid.Row - 1;
  if (X < 0) or (X > High(FSpotView)) then Exit;
  R := FSpots[FSpotView[X]];
  ShowPage(0);
  HideSugg;
  FSuggSetting := True;
  try
    fCall.Value := R.S.Call;
  finally
    FSuggSetting := False;
  end;
  FLastPreset := '';
  fFreq.Value := HzToMHzText(Round(R.S.FreqKHz * 1000));
  TuneRig;
  X := chMode.Items.IndexOf(R.Mode);
  if (X >= 0) and (X <> chMode.ItemIndex) then chMode.ItemIndex := X;
  if fCall.Edit.CanFocus then fCall.Edit.SetFocus;
  fCall.Edit.SelStart := Length(fCall.Value);
end;

procedure TMainForm.SpotBarResize(Sender: TObject);
var
  W: Integer;
begin
  W := (Sender as TControl).ClientWidth - lblSpotInfo.Left - Sc(20);
  if W < Sc(200) then W := Sc(200);
  lblSpotInfo.Width := W;
end;

procedure TMainForm.SpotResize(Sender: TObject);
var
  I, W: Integer;
begin
  W := 0;
  for I := 0 to SpotGrid.ColCount - 1 do
    if I <> 6 then Inc(W, SpotGrid.ColWidths[I]);
  W := SpotGrid.ClientWidth - W - Sc(4);
  if W < Sc(160) then W := Sc(160);
  SpotGrid.ColWidths[6] := W;
end;

{ the newest spots (15 minutes) as dots on the grey line map }
procedure TMainForm.SpotsToGrey;
var
  I: Integer;
  C: TColor;
begin
  if Grey = nil then Exit;
  Grey.ClearSpots;
  for I := 0 to High(FSpots) do
  begin
    if Now - FSpots[I].S.At > 15 / MinsPerDay then Break;
    if not FSpots[I].HasPos then Continue;
    case FSpots[I].Kind of
      3: C := RGBToColor(220, 38, 38);
      2: C := RGBToColor(234, 140, 0);
    else
      C := RGBToColor(100, 116, 139);
    end;
    Grey.AddSpot(FSpots[I].Lat, FSpots[I].Lon, C);
  end;
end;
