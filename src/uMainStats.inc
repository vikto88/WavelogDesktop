{ Wavelog Desktop - main window, part of uMain.pas (included there):
  statistics, the award tables (DXCC, CQ, ITU, WPX, VUCC). }

{ ---------- awards: the key of a QSO in the table ---------- }

function TMainForm.AwardKey(const Q: TQso; out AName: string): string;
var
  Z: Integer;
  CI: TCtyInfo;
begin
  Result := '';
  AName := '';
  case FAward of
    0:
      begin
        if (Q.Dxcc <> '') and (Q.Dxcc <> '0') then Result := Q.Dxcc
        else Result := UpperCase(Trim(Q.Country));
        AName := Q.Country;
        if AName = '' then AName := 'DXCC ' + Q.Dxcc;
      end;
    1:
      begin
        Z := StrToIntDef(Q.Cqz, 0);
        { the local logbook may lack it: the country file knows the CQ zone }
        if (Z = 0) and (Cty <> nil) and Cty.LookupEx(Q.Call, Q.QDate, CI) then Z := CI.Cqz;
        if (Z >= 1) and (Z <= 40) then Result := Format('%.2d', [Z]);
        AName := Result;
      end;
    2:
      begin
        Z := StrToIntDef(Q.Ituz, 0);
        if (Z >= 1) and (Z <= 90) then Result := Format('%.2d', [Z]);
        AName := Result;
      end;
    3:
      begin
        Result := WpxPrefix(Q.Call);
        AName := Result;
      end;
    4:
      begin
        Result := UpperCase(Copy(Trim(Q.Locator), 1, 4));
        if not IsGrid4(Result) then Result := '';
        AName := Result;
      end;
  end;
end;

{ ---------- statistics + map ---------- }

procedure TMainForm.BuildStats;
var
  Bar: TPanel;
begin
  { statistics: period chips on top, everything else is painted }
  Bar := MakePanel(Pages[3], 0);
  Bar.Align := alTop;
  Bar.Height := 64;
  chView := MakeChips(Bar, Tr('View'), Tr('Overview') + ',DXCC,CQ,ITU,WPX,VUCC', 20, 6, 440);
  chView.ItemIndex := 0;
  chView.OnChange := @ViewChange;
  chPeriod := MakeChips(Bar, Tr('Period'), Tr('All time') + ',' + Tr('12 months') + ',' +
    Tr('30 days') + ',' + Tr('7 days') + ',' + Tr('Today'), 480, 6, 600);
  chPeriod.ItemIndex := 0;
  chPeriod.OnChange := @PeriodChange;

  StatBox := TPaintBox.Create(Self);
  StatBox.Parent := Pages[3];
  StatBox.Align := alClient;
  StatBox.BorderSpacing.Left := 20;
  StatBox.BorderSpacing.Right := 20;
  StatBox.BorderSpacing.Bottom := 20;
  StatBox.OnPaint := @StatPaint;

  { DXCC: countries x bands, W - worked, C - confirmed }
  DxPanel := MakePanel(Pages[3], 0);
  DxPanel.Align := alClient;
  DxPanel.BorderSpacing.Left := 20;
  DxPanel.BorderSpacing.Right := 20;
  DxPanel.BorderSpacing.Bottom := 20;
  DxPanel.Visible := False;

  Bar := MakePanel(DxPanel, 0);
  Bar.Align := alTop;
  Bar.Height := 46;
  cbDxUnconf := TWCheck.Create(Self);
  cbDxUnconf.Parent := Bar;
  cbDxUnconf.Align := alRight;
  cbDxUnconf.Width := 280;
  cbDxUnconf.Title := Tr('Only unconfirmed');
  cbDxUnconf.OnChange := @DxFilter;
  fDxSearch := TWField.Create(Self);
  fDxSearch.Parent := Bar;
  fDxSearch.SetBounds(0, 2, 240, 34);
  fDxSearch.Edit.TextHint := Tr('Search country');
  fDxSearch.OnChange := @DxFilter;
  lblDxInfo := MakeLabel(Bar, '', 1);
  lblDxInfo.AutoSize := False;
  lblDxInfo.SetBounds(256, 2, 560, 34);
  lblDxInfo.Layout := tlCenter;

  DxWrap := MakePanel(DxPanel, 0);
  DxWrap.Align := alClient;
  DxWrap.OnResize := @DxResize;
  DxScroll := TWScroll.Create(Self);
  DxScroll.Parent := DxWrap;
  DxScroll.Align := alRight;
  DxScroll.Width := 12;
  DxScroll.BorderSpacing.Left := 8;
  DxScroll.OnChange := @DxScrollChange;
  DxGrid := TDrawGrid.Create(Self);
  DxGrid.Parent := DxWrap;
  DxGrid.Align := alClient;
  DxGrid.BorderStyle := bsNone;
  DxGrid.FixedCols := 0;
  DxGrid.FixedRows := 1;
  DxGrid.ColCount := 3;
  DxGrid.RowCount := 1;
  DxGrid.DefaultRowHeight := 30;
  DxGrid.GridLineWidth := 0;
  DxGrid.Options := [goRowSelect, goThumbTracking];
  DxGrid.ScrollBars := ssNone;
  DxGrid.DefaultDrawing := False;
  DxGrid.OnDrawCell := @DxDrawCell;
  DxGrid.OnTopLeftChanged := @DxTopChanged;

  BuildMap;
end;
