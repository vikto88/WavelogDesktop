{ Wavelog Desktop - main window, part of uMain.pas (included there):
  the QSOs of this session under the form. }

{ ---------- recent QSOs under the form ---------- }

{ the information strip follows the card width (normal window) }
procedure TMainForm.EntryResize(Sender: TObject);
begin
  if (Pills = nil) or Cfg.Compact then Exit;
  Pills.Width := Max(Sc(400), FEntryCard.ClientWidth - 2 * Sc(20));
  PlaceGrey;
end;

{ the grey line map takes the free place right of the fields - only when the
  window is wide enough (maximized); 2:1 like the world map }
{ your callsign: the station of the local logbook, or the Wavelog station profile }
function TMainForm.MyCallsign: string;
var
  I: Integer;
begin
  Result := '';
  if Cfg.Offline then
  begin
    for I := 0 to High(FLocalSt) do
      if FLocalSt[I].Id = DbCurrentStation then Result := FLocalSt[I].Callsign;
  end
  else
  begin
    I := FStationIds.IndexOf(Cfg.StationId);
    if (I >= 0) and (I < StationCalls.Count) then Result := StationCalls[I];
  end;
  Result := UpperCase(Trim(Result));
end;

{ the callsign's page on QRZ.com, HamQTH, eQSL or Club Log (his log, searched for you) }
procedure TMainForm.ProfileClick(Sender: TObject);
var
  C, Base, Mine: string;
  P: TStringList;
  I: Integer;
begin
  C := UpperCase(Trim(fCall.Value));
  if Length(C) < 3 then
  begin
    SetStatus(lblStatus, Tr('Enter a callsign'), False);
    if fCall.Edit.CanFocus then fCall.Edit.SetFocus;
    Exit;
  end;
  { UA/UK8APK, UK8APK/P -> UK8APK: the longest part is the callsign itself }
  Base := C;
  P := TStringList.Create;
  try
    P.Delimiter := '/';
    P.StrictDelimiter := True;
    P.DelimitedText := C;
    Base := '';
    for I := 0 to P.Count - 1 do
      if Length(P[I]) > Length(Base) then Base := P[I];
  finally
    P.Free;
  end;
  case (Sender as TWButton).Tag of
    0: OpenURL('https://www.qrz.com/db/' + Base);
    1: OpenURL('https://www.hamqth.com/' + Base);
    2: OpenURL('https://www.eqsl.cc/Member.cfm?' + Base);
    3:
      begin
        Mine := MyCallsign;
        if Mine <> '' then
          OpenURL('https://clublog.org/logsearch.php?log=' + C + '&call=' + Mine)
        else
          OpenURL('https://clublog.org/logsearch.php?log=' + C);
      end;
  end;
end;

procedure TMainForm.PlaceGrey;
var
  XL, T, B, AW, AH, W, H: Integer;
begin
  if (Grey = nil) or (Pills = nil) or (FEntryCard = nil) then Exit;
  XL := Sc(1040);  { right of the profile buttons }
  T := Sc(22);
  if Pills.Visible then B := Pills.Top - Sc(14) else B := btnSave.Top - Sc(14);
  AW := FEntryCard.ClientWidth - Sc(20) - XL;
  AH := B - T;
  if Cfg.Compact or not Cfg.ShowGrey or (AW < Sc(380)) or (AH < Sc(160)) then
  begin
    Grey.Visible := False;
    Exit;
  end;
  W := Min(AW, 2 * AH);
  H := W div 2;
  Grey.SetBounds(XL + (AW - W) div 2, T + (AH - H) div 2, W, H);
  if not Grey.Visible then
  begin
    Grey.Visible := True;
    FGreyMin := -1;  { title and night at the next second }
    { the satellite picture under it, if that layer is switched on }
    if Cfg.MapRelief and (Relief = nil) and not ReliefBusy then
      ReliefStartLoading(MapDataDir, @ReliefLoaded, @GeoProgress);
  end;
end;

{ rows of FQsos with this callsign, newest first (from the index; if the index is
  out of date - the slow way) }
function TMainForm.CallRows(const ACall: string): TIdxArray;
var
  I, K, N, R: Integer;
  Ok: Boolean;
begin
  Result := nil;
  N := 0;
  Ok := (FCallIdx <> nil) and (FCallIdx.Count = Length(FQsos));
  if Ok and FCallIdx.Find(ACall, I) then
  begin
    { Find gives one of the equal entries: go to the first of them }
    while (I > 0) and (FCallIdx[I - 1] = ACall) do Dec(I);
    while (I < FCallIdx.Count) and (FCallIdx[I] = ACall) do
    begin
      R := Integer(PtrInt(FCallIdx.Objects[I]));
      if (R > High(FQsos)) or (FQsos[R].Call <> ACall) then
      begin
        Ok := False;
        Break;
      end;
      SetLength(Result, N + 1);
      Result[N] := R;
      Inc(N);
      Inc(I);
    end;
    if Ok then
    begin
      { rows ascending = newest first (FQsos is sorted that way) }
      for I := 1 to High(Result) do
      begin
        R := Result[I];
        K := I - 1;
        while (K >= 0) and (Result[K] > R) do
        begin
          Result[K + 1] := Result[K];
          Dec(K);
        end;
        Result[K + 1] := R;
      end;
      Exit;
    end;
  end
  else if Ok then
    Exit;  { the index is right: no such callsign }
  { fallback }
  SetLength(Result, 0);
  N := 0;
  for I := 0 to High(FQsos) do
    if FQsos[I].Call = ACall then
    begin
      SetLength(Result, N + 1);
      Result[N] := I;
      Inc(N);
    end;
end;

{ a download of only the new QSOs: add them to what we have (QSOs logged from
  here are there already) and keep the newest-first order }
procedure TMainForm.MergeFetched(const ANew: TQsoArray; const AMsg: string);
var
  All, Sorted: TQsoArray;
  I, K, N: Integer;
  Have, Quiet: Boolean;
begin
  if Length(ANew) = 0 then
  begin
    FLastSync := Now;
    FootBox.Invalidate;
    Exit;
  end;
  All := Copy(FQsos, 0, Length(FQsos));
  N := Length(All);
  for I := 0 to High(ANew) do
  begin
    Have := False;
    for K := 0 to High(FQsos) do
      if SameQso(FQsos[K], ANew[I]) then
      begin
        All[K] := ANew[I];  { the server's copy is the right one }
        Have := True;
        Break;
      end;
    if not Have then
    begin
      SetLength(All, N + 1);
      All[N] := ANew[I];
      Inc(N);
    end;
  end;
  SortNewestFirst(All, Sorted);
  Quiet := FQuietRefresh;
  FQuietRefresh := True;  { keep the scroll position of the log table }
  ApplyLog(Sorted, Format('%d QSO', [Length(Sorted)]));
  FQuietRefresh := Quiet;
end;
