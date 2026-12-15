{ Wavelog Desktop - main window, part of uMain.pas (included there):
  the transceiver (CAT), WSJT-X, satellite / propagation, contest. }

{ ---------- transceiver (CAT) and WSJT-X ---------- }

{ (re)start CAT and the WSJT-X listener with the settings }
procedure TMainForm.StartRig;
var
  P: TCatParams;
begin
  FCatHz := 0;
  FCatMode := '';
  FCatOnline := False;
  FRadioOff := False;
  FRadioDirty := True;
  if Cfg.CatKind > 0 then
  begin
    P.Kind := TCatKind(Cfg.CatKind);
    P.Host := Cfg.CatHost;
    P.Port := Cfg.CatPort;
    P.Rig := Cfg.CatRig;
    P.PollMs := Cfg.CatPollMs;
    P.CivPort := Cfg.CivPort;
    P.CivBaud := Cfg.CivBaud;
    P.CivAddr := Cfg.CivAddr;
    P.CivDtr := Cfg.CivDtr;
    P.CivRts := Cfg.CivRts;
    CatStart(P);
  end
  else
    CatStop;
  if Cfg.WsjtOn then
    WsjtStart(Cfg.WsjtAddr, Cfg.WsjtPort)
  else
    WsjtStop;
  UpdateFreqTitle;
  FootBox.Invalidate;
end;

{ "Frequency, MHz  [CAT]": where the frequency comes from }
procedure TMainForm.UpdateFreqTitle;
var
  S: string;
begin
  S := Tr('Frequency, MHz');
  if FCatOnline then
    S := S + '  [CAT]'
  else if WsjtFresh and Cfg.WsjtFollow and (FWsjtHz > 0) then
    S := S + '  [' + WsjtLastId + ']';
  if fFreq.Title <> S then fFreq.Title := S;
end;

function TMainForm.WsjtFresh: Boolean;
begin
  Result := Cfg.WsjtOn and (WsjtLastSeen > 0) and (Now - WsjtLastSeen < 30 / SecsPerDay);
end;

{ the frequency / mode set by the program (rig, WSJT-X): no echo to the rig }
procedure TMainForm.SetFormFreq(AHz: Int64);
begin
  if AHz <= 0 then Exit;
  FCatSetting := True;
  try
    FLastPreset := '';
    fFreq.Value := HzToMHzText(AHz);
  finally
    FCatSetting := False;
  end;
end;

procedure TMainForm.SetFormMode(const AMode: string);
var
  X: Integer;
begin
  X := chMode.Items.IndexOf(AMode);
  if (X < 0) or (X = chMode.ItemIndex) then Exit;
  FCatSetting := True;
  try
    chMode.ItemIndex := X;  { ModeChange: RST, hints }
  finally
    FCatSetting := False;
  end;
end;

{ the user chose a band / frequency: the rig goes there too }
procedure TMainForm.TuneRig;
var
  F: Double;
begin
  if FCatSetting or not Cfg.CatTune or not CatActive then Exit;
  F := ParseFreq;
  if F > 0 then CatSetFreq(Round(F * 1000000));
end;

procedure TMainForm.FreqLeave(Sender: TObject);
var
  F: Double;
begin
  if not Cfg.CatTune or not CatActive or not FCatOnline then Exit;
  F := ParseFreq;
  if (F > 0) and (Round(F * 1000000) <> FCatHz) then CatSetFreq(Round(F * 1000000));
end;

{ the rig changed (main thread) }
procedure TMainForm.CatChanged(Sender: TObject);
var
  S: TCatState;
  M, Cur: string;
begin
  S := CatState;
  FCatOnline := S.Online;
  if S.Online then
  begin
    if S.FreqHz <> FCatHz then
    begin
      FCatHz := S.FreqHz;
      { the operator is typing a frequency: it is sent to the rig when he leaves the field }
      if not fFreq.Edit.Focused then SetFormFreq(S.FreqHz);
      FRadioDirty := True;
    end;
    if S.Mode <> FCatMode then
    begin
      FCatMode := S.Mode;
      Cur := '';
      if (chMode.ItemIndex >= 0) and (chMode.ItemIndex < chMode.Items.Count) then
        Cur := chMode.Items[chMode.ItemIndex];
      M := CatModeToApp(S.Mode, Cur);
      if M <> '' then SetFormMode(M);
      FRadioDirty := True;
    end;
  end
  else
  begin
    FCatHz := 0;
    FCatMode := '';
  end;
  UpdateFreqTitle;
  FootBox.Invalidate;
end;

{ the rig state for Wavelog (its CAT box, the bandmap): on a change, at most every
  3 s, and every 2 minutes so Wavelog does not take the radio for gone }
procedure TMainForm.SendRadio;
var
  J: TNetJob;
  Hz: Int64;
  M, Cur: string;
begin
  if not Cfg.CatRadio or FRadioOff or FRadioBusy or Cfg.Offline or not ServerReady then Exit;
  Cur := '';
  if (chMode.ItemIndex >= 0) and (chMode.ItemIndex < chMode.Items.Count) then
    Cur := chMode.Items[chMode.ItemIndex];
  if FCatOnline then
  begin
    Hz := FCatHz;
    M := FCatMode;
    { "data" modes of the rig mean nothing to Wavelog: the program's mode }
    if (Pos('PKT', M) = 1) or (Pos('DATA', M) = 1) or (Pos('DIG', M) = 1) or (M = '') then
      M := Cur;
  end
  else if WsjtFresh and (FWsjtHz > 0) then
  begin
    Hz := FWsjtHz;
    M := FWsjtMode;
  end
  else
    Exit;
  Inc(FRadioSec);
  if not ((FRadioDirty and (FRadioSec >= 3)) or (FRadioSec >= 120)) then Exit;
  FRadioDirty := False;
  FRadioSec := 0;
  FRadioBusy := True;
  J := TNetJob.Create(nkRadio);
  J.Call := Cfg.CatRadioName;
  J.Hz := Hz;
  J.Mode := M;
  J.Q.Power := Trim(fPower.Value);
  J.OnDone := @OnRadio;
  NetPost(J);
end;

procedure TMainForm.OnRadio(AJob: TNetJob);
begin
  FRadioBusy := False;
  if AJob.Ok then Exit;
  { the key may not write radios (or the server does not know api/radio):
    no more tries until the settings are saved again }
  if (AJob.Status = 400) or (AJob.Status = 401) or (AJob.Status = 403) or (AJob.Status = 404) then
  begin
    FRadioOff := True;
    LogError('Wavelog radio: ' + AJob.Msg);
    SetStatus(lblStatus, Format(Tr('Wavelog does not take the rig frequency (%s) - turned off ' +
      'until the settings are saved'), [AJob.Msg]), False);
  end;
end;

{ a message of WSJT-X / JTDX / MSHV (main thread) }
procedure TMainForm.WsjtMessage(const AMsg: TWsjtMsg);
var
  Q: TQso;
  K: string;
begin
  case AMsg.Kind of
    -1:
      begin
        SetStatus(lblStatus, 'WSJT-X: ' + WsjtErr, False);
        FootBox.Invalidate;
      end;
    0, 6:
      begin
        UpdateFreqTitle;
        FootBox.Invalidate;
      end;
    1:
      begin
        if (AMsg.DialHz <> FWsjtHz) or (AMsg.Mode <> FWsjtMode) then FRadioDirty := True;
        FWsjtHz := AMsg.DialHz;
        FWsjtMode := AMsg.Mode;
        { the DX call chosen there (double click on a decode) }
        if Cfg.WsjtTakeCall and (AMsg.DxCall <> FWsjtCall) then
        begin
          FWsjtCall := AMsg.DxCall;
          if (AMsg.DxCall <> '') and (UpperCase(Trim(fCall.Value)) <> AMsg.DxCall) then
          begin
            HideSugg;
            FSuggSetting := True;
            try
              fCall.Value := AMsg.DxCall;
            finally
              FSuggSetting := False;
            end;
          end;
        end;
        { no CAT: the frequency and mode of WSJT-X }
        if Cfg.WsjtFollow and not FCatOnline then
        begin
          if (AMsg.DialHz > 0) and (AMsg.DialHz <> FWsjtSetHz) then
          begin
            FWsjtSetHz := AMsg.DialHz;
            if not fFreq.Edit.Focused then SetFormFreq(AMsg.DialHz);
          end;
          if (AMsg.Mode <> '') and (AMsg.Mode <> FWsjtSetMode) then
          begin
            FWsjtSetMode := AMsg.Mode;
            SetFormMode(AMsg.Mode);
          end;
        end;
        UpdateFreqTitle;
      end;
    5:
      begin
        Q := AMsg.Q;
        { some setups send the same QSO twice }
        K := Q.Call + '|' + Q.QDate + '|' + Copy(Q.QTime, 1, 4);
        if FWsjtKeys.IndexOf(K) >= 0 then Exit;
        FWsjtKeys.Add(K);
        while FWsjtKeys.Count > 50 do FWsjtKeys.Delete(0);
        if Q.Power = '' then Q.Power := Trim(fPower.Value);
        if Q.Mode = '' then Q.Mode := 'FT8';
        if Cfg.WsjtAutoLog then
        begin
          LogQso(Q, 1);
          Exit;
        end;
        { into the form, with the time of the QSO: the operator checks it and presses Enter }
        ShowPage(0);
        HideSugg;
        FSuggSetting := True;
        try
          fCall.Value := Q.Call;
        finally
          FSuggSetting := False;
        end;
        if Q.RstS <> '' then fRstS.Value := Q.RstS;
        if Q.RstR <> '' then fRstR.Value := Q.RstR;
        if Q.Locator <> '' then fLoc.Value := Q.Locator;
        if Q.Name <> '' then fName.Value := Q.Name;
        if Q.Comment <> '' then fComment.Value := Q.Comment;
        if (AMsg.DialHz > 0) and not FCatOnline then SetFormFreq(AMsg.DialHz);
        SetFormMode(Q.Mode);
        chTime.SelectSilent(1);
        fDate.Edit.ReadOnly := False;
        fTime.Edit.ReadOnly := False;
        fDate.Value := Copy(Q.QDate, 1, 4) + '-' + Copy(Q.QDate, 5, 2) + '-' + Copy(Q.QDate, 7, 2);
        fTime.Value := Copy(Q.QTime, 1, 2) + ':' + Copy(Q.QTime, 3, 2) + ':' + Copy(Q.QTime, 5, 2);
        FWsjtTime := True;
        SetStatus(lblStatus, Format(Tr('The QSO with %s from %s is in the form - check it and ' +
          'press Enter'), [Q.Call, AMsg.Id]), True);
        if btnSave.CanFocus then btnSave.SetFocus;
      end;
  end;
end;

{ ---------- satellite / propagation, contest ---------- }

procedure TMainForm.PropChange(Sender: TObject);
begin
  if chProp.ItemIndex > 0 then Cfg.PropMode := chProp.Items[chProp.ItemIndex]
  else Cfg.PropMode := '';
  LayoutEntry;
  if fSat.Visible and (Trim(fSat.Value) = '') then fSat.Value := Cfg.SatName;
end;

{ contest on: "Sent" / "Received" instead of "Name"; AValue: the exchange to send
  is put in again (a serial number typed by hand stays until then) }
procedure TMainForm.ContestFields(AValue: Boolean);
begin
  fName.Visible := not Cfg.ContestOn;
  fStx.Visible := Cfg.ContestOn;
  fSrx.Visible := Cfg.ContestOn;
  if not Cfg.ContestOn then Exit;
  if Cfg.ContestId <> '' then
    fStx.Title := Tr('Sent') + ' (' + Cfg.ContestId + ')'
  else
    fStx.Title := Tr('Sent');
  if not AValue then Exit;
  { a fixed exchange (zone, region ...) or the serial number }
  if Trim(Cfg.ContestSent) <> '' then
    fStx.Value := Trim(Cfg.ContestSent)
  else
    fStx.Value := Format('%.3d', [Cfg.ContestNext]);
end;
