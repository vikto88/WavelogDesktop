unit uSetForm;

{ Settings window: "Connection" and "Bands" tabs.
  Built in code like the main form; everything is self-drawn (uControls). }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, LCLType,
  uTheme, uControls, uLang, uSettings, uApi, uSys, uKeys, uLocalDb, uSound, uUpdate,
  uCat, uWsjt, LCLIntf, Dialogs;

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
    lblTab: TLabel;   { name of the open tab above the page }
    PgConn, PgBands, PgKeys, PgSt, PgUi, PgModes, PgTpl: TWCard;
    { modes tab: ModeSlots places }
    MChk, MVhf: array of TWCheck;
    MName, MRst: array of TWField;
    { templates tab }
    TplKey, TplTitle, TplRstS, TplRstR, TplCmt: array[0..TplCount - 1] of TWField;
    TplVal: array[0..TplCount - 1] of Word;
    { transceiver (CAT) and WSJT-X tabs }
    PgCat, PgWsjt: TWCard;
    chCatKind, chCatRig, chCivBaud, chCivModel: TWChips;
    sCivPort, sCivAddr: TWField;
    sCatHost, sCatPort, sCatPoll, sCatName, sWsjtAddr, sWsjtPort: TWField;
    cbCivDtr, cbCivRts,
    cbCatTune, cbCatMode, cbCatRadio, cbWsjtOn, cbWsjtAuto, cbWsjtCall, cbWsjtFollow: TWCheck;
    lblCatHint, lblCatState, lblWsjtState, lblCatNote: TLabel;
    { contest and DX cluster tabs }
    PgContest, PgCluster: TWCard;
    cbContestOn, cbClusterOn: TWCheck;
    sContestId, sContestSent, sContestNext: TWField;
    sClusterHost, sClusterPort, sClusterCall, sClusterCmd: TWField;
    chContestList, chClusterList: TWChips;
    FStateTimer: TTimer;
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
    procedure BackupClick(Sender: TObject);
    procedure OpenBackupClick(Sender: TObject);
    procedure ModesDefaultClick(Sender: TObject);
    procedure ShowModes;
    procedure ShowTplKeys;
    procedure BuildModes;
    procedure BuildTpl;
    procedure BuildCat;
    procedure BuildWsjt;
    procedure CatKindChange(Sender: TObject);
    procedure CivModelChange(Sender: TObject);
    procedure BuildContest;
    procedure BuildClusterTab;
    procedure ContestPick(Sender: TObject);
    procedure ClusterPick(Sender: TObject);
    procedure StateTick(Sender: TObject);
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

const
  { ADIF CONTEST_ID of common contests }
  ContestIds: array[0..16] of string = ('CQ-WW-CW', 'CQ-WW-SSB', 'CQ-WW-RTTY', 'CQ-WPX-CW',
    'CQ-WPX-SSB', 'CQ-WPX-RTTY', 'CQ-160-CW', 'CQ-160-SSB', 'ARRL-DX-CW', 'ARRL-DX-SSB',
    'ARRL-10', 'ARRL-160', 'IARU-HF', 'RDXC', 'EU-HF', 'OK-OM-DX', 'WAE-DX-CW');
  { DX clusters; the Reverse Beacon Network (skimmers) on 7000 / 7001 }
  ClusterHosts: array[0..5] of string = ('dxc.n2ki.com:7300 (DXSpider)',
    'dx.hamnet.network:7300 (DXSpider)', 'dxcluster.f5len.org:7373 (DXSpider)',
    'dxc.ve7cc.net:23 (CC Cluster)', 'telnet.reversebeacon.net:7000 (RBN: CW, RTTY)',
    'telnet.reversebeacon.net:7001 (RBN: FT8, FT4)');
  { CI-V addresses (hex) of common Icom rigs }
  CivModels: array[0..17] of string = ('IC-7300=94', 'IC-705=A4', 'IC-9700=A2', 'IC-7610=98',
    'IC-7100=88', 'IC-7000=70', 'IC-7200=76', 'IC-7410=80', 'IC-7600=7A', 'IC-7851=8E',
    'IC-905=AC', 'IC-706MkIIG=58', 'IC-718=5E', 'IC-746=56', 'IC-746PRO=66',
    'IC-756PRO III=6E', 'IC-910H=60', 'IC-R8600=96');

function HotkeyText: string;
var
  A: THotAction;
  I: Integer;
  T: string;
begin
  Result := '';
  for A := Low(THotAction) to High(THotAction) do
    if HotKeys[A] <> 0 then
      Result := Result + KeyText(HotKeys[A]) + #9 + Tr(HotCaption[A]) + LineEnding;
  for I := 0 to TplCount - 1 do
    if (Tpls[I].Key <> 0) and ((Tpls[I].RstS <> '') or (Tpls[I].RstR <> '') or
      (Tpls[I].Comment <> '')) then
    begin
      T := Tpls[I].Title;
      if T = '' then T := Trim(Tpls[I].RstS + ' ' + Tpls[I].RstR + ' ' + Tpls[I].Comment);
      Result := Result + KeyText(Tpls[I].Key) + #9 + Tr('Template') + ': ' + T + LineEnding;
    end;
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
  ClientWidth := 952;
  ClientHeight := 660;
  Color := Theme.Bg;
  if UIFontName <> 'default' then Font.Name := UIFontName;
  Font.Size := 10;
  KeyPreview := True;
  OnKeyDown := @KeyDownEv;

  { the tabs are a list on the left: there are too many for one row }
  chTab := TWChips.Create(Self);
  chTab.Parent := Self;
  chTab.Vertical := True;
  chTab.SetBounds(20, 20, 180, 560);
  chTab.OnChange := @TabChange;
  lblTab := Lbl(Self, '', 216, 18, 700, False);
  lblTab.Height := 40;
  lblTab.Font.Size := 15;
  lblTab.Font.Style := [fsBold];

  { ---- connection ---- }
  PgConn := TWCard.Create(Self);
  PgConn.Parent := Self;
  PgConn.SetBounds(212, 66, 720, 520);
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
  PgUi.SetBounds(212, 66, 720, 520);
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
  PgBands.SetBounds(212, 66, 720, 520);
  PgBands.Color := Theme.Card;
  PgBands.Visible := False;

  { 16 bands (with 13cm and 3cm): the rows are a little tighter }
  Lbl(PgBands, Tr('Show button'), 20, 6, 110, True);
  Lbl(PgBands, Tr('Calling SSB/AM'), 140, 6, 110, True);
  Lbl(PgBands, Tr('Calling FM'), 252, 6, 110, True);
  Lbl(PgBands, Tr('Frequently used, MHz (comma separated)'), 364, 6, 340, True);

  SetLength(BChk, Length(Bands));
  SetLength(BSsb, Length(Bands));
  SetLength(BFm, Length(Bands));
  SetLength(BFav, Length(Bands));
  Y := 28;
  for I := 0 to High(Bands) do
  begin
    BChk[I] := TWCheck.Create(Self);
    BChk[I].Parent := PgBands;
    BChk[I].SetBounds(20, Y, 110, 27);
    BChk[I].Title := Bands[I].Name;
    BChk[I].Checked := Bands[I].Enabled;
    BSsb[I] := Fld(PgBands, '', 140, Y, 100, 27);
    BSsb[I].NumMode := nmFreq;
    BSsb[I].Value := Bands[I].CallSsb;
    BFm[I] := Fld(PgBands, '', 252, Y, 100, 27);
    BFm[I].NumMode := nmFreq;
    BFm[I].Value := Bands[I].CallFm;
    BFm[I].Visible := IsVhfBand(Bands[I].Name);  { no FM on HF }
    BFav[I] := Fld(PgBands, '', 364, Y, 336, 27);
    BFav[I].NumMode := nmList;
    BFav[I].Value := Bands[I].Favs;
    Inc(Y, 29);
  end;
  HintL := Lbl(PgBands, Tr('SSB/AM calling is used for SSB and AM, FM calling for FM (6m and up); ' +
    'CW and digital modes use the standard frequencies.'), 20, Y, 680, True);
  HintL.Height := 30;
  HintL.WordWrap := True;
  HintL.Font.Size := 8;

  { ---- stations of the local logbook ---- }
  PgSt := TWCard.Create(Self);
  PgSt.Parent := Self;
  PgSt.SetBounds(212, 66, 720, 520);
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
  PgKeys.SetBounds(212, 66, 720, 520);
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
  lblStatus.SetBounds(216, 596, 450, 56);
  lblStatus.Layout := tlCenter;

  btnCancel := Btn(Self, Tr('Cancel'), 682, 604, 116, False, @CancelClick);
  btnOk := Btn(Self, Tr('Save'), 810, 604, 122, True, @OkClick);

  { ---- service: sounds, updates, data folder ---- }
  PgSvc := TWCard.Create(Self);
  PgSvc.Parent := Self;
  PgSvc.SetBounds(212, 66, 720, 520);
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

  Lbl(PgSvc, Tr('COPIES OF THE LOCAL LOGBOOK'), 20, 308, 680, True).Font.Style := [fsBold];
  Btn(PgSvc, Tr('Make a copy now'), 20, 334, 240, False, @BackupClick);
  Btn(PgSvc, Tr('Open the copies folder'), 272, 334, 240, False, @OpenBackupClick);
  with Lbl(PgSvc, Format(Tr('logbook.sqlite is copied once a day while the local logbook is ' +
    'open; the %d newest copies are kept: %s'), [BackupKeep, DbBackupDir]), 20, 388, 680, True) do
  begin
    Height := 60;
    WordWrap := True;
  end;

  BuildModes;
  BuildTpl;
  BuildCat;
  BuildWsjt;
  BuildContest;
  BuildClusterTab;
  FStateTimer := TTimer.Create(Self);
  FStateTimer.Interval := 1000;
  FStateTimer.OnTimer := @StateTick;
  FStateTimer.Enabled := True;
  StateTick(nil);

  ScaleForm(Self);
  ClientWidth := Sc(952);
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
  if (chTab.ItemIndex >= 0) and (chTab.ItemIndex < chTab.Items.Count) then
    lblTab.Caption := chTab.Items[chTab.ItemIndex];
end;

{ ---- modes: ModeSlots places in two columns; empty name = unused place ---- }
procedure TSetForm.BuildModes;
var
  I, X, Y, C: Integer;
  HintL: TLabel;
begin
  PgModes := TWCard.Create(Self);
  PgModes.Parent := Self;
  PgModes.SetBounds(212, 66, 720, 520);
  PgModes.Color := Theme.Card;
  PgModes.Visible := False;
  SetLength(MChk, ModeSlots);
  SetLength(MVhf, ModeSlots);
  SetLength(MName, ModeSlots);
  SetLength(MRst, ModeSlots);
  for C := 0 to 1 do
  begin
    X := 20 + C * 350;
    Lbl(PgModes, Tr('Mode'), X + 36, 12, 110, True);
    Lbl(PgModes, 'RST', X + 156, 12, 70, True);
    Lbl(PgModes, Tr('6m and up'), X + 232, 12, 110, True);
  end;
  for I := 0 to ModeSlots - 1 do
  begin
    X := 20 + (I div (ModeSlots div 2)) * 350;
    Y := 36 + (I mod (ModeSlots div 2)) * 34;
    MChk[I] := TWCheck.Create(Self);
    MChk[I].Parent := PgModes;
    MChk[I].SetBounds(X, Y, 30, 30);
    MChk[I].Title := '';
    MName[I] := Fld(PgModes, '', X + 36, Y, 110, 30);
    MName[I].Edit.CharCase := ecUpperCase;
    MRst[I] := Fld(PgModes, '', X + 156, Y, 66, 30);
    MVhf[I] := TWCheck.Create(Self);
    MVhf[I].Parent := PgModes;
    MVhf[I].SetBounds(X + 232, Y, 30, 30);
    MVhf[I].Title := '';
  end;
  ShowModes;
  Btn(PgModes, Tr('Defaults'), 20, 456, 150, False, @ModesDefaultClick);
  HintL := Lbl(PgModes, Tr('Ticked modes are buttons in the main window, in this order ' +
    '(what does not fit goes into the "..." button). RST is put in when the mode is chosen. ' +
    'Type a name into an empty place to add a mode.'), 190, 446, 510, True);
  HintL.Height := 64;
  HintL.WordWrap := True;
  HintL.Font.Size := 9;
end;

procedure TSetForm.ShowModes;
var
  I: Integer;
begin
  for I := 0 to ModeSlots - 1 do
    if I <= High(Modes) then
    begin
      MChk[I].Checked := Modes[I].Enabled;
      MName[I].Value := Modes[I].Name;
      MRst[I].Value := Modes[I].Rst;
      MVhf[I].Checked := Modes[I].VhfOnly;
    end
    else
    begin
      MChk[I].Checked := True;
      MName[I].Value := '';
      MRst[I].Value := '';
      MVhf[I].Checked := False;
    end;
end;

procedure TSetForm.ModesDefaultClick(Sender: TObject);
var
  Old: TModeCfgArray;
begin
  Old := Copy(Modes, 0, Length(Modes));
  DefaultModes;
  ShowModes;
  Modes := Old;
end;

{ ---- contest ---- }
procedure TSetForm.BuildContest;
var
  HintL: TLabel;
  I: Integer;
begin
  PgContest := TWCard.Create(Self);
  PgContest.Parent := Self;
  PgContest.SetBounds(212, 66, 720, 520);
  PgContest.Color := Theme.Card;
  PgContest.Visible := False;
  cbContestOn := Chk(PgContest, Tr('Contest mode'), 20, 14, Cfg.ContestOn);
  cbContestOn.Width := 680;
  sContestId := Fld(PgContest, Tr('Contest (ADIF CONTEST_ID)'), 20, 56, 260, 54);
  sContestId.Value := Cfg.ContestId;
  sContestId.Edit.CharCase := ecUpperCase;
  chContestList := TWChips.Create(Self);
  chContestList.Parent := PgContest;
  chContestList.SetBounds(292, 56, 200, 54);
  chContestList.Title := Tr('Choose');
  chContestList.DropDown := True;
  for I := Low(ContestIds) to High(ContestIds) do chContestList.Items.Add(ContestIds[I]);
  chContestList.SelectSilent(chContestList.Items.IndexOf(Cfg.ContestId));
  chContestList.OnChange := @ContestPick;
  sContestSent := Fld(PgContest, Tr('Exchange to send (empty - serial number)'), 20, 126, 320, 54);
  sContestSent.Value := Cfg.ContestSent;
  sContestSent.Edit.CharCase := ecUpperCase;
  sContestNext := Fld(PgContest, Tr('Next serial number'), 352, 126, 160, 54);
  sContestNext.NumMode := nmInt;
  sContestNext.Value := IntToStr(Cfg.ContestNext);
  HintL := Lbl(PgContest, Tr('In contest mode the form has "Sent" and "Received" in the place of ' +
    '"Name". The serial number goes up by itself after each QSO. A QSO with the same callsign on ' +
    'the same band and mode in this contest is shown as a dupe. The Cabrillo file is made by ' +
    'Wavelog (Contesting - Cabrillo export) or from an ADIF export.'), 20, 200, 680, True);
  HintL.Height := 84;
  HintL.WordWrap := True;
end;

procedure TSetForm.ContestPick(Sender: TObject);
begin
  if chContestList.ItemIndex >= 0 then
    sContestId.Value := chContestList.Items[chContestList.ItemIndex];
end;

{ ---- DX cluster ---- }
procedure TSetForm.BuildClusterTab;
var
  HintL: TLabel;
  I: Integer;
begin
  PgCluster := TWCard.Create(Self);
  PgCluster.Parent := Self;
  PgCluster.SetBounds(212, 66, 720, 520);
  PgCluster.Color := Theme.Card;
  PgCluster.Visible := False;
  cbClusterOn := Chk(PgCluster, Tr('Connect to the DX cluster'), 20, 14, Cfg.ClusterOn);
  cbClusterOn.Width := 680;
  sClusterHost := Fld(PgCluster, Tr('Address'), 20, 56, 300, 54);
  sClusterHost.Value := Cfg.ClusterHost;
  sClusterPort := Fld(PgCluster, Tr('Port'), 332, 56, 100, 54);
  sClusterPort.NumMode := nmInt;
  sClusterPort.Value := IntToStr(Cfg.ClusterPort);
  chClusterList := TWChips.Create(Self);
  chClusterList.Parent := PgCluster;
  chClusterList.SetBounds(444, 56, 256, 54);
  chClusterList.Title := Tr('Choose');
  chClusterList.DropDown := True;
  for I := Low(ClusterHosts) to High(ClusterHosts) do
    chClusterList.Items.Add(ClusterHosts[I]);
  chClusterList.SelectSilent(-1);
  chClusterList.OnChange := @ClusterPick;
  sClusterCall := Fld(PgCluster, Tr('Login (empty - the callsign of the station)'), 20, 126, 300, 54);
  sClusterCall.Value := Cfg.ClusterCall;
  sClusterCall.Edit.CharCase := ecUpperCase;
  sClusterCmd := Fld(PgCluster, Tr('Commands after the login (separated by ;)'), 20, 196, 680, 54);
  sClusterCmd.Value := Cfg.ClusterCmd;
  HintL := Lbl(PgCluster, Tr('The spots are on the "Cluster" page: red - a new country, orange - ' +
    'a new band, grey - worked. A double click puts the spot into the form (and tunes the rig with ' +
    'CAT). The newest spots are also dots on the grey line map. For example "sh/dx 30" asks a ' +
    'DXSpider cluster for the last 30 spots.'), 20, 270, 680, True);
  HintL.Height := 84;
  HintL.WordWrap := True;
end;

procedure TSetForm.ClusterPick(Sender: TObject);
var
  S: string;
  P, Q: Integer;
begin
  if chClusterList.ItemIndex < 0 then Exit;
  { "host:port (note)" }
  S := chClusterList.Items[chClusterList.ItemIndex];
  Q := Pos(' ', S);
  if Q > 0 then S := Copy(S, 1, Q - 1);
  P := Pos(':', S);
  if P = 0 then Exit;
  sClusterHost.Value := Copy(S, 1, P - 1);
  sClusterPort.Value := Copy(S, P + 1, MaxInt);
end;

{ ---- the transceiver: hamlib rigctld or OmniRig ---- }
procedure TSetForm.BuildCat;
var
  HintL: TLabel;
  I: Integer;
begin
  PgCat := TWCard.Create(Self);
  PgCat.Parent := Self;
  PgCat.SetBounds(212, 66, 720, 520);
  PgCat.Color := Theme.Card;
  PgCat.Visible := False;
  chCatKind := TWChips.Create(Self);
  chCatKind.Parent := PgCat;
  chCatKind.SetBounds(20, 14, 600, 54);
  chCatKind.Title := Tr('Connection to the rig');
  chCatKind.Items.Add(Tr('Off'));
  chCatKind.Items.Add('hamlib rigctld');
  chCatKind.Items.Add('OmniRig');
  chCatKind.Items.Add('CI-V (Icom)');
  chCatKind.ItemIndex := Cfg.CatKind;
  chCatKind.OnChange := @CatKindChange;
  sCatHost := Fld(PgCat, Tr('rigctld address'), 20, 84, 260, 54);
  sCatHost.Value := Cfg.CatHost;
  sCatPort := Fld(PgCat, Tr('Port'), 292, 84, 100, 54);
  sCatPort.NumMode := nmInt;
  sCatPort.Value := IntToStr(Cfg.CatPort);
  chCatRig := TWChips.Create(Self);
  chCatRig.Parent := PgCat;
  chCatRig.SetBounds(20, 84, 372, 54);
  chCatRig.Title := 'OmniRig';
  chCatRig.Items.Add('Rig 1');
  chCatRig.Items.Add('Rig 2');
  chCatRig.ItemIndex := Cfg.CatRig - 1;
  { CI-V: port, speed, address of the rig (with a list of models) }
  sCivPort := Fld(PgCat, Tr('Port'), 20, 84, 140, 54);
  sCivPort.Value := Cfg.CivPort;
  chCivBaud := TWChips.Create(Self);
  chCivBaud.Parent := PgCat;
  chCivBaud.SetBounds(172, 84, 120, 54);
  chCivBaud.Title := Tr('Baud');
  chCivBaud.DropDown := True;
  chCivBaud.Items.CommaText := '4800,9600,19200,38400,57600,115200';
  I := chCivBaud.Items.IndexOf(IntToStr(Cfg.CivBaud));
  if I < 0 then I := 2;
  chCivBaud.ItemIndex := I;
  sCivAddr := Fld(PgCat, Tr('Address, hex'), 304, 84, 90, 54);
  sCivAddr.Value := IntToHex(Cfg.CivAddr, 2);
  sCivAddr.Edit.CharCase := ecUpperCase;
  chCivModel := TWChips.Create(Self);
  chCivModel.Parent := PgCat;
  chCivModel.SetBounds(406, 84, 140, 54);
  chCivModel.Title := Tr('Model');
  chCivModel.DropDown := True;
  for I := Low(CivModels) to High(CivModels) do
    chCivModel.Items.Add(Copy(CivModels[I], 1, Pos('=', CivModels[I]) - 1));
  chCivModel.SelectSilent(-1);
  for I := Low(CivModels) to High(CivModels) do
    if StrToIntDef('$' + Copy(CivModels[I], Pos('=', CivModels[I]) + 1, 2), -1) = Cfg.CivAddr then
    begin
      chCivModel.SelectSilent(I - Low(CivModels));
      Break;
    end;
  chCivModel.OnChange := @CivModelChange;
  sCatPoll := Fld(PgCat, Tr('Ask every, ms'), 556, 84, 144, 54);
  sCatPoll.NumMode := nmInt;
  sCatPoll.Value := IntToStr(Cfg.CatPollMs);
  lblCatHint := Lbl(PgCat, '', 20, 146, 680, True);
  lblCatHint.Height := 64;
  lblCatHint.WordWrap := True;
  cbCatTune := Chk(PgCat, Tr('Band buttons and frequencies tune the rig'), 20, 214, Cfg.CatTune);
  cbCatTune.Width := 680;
  cbCatMode := Chk(PgCat, Tr('Mode buttons switch the rig: SSB, CW, AM, FM (digital modes are ' +
    'left to their program)'), 20, 248, Cfg.CatSetMode);
  cbCatMode.Width := 680;
  cbCatRadio := Chk(PgCat, Tr('Send the frequency and mode to Wavelog (CAT in the web log, bandmap)'),
    20, 282, Cfg.CatRadio);
  cbCatRadio.Width := 680;
  sCatName := Fld(PgCat, Tr('Radio name in Wavelog'), 44, 318, 260, 54);
  sCatName.Value := Cfg.CatRadioName;
  lblCatState := Lbl(PgCat, '', 20, 388, 680, False);
  lblCatState.Height := 44;
  lblCatState.WordWrap := True;
  HintL := Lbl(PgCat, Tr('The frequency field follows the rig; while you type in it, it waits. ' +
    'WSJT-X and other programs can share the rig through rigctld or OmniRig.'), 20, 438, 680, True);
  HintL.Height := 44;
  HintL.WordWrap := True;
  HintL.Font.Size := 9;
  lblCatNote := HintL;
  { CI-V only: the DTR / RTS lines of the port. They stand where the "tune"
    box stands; CatKindChange moves the boxes below them one row down }
  cbCivDtr := Chk(PgCat, Tr('DTR on (power for the cable)'), 20, 214, Cfg.CivDtr);
  cbCivDtr.Width := 330;
  cbCivRts := Chk(PgCat, Tr('RTS on (often PTT!)'), 360, 214, Cfg.CivRts);
  cbCivRts.Width := 340;
  CatKindChange(nil);
end;

procedure TSetForm.CivModelChange(Sender: TObject);
var
  S: string;
begin
  if chCivModel.ItemIndex < 0 then Exit;
  S := CivModels[Low(CivModels) + chCivModel.ItemIndex];
  sCivAddr.Value := Copy(S, Pos('=', S) + 1, 2);
end;

procedure TSetForm.CatKindChange(Sender: TObject);
var
  K, D: Integer;
  P: string;
  Shifted: Boolean;
begin
  K := chCatKind.ItemIndex;
  sCatHost.Visible := K = 1;
  sCatPort.Visible := K = 1;
  chCatRig.Visible := K = 2;
  sCivPort.Visible := K = 3;
  chCivBaud.Visible := K = 3;
  sCivAddr.Visible := K = 3;
  chCivModel.Visible := K = 3;
  cbCivDtr.Visible := K = 3;
  cbCivRts.Visible := K = 3;
  { CI-V: one more row (DTR / RTS) under the hint; the step is the distance
    between two boxes, so it is right at any interface scale }
  Shifted := cbCatTune.Top > cbCivDtr.Top;
  if (K = 3) <> Shifted then
  begin
    D := cbCatMode.Top - cbCatTune.Top;
    if K <> 3 then D := -D;
    cbCatTune.Top := cbCatTune.Top + D;
    cbCatMode.Top := cbCatMode.Top + D;
    cbCatRadio.Top := cbCatRadio.Top + D;
    sCatName.Top := sCatName.Top + D;
    lblCatState.Top := lblCatState.Top + D;
    lblCatNote.Top := lblCatNote.Top + D;
  end;
  sCatPoll.Visible := K > 0;
  cbCatTune.Enabled := K > 0;
  cbCatMode.Enabled := K > 0;
  cbCatRadio.Enabled := K > 0;
  case K of
    1: lblCatHint.Caption := Tr('Start rigctld yourself, e.g.  rigctld -m 3073 -r COM3 -s 19200  ' +
         '(the model number of your rig: rigctl -l). The default port is 4532.');
    2: lblCatHint.Caption := Tr('OmniRig must be installed and set up for your rig (Rig 1 or Rig 2). ' +
         'Windows only.');
    3:
      begin
        P := CatListPorts;
        if P = '' then P := Tr('none');
        lblCatHint.Caption := Tr('The port of the rig (USB of IC-7300, IC-705, IC-9700 ...) or of the ' +
          'CI-V cable. On the rig: CI-V baud rate as here (or Auto), CI-V Transceive on. The port ' +
          'belongs to one program: if WSJT-X needs the rig too, connect both through rigctld or ' +
          'OmniRig.') + ' ' + Tr('Ports found') + ': ' + P;
      end;
  else
    lblCatHint.Caption := Tr('Without CAT the frequency and mode are chosen by hand (or follow ' +
      'WSJT-X, see the next tab).');
  end;
end;

{ ---- WSJT-X / JTDX / MSHV over UDP ---- }
procedure TSetForm.BuildWsjt;
var
  HintL: TLabel;
begin
  PgWsjt := TWCard.Create(Self);
  PgWsjt.Parent := Self;
  PgWsjt.SetBounds(212, 66, 720, 520);
  PgWsjt.Color := Theme.Card;
  PgWsjt.Visible := False;
  cbWsjtOn := Chk(PgWsjt, Tr('Receive from WSJT-X, JTDX, MSHV (UDP)'), 20, 14, Cfg.WsjtOn);
  cbWsjtOn.Width := 680;
  sWsjtAddr := Fld(PgWsjt, Tr('Address'), 20, 56, 260, 54);
  sWsjtAddr.Value := Cfg.WsjtAddr;
  sWsjtPort := Fld(PgWsjt, Tr('Port'), 292, 56, 100, 54);
  sWsjtPort.NumMode := nmInt;
  sWsjtPort.Value := IntToStr(Cfg.WsjtPort);
  cbWsjtAuto := Chk(PgWsjt, Tr('A QSO logged there is logged here at once (otherwise it is ' +
    'put into the form)'), 20, 128, Cfg.WsjtAutoLog);
  cbWsjtAuto.Width := 680;
  cbWsjtCall := Chk(PgWsjt, Tr('The DX call goes into the callsign field'), 20, 162, Cfg.WsjtTakeCall);
  cbWsjtCall.Width := 680;
  cbWsjtFollow := Chk(PgWsjt, Tr('Without CAT: frequency and mode follow WSJT-X'), 20, 196,
    Cfg.WsjtFollow);
  cbWsjtFollow.Width := 680;
  HintL := Lbl(PgWsjt, Tr('In WSJT-X: File - Settings - Reporting, UDP Server 127.0.0.1, port 2237. ' +
    'If JTAlert or GridTracker listen too, put 224.0.0.1 (multicast) there and here. If another ' +
    'program already sends the QSOs to Wavelog (WaveLogGate ...), turn one of them off.'),
    20, 244, 680, True);
  HintL.Height := 84;
  HintL.WordWrap := True;
  lblWsjtState := Lbl(PgWsjt, '', 20, 340, 680, False);
  lblWsjtState.Height := 44;
  lblWsjtState.WordWrap := True;
end;

{ what the rig and WSJT-X are doing now (with the settings in use) }
procedure TSetForm.StateTick(Sender: TObject);
var
  S: TCatState;
begin
  if not CatActive then
    lblCatState.Caption := Tr('Now: CAT is off')
  else
  begin
    S := CatState;
    if S.Online then
      lblCatState.Caption := Format(Tr('Now: connected, %s MHz %s'), [HzToMHzText(S.FreqHz), S.Mode])
    else
      lblCatState.Caption := Tr('Now: no connection') + ' - ' + S.Err;
  end;
  if not WsjtRunning then
    lblWsjtState.Caption := Tr('Now: not listening')
  else if WsjtErr <> '' then
    lblWsjtState.Caption := Tr('Now') + ': ' + WsjtErr
  else if WsjtLastSeen > 0 then
    lblWsjtState.Caption := Format(Tr('Now: the last message from %s at %s'),
      [WsjtLastId, FormatDateTime('hh:nn:ss', WsjtLastSeen)])
  else
    lblWsjtState.Caption := Tr('Now: listening, no messages yet');
end;

{ ---- templates: a key puts RST and a comment into the form ---- }
procedure TSetForm.BuildTpl;
var
  I, Y: Integer;
  HintL: TLabel;
begin
  PgTpl := TWCard.Create(Self);
  PgTpl.Parent := Self;
  PgTpl.SetBounds(212, 66, 720, 520);
  PgTpl.Color := Theme.Card;
  PgTpl.Visible := False;
  Lbl(PgTpl, Tr('Key'), 20, 12, 120, True);
  Lbl(PgTpl, Tr('Name'), 150, 12, 130, True);
  Lbl(PgTpl, Tr('RST sent'), 290, 12, 76, True);
  Lbl(PgTpl, Tr('RST rcvd'), 370, 12, 76, True);
  Lbl(PgTpl, Tr('Comment'), 450, 12, 250, True);
  for I := 0 to TplCount - 1 do
  begin
    Y := 36 + I * 42;
    TplKey[I] := Fld(PgTpl, '', 20, Y, 120, 34);
    TplKey[I].Edit.ReadOnly := True;
    TplKey[I].Edit.Tag := 200 + I;
    TplKey[I].Edit.OnKeyDown := @KeyCapture;
    TplVal[I] := Tpls[I].Key;
    TplTitle[I] := Fld(PgTpl, '', 150, Y, 130, 34);
    TplTitle[I].Value := Tpls[I].Title;
    TplRstS[I] := Fld(PgTpl, '', 290, Y, 70, 34);
    TplRstS[I].Value := Tpls[I].RstS;
    TplRstR[I] := Fld(PgTpl, '', 370, Y, 70, 34);
    TplRstR[I].Value := Tpls[I].RstR;
    TplCmt[I] := Fld(PgTpl, '', 450, Y, 250, 34);
    TplCmt[I].Value := Tpls[I].Comment;
  end;
  ShowTplKeys;
  HintL := Lbl(PgTpl, Tr('The key of a template puts its RST and comment into the form ' +
    '(an empty field of the template leaves the form field alone). Click a key field and ' +
    'press the keys; Backspace removes the key. The list is also shown by F1.'),
    20, 380, 680, True);
  HintL.Height := 64;
  HintL.WordWrap := True;
  HintL.Font.Size := 9;
end;

procedure TSetForm.ShowTplKeys;
var
  I: Integer;
begin
  for I := 0 to TplCount - 1 do
    if TplVal[I] = 0 then TplKey[I].Value := '-' else TplKey[I].Value := KeyText(TplVal[I]);
end;

procedure TSetForm.BackupClick(Sender: TObject);
var
  F, E: string;
begin
  if not DbReady and FileExists(ExtractFilePath(SettingsFile) + 'logbook.sqlite') then
    DbOpen(ExtractFilePath(SettingsFile) + 'logbook.sqlite', E);
  if not DbReady then
  begin
    Status(Tr('There is no local logbook yet'), False);
    Exit;
  end;
  if DbBackup(True, F, E) then
    Status(Tr('Copy made') + ': ' + ExtractFileName(F), True)
  else
    Status(Tr('Error') + ': ' + E, False);
end;

procedure TSetForm.OpenBackupClick(Sender: TObject);
begin
  if DirectoryExists(DbBackupDir) then
    OpenDocument(DbBackupDir)
  else
    Status(Tr('No copies yet'), True);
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
  AddTab(Tr('Modes'), PgModes);
  AddTab(Tr('Templates'), PgTpl);
  AddTab(Tr('Transceiver (CAT)'), PgCat);
  AddTab('WSJT-X', PgWsjt);
  AddTab(Tr('DX cluster'), PgCluster);
  AddTab(Tr('Contest'), PgContest);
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
  T: PtrInt;
begin
  if Key = VK_TAB then Exit;  { Tab still moves between the fields }
  T := (Sender as TEdit).Tag;
  if (Key = VK_BACK) and (Shift = []) then
  begin
    if T >= 200 then
    begin
      TplVal[T - 200] := 0;
      ShowTplKeys;
    end
    else
    begin
      KVal[THotAction(T - 100)] := 0;
      ShowKeys;
    end;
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
  Status('', True);
  if T >= 200 then
  begin
    TplVal[T - 200] := C;
    ShowTplKeys;
  end
  else
  begin
    A := THotAction(T - 100);
    KVal[A] := C;
    ShowKeys;
  end;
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
  I, K: Integer;
  NewB: TBandCfgArray;
  NewM: TModeCfgArray;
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
  { templates: their keys may not be hot keys or the keys of other templates }
  for I := 0 to TplCount - 1 do
  begin
    if TplVal[I] = 0 then Continue;
    for A := Low(THotAction) to High(THotAction) do
      if KVal[A] = TplVal[I] then
      begin
        ShowTab(PgTpl);
        Status(Format(Tr('%s is assigned twice: "%s" and "%s"'),
          [KeyText(TplVal[I]), Tr('Template') + ' ' + IntToStr(I + 1), Tr(HotCaption[A])]), False);
        Exit;
      end;
    for K := I + 1 to TplCount - 1 do
      if TplVal[K] = TplVal[I] then
      begin
        ShowTab(PgTpl);
        Status(Format(Tr('%s is assigned twice: "%s" and "%s"'),
          [KeyText(TplVal[I]), Tr('Template') + ' ' + IntToStr(I + 1),
          Tr('Template') + ' ' + IntToStr(K + 1)]), False);
        Exit;
      end;
  end;
  { modes: the places with a name, in their order; a name only once }
  SetLength(NewM, 0);
  for I := 0 to ModeSlots - 1 do
  begin
    N := UpperCase(Trim(MName[I].Value));
    if N = '' then Continue;
    for K := 0 to High(NewM) do
      if NewM[K].Name = N then
      begin
        ShowTab(PgModes);
        Status(Format(Tr('The mode %s is in the list twice'), [N]), False);
        MName[I].Edit.SetFocus;
        Exit;
      end;
    SetLength(NewM, Length(NewM) + 1);
    NewM[High(NewM)].Name := N;
    NewM[High(NewM)].Enabled := MChk[I].Checked;
    NewM[High(NewM)].Rst := Trim(MRst[I].Value);
    NewM[High(NewM)].VhfOnly := MVhf[I].Checked;
  end;
  if Length(NewM) = 0 then
  begin
    ShowTab(PgModes);
    Status(Tr('The list of modes is empty'), False);
    Exit;
  end;
  K := StrToIntDef(Trim(sCatPort.Value), 0);
  if (chCatKind.ItemIndex = 1) and ((K <= 0) or (K > 65535)) then
  begin
    ShowTab(PgCat);
    Status(Tr('Enter the rigctld port (usually 4532)'), False);
    Exit;
  end;
  K := StrToIntDef(Trim(sWsjtPort.Value), 0);
  if cbWsjtOn.Checked and ((K <= 0) or (K > 65535)) then
  begin
    ShowTab(PgWsjt);
    Status(Tr('Enter the UDP port (usually 2237)'), False);
    Exit;
  end;
  K := StrToIntDef('$' + Trim(sCivAddr.Value), -1);
  if (chCatKind.ItemIndex = 3) and ((K < 1) or (K > $FF) or (Trim(sCivPort.Value) = '')) then
  begin
    ShowTab(PgCat);
    Status(Tr('Enter the COM port and the CI-V address of the rig (IC-7300: 94)'), False);
    Exit;
  end;
  if (K >= 1) and (K <= $FF) then Cfg.CivAddr := K;
  Cfg.CivPort := Trim(sCivPort.Value);
  if chCivBaud.ItemIndex >= 0 then
    Cfg.CivBaud := StrToIntDef(chCivBaud.Items[chCivBaud.ItemIndex], 19200);
  Cfg.CivDtr := cbCivDtr.Checked;
  Cfg.CivRts := cbCivRts.Checked;
  Cfg.CatKind := chCatKind.ItemIndex;
  if Cfg.CatKind < 0 then Cfg.CatKind := 0;
  Cfg.CatHost := Trim(sCatHost.Value);
  Cfg.CatPort := StrToIntDef(Trim(sCatPort.Value), 4532);
  Cfg.CatRig := chCatRig.ItemIndex + 1;
  if Cfg.CatRig < 1 then Cfg.CatRig := 1;
  Cfg.CatPollMs := StrToIntDef(Trim(sCatPoll.Value), 1000);
  if Cfg.CatPollMs < 200 then Cfg.CatPollMs := 200;
  Cfg.CatTune := cbCatTune.Checked;
  Cfg.CatSetMode := cbCatMode.Checked;
  Cfg.CatRadio := cbCatRadio.Checked;
  Cfg.CatRadioName := Trim(sCatName.Value);
  if Cfg.CatRadioName = '' then Cfg.CatRadioName := 'Wavelog Desktop';
  K := StrToIntDef(Trim(sClusterPort.Value), 0);
  if cbClusterOn.Checked and ((Trim(sClusterHost.Value) = '') or (K <= 0) or (K > 65535)) then
  begin
    ShowTab(PgCluster);
    Status(Tr('Enter the address and the port of the DX cluster'), False);
    Exit;
  end;
  if cbContestOn.Checked and (Trim(sContestId.Value) = '') then
  begin
    ShowTab(PgContest);
    Status(Tr('Enter the contest (its ADIF CONTEST_ID, e.g. CQ-WW-SSB)'), False);
    Exit;
  end;
  Cfg.ClusterOn := cbClusterOn.Checked;
  Cfg.ClusterHost := Trim(sClusterHost.Value);
  if K > 0 then Cfg.ClusterPort := K;
  Cfg.ClusterCall := UpperCase(Trim(sClusterCall.Value));
  Cfg.ClusterCmd := Trim(sClusterCmd.Value);
  Cfg.ContestOn := cbContestOn.Checked;
  Cfg.ContestId := UpperCase(Trim(sContestId.Value));
  Cfg.ContestSent := UpperCase(Trim(sContestSent.Value));
  Cfg.ContestNext := StrToIntDef(Trim(sContestNext.Value), Cfg.ContestNext);
  if Cfg.ContestNext < 1 then Cfg.ContestNext := 1;
  Cfg.WsjtOn := cbWsjtOn.Checked;
  Cfg.WsjtAddr := Trim(sWsjtAddr.Value);
  if Cfg.WsjtAddr = '' then Cfg.WsjtAddr := '127.0.0.1';
  Cfg.WsjtPort := StrToIntDef(Trim(sWsjtPort.Value), 2237);
  Cfg.WsjtAutoLog := cbWsjtAuto.Checked;
  Cfg.WsjtTakeCall := cbWsjtCall.Checked;
  Cfg.WsjtFollow := cbWsjtFollow.Checked;
  Modes := NewM;
  for I := 0 to TplCount - 1 do
  begin
    Tpls[I].Key := TplVal[I];
    Tpls[I].Title := Trim(TplTitle[I].Value);
    Tpls[I].RstS := Trim(TplRstS[I].Value);
    Tpls[I].RstR := Trim(TplRstR[I].Value);
    Tpls[I].Comment := Trim(TplCmt[I].Value);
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
