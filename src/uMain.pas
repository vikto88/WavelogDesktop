unit uMain;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, ExtCtrls, StdCtrls,
  Grids, LCLIntf, LCLType, DateUtils, Math, LazUTF8,
  uTheme, uControls, uLang, uSettings, uApi, uExtra, uSetForm, uNet, uSys,
  uQsoForm, uKeys, uMap, uLocalDb, uDxcc, uSound, uUpdate, uGrey, uSolar, uProfIcons;

type
  { one row of the DXCC table }
  TDxRow = record
    Name: string;
    Marks: array of Byte;   { per band column: 0 = -, 1 = worked, 2 = confirmed }
    NW, NC: Integer;        { bands worked / confirmed }
  end;
  TDxRows = array of TDxRow;

  { TMainForm - the whole UI is built in code (no .lfm), which keeps the
    project easy to read, diff and translate. }
  TMainForm = class(TForm)
  private
    pnlHeader, pnlClock, pnlBody, pnlFooter: TPanel;
    FInHead: Boolean;
    lblVer, lblAuthor, lblAuthorT, lbl73: TLabel;
    AuthBox: TPanel;
    FootBox: TPaintBox;
    FNetState: Integer;     { 0 = waiting, 1 = OK, 2 = no connection }
    FNetErr: string;        { why the last log download failed }
    FRetryIn: Integer;      { seconds to the next automatic try, 0 = none }
    FRetries: Integer;      { automatic tries in a row }
    FLastSync: TDateTime;
    ClockBox: TPaintBox;
    FUtcT, FUtcD, FLocT, FLocD: string;
    FBeepKey: string;
    FLastExc: TDateTime;  { time of the last error window }
    FNavShift: Integer;   { page buttons moved right by this (wide clock fonts) }
    FUpd: TUpdResult;     { the last update check that found a newer version }
    FUpdPending: Boolean; { show the update window when the program is free }
    FUpdSec: Integer;     { seconds since the last update check }
    btnTheme: TWButton;
    NavBtn: array[0..4] of TWButton;
    Pages: array[0..4] of TPanel;
    btnCompact: TWButton;
    FEntryCard: TWCard;
    chBand: TWChips;
    FLastPreset: string;
    FFullH: Integer;
    FWasCompact: Boolean;
    FStats: TStatsData;
    FStatsDirty: Boolean;
    FImporting: Boolean;
    FImportJob: TNetJob;
    FRefreshing, FPosting, FQuietRefresh: Boolean;
    FAutoSec: Integer;
    FModal: Boolean;
    FNormL, FNormT: Integer;
    btnCsv, btnEdit, btnDelete: TWButton;
    StatBox, InfoBox: TPaintBox;
    MapView: TMapView;
    chMapBand: TWChips;
    cbMapGrid, cbMapNames, cbMapRelief: TWCheck;
    FMapDirty, FMapFirst: Boolean;
    FCityQth: string;  { QTH that was filled in from the locator }
    FLocalSt: TDbStations;
    chPeriod, chView: TWChips;
    { DXCC table (statistics tab, view "DXCC") }
    DxPanel, DxWrap: TPanel;
    DxGrid: TDrawGrid;
    DxScroll: TWScroll;
    fDxSearch: TWField;
    cbDxUnconf: TWCheck;
    lblDxInfo: TLabel;
    FDxAll, FDxRows: TDxRows;
    FDxBands: TStringList;
    FDxDirty: Boolean;
    FDxConf: Integer;
    btnExport, btnImport: TWButton;
    dlgSave: TSaveDialog;
    dlgOpen: TOpenDialog;
    FTimer, FStartTimer, FLookupTimer: TTimer;
    FLookupBusy: Boolean;
    FReady: Boolean;  { construction finished: window size/position may be set }
    FQsos: TQsoArray;            { the Wavelog log, newest first }
    FFS: TFormatSettings;
    FLogLoaded: Boolean;
    FStationIds, FStationNames, FStationGrids: TStringList;
    FAutoName, FAutoQth, FAutoLoc: string;  { what was filled in automatically }
    FLoadingStations: Boolean;
    FSeenDxcc, FSeenDxccBand, FSeenGrid, FSeenGridBand: TStringList;
    FLookup: TLookupInfo;
    FLookupCall: string;
    { entry page }
    fCall, fFreq, fRstS, fRstR, fName: TWField;
    fQth, fLoc, fPower, fComment, fDate, fTime: TWField;
    chMode, chStation, chTime: TWChips;
    btnSave, btnClear: TWButton;
    lblStatus: TWNote;
    Pills: TWPills;          { callsign information under the form }
    Grey: TGreyLine;         { day / night map right of the form (wide window) }
    ProfBtn: array[0..3] of TWButton;  { QRZ, HamQTH, eQSL, Club Log for the callsign }
    FGreyMin: Integer;       { minute of the last grey line update }
    FSolarSec: Integer;      { seconds since the band conditions were asked }
    RecentWrap: TPanel;      { recent QSOs / QSOs with the callsign, under the card }
    lblRecent: TLabel;
    RecentGrid: TDrawGrid;
    FRecent: array of Integer;  { rows of RecentGrid -> index in FQsos (-1 = not in the log) }
    FRecentQ: TQsoArray;        { rows of RecentGrid }
    FSessQ: TQsoArray;          { QSOs logged since the program started, newest first }
    FRecentCall: string;
    { log page }
    btnRefresh: TWButton;
    lblLogInfo: TLabel;
    Grid: TDrawGrid;
    GridWrap: TPanel;
    Scroll: TWScroll;
    { settings page }
    chFav: TWChips;
    FFavBand: string;
    FFavW, FFullW: Integer;

    function MakePanel(AParent: TWinControl; ATag: Integer): TPanel;
    function MakeCard(AParent: TWinControl; AHeight: Integer): TWCard;
    function MakeLabel(AParent: TWinControl; const ACaption: string; ATag: Integer): TLabel;
    function MakeButton(AParent: TWinControl; const ATitle: string;
      AX, AY, AW, AH: Integer; APrimary: Boolean; AClick: TNotifyEvent): TWButton;
    function MakeField(AParent: TWinControl; const ATitle: string;
      AX, AY, AW: Integer): TWField;
    function MakeChips(AParent: TWinControl; const ATitle, AItems: string;
      AX, AY, AW: Integer): TWChips;

    procedure BuildChrome;
    procedure BuildEntry;
    procedure BuildLog;
    procedure BuildStats;
    procedure Recolor(AParent: TWinControl);
    procedure ApplyAll;
    procedure ShowPage(AIndex: Integer);
    procedure SetStatus(ALabel: TLabel; const AMsg: string; AGood: Boolean); overload;
    procedure SetStatus(ANote: TWNote; const AMsg: string; AGood: Boolean); overload;
    procedure UpdateModeChips(const ABand: string);
    procedure AutoFill(const AName, AQth, AGrid: string);
    procedure FillFromLog(const ACall: string);
    procedure StationGridToCfg(AOldIndex, ANewIndex: Integer);

    procedure NavClick(Sender: TObject);
    procedure TimerTick(Sender: TObject);
    procedure ClockPaint(Sender: TObject);
    procedure PlaceNav(AClockEnd: Integer);
    procedure DoBeep(AKind: TBeep; const AKey: string);
    procedure UpdChecked(const R: TUpdResult);
    procedure ShowUpdate;
    procedure VerClick(Sender: TObject);
    procedure AppException(Sender: TObject; E: Exception);
    procedure StartupTick(Sender: TObject);
    procedure LookupTick(Sender: TObject);
    procedure AuthorClick(Sender: TObject);
    procedure AuthorEnter(Sender: TObject);
    procedure AuthorLeave(Sender: TObject);
    procedure FootPaint(Sender: TObject);
    procedure NetState(AOk: Boolean);
    procedure ThemeClick(Sender: TObject);
    procedure ModeChange(Sender: TObject);
    procedure BandChange(Sender: TObject);
    procedure CompactClick(Sender: TObject);
    procedure ExportClick(Sender: TObject);
    procedure ImportClick(Sender: TObject);
    procedure CsvClick(Sender: TObject);
    procedure EditClick(Sender: TObject);
    procedure DeleteClick(Sender: TObject);
    procedure GridDblClick(Sender: TObject);
    procedure GridKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure OnStations(AJob: TNetJob);
    procedure OnFetch(AJob: TNetJob);
    procedure OnLookup(AJob: TNetJob);
    procedure OnPosted(AJob: TNetJob);
    procedure OnEdited(AJob: TNetJob);
    procedure OnImportProgress(AJob: TNetJob);
    procedure OnImported(AJob: TNetJob);
    procedure BeginModal;
    procedure EndModal;
    procedure RestoreWindow;
    procedure SaveWindow;
    procedure StepBand(ADelta: Integer);
    procedure StepMode(ADelta: Integer);
    function SelectedQso(out AIndex: Integer): Boolean;
    function ServerReady: Boolean;
    procedure StatPaint(Sender: TObject);
    procedure BuildMap;
    procedure UpdateMap;
    procedure GeoLoaded(Sender: TObject);
    procedure GeoProgress(Sender: TObject);
    function MapDataDir: string;
    procedure MapBandChange(Sender: TObject);
    procedure MapOptChange(Sender: TObject);
    procedure MapReliefChange(Sender: TObject);
    procedure ReliefLoaded(Sender: TObject);
    procedure MapZoomIn(Sender: TObject);
    procedure MapZoomOut(Sender: TObject);
    procedure MapWorld(Sender: TObject);
    procedure MapHome(Sender: TObject);
    procedure MapHover(Sender: TObject);
    procedure MapInfoPaint(Sender: TObject);
    procedure LocToQth;
    { local logbook (mode without a Wavelog server) }
    procedure OpenLocal;
    procedure SelectLocalStation(AIndex: Integer);
    procedure LocalReload;
    procedure ApplyLog(const AQ: TQsoArray; const AMsg: string);
    procedure CtyLoaded(Sender: TObject);
    function CanEdit: Boolean;
    function LocalLookup(const ACall, ADate: string; out AInfo: TLookupInfo): Boolean;
    procedure PeriodChange(Sender: TObject);
    procedure ViewChange(Sender: TObject);
    procedure DxRebuild;
    procedure DxFilter(Sender: TObject);
    procedure DxDrawCell(Sender: TObject; aCol, aRow: Integer; aRect: TRect; aState: TGridDrawState);
    procedure DxResize(Sender: TObject);
    procedure DxScrollChange(Sender: TObject);
    procedure DxTopChanged(Sender: TObject);
    procedure DxUpdateScroll;
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure TimeModeChange(Sender: TObject);
    procedure StationChange(Sender: TObject);
    procedure HintChange(Sender: TObject);
    procedure LayoutFixChange(Sender: TObject);
    procedure PowerExit(Sender: TObject);
    procedure FormCloseEv(Sender: TObject; var CloseAction: TCloseAction);
    procedure CallExit(Sender: TObject);
    procedure EntryKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure SaveQsoClick(Sender: TObject);
    procedure ClearClick(Sender: TObject);
    procedure RefreshClick(Sender: TObject);
    procedure SettingsClick(Sender: TObject);
    procedure FavChange(Sender: TObject);
    procedure RebuildBandChips;
    procedure LayoutEntry;
    procedure FitWindow;
    procedure ClearAfterQso;
    function OnTop: Boolean;
    procedure WinStateChange(Sender: TObject);
    function BandFreq(const ABand, AMode: string): string;
    procedure GridDrawCell(Sender: TObject; aCol, aRow: Integer;
      aRect: TRect; aState: TGridDrawState);
    procedure GridResize(Sender: TObject);
    procedure GridTopChanged(Sender: TObject);
    procedure ScrollChange(Sender: TObject);

    procedure ClearEntry;
    procedure ApplyCompact;
    procedure ApplyRstDefaults;
    procedure SyncBandChip;
    procedure RememberEntry;
    procedure LoadStations;
    procedure RebuildSets;
    procedure UpdateHints;
    procedure RecentFill;
    procedure EntryResize(Sender: TObject);
    procedure PlaceGrey;
    procedure ProfileClick(Sender: TObject);
    function MyCallsign: string;
    procedure SolarLoaded(Sender: TObject);
    procedure UpdateBandMarks;
    procedure RecentDrawCell(Sender: TObject; aCol, aRow: Integer; aRect: TRect;
      aState: TGridDrawState);
    procedure RecentDblClick(Sender: TObject);
    procedure RecentResize(Sender: TObject);
    procedure UpdateApiLabel;
    procedure UpdateScroll;
    function ParseFreq: Double;
    function ParseManual(out AD, AT: string): Boolean;
    function CellText(ACol, ARow: Integer): string;
  public
    constructor Create(TheOwner: TComponent); override;
    destructor Destroy; override;
  end;

var
  MainForm: TMainForm;

implementation

const
  ProfNames: array[0..3] of string = ('QRZ', 'HamQTH', 'eQSL', 'Club Log');

{ ---------- small helpers ---------- }

function FmtDate(const S: string): string;
begin
  if Length(S) = 8 then
    Result := Copy(S, 1, 4) + '-' + Copy(S, 5, 2) + '-' + Copy(S, 7, 2)
  else
    Result := S;
end;

function FmtTime(const S: string): string;
begin
  if Length(S) >= 4 then
    Result := Copy(S, 1, 2) + ':' + Copy(S, 3, 2)
  else
    Result := S;
end;

function DateLine(D: TDateTime; AWithWeekday: Boolean): string;
const
  Days: array[1..7] of string = ('Sunday', 'Monday', 'Tuesday', 'Wednesday',
    'Thursday', 'Friday', 'Saturday');
  Months: array[1..12] of string = ('January', 'February', 'March', 'April',
    'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December');
var
  Y, M, Dd: Word;
begin
  DecodeDate(D, Y, M, Dd);
  Result := IntToStr(Dd) + ' ' + Tr(Months[M]);
  if AWithWeekday then
    Result := Tr(Days[DayOfWeek(D)]) + ', ' + Result + ' ' + IntToStr(Y);
end;

{ Converts Cyrillic letters to the Latin letters that sit on the same keys
  (JCUKEN -> QWERTY), so a callsign typed with the wrong keyboard layout still works.
  Works on UTF-8 bytes; code points are written as numbers on purpose. }

function TzText: string;
var
  Mins: Integer;
  Sg: string;
begin
  Mins := Round((Now - LocalTimeToUniversal(Now)) * 1440);
  if Mins < 0 then Sg := '-' else Sg := '+';
  Mins := Abs(Mins);
  Result := 'UTC' + Sg + Format('%.2d:%.2d', [Mins div 60, Mins mod 60]);
end;

{ ---------- construction helpers ---------- }

function TMainForm.MakePanel(AParent: TWinControl; ATag: Integer): TPanel;
begin
  Result := TPanel.Create(Self);
  Result.Parent := AParent;
  Result.BevelOuter := bvNone;
  Result.Caption := '';
  Result.ParentBackground := False;
  Result.Tag := ATag;  { 0 = background, 1 = header, 2 = card, 3 = divider }
end;

function TMainForm.MakeCard(AParent: TWinControl; AHeight: Integer): TWCard;
begin
  Result := TWCard.Create(Self);
  Result.Parent := AParent;
  Result.Tag := 2;
  Result.Align := alTop;
  Result.Height := AHeight + 2 * CardPad;
  Result.BorderSpacing.Around := 20;
end;

function TMainForm.MakeLabel(AParent: TWinControl; const ACaption: string;
  ATag: Integer): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := AParent;
  Result.Caption := ACaption;
  Result.Tag := ATag;  { 0 = text, 1 = dim }
end;

function TMainForm.MakeButton(AParent: TWinControl; const ATitle: string;
  AX, AY, AW, AH: Integer; APrimary: Boolean; AClick: TNotifyEvent): TWButton;
begin
  if AParent is TWCard then
  begin
    Inc(AX, CardPad);
    Inc(AY, CardPad);
  end;
  Result := TWButton.Create(Self);
  Result.Parent := AParent;
  Result.OnHeader := (AParent = pnlHeader) or (AParent = pnlClock);
  Result.SetBounds(AX, AY, AW, AH);
  Result.Title := ATitle;
  Result.Primary := APrimary;
  Result.OnClick := AClick;
end;

function TMainForm.MakeField(AParent: TWinControl; const ATitle: string;
  AX, AY, AW: Integer): TWField;
begin
  if AParent is TWCard then
  begin
    Inc(AX, CardPad);
    Inc(AY, CardPad);
  end;
  Result := TWField.Create(Self);
  Result.Parent := AParent;
  Result.SetBounds(AX, AY, AW, 54);
  Result.Title := ATitle;
  Result.Bold := True;  { main window: bold title and text }
end;

function TMainForm.MakeChips(AParent: TWinControl; const ATitle, AItems: string;
  AX, AY, AW: Integer): TWChips;
begin
  if AParent is TWCard then
  begin
    Inc(AX, CardPad);
    Inc(AY, CardPad);
  end;
  Result := TWChips.Create(Self);
  Result.Parent := AParent;
  Result.SetBounds(AX, AY, AW, 54);
  Result.Title := ATitle;
  Result.TitleBold := True;  { main window: bold titles, easier to read }
  { only the comma separates items: "Всё время" stays one chip }
  Result.Items.Delimiter := ',';
  Result.Items.StrictDelimiter := True;
  if AItems <> '' then
    Result.Items.DelimitedText := AItems;
end;

procedure TMainForm.SetStatus(ANote: TWNote; const AMsg: string; AGood: Boolean);
begin
  if AGood then ANote.ShowMsg(AMsg, 1) else ANote.ShowMsg(AMsg, 2);
end;

procedure TMainForm.SetStatus(ALabel: TLabel; const AMsg: string; AGood: Boolean);
begin
  ALabel.Caption := AMsg;
  if AGood then
    ALabel.Font.Color := Theme.Good
  else
    ALabel.Font.Color := Theme.Bad;
end;

{ ---------- form ---------- }

constructor TMainForm.Create(TheOwner: TComponent);
begin
  inherited CreateNew(TheOwner);
  FFS := DefaultFormatSettings;
  FFS.DecimalSeparator := '.';

  FStationIds := TStringList.Create;
  FStationNames := TStringList.Create;
  FStationGrids := TStringList.Create;
  FSeenDxcc := TStringList.Create;
  FSeenDxccBand := TStringList.Create;
  FSeenGrid := TStringList.Create;
  FSeenGridBand := TStringList.Create;
  FSeenGridBand.Sorted := True;
  FSeenGridBand.Duplicates := dupIgnore;
  FSeenDxcc.Sorted := True;
  FSeenDxcc.Duplicates := dupIgnore;
  FSeenDxccBand.Sorted := True;
  FSeenDxccBand.Duplicates := dupIgnore;
  FSeenGrid.Sorted := True;
  FSeenGrid.Duplicates := dupIgnore;

  Caption := AppName;
  { the icon is linked into the exe; if this widgetset did not pick it up,
    take a copy from icons/ next to the program (if someone put it there) }
  if Application.Icon.Empty and
    FileExists(ExtractFilePath(ParamStr(0)) + 'icons' + PathDelim + 'WavelogDesktop.ico') then
  try
    Application.Icon.LoadFromFile(ExtractFilePath(ParamStr(0)) + 'icons' + PathDelim + 'WavelogDesktop.ico');
  except
  end;
  Position := poScreenCenter;
  ClientWidth := Sc(1100);
  ClientHeight := Sc(700);
  FFullH := Height;
  FFullW := Width;
  FNormL := NoPos;
  FNormT := NoPos;
  FStats := TStatsData.Create;
  FDxBands := TStringList.Create;
  FDxDirty := True;
  FStatsDirty := True;
  FDxDirty := True;
  Constraints.MinWidth := Sc(1100);
  Constraints.MinHeight := Sc(600);
  DoubleBuffered := True;
  OnClose := @FormCloseEv;
  KeyPreview := True;
  OnKeyDown := @FormKeyDown;
  dlgSave := TSaveDialog.Create(Self);
  dlgSave.Filter := 'ADIF (*.adi;*.adif)|*.adi;*.adif|*.*|*.*';
  dlgSave.DefaultExt := 'adi';
  dlgSave.Options := [ofOverwritePrompt];
  dlgOpen := TOpenDialog.Create(Self);
  dlgOpen.Filter := 'ADIF (*.adi;*.adif)|*.adi;*.adif|*.*|*.*';
  dlgOpen.Options := [ofFileMustExist];
  if UIFontName <> 'default' then Font.Name := UIFontName;
  Font.Size := 10;

  BuildChrome;
  BuildEntry;
  BuildLog;
  BuildStats;
  { everything above is laid out for 100 %; one pass scales it to UIScale }
  ScaleForm(Self);
  Grid.DefaultRowHeight := Sc(30);
  DxGrid.DefaultRowHeight := Sc(30);
  RecentGrid.DefaultRowHeight := Sc(30);
  RebuildBandChips;  { measures chip widths with the scaled fonts }
  ApplyAll;
  UpdateApiLabel;
  MapRussian := (Cfg.Lang = 'ru');
  MapLoadingText := Tr('Loading map data ...');
  MapTxtLoading := Tr('Loading map data ...');
  MapTxtPrepare := Tr('Preparing map data ...');
  MapTxtBorders := Tr('Downloading country borders: %d%%');
  MapTxtTowns := Tr('Downloading towns: %d%%');
  MapTxtRelief := Tr('Downloading the relief layer: %d%%');
  MapTxtReliefPrepare := Tr('Preparing the relief layer ...');
  MapTxtReliefFail := Tr('Relief layer not available');
  GeoStartLoading(MapDataDir, @GeoLoaded, @GeoProgress);
  RefreshAutostart;
  FReady := True;
  RestoreWindow;
  ApplyCompact;
  OnWindowStateChange := @WinStateChange;
  ShowPage(0);

  FTimer := TTimer.Create(Self);
  FTimer.Interval := 1000;
  FTimer.OnTimer := @TimerTick;
  TimerTick(nil);

  Application.OnException := @AppException;
  SolarStart(@SolarLoaded);  { band conditions (hamqsl.com) }
  if Trim(Cfg.UpdateUrl) <> '' then
    UpdStartCheck(Cfg.UpdateUrl, AppVersion, @UpdChecked);

  { network work (stations, log) starts a moment after the window is shown }
  { country lookup starts by itself after a short typing pause }
  FLookupTimer := TTimer.Create(Self);
  FLookupTimer.Enabled := False;
  FLookupTimer.Interval := 700;
  FLookupTimer.OnTimer := @LookupTick;

  FStartTimer := TTimer.Create(Self);
  FStartTimer.Interval := 300;
  FStartTimer.OnTimer := @StartupTick;
end;

destructor TMainForm.Destroy;
begin
  NetShutdown;  { no more callbacks into this (soon freed) form }
  FStationIds.Free;
  FStationNames.Free;
  FStationGrids.Free;
  FSeenDxcc.Free;
  FSeenDxccBand.Free;
  FSeenGrid.Free;
  FSeenGridBand.Free;
  FStats.Free;
  FDxBands.Free;
  inherited Destroy;
end;

procedure TMainForm.BuildChrome;
var
  I: Integer;
begin
  { footer first (alBottom), then header (alTop), then body (alClient) }
  pnlFooter := MakePanel(Self, 2);
  pnlFooter.Align := alBottom;
  pnlFooter.Height := 30;

  { "Author: UK8APK, 73!" - only the callsign is the link. The three labels sit
    left to right in a small box on the right of the footer. }
  AuthBox := MakePanel(pnlFooter, 2);
  AuthBox.Align := alRight;
  AuthBox.AutoSize := True;
  AuthBox.BorderSpacing.Right := 16;
  lblAuthorT := MakeLabel(AuthBox, Tr('Author') + ': ', 1);
  lblAuthorT.AutoSize := True;
  lblAuthorT.Left := 0;
  lblAuthorT.Align := alLeft;
  lblAuthorT.Layout := tlCenter;
  lblAuthor := MakeLabel(AuthBox, 'UK8APK', 1);
  lblAuthor.AutoSize := True;
  lblAuthor.Left := 200;
  lblAuthor.Align := alLeft;
  lblAuthor.Hint := 'https://www.qrz.ru/db/UK8APK';
  lblAuthor.ShowHint := True;
  lblAuthor.OnMouseEnter := @AuthorEnter;
  lblAuthor.OnMouseLeave := @AuthorLeave;
  lblAuthor.Layout := tlCenter;
  lblAuthor.Cursor := crHandPoint;
  lblAuthor.OnClick := @AuthorClick;
  lbl73 := MakeLabel(AuthBox, ', 73!', 1);
  lbl73.AutoSize := True;
  lbl73.Left := 400;
  lbl73.Align := alLeft;
  lbl73.Layout := tlCenter;

  lblVer := MakeLabel(pnlFooter, AppName + ' ' + AppVersion, 1);
  lblVer.Align := alLeft;
  lblVer.AutoSize := True;
  lblVer.Layout := tlCenter;
  lblVer.OnClick := @VerClick;
  lblVer.BorderSpacing.Left := 16;

  { footer centre: server, API, station, log size, last update - with a
    coloured dot: green = connected, red = no connection, grey = waiting }
  FootBox := TPaintBox.Create(Self);
  FootBox.Parent := pnlFooter;
  FootBox.Align := alClient;
  FootBox.OnPaint := @FootPaint;

  pnlHeader := MakePanel(Self, 1);
  pnlHeader.Align := alTop;
  pnlHeader.Height := 76;

  { left: big UTC clock, divider, big local clock - each with a date line below
    (painted: the tags sit right after the digits whatever the font is) }
  ClockBox := TPaintBox.Create(Self);
  ClockBox.Parent := pnlHeader;
  ClockBox.SetBounds(0, 0, 490, 76);
  ClockBox.OnPaint := @ClockPaint;

  { middle: page tabs }
  NavBtn[0] := MakeButton(pnlHeader, Tr('Logging'), 456, 21, 78, 34, False, @NavClick);
  NavBtn[0].Tag := 0;
  NavBtn[1] := MakeButton(pnlHeader, Tr('Log'), 540, 21, 82, 34, False, @NavClick);
  NavBtn[1].Tag := 1;
  NavBtn[3] := MakeButton(pnlHeader, Tr('Statistics'), 628, 21, 104, 34, False, @NavClick);
  NavBtn[3].Tag := 3;
  NavBtn[4] := MakeButton(pnlHeader, Tr('Map'), 738, 21, 72, 34, False, @NavClick);
  NavBtn[4].Tag := 4;

  { right: theme switch + settings }
  pnlClock := MakePanel(pnlHeader, 1);
  pnlClock.Align := alRight;
  pnlClock.Width := 240;
  pnlClock.BorderSpacing.Right := 16;

  btnTheme := MakeButton(pnlClock, '', 0, 18, 44, 40, False, @ThemeClick);
  btnTheme.Icon := wiMoon;
  btnTheme.Hint := Tr('Theme');
  btnTheme.ShowHint := True;

  btnCompact := MakeButton(pnlClock, '', 52, 18, 44, 40, False, @CompactClick);
  btnCompact.Icon := wiCompact;
  btnCompact.Hint := Tr('Compact mode');
  btnCompact.ShowHint := True;

  NavBtn[2] := MakeButton(pnlClock, Tr('Settings'), 104, 18, 136, 40, False, @SettingsClick);
  NavBtn[2].Tag := 2;
  NavBtn[2].Icon := wiGear;

  pnlBody := MakePanel(Self, 0);
  pnlBody.Align := alClient;

  for I := 0 to 4 do
  begin
    Pages[I] := MakePanel(pnlBody, 0);
    Pages[I].Align := alClient;
    Pages[I].Visible := False;
  end;
end;

procedure TMainForm.BuildEntry;
var
  Card: TWCard;
  I: Integer;
begin
  { alTop controls stack with the LAST created on top, so the status line
    (which must sit under the card) is created first }
  lblStatus := TWNote.Create(Self);
  lblStatus.Parent := Pages[0];
  lblStatus.Align := alTop;
  lblStatus.Height := 36;
  lblStatus.BorderSpacing.Left := 20;
  lblStatus.BorderSpacing.Right := 20;
  lblStatus.IdleText := Tr('Ready. Enter - log the QSO, Esc - clear, F1 - hot keys');

  Card := MakeCard(Pages[0], 442);
  FEntryCard := Card;
  Card.OnResize := @EntryResize;

  { row 1 }
  fCall := MakeField(Card, Tr('Callsign'), 20, 18, 230);
  fCall.Edit.CharCase := ecUpperCase;
  fCall.Edit.Font.Size := 14;
  fFreq := MakeField(Card, Tr('Frequency, MHz'), 262, 18, 140);
  fRstS := MakeField(Card, Tr('RST sent'), 414, 18, 84);
  fRstR := MakeField(Card, Tr('RST rcvd'), 510, 18, 84);
  fName := MakeField(Card, Tr('Name'), 606, 18, 230);
  { profile pages of the callsign: square buttons with the sites' icons right of "Name" }
  for I := 0 to 3 do
  begin
    ProfBtn[I] := MakeButton(Card, '', 0, 0, 34, 34, False, @ProfileClick);
    ProfBtn[I].Tag := I;
    ProfBtn[I].Picture := ProfIcon(I);
    if ProfBtn[I].Picture = nil then ProfBtn[I].Title := Copy(ProfNames[I], 1, 3);
    ProfBtn[I].ShowHint := True;
    ProfBtn[I].Hint := Format(Tr('Open the profile of the callsign on %s'), [ProfNames[I]]);
  end;

  { row 2 }
  chMode := MakeChips(Card, Tr('Mode'), 'SSB,CW,FT8,FT4,FM,AM,RTTY,PSK31', 20, 88, 700);
  if chMode.Items.IndexOf(Cfg.Mode) >= 0 then
    chMode.SelectSilent(chMode.Items.IndexOf(Cfg.Mode));
  chMode.OnChange := @ModeChange;

  { row 3: frequency presets (a click puts the calling frequency of band + mode) }
  { bands chosen in Settings; positions are set by LayoutEntry }
  chBand := MakeChips(Card, Tr('Bands'), '', 20, 158, 816);
  chBand.FireSame := True;
  chBand.OnChange := @BandChange;
  { calling + frequently used frequencies of the current band }
  chFav := MakeChips(Card, '', '', 20, 228, 300);
  chFav.FireSame := True;
  chFav.OnChange := @FavChange;

  { row 4 }
  fQth := MakeField(Card, Tr('QTH'), 20, 228, 200);
  fLoc := MakeField(Card, Tr('Locator'), 232, 228, 110);
  fLoc.Edit.CharCase := ecUpperCase;
  fPower := MakeField(Card, Tr('Power, W'), 354, 228, 100);
  fComment := MakeField(Card, Tr('Comment'), 466, 228, 370);

  { row 5: station profile, time source, manual date/time }
  chStation := MakeChips(Card, Tr('Station profile'), '', 20, 298, 380);
  chStation.Items.Add('ID ' + Cfg.StationId);
  chStation.OnChange := @StationChange;
  chStation.DropDown := True;
  chTime := MakeChips(Card, Tr('Time (UTC)'), Tr('Now') + ',' + Tr('Manual'), 420, 298, 190);
  chTime.OnChange := @TimeModeChange;
  { wide enough for the date in the bold font of Windows XP too }
  fDate := MakeField(Card, Tr('Date'), 622, 298, 150);
  fTime := MakeField(Card, Tr('Time'), 784, 298, 104);
  fDate.Edit.ReadOnly := True;
  fTime.Edit.ReadOnly := True;

  { row 6: buttons + hints (ApplyCompact moves them up in compact mode) }
  btnSave := MakeButton(Card, Tr('Log QSO'), 20, 376, 170, 44, True, @SaveQsoClick);
  btnClear := MakeButton(Card, Tr('Clear'), 202, 376, 100, 44, False, @ClearClick);

  Grey := TGreyLine.Create(Self);
  Grey.Parent := Card;
  Grey.Visible := False;
  Grey.Title := Tr('Grey line');

  Pills := TWPills.Create(Self);
  Pills.Parent := Card;
  Pills.SetBounds(20, 376, 816, 74);
  Pills.EmptyText := Tr('Type a callsign - information about it appears here');

  { under the card: recent QSOs, or the QSOs with the typed callsign }
  RecentWrap := MakePanel(Pages[0], 0);
  RecentWrap.Align := alClient;
  RecentWrap.BorderSpacing.Left := 20;
  RecentWrap.BorderSpacing.Right := 20;
  RecentWrap.BorderSpacing.Bottom := 16;
  lblRecent := MakeLabel(RecentWrap, Format(Tr('This session: %d QSO'), [0]), 1);
  lblRecent.Align := alTop;
  lblRecent.AutoSize := False;
  lblRecent.Height := 28;
  lblRecent.Layout := tlCenter;
  lblRecent.Font.Style := [fsBold];
  RecentGrid := TDrawGrid.Create(Self);
  RecentGrid.Parent := RecentWrap;
  RecentGrid.Align := alClient;
  RecentGrid.BorderStyle := bsNone;
  RecentGrid.FixedCols := 0;
  RecentGrid.FixedRows := 1;
  RecentGrid.ColCount := 8;
  RecentGrid.RowCount := 1;
  RecentGrid.DefaultRowHeight := 30;
  RecentGrid.GridLineWidth := 0;
  RecentGrid.Options := [goRowSelect, goThumbTracking];
  RecentGrid.ScrollBars := ssAutoVertical;
  RecentGrid.DefaultDrawing := False;
  RecentGrid.ColWidths[0] := Sc(110);
  RecentGrid.ColWidths[1] := Sc(70);
  RecentGrid.ColWidths[2] := Sc(130);
  RecentGrid.ColWidths[3] := Sc(100);
  RecentGrid.ColWidths[4] := Sc(80);
  RecentGrid.ColWidths[5] := Sc(110);
  RecentGrid.ColWidths[6] := Sc(190);
  RecentGrid.ColWidths[7] := Sc(220);
  RecentGrid.OnDrawCell := @RecentDrawCell;
  RecentGrid.OnDblClick := @RecentDblClick;
  RecentGrid.OnResize := @RecentResize;

  fRstS.Value := '59';
  fRstR.Value := '59';
  fPower.Value := Cfg.Power;
  { remember last frequency + mode between runs }
  fFreq.Value := Cfg.Freq;
  ApplyRstDefaults;
  RebuildBandChips;

  fCall.Edit.OnKeyDown := @EntryKeyDown;
  fFreq.Edit.OnKeyDown := @EntryKeyDown;
  fRstS.Edit.OnKeyDown := @EntryKeyDown;
  fRstR.Edit.OnKeyDown := @EntryKeyDown;
  fName.Edit.OnKeyDown := @EntryKeyDown;
  fQth.Edit.OnKeyDown := @EntryKeyDown;
  fLoc.Edit.OnKeyDown := @EntryKeyDown;
  fPower.Edit.OnKeyDown := @EntryKeyDown;
  fComment.Edit.OnKeyDown := @EntryKeyDown;
  fDate.Edit.OnKeyDown := @EntryKeyDown;
  fTime.Edit.OnKeyDown := @EntryKeyDown;

  fCall.NumMode := nmCall;
  fLoc.NumMode := nmLoc;
  fFreq.NumMode := nmFreq;
  fRstS.NumMode := nmRst;
  fRstR.NumMode := nmRst;
  fPower.NumMode := nmFreq;
  fDate.NumMode := nmDate;
  fTime.NumMode := nmTime;
  fCall.OnChange := @LayoutFixChange;
  fLoc.OnChange := @LayoutFixChange;
  fFreq.OnChange := @HintChange;
  fCall.OnLeave := @CallExit;
  fPower.OnLeave := @PowerExit;
end;

procedure TMainForm.BuildLog;
var
  Bar, Wrap: TPanel;
begin
  Bar := MakePanel(Pages[1], 0);
  Bar.Align := alTop;
  Bar.Height := 80;

  btnRefresh := MakeButton(Bar, Tr('Refresh'), 20, 12, 140, 34, True, @RefreshClick);
  btnExport := MakeButton(Bar, Tr('Export ADIF'), 172, 12, 150, 34, False, @ExportClick);
  btnImport := MakeButton(Bar, Tr('Import ADIF'), 334, 12, 150, 34, False, @ImportClick);
  btnCsv := MakeButton(Bar, Tr('Export CSV'), 496, 12, 140, 34, False, @CsvClick);
  btnEdit := MakeButton(Bar, Tr('Edit'), 660, 12, 130, 34, False, @EditClick);
  btnDelete := MakeButton(Bar, Tr('Delete'), 802, 12, 120, 34, False, @DeleteClick);
  lblLogInfo := MakeLabel(Bar, '', 1);
  lblLogInfo.AutoSize := False;
  lblLogInfo.SetBounds(20, 50, 1040, 26);
  lblLogInfo.Layout := tlCenter;

  Wrap := MakePanel(Pages[1], 0);
  Wrap.Align := alClient;
  Wrap.BorderSpacing.Left := 20;
  Wrap.BorderSpacing.Right := 20;
  Wrap.BorderSpacing.Bottom := 20;
  GridWrap := Wrap;
  Wrap.OnResize := @GridResize;

  Scroll := TWScroll.Create(Self);
  Scroll.Parent := Wrap;
  Scroll.Align := alRight;
  Scroll.Width := 12;
  Scroll.BorderSpacing.Left := 8;
  Scroll.OnChange := @ScrollChange;

  Grid := TDrawGrid.Create(Self);
  Grid.Parent := Wrap;
  Grid.Align := alClient;
  Grid.BorderStyle := bsNone;
  Grid.FixedCols := 0;
  Grid.FixedRows := 1;
  Grid.ColCount := 8;
  Grid.RowCount := 1;
  Grid.DefaultRowHeight := 30;
  Grid.GridLineWidth := 0;
  Grid.Options := [goRowSelect, goThumbTracking];
  Grid.ScrollBars := ssNone;  { we draw our own thin scrollbar (Scroll) }
  Grid.DefaultDrawing := False;
  Grid.ColWidths[0] := Sc(110);
  Grid.ColWidths[1] := Sc(70);
  Grid.ColWidths[2] := Sc(130);
  Grid.ColWidths[3] := Sc(100);
  Grid.ColWidths[4] := Sc(80);
  Grid.ColWidths[5] := Sc(110);
  Grid.ColWidths[6] := Sc(190);
  Grid.ColWidths[7] := Sc(220);
  Grid.OnDrawCell := @GridDrawCell;
  Grid.OnTopLeftChanged := @GridTopChanged;
  Grid.OnDblClick := @GridDblClick;
  Grid.OnKeyDown := @GridKeyDown;
end;

procedure TMainForm.UpdateApiLabel;
begin
  if FootBox <> nil then FootBox.Invalidate;
  { editing / deleting exist only in API v2 }
  if btnEdit <> nil then
  begin
    btnEdit.Visible := CanEdit;
    btnDelete.Visible := CanEdit;
  end;
end;

procedure TMainForm.NetState(AOk: Boolean);
begin
  if AOk then FNetState := 1 else FNetState := 2;
  if FootBox <> nil then FootBox.Invalidate;
end;

procedure TMainForm.FootPaint(Sender: TObject);
const
  FootSep = '  '#$C2#$B7'  ';   { middle dot in UTF-8 }
var
  C: TCanvas;
  S, Host: string;
  Dot: TColor;
  P, X, Y, W: Integer;
begin
  C := FootBox.Canvas;
  C.Font.Assign(lblAuthorT.Font);  { plain footer text (lblVer may be a bold link) }
  C.Brush.Style := bsSolid;
  C.Brush.Color := pnlFooter.Color;
  C.FillRect(Rect(0, 0, FootBox.Width, FootBox.Height));
  if Cfg.Offline then
  begin
    S := Tr('Local logbook (no server)');
    if DbReady then
    begin
      Dot := Theme.Good;
      if (chStation.ItemIndex >= 0) and (chStation.ItemIndex < chStation.Items.Count) then
        S := S + FootSep + chStation.Items[chStation.ItemIndex];
      S := S + FootSep + Format('%d QSO', [Length(FQsos)]) + FootSep + ExtractFileName(DbFileName);
    end
    else
    begin
      Dot := Theme.Bad;
      S := S + FootSep + Tr('database not available');
    end;
  end
  else if not ServerReady then
  begin
    S := Tr('Server not set up - open Settings');
    Dot := Theme.Warn;
  end
  else
  begin
    { https://wavelog.example.org/index.php -> wavelog.example.org }
    Host := Trim(Cfg.ServerUrl);
    P := Pos('://', Host);
    if P > 0 then Delete(Host, 1, P + 2);
    P := Pos('/', Host);
    if P > 0 then Host := Copy(Host, 1, P - 1);
    if UseV2 then S := 'API v2' else S := 'API v1';
    S := S + FootSep + Host;
    if (chStation <> nil) and (chStation.ItemIndex >= 0) and
       (chStation.ItemIndex < chStation.Items.Count) and (FStationIds.Count > 0) then
      S := S + FootSep + chStation.Items[chStation.ItemIndex];
    case FNetState of
      1:
        begin
          Dot := Theme.Good;
          if FLogLoaded then
            S := S + FootSep + Format(Tr('%d QSO, updated %s'),
              [Length(FQsos), FormatDateTime('hh:nn', FLastSync)]);
        end;
      2:
        begin
          Dot := Theme.Bad;
          S := S + FootSep + Tr('no connection');
          if FNetErr <> '' then S := S + ' (' + FNetErr + ')';
          if FRetryIn > 0 then S := S + FootSep + Format(Tr('next try in %d s'), [FRetryIn]);
        end;
    else
      Dot := Theme.Dim;
      S := S + FootSep + Tr('connecting ...');
    end;
  end;
  { centred: dot + text }
  W := Sc(14) + C.TextWidth(S);
  X := (FootBox.Width - W) div 2;
  if X < 0 then X := 0;
  Y := FootBox.Height div 2;
  C.Pen.Color := Dot;
  C.Brush.Color := Dot;
  C.Ellipse(X, Y - Sc(4), X + Sc(8), Y + Sc(4));
  C.Brush.Style := bsClear;
  C.Font.Color := Theme.Dim;
  C.TextOut(X + Sc(14), Y - C.TextHeight(S) div 2, S);
  C.Brush.Style := bsSolid;
end;

{ ---------- theme ---------- }

procedure TMainForm.Recolor(AParent: TWinControl);
var
  I: Integer;
  C: TControl;
  Prev: Boolean;
begin
  for I := 0 to AParent.ControlCount - 1 do
  begin
    C := AParent.Controls[I];
    if C is TPanel then
    begin
      Prev := FInHead;
      if C = pnlHeader then FInHead := True;
      case C.Tag of
        1: TPanel(C).Color := Theme.Header;
        2: TPanel(C).Color := Theme.Card;
        3: if FInHead then TPanel(C).Color := Theme.HeadBorder
           else TPanel(C).Color := Theme.Border;
      else
        TPanel(C).Color := Theme.Bg;
      end;
      TPanel(C).Invalidate;
      Recolor(TPanel(C));
      FInHead := Prev;
    end
    else if C is TLabel then
    begin
      if C.Tag = 1 then
      begin
        if FInHead then TLabel(C).Font.Color := Theme.HeadDim
        else TLabel(C).Font.Color := Theme.Dim;
      end
      else
      begin
        if FInHead then TLabel(C).Font.Color := Theme.HeadText
        else TLabel(C).Font.Color := Theme.Text;
      end;
    end
    else if C is TWField then
      TWField(C).ApplyColors
    else
      C.Invalidate;
  end;
end;

procedure TMainForm.ApplyAll;
begin
  { the icon shows the theme you will switch TO }
  if ThemeDark then btnTheme.Icon := wiSun else btnTheme.Icon := wiMoon;
  Color := Theme.Bg;
  Recolor(Self);
  lblAuthor.Font.Color := Theme.Accent;  { looks like a link }
  if FUpd.Newer then lblVer.Font.Color := Theme.Accent;  { "new version" link }
  Grid.Color := Theme.Field;
  DxGrid.Color := Theme.Field;
  DxGrid.Invalidate;
  Grid.Invalidate;
  RecentGrid.Color := Theme.Bg;
  RecentGrid.Invalidate;
  Invalidate;
end;

procedure TMainForm.ShowPage(AIndex: Integer);
var
  I: Integer;
begin
  for I := 0 to 4 do
  begin
    Pages[I].Visible := (I = AIndex);
    NavBtn[I].Primary := (I = AIndex);
  end;
  if AIndex = 1 then UpdateScroll;
  if AIndex = 3 then StatBox.Invalidate;
  if AIndex = 4 then
  begin
    { the download failed earlier (no internet?) - try again now }
    if ((Geo = nil) or not Geo.Loaded) and not GeoBusy then
      GeoStartLoading(MapDataDir, @GeoLoaded, @GeoProgress);
    { the relief picture is big: it is fetched / loaded only when the map is used }
    if Cfg.MapRelief and (Relief = nil) and not ReliefBusy then
      ReliefStartLoading(MapDataDir, @ReliefLoaded, @GeoProgress);
    if FMapDirty then UpdateMap;
    MapView.Invalidate;
  end;
end;

{ ---------- network startup ---------- }

procedure TMainForm.StartupTick(Sender: TObject);
begin
  FStartTimer.Enabled := False;
  { the window exists now (for gtk2 the hint is kept after it is shown) }
  if OnTop then SetTopMost(Handle, True);
  if Cfg.Offline then
  begin
    OpenLocal;
    LocalReload;
    Exit;
  end;
  if not ServerReady then Exit;
  LoadStations;
  RefreshClick(nil);
end;

function TMainForm.ServerReady: Boolean;
begin
  Result := (not Cfg.Offline) and (Trim(Cfg.ServerUrl) <> '') and (Trim(Cfg.ApiKey) <> '');
end;

function TMainForm.CanEdit: Boolean;
begin
  Result := Cfg.Offline or UseV2;
end;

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
  A: Integer;
  N: string;
begin
  AInfo.Ok := False;
  AInfo.Country := '';
  AInfo.DxccId := 0;
  AInfo.Name := '';
  AInfo.Grid := '';
  AInfo.Qth := '';
  Result := (Cty <> nil) and Cty.Lookup(ACall, ADate, A, N);
  if Result then
  begin
    AInfo.Ok := True;
    AInfo.Country := N;
    AInfo.DxccId := A;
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

{ ---------- events ---------- }

procedure TMainForm.NavClick(Sender: TObject);
begin
  ShowPage((Sender as TWButton).Tag);
end;

{ startup check: only a newer version is worth a message }
procedure TMainForm.UpdChecked(const R: TUpdResult);
begin
  if not (R.Ok and R.Newer) then Exit;
  FUpd := R;
  { in the footer for good: "Wavelog Desktop 0.8.4  ->  new version 0.8.5", click = the window }
  lblVer.Caption := AppName + ' ' + AppVersion + '   ' + #$E2#$86#$92 + '   ' +
    Format(Tr('new version %s'), [R.Version]);
  lblVer.Font.Color := Theme.Accent;
  lblVer.Font.Style := [fsBold];
  lblVer.Cursor := crHandPoint;
  { the window once per version, unless "skip this version" was chosen }
  if R.Version <> Cfg.SkipVersion then FUpdPending := True;
end;

{ "A new version is available": download / later / skip this version }
procedure TMainForm.ShowUpdate;
var
  Msg, Notes: string;
  R: TModalResult;
begin
  if not FUpd.Newer then Exit;
  Notes := Trim(FUpd.Notes);
  if UTF8Length(Notes) > 600 then Notes := UTF8Copy(Notes, 1, 600) + ' ...';
  Msg := Format(Tr('A new version is available: %s'), [FUpd.Version]) + LineEnding +
    Format(Tr('You have: %s'), [AppVersion]);
  if Notes <> '' then Msg := Msg + LineEnding + LineEnding + Notes;
  BeginModal;
  try
    R := QuestionDlg(AppName, Msg, mtInformation,
      [mrYes, Tr('Download'), 'IsDefault', mrNo, Tr('Later'), mrIgnore, Tr('Skip this version')], 0);
  finally
    EndModal;
  end;
  case R of
    mrYes:
      if FUpd.Url <> '' then OpenURL(FUpd.Url)
      else OpenURL('https://github.com/vikto88/WavelogDesktop/releases');
    mrIgnore:
      begin
        Cfg.SkipVersion := FUpd.Version;
        SaveSettings;
      end;
  end;
end;

procedure TMainForm.VerClick(Sender: TObject);
begin
  if FUpd.Newer then ShowUpdate;
end;

{ unexpected errors go to errors.log as well (Settings - Service) }
procedure TMainForm.AppException(Sender: TObject; E: Exception);
var
  S: string;
  I: Integer;
  Frames: PCodePointer;
begin
  { where it happened: with line info in the build these are unit names and lines }
  S := E.ClassName + ': ' + E.Message + LineEnding + '  ' + BackTraceStrFunc(ExceptAddr);
  Frames := ExceptFrames;
  for I := 0 to ExceptFrameCount - 1 do
    S := S + LineEnding + '  ' + BackTraceStrFunc(Frames[I]);
  LogError(S);
  { one error often repeats on every repaint: one window, the rest only to the log }
  if (FLastExc > 0) and (Now - FLastExc < 5 / 86400) then Exit;
  FLastExc := Now;
  Application.ShowException(E);
  FLastExc := Now;
end;

procedure TMainForm.ClockPaint(Sender: TObject);
var
  C: TCanvas;
  X, TW, TH, GH, Y0, XDiv, WD: Integer;

  { big time + small tag on the same baseline + date below; returns the width }
  function Block(AX: Integer; const ATime, ATag, ADate: string; ATimeColor: TColor): Integer;
  var
    W: Integer;
  begin
    C.Font.Name := MonoFontName;
    C.Font.Size := Sc(22);
    C.Font.Style := [fsBold];
    C.Font.Color := ATimeColor;
    TW := C.TextWidth(ATime);
    TH := C.TextHeight('0');
    C.TextOut(AX, Y0, ATime);
    W := TW;
    C.Font.Name := UIFontName;
    C.Font.Size := Sc(10);
    C.Font.Style := [];
    C.Font.Color := Theme.HeadDim;
    GH := C.TextHeight('W');
    { baselines: about 80 % of the text height from the top }
    C.TextOut(AX + TW + Sc(8), Y0 + (TH * 4) div 5 - (GH * 4) div 5, ATag);
    Inc(W, Sc(8) + C.TextWidth(ATag));
    C.Font.Size := Sc(9);
    C.TextOut(AX, Y0 + TH + Sc(1), ADate);
    WD := C.TextWidth(ADate);
    if WD > W then W := WD;
    Result := W;
  end;

begin
  C := ClockBox.Canvas;
  C.Brush.Color := pnlHeader.Color;
  C.FillRect(ClockBox.ClientRect);
  C.Brush.Style := bsClear;
  Y0 := Sc(8);
  X := Sc(20);
  X := X + Block(X, FUtcT, 'UTC', FUtcD, Theme.HeadText);
  XDiv := X + Sc(20);
  C.Pen.Color := Theme.HeadBorder;
  C.Line(XDiv, Sc(14), XDiv, Sc(62));
  X := XDiv + Sc(22) + Block(XDiv + Sc(22), FLocT, Tr('Local'), FLocD, RGBToColor(176, 196, 240));
  C.Brush.Style := bsSolid;
  PlaceNav(X);
end;

{ page buttons right after the clocks: fonts differ (Linux fonts are wider),
  so the place is measured, not fixed }
procedure TMainForm.PlaceNav(AClockEnd: Integer);
var
  L, D, I: Integer;
begin
  L := Max(Sc(456), AClockEnd + Sc(28));
  D := L - NavBtn[0].Left;
  if D = 0 then Exit;
  for I := 0 to High(NavBtn) do
    if (I <> 2) and (NavBtn[I] <> nil) then  { 2 = Settings, on the right }
      NavBtn[I].Left := NavBtn[I].Left + D;
  ClockBox.Width := L;
  FNavShift := L - Sc(456);
  if not Cfg.Compact then FitWindow;
end;

procedure TMainForm.TimerTick(Sender: TObject);
var
  U, L: TDateTime;
begin
  L := Now;
  U := LocalTimeToUniversal(L);
  FUtcT := FormatDateTime('hh:nn:ss', U);
  FUtcD := DateLine(U, True);
  FLocT := FormatDateTime('hh:nn:ss', L);
  FLocD := DateLine(L, False) + ', ' + TzText;
  ClockBox.Invalidate;
  { updates: the window when nothing else is open; a new check once a day }
  if FUpdPending and FReady and not FModal and Visible then
  begin
    FUpdPending := False;
    ShowUpdate;
  end;
  Inc(FUpdSec);
  if (FUpdSec >= 86400) and (Trim(Cfg.UpdateUrl) <> '') then
  begin
    FUpdSec := 0;
    UpdStartCheck(Cfg.UpdateUrl, AppVersion, @UpdChecked);
  end;
  { band conditions: new data every 30 minutes }
  Inc(FSolarSec);
  if FSolarSec >= 1800 then
  begin
    FSolarSec := 0;
    SolarStart(@SolarLoaded);
  end;
  if (Grey <> nil) and (MinuteOf(U) <> FGreyMin) then
  begin
    FGreyMin := MinuteOf(U);
    UpdateBandMarks;  { day / night may have changed }
    Grey.Title := Tr('Grey line') + '  ' + FormatDateTime('hh:nn', U) + ' UTC';
    Grey.UpdateNight;
  end;
  if chTime.ItemIndex = 0 then
  begin
    fDate.Value := FormatDateTime('yyyy-mm-dd', U);
    fTime.Value := FormatDateTime('hh:nn:ss', U);
  end;
  lblStatus.Tick;
  { automatic retry of a failed log download }
  if FRetryIn > 0 then
  begin
    Dec(FRetryIn);
    if FRetryIn = 0 then RefreshClick(FTimer) else FootBox.Invalidate;
  end;
  {$IFDEF WINDOWS}
  { Windows may drop "topmost" when another program is activated - restore it }
  if OnTop and not FModal and HandleAllocated then SetTopMost(Handle, True);
  {$ENDIF}
  { log auto-refresh }
  if (Cfg.AutoRefresh > 0) and FLogLoaded and not FImporting then
  begin
    Inc(FAutoSec);
    if FAutoSec >= Cfg.AutoRefresh * 60 then
    begin
      FAutoSec := 0;
      if NetPending = 0 then RefreshClick(FTimer);
    end;
  end;
end;

procedure TMainForm.ThemeClick(Sender: TObject);
begin
  Cfg.Dark := not Cfg.Dark;
  ApplyTheme(Cfg.Dark);
  SaveSettings;
  ApplyAll;
  UpdateHints;
end;

procedure TMainForm.AuthorEnter(Sender: TObject);
begin
  lblAuthor.Font.Style := [fsUnderline];
end;

procedure TMainForm.AuthorLeave(Sender: TObject);
begin
  lblAuthor.Font.Style := [];
end;

procedure TMainForm.AuthorClick(Sender: TObject);
begin
  OpenURL('https://www.qrz.ru/db/UK8APK');
end;

procedure TMainForm.ApplyRstDefaults;
var
  M, Def: string;
begin
  M := chMode.Items[chMode.ItemIndex];
  if (M = 'CW') or (M = 'RTTY') or (M = 'PSK31') then
    Def := '599'
  else if (M = 'FT8') or (M = 'FT4') then
    Def := '-10'
  else
    Def := '59';
  { only overwrite values that still look like defaults }
  if (fRstS.Value = '') or (fRstS.Value = '59') or (fRstS.Value = '599') or (fRstS.Value = '-10') then
    fRstS.Value := Def;
  if (fRstR.Value = '') or (fRstR.Value = '59') or (fRstR.Value = '599') or (fRstR.Value = '-10') then
    fRstR.Value := Def;
end;

procedure TMainForm.ModeChange(Sender: TObject);
var
  M, NewF: string;
begin
  ApplyRstDefaults;
  M := chMode.Items[chMode.ItemIndex];
  Cfg.Mode := M;
  { a band preset follows the mode (SSB 14.200 -> FT8 14.074), but a frequency
    typed by hand is left alone }
  if (FLastPreset <> '') and (chBand.ItemIndex >= 0) and
     (Trim(fFreq.Value) = FLastPreset) then
  begin
    NewF := BandFreq(chBand.Items[chBand.ItemIndex], M);
    if NewF <> '' then
    begin
      FLastPreset := NewF;
      fFreq.Value := NewF;
    end;
  end;
  UpdateHints;
end;

procedure TMainForm.BandChange(Sender: TObject);
var
  F: string;
begin
  if chBand.ItemIndex < 0 then Exit;
  UpdateModeChips(chBand.Items[chBand.ItemIndex]);
  F := BandFreq(chBand.Items[chBand.ItemIndex], chMode.Items[chMode.ItemIndex]);
  if F = '' then Exit;
  FLastPreset := F;
  fFreq.Value := F;
  if fCall.Edit.CanFocus then fCall.Edit.SetFocus;
end;

function TMainForm.BandFreq(const ABand, AMode: string): string;
var
  X: Integer;
begin
  Result := '';
  X := BandIndex(ABand);
  if X >= 0 then
  begin
    if (AMode = 'SSB') or (AMode = 'AM') then Result := Bands[X].CallSsb
    else if AMode = 'FM' then Result := Bands[X].CallFm;
  end;
  { CW, digital modes, or no calling frequency set: the standard one }
  if Result = '' then Result := PresetFreq(ABand, AMode);
end;

{ items for the favourites row: calling frequency first, then the user's list }
procedure FavItems(const ABand: string; AList: TStrings);
var
  X, I: Integer;
  L: TStringList;
begin
  AList.Clear;
  X := BandIndex(ABand);
  if X < 0 then Exit;
  if Bands[X].CallSsb <> '' then AList.Add(Bands[X].CallSsb);
  if (Bands[X].CallFm <> '') and (AList.IndexOf(Bands[X].CallFm) < 0) then
    AList.Add(Bands[X].CallFm);
  L := TStringList.Create;
  try
    L.CommaText := Bands[X].Favs;
    for I := 0 to L.Count - 1 do
      if (Trim(L[I]) <> '') and (AList.IndexOf(Trim(L[I])) < 0) then
        AList.Add(Trim(L[I]));
  finally
    L.Free;
  end;
end;

procedure TMainForm.SyncBandChip;
var
  F, V: Double;
  X, I: Integer;
  B: string;
begin
  B := '';
  X := -1;
  F := ParseFreq;
  if F > 0 then B := BandFromFreq(F);
  if B <> '' then
  begin
    X := chBand.Items.IndexOf(B);
    UpdateModeChips(B);
  end;
  chBand.SelectSilent(X);

  if B <> FFavBand then
  begin
    FFavBand := B;
    chFav.SelectSilent(-1);
    FavItems(B, chFav.Items);
    if chFav.Items.Count > 0 then
      chFav.Title := Tr('Frequencies') + ' ' + B
    else
      chFav.Title := '';
    chFav.Invalidate;
  end;
  X := -1;
  for I := 0 to chFav.Items.Count - 1 do
  begin
    V := StrToFloatDef(chFav.Items[I], 0, FFS);
    if (F > 0) and (Abs(V - F) < 0.0000005) then X := I;
  end;
  chFav.SelectSilent(X);
end;

{ FM and AM are offered only on 6m / 2m / 70cm; on HF a selected FM/AM becomes SSB }
procedure TMainForm.UpdateModeChips(const ABand: string);
const
  AllModes = 'SSB,CW,FT8,FT4,FM,AM,RTTY,PSK31';
  HfModes = 'SSB,CW,FT8,FT4,RTTY,PSK31';
var
  Want, M: string;
  X: Integer;
begin
  if IsVhfBand(ABand) then Want := AllModes else Want := HfModes;
  if chMode.Items.CommaText = Want then Exit;
  M := '';
  if (chMode.ItemIndex >= 0) and (chMode.ItemIndex < chMode.Items.Count) then
    M := chMode.Items[chMode.ItemIndex];
  chMode.Items.CommaText := Want;
  X := chMode.Items.IndexOf(M);
  if X < 0 then X := 0;  { SSB }
  chMode.SelectSilent(-1);
  chMode.SelectSilent(X);
  if chMode.Items[X] <> M then
  begin
    Cfg.Mode := chMode.Items[X];
    ApplyRstDefaults;
  end;
  chMode.Invalidate;
end;

procedure TMainForm.FavChange(Sender: TObject);
begin
  if chFav.ItemIndex < 0 then Exit;
  FLastPreset := '';
  fFreq.Value := chFav.Items[chFav.ItemIndex];
  if fCall.Edit.CanFocus then fCall.Edit.SetFocus;
end;

{ band buttons = bands enabled in Settings; the favourites row gets a fixed
  place (wide enough for the longest list) so the form does not jump around }
procedure TMainForm.RebuildBandChips;
var
  I, W: Integer;
  Tmp: TWChips;
begin
  chBand.SelectSilent(-1);
  chBand.Items.Clear;
  for I := 0 to High(Bands) do
    if Bands[I].Enabled then chBand.Items.Add(Bands[I].Name);

  FFavW := 0;
  Tmp := TWChips.Create(nil);
  try
    Tmp.Font.Assign(chFav.Font);
    for I := 0 to High(Bands) do
    begin
      FavItems(Bands[I].Name, Tmp.Items);
      if Tmp.Items.Count = 0 then Continue;
      Tmp.Title := Tr('Frequencies') + ' ' + Bands[I].Name;
      W := Tmp.ContentWidth;
      if W > FFavW then FFavW := W;
    end;
  finally
    Tmp.Free;
  end;
  FFavBand := '#';  { force a refill }
  SyncBandChip;
  LayoutEntry;
  UpdateBandMarks;
end;

{ places the rows of the entry card; compact mode skips QTH..time rows }
procedure TMainForm.LayoutEntry;
var
  Y, BW, FW, RowW, X0: Integer;
  Full: Boolean;
begin
  if FEntryCard = nil then Exit;
  Full := not Cfg.Compact;
  RowW := Sc(816);
  X0 := Sc(20);
  Y := Sc(158);
  BW := 0;
  if chBand.Items.Count > 0 then
  begin
    { the band row may be wider than the other rows (14 bands with 23cm) }
    BW := chBand.ContentWidth;
    if Full then
    begin
      if BW > Max(Sc(860), FEntryCard.ClientWidth - 2 * X0) then
        BW := Max(Sc(860), FEntryCard.ClientWidth - 2 * X0);
    end
    else if BW > Sc(860) then
      BW := Sc(860);
    chBand.SetBounds(X0, Y, BW, Sc(54));
  end;
  chBand.Visible := (chBand.Items.Count > 0);

  FW := FFavW;
  if FW > RowW then FW := RowW;
  if FW > 0 then
  begin
    if (BW > 0) and (BW + Sc(28) + FW <= RowW) then
      chFav.SetBounds(X0 + BW + Sc(28), Y, FW, Sc(54))   { same row as the bands }
    else
    begin
      if BW > 0 then Inc(Y, Sc(70));
      chFav.SetBounds(X0, Y, FW, Sc(54));
    end;
  end;
  chFav.Visible := (FW > 0);
  if (BW > 0) or (FW > 0) then Inc(Y, Sc(70));

  if Full then
  begin
    fQth.Top := Y;
    fLoc.Top := Y;
    fPower.Top := Y;
    fComment.SetBounds(Sc(466), Y, Sc(370), Sc(54));
    Inc(Y, Sc(70));
    { one station = nothing to choose: the time / date move to the left }
    chStation.Visible := chStation.Items.Count > 1;
    chStation.Top := Y;
    if chStation.Visible then
    begin
      chTime.SetBounds(Sc(420), Y, Sc(190), Sc(54));
      fDate.Left := Sc(622);
      fTime.Left := Sc(784);
    end
    else
    begin
      chTime.SetBounds(X0, Y, Sc(190), Sc(54));
      fDate.Left := X0 + Sc(202);
      fTime.Left := X0 + Sc(364);
    end;
    fDate.Top := Y;
    fTime.Top := Y;
    Inc(Y, Sc(78));
  end;
  if not Full then
  begin
    { compact: the comment gets its own full-width row }
    fComment.SetBounds(X0, Y, RowW, Sc(54));
    Inc(Y, Sc(70));
  end;
  { QRZ / HamQTH / eQSL / Club Log: right of "Name", normal window only }
  for BW := 0 to 3 do
  begin
    ProfBtn[BW].Visible := Full;
    { in one row, level with the boxes of the fields (under their titles) }
    ProfBtn[BW].SetBounds(fName.Left + fName.Width + Sc(12) + BW * Sc(40),
      fName.Top + Sc(20), Sc(34), Sc(34));
  end;
  { information strip: as wide as the card (two rows of pills); can be switched off }
  Pills.Visible := Cfg.ShowPills;
  if Full then
    Pills.SetBounds(X0, Y, Max(RowW, FEntryCard.ClientWidth - 2 * X0), Sc(74))
  else
    Pills.SetBounds(X0, Y, RowW, Sc(74));
  if Cfg.ShowPills then Inc(Y, Sc(88));
  btnSave.SetBounds(X0, Y, Sc(170), Sc(44));
  btnClear.SetBounds(Sc(202), Y, Sc(100), Sc(44));
  FEntryCard.Height := Y + Sc(66);
  RecentWrap.Visible := Full and Cfg.ShowSession;
  PlaceGrey;
  FitWindow;
end;

{ window size: compact = exactly the card, normal = at least the card }
{ maximized -> normal: the window must not stay smaller than the form }
procedure TMainForm.WinStateChange(Sender: TObject);
begin
  if WindowState = wsNormal then FitWindow;
end;

procedure TMainForm.FitWindow;
var
  Need, CW, FullMinW: Integer;
begin
  if (not FReady) or (pnlHeader = nil) or (lblStatus = nil) or (FEntryCard = nil) then Exit;
  CW := Sc(940);  { compact: room for all 14 band buttons }
  FullMinW := Sc(1100) + FNavShift;
  { header + card with its margins + status line + footer }
  Need := pnlHeader.Height + 2 * FEntryCard.BorderSpacing.Around + FEntryCard.Height +
    lblStatus.Height + pnlFooter.Height + Sc(12);
  if WindowState <> wsNormal then
  begin
    { maximized: only the limits, so they are there when the window is restored }
    if not Cfg.Compact then
    begin
      Constraints.MaxHeight := 0;
      Constraints.MaxWidth := 0;
      Constraints.MinWidth := FullMinW;
      Constraints.MinHeight := Need;
    end;
    Exit;
  end;
  Constraints.MaxHeight := 0;
  Constraints.MaxWidth := 0;
  Constraints.MinHeight := 0;
  Constraints.MinWidth := 0;
  if Cfg.Compact then
  begin
    if not FWasCompact then
    begin
      { leaving the normal window: remember it, jump to the compact place }
      FFullW := Width;
      FFullH := Height;
      FNormL := Left;
      FNormT := Top;
      if Cfg.Win.CL <> NoPos then
      begin
        Left := Cfg.Win.CL;
        Top := Cfg.Win.CT;
      end;
    end;
    ClientWidth := CW;
    ClientHeight := Need;
    { fixed size: no resizing, no maximizing }
    Constraints.MinWidth := Width;
    Constraints.MaxWidth := Width;
    Constraints.MinHeight := Height;
    Constraints.MaxHeight := Height;
  end
  else
  begin
    if FWasCompact then
    begin
      Cfg.Win.CL := Left;
      Cfg.Win.CT := Top;
      Width := FFullW;
      Height := FFullH;
      if FNormL <> NoPos then
      begin
        Left := FNormL;
        Top := FNormT;
      end;
    end;
    if ClientWidth < FullMinW then ClientWidth := FullMinW;
    if ClientHeight < Need then ClientHeight := Need;
    Constraints.MinWidth := FullMinW;
    Constraints.MinHeight := Need;
  end;
  FWasCompact := Cfg.Compact;
end;

procedure TMainForm.SettingsClick(Sender: TObject);
var
  LangCh, SrvCh, ScaleCh, Ok: Boolean;
begin
  BeginModal;
  try
    Ok := RunSettings(Self, Cfg.Compact, LangCh, SrvCh, ScaleCh);
  finally
    EndModal;
  end;
  if not Ok then Exit;
  { compact window: on top / opacity may have changed }
  if HandleAllocated then SetTopMost(Handle, OnTop);
  AlphaBlendValue := Round(Cfg.CompactAlpha * 255 / 100);
  AlphaBlend := Cfg.Compact and (Cfg.CompactAlpha < 100);
  ApplyTheme(Cfg.Dark);
  ApplyAll;
  UpdateApiLabel;
  RebuildBandChips;
  FDxDirty := True;
  if DxPanel.Visible then DxFilter(nil);
  if Cfg.MyGrid = '' then StationGridToCfg(-1, FStationIds.IndexOf(Cfg.StationId));
  if Cfg.Offline and not SrvCh then
  begin
    OpenLocal;    { stations may have been added / renamed }
    LocalReload;
  end;
  StatBox.Invalidate;
  FMapDirty := True;
  if Pages[4].Visible then UpdateMap;
  FAutoSec := 0;
  if LangCh or ScaleCh then
    SetStatus(lblStatus, Tr('Saved. Language and scale change after restart.'), True);
  if SrvCh then
  begin
    FLogLoaded := False;
    FLookupCall := '';
    SetLength(FQsos, 0);
    if Cfg.Offline then
    begin
      OpenLocal;
      LocalReload;
    end
    else
    begin
      DbClose;
      if ServerReady then
      begin
        LoadStations;
        RefreshClick(nil);
      end;
    end;
    UpdateApiLabel;
  end;
  UpdateHints;
end;

{ a modal window must not hide behind an "always on top" main window }
procedure TMainForm.BeginModal;
begin
  FModal := True;
  if OnTop then SetTopMost(Handle, False);
end;

procedure TMainForm.EndModal;
begin
  FModal := False;
  if OnTop then SetTopMost(Handle, True);
end;

procedure TMainForm.RememberEntry;
begin
  Cfg.Power := Trim(fPower.Value);
  Cfg.Freq := Trim(fFreq.Value);
  if chMode.ItemIndex >= 0 then Cfg.Mode := chMode.Items[chMode.ItemIndex];
end;

{ compact mode: callsign / frequency / RST / name, mode and bands only;
  narrow window, always on top of other windows }
procedure TMainForm.ApplyCompact;
var
  Full: Boolean;
begin
  Full := not Cfg.Compact;
  fQth.Visible := Full;
  fLoc.Visible := Full;
  fPower.Visible := Full;
  chStation.Visible := Full and (chStation.Items.Count > 1);
  chTime.Visible := Full;
  fDate.Visible := Full;
  fTime.Visible := Full;
  NavBtn[0].Visible := Full;
  NavBtn[1].Visible := Full;
  NavBtn[3].Visible := Full;
  NavBtn[4].Visible := Full;
  if not Full then
  begin
    { the hidden manual date/time must not be used silently }
    chTime.SelectSilent(0);
    TimeModeChange(nil);
    ShowPage(0);
  end;
  btnCompact.Primary := Cfg.Compact;
  btnCompact.Invalidate;
  if Cfg.Compact then
  begin
    if WindowState <> wsNormal then WindowState := wsNormal;
    BorderIcons := [biSystemMenu, biMinimize];
  end
  else
    BorderIcons := [biSystemMenu, biMinimize, biMaximize];
  LayoutEntry;
  { always on top: WinAPI on Windows (LCL's fsStayOnTop is unreliable there and
    is dropped when the program loses focus), fsStayOnTop elsewhere }
  if HandleAllocated then SetTopMost(Handle, OnTop);
  { see-through compact window (layered window on Windows, opacity on Linux) }
  AlphaBlendValue := Round(Cfg.CompactAlpha * 255 / 100);
  AlphaBlend := Cfg.Compact and (Cfg.CompactAlpha < 100);
end;

procedure TMainForm.CompactClick(Sender: TObject);
begin
  Cfg.Compact := not Cfg.Compact;
  ApplyCompact;
  SaveSettings;
end;

procedure TMainForm.FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
var
  A: THotAction;
  OnEntry, OnGrid: Boolean;
begin
  if (Key = VK_ESCAPE) and FImporting then
  begin
    if FImportJob <> nil then FImportJob.Abort := True;
    Key := 0;
    Exit;
  end;
  if not FindHotAction(KeyCode(Key, Shift), A) then Exit;
  OnEntry := Pages[0].Visible;
  OnGrid := Pages[1].Visible and Grid.Focused;
  case A of
    haLog: if OnEntry then SaveQsoClick(nil) else Exit;
    haClear: if OnEntry then ClearClick(nil) else Exit;
    haHelp:
      begin
        BeginModal;
        try
          ShowMessage(Tr('Hot keys') + LineEnding + LineEnding +
            StringReplace(HotkeyText, #9, '  -  ', [rfReplaceAll]));
        finally
          EndModal;
        end;
      end;
    haCall:
      begin
        ShowPage(0);
        if fCall.Edit.CanFocus then fCall.Edit.SetFocus;
      end;
    haFreq:
      begin
        ShowPage(0);
        if fFreq.Edit.CanFocus then fFreq.Edit.SetFocus;
      end;
    haRefresh: RefreshClick(nil);
    haCompact: CompactClick(nil);
    haTheme: ThemeClick(nil);
    haSettings: SettingsClick(nil);
    haPageQso: ShowPage(0);
    haPageLog: if not Cfg.Compact then ShowPage(1) else Exit;
    haPageStat: if not Cfg.Compact then ShowPage(3) else Exit;
    haPageMap: if not Cfg.Compact then ShowPage(4) else Exit;
    haBandPrev: if OnEntry then StepBand(-1) else Exit;
    haBandNext: if OnEntry then StepBand(1) else Exit;
    haModePrev: if OnEntry then StepMode(-1) else Exit;
    haModeNext: if OnEntry then StepMode(1) else Exit;
    haEdit: if Pages[1].Visible and CanEdit then EditClick(nil) else Exit;
    haDelete: if OnGrid and CanEdit then DeleteClick(nil) else Exit;
  end;
  Key := 0;
end;

procedure TMainForm.StepBand(ADelta: Integer);
var
  X: Integer;
begin
  if chBand.Items.Count = 0 then Exit;
  X := chBand.ItemIndex + ADelta;
  if chBand.ItemIndex < 0 then
  begin
    if ADelta > 0 then X := 0 else X := chBand.Items.Count - 1;
  end;
  if X < 0 then X := chBand.Items.Count - 1;
  if X >= chBand.Items.Count then X := 0;
  chBand.ItemIndex := X;  { fires BandChange (FireSame) }
end;

procedure TMainForm.StepMode(ADelta: Integer);
var
  X: Integer;
begin
  X := chMode.ItemIndex + ADelta;
  if X < 0 then X := chMode.Items.Count - 1;
  if X >= chMode.Items.Count then X := 0;
  chMode.ItemIndex := X;
end;

procedure TMainForm.TimeModeChange(Sender: TObject);
var
  Manual: Boolean;
begin
  Manual := (chTime.ItemIndex = 1);
  fDate.Edit.ReadOnly := not Manual;
  fTime.Edit.ReadOnly := not Manual;
  if Manual then fDate.Edit.SetFocus;
end;

procedure TMainForm.EntryKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  { Enter / Esc are hot keys now (FormKeyDown, configurable in Settings) }
end;

procedure TMainForm.ClearEntry;
begin
  fCall.Value := '';
  fName.Value := '';
  fQth.Value := '';
  fLoc.Value := '';
  fComment.Value := '';
  FLookupCall := '';
  FAutoName := '';
  FAutoQth := '';
  FAutoLoc := '';
  FCityQth := '';
  UpdateHints;
end;

{ after a QSO: only the fields chosen in Settings }
procedure TMainForm.ClearAfterQso;
begin
  if Cfg.ClearCall then fCall.Value := '';
  if Cfg.ClearName then fName.Value := '';
  if Cfg.ClearQth then fQth.Value := '';
  if Cfg.ClearLoc then fLoc.Value := '';
  if Cfg.ClearComment then fComment.Value := '';
  if Cfg.ClearRst then
  begin
    fRstS.Value := '';
    fRstR.Value := '';
    ApplyRstDefaults;
  end;
  FLookupCall := '';
  FAutoName := '';
  FAutoQth := '';
  FAutoLoc := '';
  FCityQth := '';
  UpdateHints;
end;

{ compact window above the others (if that is switched on in Settings) }
function TMainForm.OnTop: Boolean;
begin
  Result := Cfg.Compact and Cfg.CompactTop;
end;

{ fills name / QTH / locator, but never overwrites what the operator typed:
  a field is replaced only if it is empty or still holds an earlier auto value }
procedure TMainForm.AutoFill(const AName, AQth, AGrid: string);
begin
  if (AName <> '') and ((fName.Value = '') or (fName.Value = FAutoName)) then
  begin
    fName.Value := AName;
    FAutoName := AName;
  end;
  if (AQth <> '') and ((fQth.Value = '') or (fQth.Value = FAutoQth) or (fQth.Value = FCityQth)) then
  begin
    fQth.Value := AQth;
    FAutoQth := AQth;
  end;
  if (AGrid <> '') and ((fLoc.Value = '') or (fLoc.Value = FAutoLoc)) then
  begin
    fLoc.Value := AGrid;
    FAutoLoc := fLoc.Value;  { the field may have cleaned it }
  end;
end;

{ the newest QSO with this call in the loaded log that has the data }
procedure TMainForm.FillFromLog(const ACall: string);
var
  I: Integer;
  N, Q, G: string;
begin
  N := '';
  Q := '';
  G := '';
  for I := 0 to High(FQsos) do
    if SameText(FQsos[I].Call, ACall) then
    begin
      if N = '' then N := FQsos[I].Name;
      if Q = '' then Q := FQsos[I].Qth;
      if G = '' then G := UpperCase(FQsos[I].Locator);
      if (N <> '') and (Q <> '') and (G <> '') then Break;
    end;
  { a different call than before: drop the old automatic values }
  if fName.Value = FAutoName then begin fName.Value := ''; FAutoName := ''; end;
  if fQth.Value = FAutoQth then begin fQth.Value := ''; FAutoQth := ''; end;
  if fLoc.Value = FAutoLoc then begin fLoc.Value := ''; FAutoLoc := ''; end;
  AutoFill(N, Q, G);
end;

procedure TMainForm.ClearClick(Sender: TObject);
begin
  ClearEntry;
  lblStatus.Text := '';
  fCall.Edit.SetFocus;
end;

function TMainForm.ParseFreq: Double;
begin
  Result := StrToFloatDef(StringReplace(Trim(fFreq.Value), ',', '.', [rfReplaceAll]), 0, FFS);
end;

function TMainForm.ParseManual(out AD, AT: string): Boolean;
var
  Y, M, D, HH, MM, SS: Integer;
  Dt: TDateTime;
  T: string;
begin
  Result := False;
  AD := StringReplace(Trim(fDate.Value), '-', '', [rfReplaceAll]);
  T := StringReplace(Trim(fTime.Value), ':', '', [rfReplaceAll]);
  if Length(T) = 4 then T := T + '00';
  if (Length(AD) <> 8) or (Length(T) <> 6) then Exit;
  Y := StrToIntDef(Copy(AD, 1, 4), -1);
  M := StrToIntDef(Copy(AD, 5, 2), -1);
  D := StrToIntDef(Copy(AD, 7, 2), -1);
  if (Y < 1) or (M < 1) or (D < 1) then Exit;
  if not TryEncodeDate(Y, M, D, Dt) then Exit;
  HH := StrToIntDef(Copy(T, 1, 2), -1);
  MM := StrToIntDef(Copy(T, 3, 2), -1);
  SS := StrToIntDef(Copy(T, 5, 2), -1);
  if (HH < 0) or (HH > 23) or (MM < 0) or (MM > 59) or (SS < 0) or (SS > 59) then Exit;
  AT := T;
  Result := True;
end;

procedure TMainForm.SaveQsoClick(Sender: TObject);
var
  Info: TLookupInfo;
  Q: TQso;
  F: Double;
  U: TDateTime;
  MD, MT: string;
  J: TNetJob;
begin
  if Trim(fCall.Value) = '' then
  begin
    SetStatus(lblStatus, Tr('Enter a callsign'), False);
    Exit;
  end;
  F := ParseFreq;
  if F <= 0 then
  begin
    SetStatus(lblStatus, Tr('Enter the frequency in MHz'), False);
    Exit;
  end;

  Q.Call := UpperCase(Trim(fCall.Value));
  Q.Confirmed := False;
  if chTime.ItemIndex = 1 then
  begin
    if not ParseManual(MD, MT) then
    begin
      SetStatus(lblStatus, Tr('Invalid date or time'), False);
      Exit;
    end;
    Q.QDate := MD;
    Q.QTime := MT;
  end
  else
  begin
    U := LocalTimeToUniversal(Now);
    Q.QDate := FormatDateTime('yyyymmdd', U);
    Q.QTime := FormatDateTime('hhnnss', U);
  end;
  Q.Freq := FormatFloat('0.000000', F, FFS);
  Q.Band := BandFromFreq(F);
  Q.Mode := chMode.Items[chMode.ItemIndex];
  Q.RstS := Trim(fRstS.Value);
  Q.RstR := Trim(fRstR.Value);
  Q.Name := Trim(fName.Value);
  Q.Qth := Trim(fQth.Value);
  Q.Locator := UpperCase(Trim(fLoc.Value));
  Q.Power := Trim(fPower.Value);
  Q.Comment := Trim(fComment.Value);
  Q.Dxcc := '';
  Q.Country := '';
  if (FLookupCall = Q.Call) and FLookup.Ok and (FLookup.DxccId > 0) then
  begin
    Q.Dxcc := IntToStr(FLookup.DxccId);
    Q.Country := FLookup.Country;
  end;

  if FPosting then Exit;  { the previous QSO is still on its way }
  if Cfg.Offline then
  begin
    { local logbook: the same result handling as a server answer }
    if LocalLookup(Q.Call, Q.QDate, Info) then
    begin
      Q.Dxcc := IntToStr(Info.DxccId);
      Q.Country := Info.Country;
    end;
    J := TNetJob.Create(nkPost);
    try
      J.Q := Q;
      if not DbReady then
        J.Msg := Tr('Local logbook not available')
      else if DbIsDupe(Q) then
      begin
        J.IsDupe := True;
        J.Msg := Q.Call + ', ' + Q.Band + ' ' + Q.Mode + ', ' + FmtDate(Q.QDate) + ' ' + FmtTime(Q.QTime);
      end
      else
        J.Ok := DbAdd(J.Q, J.Msg);
      FPosting := True;
      OnPosted(J);
    finally
      J.Free;
    end;
    Exit;
  end;
  FPosting := True;
  btnSave.Enabled := False;
  lblStatus.ShowMsg(Tr('Sending') + ' ' + Q.Call + ' ...', 0);
  J := TNetJob.Create(nkPost);
  J.Q := Q;
  J.OnDone := @OnPosted;
  NetPost(J);
end;

procedure TMainForm.OnPosted(AJob: TNetJob);
var
  I: Integer;
  Q: TQso;
begin
  FPosting := False;
  btnSave.Enabled := True;
  Q := AJob.Q;
  NetState(AJob.Ok or AJob.IsDupe);
  if AJob.Ok then
  begin
    SetStatus(lblStatus, Tr('QSO added') + ': ' + Q.Call, True);
    RememberEntry;
    SaveSettings;
    FStatsDirty := True;
    FDxDirty := True;
    if FLogLoaded then
    begin
      { put the new QSO on top of the local copy, so dupe checks see it at once }
      SetLength(FQsos, Length(FQsos) + 1);
      for I := High(FQsos) downto 1 do
        FQsos[I] := FQsos[I - 1];
      FQsos[0] := Q;
      Grid.RowCount := Length(FQsos) + 1;
    end;
    { this session's QSOs: the table under the form }
    SetLength(FSessQ, Length(FSessQ) + 1);
    for I := High(FSessQ) downto 1 do
      FSessQ[I] := FSessQ[I - 1];
    FSessQ[0] := Q;
    RecentFill;
    if FLogLoaded then
    begin
      RebuildSets;
      UpdateScroll;
      FMapDirty := True;
    end;
    { local logbook: read it back, so the counter, statistics and map are exact }
    if Cfg.Offline then
    begin
      FQuietRefresh := True;
      LocalReload;
      FQuietRefresh := False;
    end;
    { clear only if the operator has not started typing the next one;
      which fields - Settings, Interface }
    if Cfg.ClearAfter and (UpperCase(Trim(fCall.Value)) = Q.Call) then
    begin
      ClearAfterQso;
      if fCall.Edit.CanFocus then fCall.Edit.SetFocus;
    end;
  end
  else if AJob.IsDupe and Cfg.Offline then
    SetStatus(lblStatus, Tr('Already in the local logbook') + ': ' + AJob.Msg, False)
  else if AJob.IsDupe then
    SetStatus(lblStatus, Tr('Rejected by Wavelog as a duplicate') + ': ' + AJob.Msg, False)
  else
    SetStatus(lblStatus, Tr('Error') + ': ' + AJob.Msg, False);
end;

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
  for I := 0 to High(FQsos) do
  begin
    B := LowerCase(FQsos[I].Band);
    if (FQsos[I].Dxcc <> '') and (FQsos[I].Dxcc <> '0') then
    begin
      FSeenDxcc.Add(FQsos[I].Dxcc);
      FSeenDxccBand.Add(FQsos[I].Dxcc + '|' + B);
    end;
    G := UpperCase(Copy(FQsos[I].Locator, 1, 4));
    if Length(G) = 4 then
    begin
      FSeenGrid.Add(G);
      FSeenGridBand.Add(G + '|' + B);
    end;
  end;
  RecentFill;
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
  NetShutdown;
end;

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
  CallS, Band, Mode, S, Key, Nm, G, G4, Combos, Town: string;
  I, N, CI: Integer;
  F, MyLat, MyLon, HisLat, HisLon, Km, Az, U, Lat2, Lon2: Double;
  Dup: TQso;
  HaveBand, HaveDup, NewCty, HaveMy, HaveHis: Boolean;
  L: TStringList;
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
    L := TStringList.Create;
    try
      for I := 0 to High(FQsos) do
        if FQsos[I].Call = CallS then
        begin
          Inc(N);
          if L.IndexOf(FQsos[I].Band + ' ' + FQsos[I].Mode) < 0 then
            L.Add(FQsos[I].Band + ' ' + FQsos[I].Mode);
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

    if HaveDup then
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
        for I := 0 to High(FQsos) do
          if (FQsos[I].Call = CallS) and (Length(FQsos[I].Locator) >= 4) and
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
          Pills.Add(Format(Tr('New DXCC on %s'), [Band]), pkNew);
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

{ same QSO? (the server may store the time with or without seconds) }
function SameQso(const A, B: TQso): Boolean;

  function Digits(const S: string): string;
  var
    I: Integer;
  begin
    Result := '';
    for I := 1 to Length(S) do
      if S[I] in ['0'..'9'] then Result := Result + S[I];
  end;

begin
  Result := SameText(A.Call, B.Call) and (Digits(A.QDate) = Digits(B.QDate)) and
    (Copy(Digits(A.QTime), 1, 4) = Copy(Digits(B.QTime), 1, 4)) and SameText(A.Band, B.Band);
end;

{ the table under the form: the QSOs with the typed callsign (whole log), otherwise
  the QSOs of this session. A session QSO that was deleted from the log disappears. }
procedure TMainForm.RecentFill;
var
  I, K, N, X: Integer;
begin
  if RecentGrid = nil then Exit;
  N := 0;
  SetLength(FRecent, 0);
  SetLength(FRecentQ, 0);
  if Length(FRecentCall) >= 3 then
    for I := 0 to High(FQsos) do
      if FQsos[I].Call = FRecentCall then
      begin
        SetLength(FRecent, N + 1);
        SetLength(FRecentQ, N + 1);
        FRecent[N] := I;
        FRecentQ[N] := FQsos[I];
        Inc(N);
      end;
  if N > 0 then
    lblRecent.Caption := Format(Tr('QSOs with %s: %d'), [FRecentCall, N])
  else
  begin
    for K := 0 to High(FSessQ) do
    begin
      X := -1;
      if FLogLoaded then
      begin
        for I := 0 to High(FQsos) do
          if SameQso(FQsos[I], FSessQ[K]) then
          begin
            X := I;
            Break;
          end;
        if X < 0 then Continue;  { deleted }
      end;
      SetLength(FRecent, N + 1);
      SetLength(FRecentQ, N + 1);
      FRecent[N] := X;
      if X >= 0 then FRecentQ[N] := FQsos[X] else FRecentQ[N] := FSessQ[K];
      Inc(N);
    end;
    lblRecent.Caption := Format(Tr('This session: %d QSO'), [N]);
  end;
  RecentGrid.RowCount := Length(FRecent) + 1;
  if RecentGrid.RowCount > 1 then RecentGrid.TopRow := 1;
  RecentGrid.Invalidate;
end;

procedure TMainForm.RecentDrawCell(Sender: TObject; aCol, aRow: Integer; aRect: TRect;
  aState: TGridDrawState);
var
  S: string;
begin
  S := '';
  if aRow = 0 then
    S := CellText(aCol, 0)
  else if aRow - 1 <= High(FRecentQ) then
    with FRecentQ[aRow - 1] do
      case aCol of
        0: S := FmtDate(QDate);
        1: S := FmtTime(QTime);
        2: S := Call;
        3: S := Band;
        4: S := Mode;
        5: S := RstS + ' / ' + RstR;
        6: S := Name;
        7: S := Country;
      end;
  with RecentGrid.Canvas do
  begin
    Brush.Style := bsSolid;
    if aRow = 0 then
    begin
      Brush.Color := Theme.Bg;
      Font.Color := Theme.Dim;
      Font.Style := [fsBold];
    end
    else
    begin
      if Odd(aRow) then Brush.Color := Theme.Field else Brush.Color := Theme.RowAlt;
      if gdSelected in aState then Brush.Color := Theme.Hover;
      Font.Color := Theme.Text;
      if aCol = 2 then Font.Style := [fsBold] else Font.Style := [];
    end;
    FillRect(aRect);
    TextRect(aRect, aRect.Left + 10,
      aRect.Top + ((aRect.Bottom - aRect.Top) - TextHeight('Wg')) div 2, S);
  end;
end;

{ double click: edit that QSO (same dialog as on the Log tab) }
procedure TMainForm.RecentDblClick(Sender: TObject);
var
  R: Integer;
begin
  R := RecentGrid.Row - 1;
  if (R < 0) or (R > High(FRecent)) or not CanEdit then Exit;
  if (FRecent[R] < 0) or (FRecent[R] + 1 >= Grid.RowCount) then Exit;
  Grid.Row := FRecent[R] + 1;
  EditClick(nil);
end;

{ the last column takes the rest of the width }
procedure TMainForm.RecentResize(Sender: TObject);
var
  I, W: Integer;
begin
  W := 0;
  for I := 0 to RecentGrid.ColCount - 2 do Inc(W, RecentGrid.ColWidths[I]);
  W := RecentGrid.ClientWidth - W - Sc(4);
  if W < Sc(220) then W := Sc(220);
  RecentGrid.ColWidths[RecentGrid.ColCount - 1] := W;
end;

procedure TMainForm.DoBeep(AKind: TBeep; const AKey: string);
begin
  if AKey = FBeepKey then Exit;
  FBeepKey := AKey;
  PlayBeep(AKind);
end;

{ ---------- log page ---------- }

procedure TMainForm.RefreshClick(Sender: TObject);
var
  J: TNetJob;
begin
  if Cfg.Offline then
  begin
    FQuietRefresh := (Sender = FTimer);
    LocalReload;
    FQuietRefresh := False;
    Exit;
  end;
  if FImporting or FRefreshing or not ServerReady then Exit;
  FRefreshing := True;
  FQuietRefresh := (Sender = FTimer);
  if not FQuietRefresh then SetStatus(lblLogInfo, Tr('Loading the log ...'), True);
  J := TNetJob.Create(nkFetch);
  J.OnDone := @OnFetch;
  NetPost(J);
end;

procedure TMainForm.OnFetch(AJob: TNetJob);
begin
  FRefreshing := False;
  FAutoSec := 0;
  if AJob.Ok then FLastSync := Now;
  { a failed download is tried again by itself: 15 s, 30 s, 60 s }
  if AJob.Ok then
  begin
    FRetries := 0;
    FRetryIn := 0;
    FNetErr := '';
  end
  else
  begin
    FNetErr := AJob.Msg;
    if UTF8Length(FNetErr) > 60 then FNetErr := UTF8Copy(FNetErr, 1, 57) + '...';
    if FRetries < 3 then
    begin
      Inc(FRetries);
      FRetryIn := 15 shl (FRetries - 1);
    end
    else
      FRetryIn := 0;
  end;
  NetState(AJob.Ok);
  if AJob.Ok then
    ApplyLog(AJob.Qsos, AJob.Msg)
  else
  begin
    if not FQuietRefresh then
      SetStatus(lblLogInfo, Tr('Error') + ': ' + AJob.Msg, False);
    Grid.Invalidate;
    UpdateHints;
  end;
end;

{ a freshly loaded log (server or local) -> table, hints, statistics, map }
procedure TMainForm.ApplyLog(const AQ: TQsoArray; const AMsg: string);
var
  TopR: Integer;
begin
  TopR := Grid.TopRow;
  FQsos := AQ;
  FLogLoaded := True;
  FLastSync := Now;
  FStatsDirty := True;
  FDxDirty := True;
  Grid.RowCount := Length(FQsos) + 1;
  if Grid.RowCount > 1 then
  begin
    if FQuietRefresh and (TopR < Grid.RowCount) then Grid.TopRow := TopR
    else Grid.TopRow := 1;
  end;
  RebuildSets;
  UpdateScroll;
  SetStatus(lblLogInfo, AMsg + '   ' + FormatDateTime('hh:nn', Now), True);
  if Pages[3].Visible then StatBox.Invalidate;
  FMapDirty := True;
  if Pages[4].Visible then UpdateMap;
  if Pages[3].Visible and DxPanel.Visible then DxFilter(nil);
  FootBox.Invalidate;
  Grid.Invalidate;
  UpdateHints;
end;

procedure TMainForm.UpdateScroll;
var
  P: Integer;
begin
  if (Grid = nil) or (Scroll = nil) or (GridWrap = nil) then Exit;
  P := GridWrap.ClientHeight div Grid.DefaultRowHeight - 1;
  if P < 1 then P := 1;
  Scroll.Total := Grid.RowCount - 1;
  Scroll.Page := P;
  Scroll.Position := Grid.TopRow - 1;
end;

procedure TMainForm.ScrollChange(Sender: TObject);
begin
  if Grid.TopRow <> Scroll.Position + 1 then
    Grid.TopRow := Scroll.Position + 1;
end;

procedure TMainForm.GridTopChanged(Sender: TObject);
begin
  if Scroll.Position <> Grid.TopRow - 1 then
    Scroll.Position := Grid.TopRow - 1;
end;

procedure TMainForm.GridResize(Sender: TObject);
var
  W: Integer;
begin
  if (Grid = nil) or (Scroll = nil) or (GridWrap = nil) then Exit;
  { the last column takes the remaining width }
  W := GridWrap.ClientWidth - Scroll.Width - Scroll.BorderSpacing.Left
    - (Grid.ColWidths[0] + Grid.ColWidths[1] + Grid.ColWidths[2] + Grid.ColWidths[3]
    + Grid.ColWidths[4] + Grid.ColWidths[5] + Grid.ColWidths[6]);
  if W < Sc(160) then W := Sc(160);
  Grid.ColWidths[7] := W;
  UpdateScroll;
end;

function TMainForm.CellText(ACol, ARow: Integer): string;
var
  Q: TQso;
begin
  Result := '';
  if ARow = 0 then
  begin
    case ACol of
      0: Result := Tr('Date (UTC)');
      1: Result := Tr('Time');
      2: Result := Tr('Callsign');
      3: Result := Tr('Band');
      4: Result := Tr('Mode');
      5: Result := 'RST';
      6: Result := Tr('Name');
      7: Result := Tr('Country');
    end;
    Exit;
  end;
  if ARow - 1 > High(FQsos) then Exit;
  Q := FQsos[ARow - 1];
  case ACol of
    0: Result := FmtDate(Q.QDate);
    1: Result := FmtTime(Q.QTime);
    2: Result := Q.Call;
    3: Result := Q.Band;
    4: Result := Q.Mode;
    5: Result := Q.RstS + ' / ' + Q.RstR;
    6: Result := Q.Name;
    7: Result := Q.Country;
  end;
end;

procedure TMainForm.GridDrawCell(Sender: TObject; aCol, aRow: Integer;
  aRect: TRect; aState: TGridDrawState);
var
  S: string;
begin
  S := CellText(aCol, aRow);
  with Grid.Canvas do
  begin
    Brush.Style := bsSolid;
    if aRow = 0 then
    begin
      Brush.Color := Theme.Card;
      Font.Color := Theme.Dim;
      Font.Style := [fsBold];
    end
    else
    begin
      if Odd(aRow) then Brush.Color := Theme.Field else Brush.Color := Theme.RowAlt;
      if gdSelected in aState then Brush.Color := Theme.Hover;
      Font.Color := Theme.Text;
      if aCol = 2 then Font.Style := [fsBold] else Font.Style := [];
    end;
    FillRect(aRect);
    TextRect(aRect, aRect.Left + 10,
      aRect.Top + ((aRect.Bottom - aRect.Top) - TextHeight('Wg')) div 2, S);
  end;
end;

{ ---------- settings page ---------- }

{ ---------- ADIF export / import ---------- }

procedure TMainForm.ExportClick(Sender: TObject);
var
  Extra, SC: string;
  K: Integer;
  FS: TFileStream;
  I: Integer;
  Txt: string;
begin
  if Length(FQsos) = 0 then
  begin
    SetStatus(lblLogInfo, Tr('The log is empty - press Refresh first'), False);
    Exit;
  end;
  dlgSave.Filter := 'ADIF (*.adi;*.adif)|*.adi;*.adif|*.*|*.*';
  dlgSave.DefaultExt := 'adi';
  { local logbook: who and where - needed when the file goes to Wavelog later }
  Extra := '';
  if Cfg.Offline then
    for K := 0 to High(FLocalSt) do
      if FLocalSt[K].Id = DbCurrentStation then
      begin
        SC := UpperCase(Trim(FLocalSt[K].Callsign));
        if SC <> '' then
          Extra := Extra + '<STATION_CALLSIGN:' + IntToStr(Length(SC)) + '>' + SC + ' ';
        SC := UpperCase(Trim(FLocalSt[K].Grid));
        if SC <> '' then
          Extra := Extra + '<MY_GRIDSQUARE:' + IntToStr(Length(SC)) + '>' + SC + ' ';
      end;
  dlgSave.FileName := 'wavelog_' + FormatDateTime('yyyymmdd', Now) + '.adi';
  if not dlgSave.Execute then Exit;
  try
    FS := TFileStream.Create(dlgSave.FileName, fmCreate);
    try
      Txt := AppName + ' ADIF export' + LineEnding + '<ADIF_VER:5>3.1.4' + LineEnding +
        '<PROGRAMID:15>Wavelog Desktop' + LineEnding + '<EOH>' + LineEnding + LineEnding;
      FS.WriteBuffer(Txt[1], Length(Txt));
      { oldest first }
      for I := High(FQsos) downto 0 do
      begin
        Txt := BuildAdif(FQsos[I]);
        if Cfg.Offline and (Extra <> '') then
          Txt := StringReplace(Txt, '<EOR>', Extra + '<EOR>', [rfIgnoreCase]);
        Txt := Txt + LineEnding;
        FS.WriteBuffer(Txt[1], Length(Txt));
      end;
    finally
      FS.Free;
    end;
    SetStatus(lblLogInfo, Tr('Exported') + ': ' + IntToStr(Length(FQsos)) +
      ' QSO -> ' + dlgSave.FileName, True);
  except
    on E: Exception do
      SetStatus(lblLogInfo, Tr('Error') + ': ' + E.Message, False);
  end;
end;

procedure TMainForm.ImportClick(Sender: TObject);
var
  FS: TFileStream;
  Raw, E: string;
  L: TQsoArray;
  I, NOk, NDup, NSkip: Integer;
  Ok: Boolean;
  Info: TLookupInfo;
begin
  if FImporting then Exit;
  if not Cfg.Offline and ((Trim(Cfg.ServerUrl) = '') or (Trim(Cfg.ApiKey) = '')) then
  begin
    SetStatus(lblLogInfo, Tr('Set the server and key in Settings first'), False);
    Exit;
  end;
  if not dlgOpen.Execute then Exit;
  Raw := '';
  try
    FS := TFileStream.Create(dlgOpen.FileName, fmOpenRead or fmShareDenyNone);
    try
      SetLength(Raw, FS.Size);
      if FS.Size > 0 then FS.ReadBuffer(Raw[1], FS.Size);
    finally
      FS.Free;
    end;
  except
    on E: Exception do
    begin
      SetStatus(lblLogInfo, Tr('Error') + ': ' + E.Message, False);
      Exit;
    end;
  end;
  L := ParseAdif(Raw);
  if Length(L) = 0 then
  begin
    SetStatus(lblLogInfo, Tr('No QSO found in the file'), False);
    Exit;
  end;
  if Cfg.Offline then
  begin
    if MessageDlg(Format(Tr('Add %d QSO from the file to the local logbook?'), [Length(L)]),
      mtConfirmation, [mbYes, mbNo], 0) <> mrYes then Exit;
    { country for QSOs that come without DXCC }
    for I := 0 to High(L) do
      if (L[I].Dxcc = '') and LocalLookup(L[I].Call, L[I].QDate, Info) then
      begin
        L[I].Dxcc := IntToStr(Info.DxccId);
        if L[I].Country = '' then L[I].Country := Info.Country;
      end;
    Screen.Cursor := crHourGlass;
    try
      Ok := DbImport(L, NOk, NDup, NSkip, E);
    finally
      Screen.Cursor := crDefault;
    end;
    if Ok then
      SetStatus(lblLogInfo, Format(Tr('Import done: %d added, %d duplicates, %d skipped, %d errors'),
        [NOk, NDup, NSkip, 0]), True)
    else
      SetStatus(lblLogInfo, Tr('Error') + ': ' + E, False);
    if NOk > 0 then
    begin
      LocalReload;
      SetStatus(lblLogInfo, Format(Tr('Import done: %d added, %d duplicates, %d skipped, %d errors'),
        [NOk, NDup, NSkip, 0]), True);
    end;
    Exit;
  end;
  if MessageDlg(Format(Tr('Send %d QSO from the file to Wavelog?'), [Length(L)]),
    mtConfirmation, [mbYes, mbNo], 0) <> mrYes then Exit;

  FImporting := True;
  FImportJob := TNetJob.Create(nkImport);
  FImportJob.List := L;
  FImportJob.OnProgress := @OnImportProgress;
  FImportJob.OnDone := @OnImported;
  NetPost(FImportJob);
end;

procedure TMainForm.OnImportProgress(AJob: TNetJob);
begin
  SetStatus(lblLogInfo, Format(Tr('Importing %d / %d ... (Esc to stop)'),
    [AJob.Done, Length(AJob.List)]), True);
end;

procedure TMainForm.OnImported(AJob: TNetJob);
var
  Msg: string;
begin
  FImporting := False;
  FImportJob := nil;
  Msg := Format(Tr('Import done: %d added, %d duplicates, %d skipped, %d errors'),
    [AJob.NOk, AJob.NDup, AJob.NSkip, AJob.NErr]);
  if AJob.Msg <> '' then Msg := Msg + ' (' + AJob.Msg + ')';
  SetStatus(lblLogInfo, Msg, AJob.NErr = 0);
  if AJob.NOk > 0 then RefreshClick(nil);
end;

{ ---------- CSV export ---------- }

function CsvQ(const S: string): string;
begin
  Result := '"' + StringReplace(S, '"', '""', [rfReplaceAll]) + '"';
end;

{ UTF-8 with BOM and ";" - opens correctly in Excel (also Russian) and LibreOffice }
procedure TMainForm.CsvClick(Sender: TObject);
var
  FS: TFileStream;
  I: Integer;
  Txt: string;
  Q: TQso;
begin
  if Length(FQsos) = 0 then
  begin
    SetStatus(lblLogInfo, Tr('The log is empty - press Refresh first'), False);
    Exit;
  end;
  dlgSave.Filter := 'CSV (*.csv)|*.csv|*.*|*.*';
  dlgSave.DefaultExt := 'csv';
  dlgSave.FileName := 'wavelog_' + FormatDateTime('yyyymmdd', Now) + '.csv';
  if not dlgSave.Execute then Exit;
  try
    FS := TFileStream.Create(dlgSave.FileName, fmCreate);
    try
      Txt := #$EF#$BB#$BF + 'Date;Time;Call;Band;Freq;Mode;RST sent;RST rcvd;Name;QTH;' +
        'Locator;Power;DXCC;Country;Comment' + #13#10;
      FS.WriteBuffer(Txt[1], Length(Txt));
      for I := High(FQsos) downto 0 do
      begin
        Q := FQsos[I];
        Txt := FmtDate(Q.QDate) + ';' + FmtTime(Q.QTime) + ';' + CsvQ(Q.Call) + ';' +
          Q.Band + ';' + Q.Freq + ';' + CsvQ(Q.Mode) + ';' + CsvQ(Q.RstS) + ';' +
          CsvQ(Q.RstR) + ';' + CsvQ(Q.Name) + ';' + CsvQ(Q.Qth) + ';' +
          CsvQ(Q.Locator) + ';' + CsvQ(Q.Power) + ';' + Q.Dxcc + ';' +
          CsvQ(Q.Country) + ';' + CsvQ(Q.Comment) + #13#10;
        FS.WriteBuffer(Txt[1], Length(Txt));
      end;
    finally
      FS.Free;
    end;
    SetStatus(lblLogInfo, Tr('Exported') + ': ' + IntToStr(Length(FQsos)) +
      ' QSO -> ' + dlgSave.FileName, True);
  except
    on E: Exception do
      SetStatus(lblLogInfo, Tr('Error') + ': ' + E.Message, False);
  end;
end;

{ ---------- edit / delete ---------- }

function TMainForm.SelectedQso(out AIndex: Integer): Boolean;
begin
  AIndex := Grid.Row - 1;
  Result := FLogLoaded and (AIndex >= 0) and (AIndex <= High(FQsos));
  if not Result then
    SetStatus(lblLogInfo, Tr('Select a QSO in the table'), False)
  else if not CanEdit then
  begin
    SetStatus(lblLogInfo, Tr('Editing and deleting need an API v2 token (wl2_...)'), False);
    Result := False;
  end;
end;

procedure TMainForm.EditClick(Sender: TObject);
var
  Info: TLookupInfo;
  E: string;
  X, SI: Integer;
  Old, Q: TQso;
  A: TQsoAction;
  J: TNetJob;
begin
  if not SelectedQso(X) then Exit;
  Old := FQsos[X];
  Q := Old;
  BeginModal;
  try
    A := EditQso(Self, Q, {$IFDEF WINDOWS}False{$ELSE}Cfg.Compact{$ENDIF});
  finally
    EndModal;
  end;
  { a QSO of this session stays in the session table after editing }
  if A = qaSave then
    for SI := 0 to High(FSessQ) do
      if SameQso(FSessQ[SI], Old) then FSessQ[SI] := Q;
  case A of
    qaSave:
      if Cfg.Offline then
      begin
        Q.Id := Old.Id;
        if (Q.Call <> Old.Call) or (Q.Dxcc = '') then
          if LocalLookup(Q.Call, Q.QDate, Info) then
          begin
            Q.Dxcc := IntToStr(Info.DxccId);
            Q.Country := Info.Country;
          end;
        if DbUpdate(Q, E) then
        begin
          SetStatus(lblLogInfo, Tr('Saved') + ': ' + Q.Call, True);
          FQuietRefresh := True;
          LocalReload;
          FQuietRefresh := False;
        end
        else
          SetStatus(lblLogInfo, Tr('Error') + ': ' + E, False);
      end
      else
      begin
        J := TNetJob.Create(nkUpdate);
        J.Q := Old;
        J.NewQ := Q;
        J.OnDone := @OnEdited;
        SetStatus(lblLogInfo, Tr('Saving') + ' ' + Q.Call + ' ...', True);
        NetPost(J);
      end;
    qaDelete: DeleteClick(nil);
  end;
end;

procedure TMainForm.DeleteClick(Sender: TObject);
var
  E, S: string;
  X: Integer;
  Q: TQso;
  J: TNetJob;
  Ans: Integer;
begin
  if not SelectedQso(X) then Exit;
  Q := FQsos[X];
  BeginModal;
  try
    if Cfg.Offline then S := Tr('Delete the QSO with %s (%s %s) from the local logbook?')
    else S := Tr('Delete the QSO with %s (%s %s) from Wavelog?');
    Ans := MessageDlg(Format(S,
      [Q.Call, FmtDate(Q.QDate), FmtTime(Q.QTime)]), mtConfirmation, [mbYes, mbNo], 0, mbNo);
  finally
    EndModal;
  end;
  if Ans <> mrYes then Exit;
  if Cfg.Offline then
  begin
    if DbDelete(Q.Id, E) then
    begin
      SetStatus(lblLogInfo, Tr('Deleted') + ': ' + Q.Call, True);
      FQuietRefresh := True;
      LocalReload;
      FQuietRefresh := False;
    end
    else
      SetStatus(lblLogInfo, Tr('Error') + ': ' + E, False);
    Exit;
  end;
  J := TNetJob.Create(nkDelete);
  J.Q := Q;
  J.OnDone := @OnEdited;
  SetStatus(lblLogInfo, Tr('Deleting') + ' ' + Q.Call + ' ...', True);
  NetPost(J);
end;

procedure TMainForm.OnEdited(AJob: TNetJob);
begin
  if AJob.Ok then
  begin
    if AJob.Kind = nkDelete then
      SetStatus(lblLogInfo, Tr('Deleted') + ': ' + AJob.Q.Call, True)
    else
      SetStatus(lblLogInfo, Tr('Saved') + ': ' + AJob.NewQ.Call, True);
    FLogLoaded := True;
    RefreshClick(FTimer);  { quiet reload, keeps the scroll position }
  end
  else
    SetStatus(lblLogInfo, Tr('Error') + ': ' + Tr(AJob.Msg), False);
end;

procedure TMainForm.GridDblClick(Sender: TObject);
begin
  if CanEdit then EditClick(nil);
end;

procedure TMainForm.GridKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (Key = VK_RETURN) and (Shift = []) and CanEdit then
  begin
    Key := 0;
    EditClick(nil);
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
  chView := MakeChips(Bar, Tr('View'), Tr('Overview') + ',DXCC', 20, 6, 190);
  chView.ItemIndex := 0;
  chView.OnChange := @ViewChange;
  chPeriod := MakeChips(Bar, Tr('Period'), Tr('All time') + ',' + Tr('12 months') + ',' +
    Tr('30 days') + ',' + Tr('7 days') + ',' + Tr('Today'), 230, 6, 600);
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
  Dx := (chView.ItemIndex = 1);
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
  K: string;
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

    SetLength(FDxAll, 0);
    N := 0;
    Map.Sorted := True;
    for I := 0 to High(FQsos) do
    begin
      if (FQsos[I].Dxcc <> '') and (FQsos[I].Dxcc <> '0') then
        K := FQsos[I].Dxcc
      else
        K := UpperCase(Trim(FQsos[I].Country));
      if K = '' then Continue;
      X := Map.IndexOf(K);
      if X < 0 then
      begin
        SetLength(FDxAll, N + 1);
        FDxAll[N].Name := FQsos[I].Country;
        if FDxAll[N].Name = '' then FDxAll[N].Name := 'DXCC ' + FQsos[I].Dxcc;
        SetLength(FDxAll[N].Marks, FDxBands.Count);
        for J := 0 to FDxBands.Count - 1 do FDxAll[N].Marks[J] := 0;
        Map.AddObject(K, TObject(PtrInt(N)));
        X := N;
        Inc(N);
      end
      else
        X := PtrInt(Map.Objects[X]);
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
    lblDxInfo.Caption := Format(Tr('DXCC: %d, confirmed: %d  -  shown %d  -  W - worked, C - confirmed'),
      [Length(FDxAll), FDxConf, N]);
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
      if aCol = 0 then S := Tr('Country')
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


end.
