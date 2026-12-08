unit uSetForm;

{ Settings window: "Connection" and "Bands" tabs.
  Built in code like the main form; everything is self-drawn (uControls). }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, LCLType,
  uTheme, uControls, uLang, uSettings, uApi, uSys, uKeys, uLocalDb, uSound, uUpdate,
  LCLIntf, Dialogs;

type
  { one row on the "Stations" tab }
  TStRow = record
    Id: Int64;
    FName, FCall, FGrid: TWField;
    BDel: TWButton;
    Deleted: Boolean;
  end;

  TSetForm = class(TForm)
  private
    chTab: TWChips;
    PgConn, PgBands, PgKeys, PgSt, PgUi: TWCard;
    lblLocalNote: TLabel;
    SRows: array of TStRow;
    btnStAdd: TWButton;
    lblStNote: TLabel;
    FBuilt: Boolean;
    FTabPg: array of TWCard;  { page of each tab chip }
    FStLoaded: Boolean;  { the form is already scaled: new controls must be scaled by hand }
    sUrl, sKey, sStation, sTimeout, sGrid, sAuto: TWField;
    chTheme, chLang, chScale, chMode: TWChips;
    cbAutostart: TWCheck;
    { service tab }
    PgSvc: TWCard;
    cbSndDxcc, cbSndDupe: TWCheck;
    { interface tab }
    cbShPills, cbShSess, cbShGrey, cbShMarks, cbTop: TWCheck;
    cbClear, cbClCall, cbClName, cbClQth, cbClLoc, cbClComment, cbClRst: TWCheck;
    chAlpha: TWChips;
    sUpd: TWField;
    btnUpd: TWButton;
    KFld: array[THotAction] of TWField;
    KVal: array[THotAction] of Word;
    BChk: array of TWCheck;
    BSsb, BFm, BFav: array of TWField;
    lblStatus: TLabel;
    btnTest, btnCancel, btnOk: TWButton;
    FFS: TFormatSettings;
    FLangChanged, FServerChanged, FScaleChanged: Boolean;
    function Lbl(AParent: TWinControl; const S: string; AX, AY, AW: Integer;
      ADim: Boolean): TLabel;
    function Fld(AParent: TWinControl; const ATitle: string; AX, AY, AW, AH: Integer): TWField;
    function Btn(AParent: TWinControl; const ATitle: string; AX, AY, AW: Integer;
      APrimary: Boolean; AClick: TNotifyEvent): TWButton;
    procedure Status(const S: string; AGood: Boolean);
    procedure TabChange(Sender: TObject);
    procedure ModeChange(Sender: TObject);
    { the "Stations" tab exists only for the local logbook }
    procedure RebuildTabs;
    procedure ShowTab(APage: TWCard);
    procedure LoadSt;
    procedure SndDxccTest(Sender: TObject);
    function Chk(AParent: TWinControl; const ATitle: string; AX, AY: Integer;
      AChecked: Boolean): TWCheck;
    procedure ClearChange(Sender: TObject);
    procedure SndDupeTest(Sender: TObject);
    procedure UpdClick(Sender: TObject);
    procedure UpdDone(const R: TUpdResult);
    procedure OpenDataClick(Sender: TObject);
    procedure OpenLogClick(Sender: TObject);
    { local mode: the server fields are hidden, the rest moves up }
    procedure LayoutConn;
    procedure TestClick(Sender: TObject);
    procedure OkClick(Sender: TObject);
    procedure CancelClick(Sender: TObject);
    procedure KeyDownEv(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure KeyCapture(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure KeysDefaultClick(Sender: TObject);
    procedure ShowKeys;
    procedure AddStRow(const St: TDbStation);
    procedure StAddClick(Sender: TObject);
    procedure StDelClick(Sender: TObject);
    procedure LayoutSt;
    function SaveStations(out AErr: string): Boolean;
    function CheckFreq(const ABand, AText: string; out ANorm, AErr: string): Boolean;
    function NormFavs(const ABand, AText: string; out ANorm, AErr: string): Boolean;
  public
    constructor Create(TheOwner: TComponent); override;
  end;

{ shows the window; True = the user pressed Save (Cfg and Bands are saved) }
function RunSettings(AOwner: TForm; AOnTop: Boolean;
  out ALangChanged, AServerChanged, AScaleChanged: Boolean): Boolean;

{ text of the hot key list (also shown by F1) }
function HotkeyText: string;

implementation

function HotkeyText: string;
var
  A: THotAction;
begin
  Result := '';
  for A := Low(THotAction) to High(THotAction) do
    if HotKeys[A] <> 0 then
      Result := Result + KeyText(HotKeys[A]) + #9 + Tr(HotCaption[A]) + LineEnding;
end;

function RunSettings(AOwner: TForm; AOnTop: Boolean;
  out ALangChanged, AServerChanged, AScaleChanged: Boolean): Boolean;
var
  F: TSetForm;
begin
  F := TSetForm.Create(AOwner);
  try
    { a compact main window stays on top - the dialog must not hide behind it }
    if AOnTop then F.FormStyle := fsStayOnTop;
    Result := (F.ShowModal = mrOk);
    ALangChanged := F.FLangChanged;
    AServerChanged := F.FServerChanged;
    AScaleChanged := F.FScaleChanged;
  finally
    UpdCancel;  { a check still running must not call back into a freed window }
    F.Free;
  end;
end;

{ TSetForm }

function TSetForm.Lbl(AParent: TWinControl; const S: string; AX, AY, AW: Integer;
  ADim: Boolean): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := AParent;
  Result.AutoSize := False;
  Result.SetBounds(AX, AY, AW, 20);
  Result.Caption := S;
  Result.Font.Size := 9;
  if ADim then Result.Font.Color := Theme.Dim else Result.Font.Color := Theme.Text;
end;

function TSetForm.Fld(AParent: TWinControl; const ATitle: string;
  AX, AY, AW, AH: Integer): TWField;
begin
  Result := TWField.Create(Self);
  Result.Parent := AParent;
  Result.SetBounds(AX, AY, AW, AH);
  Result.Title := ATitle;
end;

function TSetForm.Btn(AParent: TWinControl; const ATitle: string; AX, AY, AW: Integer;
  APrimary: Boolean; AClick: TNotifyEvent): TWButton;
begin
  Result := TWButton.Create(Self);
  Result.Parent := AParent;
  Result.SetBounds(AX, AY, AW, 40);
  Result.Title := ATitle;
  Result.Primary := APrimary;
  Result.OnClick := AClick;
end;

constructor TSetForm.Create(TheOwner: TComponent);
var
  I, X, Y: Integer;
  HintL: TLabel;
  A: THotAction;
begin
  inherited CreateNew(TheOwner);
  FFS := DefaultFormatSettings;
  FFS.DecimalSeparator := '.';
  Caption := AppName + ' - ' + Tr('Settings');
  BorderStyle := bsDialog;
  Position := poOwnerFormCenter;
  ClientWidth := 760;
  ClientHeight := 660;
  Color := Theme.Bg;
  if UIFontName <> 'default' then Font.Name := UIFontName;
  Font.Size := 10;
  KeyPreview := True;
  OnKeyDown := @KeyDownEv;

  chTab := TWChips.Create(Self);
  chTab.Parent := Self;
  chTab.SetBounds(20, 0, 720, 54);
  chTab.OnChange := @TabChange;

  { ---- connection ---- }
  PgConn := TWCard.Create(Self);
  PgConn.Parent := Self;
  PgConn.SetBounds(20, 66, 720, 520);
  PgConn.Color := Theme.Card;

  chMode := TWChips.Create(Self);
  chMode.Parent := PgConn;
  chMode.SetBounds(20, 14, 680, 54);
  chMode.Title := Tr('Logbook');
  chMode.Items.Add(Tr('Wavelog server'));
  chMode.Items.Add(Tr('Local, without a server (SQLite)'));
  if Cfg.Offline then chMode.ItemIndex := 1 else chMode.ItemIndex := 0;
  chMode.OnChange := @ModeChange;

  sUrl := Fld(PgConn, Tr('Wavelog server URL'), 20, 84, 560, 54);
  sKey := Fld(PgConn, Tr('API key (v1) or API v2 token (wl2_...)'), 20, 150, 560, 54);
  sStation := Fld(PgConn, Tr('Station profile ID'), 20, 216, 160, 54);
  sStation.NumMode := nmInt;
  sTimeout := Fld(PgConn, Tr('Timeout, s'), 192, 216, 120, 54);
  sTimeout.NumMode := nmInt;
  sGrid := Fld(PgConn, Tr('My locator (empty - from station profile)'), 324, 216, 290, 54);
  sGrid.Edit.CharCase := ecUpperCase;

  sAuto := Fld(PgConn, Tr('Auto-refresh of the log, min (0 - off)'), 20, 282, 300, 54);
  sAuto.NumMode := nmInt;
  btnTest := Btn(PgConn, Tr('Test connection'), 20, 356, 190, False, @TestClick);
  lblLocalNote := Lbl(PgConn, Tr('Without a server nothing has to be set up here: QSOs are ' +
    'kept in logbook.sqlite, the places you work from are on the "Stations" tab.'),
    20, 84, 680, True);
  lblLocalNote.Height := 40;
  lblLocalNote.WordWrap := True;

  { ---- interface: theme, language, scale, autostart ---- }
  PgUi := TWCard.Create(Self);
  PgUi.Parent := Self;
  PgUi.SetBounds(20, 66, 720, 520);
  PgUi.Color := Theme.Card;
  PgUi.Visible := False;

  chTheme := TWChips.Create(Self);
  chTheme.Parent := PgUi;
  chTheme.SetBounds(20, 14, 230, 54);
  chTheme.Title := Tr('Theme');
  chTheme.Items.Add(Tr('Dark'));
  chTheme.Items.Add(Tr('Light'));

  chLang := TWChips.Create(Self);
  chLang.Parent := PgUi;
  chLang.SetBounds(262, 14, 120, 54);
  chLang.Title := Tr('Language');
  chLang.Items.CommaText := 'RU,EN';

  chScale := TWChips.Create(Self);
  chScale.Parent := PgUi;
  chScale.SetBounds(394, 14, 310, 54);
  chScale.Title := Tr('Scale (after restart)');
  chScale.Items.CommaText := '100%,115%,130%,150%';

  cbAutostart := TWCheck.Create(Self);
  cbAutostart.Parent := PgUi;
  cbAutostart.SetBounds(20, 84, 330, 30);
  cbAutostart.Title := Tr('Start with the system');

  { left column: main window blocks, after a QSO; right: compact, sounds }
  Lbl(PgUi, Tr('MAIN WINDOW'), 20, 128, 330, True).Font.Style := [fsBold];
  cbShPills := Chk(PgUi, Tr('Callsign hints under the form'), 20, 152, Cfg.ShowPills);
  cbShSess := Chk(PgUi, Tr('Table "This session"'), 20, 186, Cfg.ShowSession);
  cbShGrey := Chk(PgUi, Tr('Grey line map (wide window)'), 20, 220, Cfg.ShowGrey);
  cbShMarks := Chk(PgUi, Tr('Band conditions under the bands'), 20, 254, Cfg.ShowBandMarks);

  Lbl(PgUi, Tr('COMPACT MODE'), 370, 128, 330, True).Font.Style := [fsBold];
  cbTop := Chk(PgUi, Tr('Always on top'), 370, 152, Cfg.CompactTop);
  chAlpha := TWChips.Create(Self);
  chAlpha.Parent := PgUi;
  chAlpha.SetBounds(370, 190, 330, 54);
  chAlpha.Title := Tr('Opacity');
  chAlpha.Items.CommaText := '100%,90%,80%,70%';
  case Cfg.CompactAlpha of
    90: chAlpha.ItemIndex := 1;
    80: chAlpha.ItemIndex := 2;
    70: chAlpha.ItemIndex := 3;
  else
    chAlpha.ItemIndex := 0;
  end;

  Lbl(PgUi, Tr('AFTER A QSO IS LOGGED'), 20, 300, 330, True).Font.Style := [fsBold];
  cbClear := Chk(PgUi, Tr('Clear the fields:'), 20, 324, Cfg.ClearAfter);
  cbClear.OnChange := @ClearChange;
  cbClCall := Chk(PgUi, Tr('Callsign'), 44, 358, Cfg.ClearCall);
  cbClName := Chk(PgUi, Tr('Name'), 196, 358, Cfg.ClearName);
  cbClQth := Chk(PgUi, 'QTH', 44, 392, Cfg.ClearQth);
  cbClLoc := Chk(PgUi, Tr('Locator'), 196, 392, Cfg.ClearLoc);
  cbClComment := Chk(PgUi, Tr('Comment'), 44, 426, Cfg.ClearComment);
  cbClRst := Chk(PgUi, 'RST', 196, 426, Cfg.ClearRst);
  ClearChange(nil);

  Lbl(PgUi, Tr('SOUND SIGNALS'), 370, 300, 330, True).Font.Style := [fsBold];
  cbSndDxcc := Chk(PgUi, Tr('New country (DXCC)'), 370, 326, Cfg.SoundDxcc);
  cbSndDxcc.Width := 220;
  Btn(PgUi, Tr('Listen'), 596, 322, 104, False, @SndDxccTest);
  cbSndDupe := Chk(PgUi, Tr('Dupe'), 370, 370, Cfg.SoundDupe);
  cbSndDupe.Width := 220;
  Btn(PgUi, Tr('Listen'), 596, 366, 104, False, @SndDupeTest);

  sUrl.Value := Cfg.ServerUrl;
  sKey.Value := Cfg.ApiKey;
  sStation.Value := Cfg.StationId;
  sTimeout.Value := IntToStr(Cfg.TimeoutSec);
  sGrid.Value := Cfg.MyGrid;
  sAuto.Value := IntToStr(Cfg.AutoRefresh);
  if Cfg.Dark then chTheme.ItemIndex := 0 else chTheme.ItemIndex := 1;
  if Cfg.Lang = 'en' then chLang.ItemIndex := 1 else chLang.ItemIndex := 0;
  case Cfg.Scale of
    115: chScale.ItemIndex := 1;
    130: chScale.ItemIndex := 2;
    150: chScale.ItemIndex := 3;
  else
    chScale.ItemIndex := 0;
  end;
  cbAutostart.Checked := GetAutostart;

  { ---- bands ---- }
  PgBands := TWCard.Create(Self);
  PgBands.Parent := Self;
  PgBands.SetBounds(20, 66, 720, 520);
  PgBands.Color := Theme.Card;
  PgBands.Visible := False;

  Lbl(PgBands, Tr('Show button'), 20, 14, 110, True);
  Lbl(PgBands, Tr('Calling SSB/AM'), 140, 14, 110, True);
  Lbl(PgBands, Tr('Calling FM'), 252, 14, 110, True);
  Lbl(PgBands, Tr('Frequently used, MHz (comma separated)'), 364, 14, 340, True);

  SetLength(BChk, Length(Bands));
  SetLength(BSsb, Length(Bands));
  SetLength(BFm, Length(Bands));
  SetLength(BFav, Length(Bands));
  Y := 36;
  for I := 0 to High(Bands) do
  begin
    BChk[I] := TWCheck.Create(Self);
    BChk[I].Parent := PgBands;
    BChk[I].SetBounds(20, Y, 110, 30);
    BChk[I].Title := Bands[I].Name;
    BChk[I].Checked := Bands[I].Enabled;
    BSsb[I] := Fld(PgBands, '', 140, Y, 100, 30);
    BSsb[I].NumMode := nmFreq;
    BSsb[I].Value := Bands[I].CallSsb;
    BFm[I] := Fld(PgBands, '', 252, Y, 100, 30);
    BFm[I].NumMode := nmFreq;
    BFm[I].Value := Bands[I].CallFm;
    BFm[I].Visible := IsVhfBand(Bands[I].Name);  { no FM on HF }
    BFav[I] := Fld(PgBands, '', 364, Y, 336, 30);
    BFav[I].NumMode := nmList;
    BFav[I].Value := Bands[I].Favs;
    Inc(Y, 32);
  end;
  HintL := Lbl(PgBands, Tr('SSB/AM calling is used for SSB and AM, FM calling for FM (6m, 2m, 70cm, 23cm); ' +
    'CW and digital modes use the standard frequencies.'), 20, Y + 2, 680, True);
  HintL.Height := 34;
  HintL.WordWrap := True;

  { ---- stations of the local logbook ---- }
  PgSt := TWCard.Create(Self);
  PgSt.Parent := Self;
  PgSt.SetBounds(20, 66, 720, 520);
  PgSt.Color := Theme.Card;
  PgSt.Visible := False;
  lblStNote := Lbl(PgSt, Tr('Places you work from (local logbook). With a Wavelog server ' +
    'the station profiles come from Wavelog.'), 20, 12, 680, True);
  lblStNote.Height := 36;
  lblStNote.WordWrap := True;
  Lbl(PgSt, Tr('Station name'), 20, 52, 250, True);
  Lbl(PgSt, Tr('Callsign'), 282, 52, 150, True);
  Lbl(PgSt, Tr('Locator'), 444, 52, 120, True);
  btnStAdd := Btn(PgSt, Tr('Add station'), 20, 460, 180, False, @StAddClick);

  { ---- hot keys: click a field and press the key combination ---- }
  PgKeys := TWCard.Create(Self);
  PgKeys.Parent := Self;
  PgKeys.SetBounds(20, 66, 720, 520);
  PgKeys.Color := Theme.Card;
  PgKeys.Visible := False;
  I := 0;
  for A := Low(THotAction) to High(THotAction) do
  begin
    if I < 10 then
    begin
      X := 20;
      Y := 14 + I * 44;
    end
    else
    begin
      X := 370;
      Y := 14 + (I - 10) * 44;
    end;
    Lbl(PgKeys, Tr(HotCaption[A]), X, Y + 8, 196, False).Font.Size := 9;
    KFld[A] := Fld(PgKeys, '', X + 200, Y, 130, 34);
    KFld[A].Edit.ReadOnly := True;
    KFld[A].Edit.Tag := 100 + Ord(A);
    KFld[A].Edit.OnKeyDown := @KeyCapture;
    KVal[A] := HotKeys[A];
    Inc(I);
  end;
  ShowKeys;
  Btn(PgKeys, Tr('Defaults'), 20, 460, 150, False, @KeysDefaultClick);
  Lbl(PgKeys, Tr('Click a field and press the keys. Backspace removes the key.'),
    190, 470, 510, True).Font.Size := 9;

  { ---- bottom ---- }
  lblStatus := TLabel.Create(Self);
  lblStatus.Parent := Self;
  lblStatus.AutoSize := False;
  lblStatus.WordWrap := True;
  lblStatus.SetBounds(24, 596, 450, 56);
  lblStatus.Layout := tlCenter;

  btnCancel := Btn(Self, Tr('Cancel'), 490, 604, 116, False, @CancelClick);
  btnOk := Btn(Self, Tr('Save'), 618, 604, 122, True, @OkClick);

  { ---- service: sounds, updates, data folder ---- }
  PgSvc := TWCard.Create(Self);
  PgSvc.Parent := Self;
  PgSvc.SetBounds(20, 66, 720, 520);
  PgSvc.Color := Theme.Card;
  PgSvc.Visible := False;
  Lbl(PgSvc, Tr('UPDATE CHECK'), 20, 14, 680, True).Font.Style := [fsBold];
  sUpd := Fld(PgSvc, Tr('Address (JSON file or GitHub Releases API)'), 20, 38, 520, 54);
  sUpd.Value := Cfg.UpdateUrl;
  btnUpd := Btn(PgSvc, Tr('Check now'), 552, 52, 150, False, @UpdClick);
  with Lbl(PgSvc, Tr('A JSON file like {"version":"0.7.3","url":"https://...","notes":"..."} ' +
    'or https://api.github.com/repos/OWNER/REPO/releases/latest. Checked at start; ' +
    'empty - off.'), 20, 98, 680, True) do
  begin
    Height := 62;
    WordWrap := True;
  end;

  Lbl(PgSvc, Tr('ERROR LOG AND DATA'), 20, 172, 680, True).Font.Style := [fsBold];
  Btn(PgSvc, Tr('Open the data folder'), 20, 198, 240, False, @OpenDataClick);
  Btn(PgSvc, Tr('Open the error log'), 272, 198, 240, False, @OpenLogClick);
  with Lbl(PgSvc, AppName + ' ' + AppVersion + '. ' + Tr('Program data') + ': ' +
    ExtractFilePath(SettingsFile), 20, 252, 680, True) do
  begin
    Height := 40;
    WordWrap := True;
  end;

  ScaleForm(Self);
  ClientWidth := Sc(760);
  ClientHeight := Sc(660);
  FBuilt := True;
  RebuildTabs;  { after scaling: station rows are added (and scaled) there }
end;

procedure TSetForm.Status(const S: string; AGood: Boolean);
begin
  lblStatus.Caption := S;
  if AGood then lblStatus.Font.Color := Theme.Good else lblStatus.Font.Color := Theme.Bad;
end;

procedure TSetForm.TabChange(Sender: TObject);
var
  I: Integer;
begin
  for I := 0 to High(FTabPg) do
    FTabPg[I].Visible := (I = chTab.ItemIndex);
end;

procedure TSetForm.RebuildTabs;
var
  Cur: TWCard;

  procedure AddTab(const ACap: string; APg: TWCard);
  begin
    chTab.Items.Add(ACap);
    SetLength(FTabPg, Length(FTabPg) + 1);
    FTabPg[High(FTabPg)] := APg;
  end;

begin
  Cur := nil;
  if (chTab.ItemIndex >= 0) and (chTab.ItemIndex <= High(FTabPg)) then
    Cur := FTabPg[chTab.ItemIndex];
  chTab.Items.Clear;
  SetLength(FTabPg, 0);
  AddTab(Tr('Connection'), PgConn);
  AddTab(Tr('Interface'), PgUi);
  AddTab(Tr('Bands'), PgBands);
  LayoutConn;
  if chMode.ItemIndex = 1 then
  begin
    LoadSt;
    AddTab(Tr('Stations'), PgSt);
  end;
  AddTab(Tr('Keys'), PgKeys);
  AddTab(Tr('Service'), PgSvc);
  if (Cur = nil) or ((Cur = PgSt) and (chMode.ItemIndex <> 1)) then Cur := PgConn;
  ShowTab(Cur);
end;

function TSetForm.Chk(AParent: TWinControl; const ATitle: string; AX, AY: Integer;
  AChecked: Boolean): TWCheck;
begin
  Result := TWCheck.Create(Self);
  Result.Parent := AParent;
  Result.SetBounds(AX, AY, 330 - (AX mod 350), 30);
  Result.Title := ATitle;
  Result.Checked := AChecked;
end;

{ the field boxes matter only while "Clear the fields" is on }
procedure TSetForm.ClearChange(Sender: TObject);
begin
  cbClCall.Enabled := cbClear.Checked;
  cbClName.Enabled := cbClear.Checked;
  cbClQth.Enabled := cbClear.Checked;
  cbClLoc.Enabled := cbClear.Checked;
  cbClComment.Enabled := cbClear.Checked;
  cbClRst.Enabled := cbClear.Checked;
end;

procedure TSetForm.SndDxccTest(Sender: TObject);
begin
  PlayBeep(bpNewDxcc);
end;

procedure TSetForm.SndDupeTest(Sender: TObject);
begin
  PlayBeep(bpDupe);
end;

procedure TSetForm.UpdClick(Sender: TObject);
begin
  if Trim(sUpd.Value) = '' then
  begin
    Status(Tr('Enter the update check address'), False);
    Exit;
  end;
  btnUpd.Enabled := False;
  Status(Tr('Checking ...'), True);
  UpdStartCheck(sUpd.Value, AppVersion, @UpdDone);
end;

procedure TSetForm.UpdDone(const R: TUpdResult);
begin
  btnUpd.Enabled := True;
  if not R.Ok then
    Status(Tr('Update check failed') + ': ' + R.Err, False)
  else if not R.Newer then
    Status(Format(Tr('You have the latest version (%s)'), [AppVersion]), True)
  else
  begin
    Status(Format(Tr('A new version is available: %s'), [R.Version]), True);
    if (R.Url <> '') and (MessageDlg(Format(Tr('A new version is available: %s'), [R.Version]) +
      LineEnding + LineEnding + Copy(R.Notes, 1, 600) + LineEnding + LineEnding +
      Tr('Open the download page?'), mtInformation, [mbYes, mbNo], 0) = mrYes) then
      OpenURL(R.Url);
  end;
end;

procedure TSetForm.OpenDataClick(Sender: TObject);
begin
  OpenDocument(ExtractFilePath(SettingsFile));
end;

procedure TSetForm.OpenLogClick(Sender: TObject);
begin
  if FileExists(ErrorLogFile) then
    OpenDocument(ErrorLogFile)
  else
    Status(Tr('No errors so far - the log is empty'), True);
end;

{ the logbook is opened only when the local mode is chosen }
procedure TSetForm.LoadSt;
var
  L: TDbStations;
  E: string;
  I: Integer;
begin
  if FStLoaded then Exit;
  FStLoaded := True;
  if not DbReady then
    DbOpen(ExtractFilePath(SettingsFile) + 'logbook.sqlite', E);
  if DbStations(L) then
    for I := 0 to High(L) do AddStRow(L[I]);
  LayoutSt;
end;

procedure TSetForm.ShowTab(APage: TWCard);
var
  I: Integer;
begin
  for I := 0 to High(FTabPg) do
    if FTabPg[I] = APage then
    begin
      chTab.SelectSilent(I);
      Break;
    end;
  TabChange(nil);
  chTab.Invalidate;
end;

procedure TSetForm.LayoutConn;
var
  Srv: Boolean;
begin
  Srv := chMode.ItemIndex = 0;
  sUrl.Visible := Srv;
  sKey.Visible := Srv;
  sStation.Visible := Srv;
  sTimeout.Visible := Srv;
  sGrid.Visible := Srv;
  sAuto.Visible := Srv;
  btnTest.Visible := Srv;
  lblLocalNote.Visible := not Srv;
end;

procedure TSetForm.ModeChange(Sender: TObject);
begin
  RebuildTabs;
end;

procedure TSetForm.KeyDownEv(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  { while a hot key field is being filled, Esc is a key to assign, not "cancel" }
  if (ActiveControl is TEdit) and (TEdit(ActiveControl).Tag >= 100) then Exit;
  if Key = VK_ESCAPE then
  begin
    Key := 0;
    ModalResult := mrCancel;
  end;
end;

procedure TSetForm.ShowKeys;
var
  A: THotAction;
begin
  for A := Low(THotAction) to High(THotAction) do
    if KVal[A] = 0 then KFld[A].Value := '-' else KFld[A].Value := KeyText(KVal[A]);
end;

procedure TSetForm.KeyCapture(Sender: TObject; var Key: Word; Shift: TShiftState);
var
  A: THotAction;
  C: Word;
begin
  if Key = VK_TAB then Exit;  { Tab still moves between the fields }
  A := THotAction((Sender as TEdit).Tag - 100);
  if (Key = VK_BACK) and (Shift = []) then
  begin
    KVal[A] := 0;
    ShowKeys;
    Key := 0;
    Exit;
  end;
  C := KeyCode(Key, Shift);
  if C = 0 then Exit;  { only Ctrl / Shift / Alt so far }
  Key := 0;
  if not KeyAllowed(C) then
  begin
    Status(Tr('Letters, digits and space need Ctrl or Alt'), False);
    Exit;
  end;
  KVal[A] := C;
  Status('', True);
  ShowKeys;
end;

procedure TSetForm.KeysDefaultClick(Sender: TObject);
var
  Old: array[THotAction] of Word;
  A: THotAction;
begin
  for A := Low(THotAction) to High(THotAction) do Old[A] := HotKeys[A];
  DefaultHotKeys;
  for A := Low(THotAction) to High(THotAction) do
  begin
    KVal[A] := HotKeys[A];
    HotKeys[A] := Old[A];
  end;
  ShowKeys;
end;

procedure TSetForm.AddStRow(const St: TDbStation);
var
  N: Integer;
begin
  N := Length(SRows);
  SetLength(SRows, N + 1);
  SRows[N].Id := St.Id;
  SRows[N].Deleted := False;
  SRows[N].FName := Fld(PgSt, '', 20, 0, 250, 34);
  SRows[N].FName.Value := St.Name;
  SRows[N].FCall := Fld(PgSt, '', 282, 0, 150, 34);
  SRows[N].FCall.NumMode := nmCall;
  SRows[N].FCall.Value := St.Callsign;
  SRows[N].FGrid := Fld(PgSt, '', 444, 0, 120, 34);
  SRows[N].FGrid.NumMode := nmLoc;
  SRows[N].FGrid.Value := St.Grid;
  SRows[N].BDel := Btn(PgSt, Tr('Delete'), 576, 0, 110, False, @StDelClick);
  SRows[N].BDel.Tag := N;
  if FBuilt and (UIScale <> 100) then
  begin
    ScaleTree(SRows[N].FName);
    ScaleTree(SRows[N].FCall);
    ScaleTree(SRows[N].FGrid);
    ScaleTree(SRows[N].BDel);
  end;
end;

{ rows one under another; deleted ones are hidden (removed on Save) }
procedure TSetForm.LayoutSt;
var
  I, Y, Vis: Integer;
begin
  Y := Sc(76);
  Vis := 0;
  for I := 0 to High(SRows) do
  begin
    SRows[I].FName.Visible := not SRows[I].Deleted;
    SRows[I].FCall.Visible := not SRows[I].Deleted;
    SRows[I].FGrid.Visible := not SRows[I].Deleted;
    SRows[I].BDel.Visible := not SRows[I].Deleted;
    if SRows[I].Deleted then Continue;
    SRows[I].FName.Top := Y;
    SRows[I].FCall.Top := Y;
    SRows[I].FGrid.Top := Y;
    SRows[I].BDel.Top := Y - Sc(3);
    Inc(Y, Sc(42));
    Inc(Vis);
  end;
  btnStAdd.Top := Y + Sc(6);
  btnStAdd.Visible := Vis < 8;
end;

procedure TSetForm.StAddClick(Sender: TObject);
var
  St: TDbStation;
begin
  St.Id := 0;
  St.Name := '';
  St.Callsign := '';
  St.Grid := '';
  AddStRow(St);
  LayoutSt;
  if SRows[High(SRows)].FName.Edit.CanFocus then SRows[High(SRows)].FName.Edit.SetFocus;
end;

procedure TSetForm.StDelClick(Sender: TObject);
var
  N, I, Vis: Integer;
begin
  N := (Sender as TWButton).Tag;
  if (N < 0) or (N > High(SRows)) then Exit;
  Vis := 0;
  for I := 0 to High(SRows) do
    if not SRows[I].Deleted then Inc(Vis);
  if Vis <= 1 then
  begin
    Status(Tr('At least one station is needed'), False);
    Exit;
  end;
  if (SRows[N].Id <> 0) and (DbStationQsos(SRows[N].Id) > 0) then
  begin
    Status(Format(Tr('Station "%s" has %d QSO - it cannot be deleted'),
      [SRows[N].FName.Value, DbStationQsos(SRows[N].Id)]), False);
    Exit;
  end;
  SRows[N].Deleted := True;
  Status('', True);
  LayoutSt;
end;

function TSetForm.SaveStations(out AErr: string): Boolean;
var
  I: Integer;
  St: TDbStation;
begin
  Result := False;
  AErr := '';
  for I := 0 to High(SRows) do
    if not SRows[I].Deleted and (Trim(SRows[I].FName.Value) = '') then
    begin
      AErr := Tr('Enter a name for every station');
      Exit;
    end;
  for I := 0 to High(SRows) do
  begin
    if SRows[I].Deleted then
    begin
      if (SRows[I].Id <> 0) and not DbDeleteStation(SRows[I].Id, AErr) then Exit;
      Continue;
    end;
    St.Id := SRows[I].Id;
    St.Name := Trim(SRows[I].FName.Value);
    St.Callsign := UpperCase(Trim(SRows[I].FCall.Value));
    St.Grid := UpperCase(Trim(SRows[I].FGrid.Value));
    if not DbSaveStation(St, AErr) then Exit;
    SRows[I].Id := St.Id;
  end;
  Result := True;
end;

procedure TSetForm.CancelClick(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

procedure TSetForm.TestClick(Sender: TObject);
var
  Old: TAppSettings;
  Msg: string;
  Ok: Boolean;
begin
  { test with the values typed here, without saving them }
  Old := Cfg;
  Cfg.ServerUrl := Trim(sUrl.Value);
  Cfg.ApiKey := Trim(sKey.Value);
  Cfg.StationId := Trim(sStation.Value);
  Cfg.TimeoutSec := StrToIntDef(Trim(sTimeout.Value), 10);
  if Cfg.TimeoutSec < 2 then Cfg.TimeoutSec := 2;
  Status('...', True);
  Application.ProcessMessages;
  Screen.Cursor := crHourGlass;
  try
    Ok := ApiCheck(Msg);
  finally
    Screen.Cursor := crDefault;
    Cfg := Old;
  end;
  if Ok then
    Status(Msg, True)
  else
    Status(Tr('Error') + ': ' + Msg, False);
end;

function TSetForm.CheckFreq(const ABand, AText: string; out ANorm, AErr: string): Boolean;
var
  F: Double;
begin
  Result := False;
  AErr := '';
  ANorm := StringReplace(Trim(AText), ',', '.', [rfReplaceAll]);
  F := StrToFloatDef(ANorm, 0, FFS);
  if F <= 0 then
  begin
    AErr := ABand + ': ' + Tr('not a frequency') + ' "' + AText + '"';
    Exit;
  end;
  if BandFromFreq(F) <> ABand then
  begin
    AErr := ABand + ': ' + ANorm + ' ' + Tr('is outside the band');
    Exit;
  end;
  ANorm := FormatFloat('0.000##', F, FFS);
  Result := True;
end;

function TSetForm.NormFavs(const ABand, AText: string; out ANorm, AErr: string): Boolean;
var
  L: TStringList;
  I: Integer;
  T, N: string;
begin
  Result := True;
  ANorm := '';
  AErr := '';
  { separators: comma, semicolon or space }
  T := StringReplace(AText, ';', ' ', [rfReplaceAll]);
  T := StringReplace(T, ',', ' ', [rfReplaceAll]);
  L := TStringList.Create;
  try
    L.Delimiter := ' ';
    L.StrictDelimiter := True;
    L.DelimitedText := T;
    for I := 0 to L.Count - 1 do
    begin
      if Trim(L[I]) = '' then Continue;
      if not CheckFreq(ABand, L[I], N, AErr) then
      begin
        Result := False;
        Exit;
      end;
      if ANorm <> '' then ANorm := ANorm + ',';
      ANorm := ANorm + N;
    end;
  finally
    L.Free;
  end;
end;

procedure TSetForm.OkClick(Sender: TObject);
var
  I: Integer;
  NewB: TBandCfgArray;
  N, Err, NewLang: string;
  NewScale: Integer;
  A, B: THotAction;
begin
  { validate the band table first }
  NewB := Copy(Bands, 0, Length(Bands));
  for I := 0 to High(NewB) do
  begin
    NewB[I].Enabled := BChk[I].Checked;
    if Trim(BSsb[I].Value) = '' then
      NewB[I].CallSsb := ''
    else if CheckFreq(NewB[I].Name, BSsb[I].Value, N, Err) then
      NewB[I].CallSsb := N
    else
    begin
      ShowTab(PgBands);
      Status(Err, False);
      BSsb[I].Edit.SetFocus;
      Exit;
    end;
    if (Trim(BFm[I].Value) = '') or not BFm[I].Visible then
      NewB[I].CallFm := ''
    else if CheckFreq(NewB[I].Name, BFm[I].Value, N, Err) then
      NewB[I].CallFm := N
    else
    begin
      ShowTab(PgBands);
      Status(Err, False);
      BFm[I].Edit.SetFocus;
      Exit;
    end;
    if not NormFavs(NewB[I].Name, BFav[I].Value, N, Err) then
    begin
      ShowTab(PgBands);
      Status(Err, False);
      BFav[I].Edit.SetFocus;
      Exit;
    end;
    NewB[I].Favs := N;
  end;
  { the same key may not do two things }
  for A := Low(THotAction) to High(THotAction) do
    for B := Succ(A) to High(THotAction) do
      if (KVal[A] <> 0) and (KVal[A] = KVal[B]) then
      begin
        ShowTab(PgKeys);
        Status(Format(Tr('%s is assigned twice: "%s" and "%s"'),
          [KeyText(KVal[A]), Tr(HotCaption[A]), Tr(HotCaption[B])]), False);
        Exit;
      end;
  for A := Low(THotAction) to High(THotAction) do HotKeys[A] := KVal[A];
  Bands := NewB;

  FServerChanged := (Trim(sUrl.Value) <> Cfg.ServerUrl) or
    (Trim(sKey.Value) <> Cfg.ApiKey) or (Trim(sStation.Value) <> Cfg.StationId) or
    ((chMode.ItemIndex = 1) <> Cfg.Offline);
  Cfg.Offline := (chMode.ItemIndex = 1);
  Cfg.ServerUrl := Trim(sUrl.Value);
  Cfg.ApiKey := Trim(sKey.Value);
  Cfg.StationId := Trim(sStation.Value);
  Cfg.TimeoutSec := StrToIntDef(Trim(sTimeout.Value), 10);
  if Cfg.TimeoutSec < 2 then Cfg.TimeoutSec := 2;
  if chMode.ItemIndex = 0 then  { without a server: from the station }
    Cfg.MyGrid := UpperCase(Trim(sGrid.Value));
  Cfg.Dark := (chTheme.ItemIndex = 0);
  if chLang.ItemIndex = 1 then NewLang := 'en' else NewLang := 'ru';
  FLangChanged := (NewLang <> Cfg.Lang);
  Cfg.Lang := NewLang;
  case chScale.ItemIndex of
    1: NewScale := 115;
    2: NewScale := 130;
    3: NewScale := 150;
  else
    NewScale := 100;
  end;
  FScaleChanged := (NewScale <> Cfg.Scale);
  Cfg.Scale := NewScale;
  Cfg.AutoRefresh := StrToIntDef(Trim(sAuto.Value), 0);
  Cfg.ShowPills := cbShPills.Checked;
  Cfg.ShowSession := cbShSess.Checked;
  Cfg.ShowGrey := cbShGrey.Checked;
  Cfg.ShowBandMarks := cbShMarks.Checked;
  Cfg.CompactTop := cbTop.Checked;
  case chAlpha.ItemIndex of
    1: Cfg.CompactAlpha := 90;
    2: Cfg.CompactAlpha := 80;
    3: Cfg.CompactAlpha := 70;
  else
    Cfg.CompactAlpha := 100;
  end;
  Cfg.ClearAfter := cbClear.Checked;
  Cfg.ClearCall := cbClCall.Checked;
  Cfg.ClearName := cbClName.Checked;
  Cfg.ClearQth := cbClQth.Checked;
  Cfg.ClearLoc := cbClLoc.Checked;
  Cfg.ClearComment := cbClComment.Checked;
  Cfg.ClearRst := cbClRst.Checked;
  Cfg.SoundDxcc := cbSndDxcc.Checked;
  Cfg.SoundDupe := cbSndDupe.Checked;
  Cfg.UpdateUrl := Trim(sUpd.Value);
  if (chMode.ItemIndex = 1) and DbReady and not SaveStations(Err) then
  begin
    ShowTab(PgSt);
    Status(Err, False);
    Exit;
  end;
  if cbAutostart.Checked <> GetAutostart then
    if not SetAutostart(cbAutostart.Checked) then
    begin
      Status(Tr('Could not change autostart'), False);
      Exit;
    end;
  SaveSettings;
  ModalResult := mrOk;
end;

end.
