unit uMain;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, ExtCtrls, StdCtrls,
  Grids, LCLIntf, LCLType, DateUtils, Math, LazUTF8,
  uTheme, uControls, uLang, uSettings, uApi, uExtra, uSetForm, uNet, uSys,
  uQsoForm, uKeys, uMap, uLocalDb, uDxcc, uSound, uUpdate, uGrey, uSolar, uProfIcons, uOutbox,
  uLogView, uCat, uWsjt, uCluster;

type
  { a DX cluster spot with what the log says about it }
  TSpotRow = record
    S: TSpot;
    Band, Mode, Country: string;
    Adif: Integer;
    Kind: Integer;       { 0 = nothing special, 1 = worked on this band, 2 = new band, 3 = new country }
    Lat, Lon: Double;
    HasPos: Boolean;
  end;
  TSpotRows = array of TSpotRow;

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
    FLastId: Int64;       { server: the last QSO id we have (0 = load the whole log) }
    FSrvTotal: Int64;     { QSOs on the server at the last download (-1 = unknown) }
    FFullAt: TDateTime;   { the last download of the whole log }
    FForceFull: Boolean;  { the next refresh loads the whole log (after an edit / delete) }
    FFlushing: Boolean;   { the queue is being sent }
    FFlushSec: Integer;   { seconds since the last try to send the queue }
    FClockWarned: Boolean;
    FCallIdx: TStringList;  { "CALL" -> row in FQsos (sorted, for quick look-ups) }
    btnQueue: TWButton;   { "Send the queue (N)" }
    { log tab: filter, order, the rows shown (indexes into FQsos) }
    FView: TIdxArray;
    FFilter: TLogFilter;
    FSortCol: TLogCol;
    FSortDesc: Boolean;
    fLogSearch: TWField;
    chLogBand, chLogMode, chLogPeriod: TWChips;
    cbLogUnconf: TWCheck;
    lblLogCount: TLabel;
    FFilterTimer: TTimer;
    FFilterBusy: Boolean;   { filling the band / mode lists: no OnChange }
    { callsign field: history (Up / Down) and calls from the log as you type }
    FCallHist: TStringList;
    FHistPos: Integer;
    FHistTyped: string;
    FHistSetting: Boolean;
    FSugg: TListBox;
    FSuggSetting: Boolean;
    FBackupSec: Integer;  { seconds since the last look at the daily logbook copy }
    { transceiver (CAT) }
    FCatHz: Int64;
    FCatMode: string;
    FCatOnline: Boolean;
    FCatSetting: Boolean;  { the program sets frequency / mode: not sent back to the rig }
    { Wavelog api/radio }
    FRadioDirty, FRadioBusy, FRadioOff: Boolean;
    FRadioSec: Integer;
    { WSJT-X }
    FWsjtHz, FWsjtSetHz: Int64;
    FWsjtMode, FWsjtSetMode, FWsjtCall: string;
    FWsjtKeys: TStringList;
    FWsjtTime: Boolean;    { the form holds the time of a WSJT-X QSO (manual time) }
    { propagation / satellite, contest exchange }
    chProp: TWChips;
    fSat, fStx, fSrx: TWField;
    FConfDxcc, FConfDxccBand: TStringList;  { confirmed countries (and on bands) }
    FAward: Integer;       { statistics table: 0 DXCC, 1 CQ zones, 2 ITU zones, 3 WPX, 4 VUCC }
    { DX cluster page }
    SpotGrid: TDrawGrid;
    chSpotBand: TWChips;
    cbSpotNew: TWCheck;
    lblSpotInfo: TLabel;
    btnCluster: TWButton;
    FSpots: TSpotRows;     { newest first }
    FSpotView: TIdxArray;
    FUpdPending: Boolean; { show the update window when the program is free }
    FUpdSec: Integer;     { seconds since the last update check }
    btnTheme: TWButton;
    NavBtn: array[0..5] of TWButton;
    Pages: array[0..5] of TPanel;   { 0 QSO, 1 log, 2 -, 3 statistics, 4 map, 5 DX cluster }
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
    btnCsv, btnEdit, btnDelete, btnUpload: TWButton;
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
    procedure FlushOutbox;
    procedure UploadClick(Sender: TObject);
    procedure OnUploadProgress(AJob: TNetJob);
    procedure OnUploaded(AJob: TNetJob);
    procedure OnFlushed(AJob: TNetJob);
    procedure QueueClick(Sender: TObject);
    procedure UpdateQueueButton;
    procedure MergeFetched(const ANew: TQsoArray; const AMsg: string);
    { log tab }
    procedure RebuildView;
    procedure FillLogFilters;
    procedure LogFilterChange(Sender: TObject);
    procedure LogSearchChange(Sender: TObject);
    procedure FilterTick(Sender: TObject);
    procedure GridMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState;
      X, Y: Integer);
    function SelectedRows: TIdxArray;
    function ExportRows: TIdxArray;
    procedure EditIndex(X: Integer);
    procedure DeleteRows(const ARows: TIdxArray);
    procedure OnDeletedMany(AJob: TNetJob);
    { callsign field }
    procedure AddHistory(const ACall: string);
    procedure HistoryStep(ADelta: Integer);
    procedure UpdateSugg;
    procedure HideSugg;
    procedure AcceptSugg;
    procedure SuggDraw(Control: TWinControl; Index: Integer; ARect: TRect;
      State: TOwnerDrawState);
    procedure SuggMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState;
      X, Y: Integer);
    procedure CallLeave(Sender: TObject);
    procedure ApplyTemplate(AIndex: Integer);
    procedure DoBackup;
    { transceiver and WSJT-X }
    procedure StartRig;
    procedure UpdateFreqTitle;
    function WsjtFresh: Boolean;
    procedure SetFormFreq(AHz: Int64);
    procedure SetFormMode(const AMode: string);
    procedure TuneRig;
    procedure FreqLeave(Sender: TObject);
    procedure CatChanged(Sender: TObject);
    procedure SendRadio;
    procedure OnRadio(AJob: TNetJob);
    procedure WsjtMessage(const AMsg: TWsjtMsg);
    procedure LogQso(const AQ: TQso; ASource: Integer);
    { satellite / propagation, contest }
    procedure PropChange(Sender: TObject);
    procedure ContestFields(AValue: Boolean);
    { awards }
    function AwardKey(const Q: TQso; out AName: string): string;
    { DX cluster }
    procedure BuildCluster;
    procedure StartCluster;
    procedure ClusterSpots(const ASpots: TSpotArray);
    procedure ClusterState(Sender: TObject);
    procedure ClusterClick(Sender: TObject);
    procedure SpotFilter(Sender: TObject);
    procedure SpotRecheck;
    procedure SpotDrawCell(Sender: TObject; aCol, aRow: Integer; aRect: TRect;
      aState: TGridDrawState);
    procedure SpotDblClick(Sender: TObject);
    procedure SpotResize(Sender: TObject);
    procedure SpotBarResize(Sender: TObject);
    procedure SpotsToGrey;
    function CallRows(const ACall: string): TIdxArray;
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

{ confirmations as small coloured letters: L = LoTW, E = eQSL, P = paper QSL }
procedure DrawQslMarks(C: TCanvas; const R: TRect; const AQsl: string);
const
  Letters = 'LEP';
var
  I, X, Y, S, TW, TH: Integer;
  Ch: Char;
begin
  if AQsl = '' then Exit;
  S := Sc(19);
  X := R.Left + Sc(8);
  Y := R.Top + ((R.Bottom - R.Top) - S) div 2;
  C.Font.Style := [fsBold];
  for I := 1 to Length(Letters) do
  begin
    Ch := Letters[I];
    if Pos(Ch, AQsl) = 0 then Continue;
    case Ch of
      'L': C.Brush.Color := Theme.Good;
      'E': C.Brush.Color := Theme.Accent;
    else
      C.Brush.Color := Theme.Warn;
    end;
    C.Pen.Color := C.Brush.Color;
    C.Brush.Style := bsSolid;
    C.RoundRect(X, Y, X + S, Y + S, Sc(6), Sc(6));
    C.Brush.Style := bsClear;
    C.Font.Color := clWhite;
    TW := C.TextWidth(Ch);
    TH := C.TextHeight(Ch);
    C.TextOut(X + (S - TW) div 2, Y + (S - TH) div 2, Ch);
    Inc(X, S + Sc(4));
  end;
  C.Brush.Style := bsSolid;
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
  FCallIdx := TStringList.Create;
  FCallIdx.Sorted := True;
  FCallIdx.Duplicates := dupAccept;
  FCallIdx.CaseSensitive := True;
  OutboxLoad;  { QSOs that did not reach the server last time }
  FSrvTotal := -1;
  ClearFilter(FFilter);
  FSortCol := lcDate;
  FSortDesc := True;
  FCallHist := TStringList.Create;
  FHistPos := -1;
  FWsjtKeys := TStringList.Create;
  CatOnChange := @CatChanged;
  WsjtOnMessage := @WsjtMessage;
  ClusterOnSpots := @ClusterSpots;
  ClusterOnState := @ClusterState;
  FConfDxcc := TStringList.Create;
  FConfDxcc.Sorted := True;
  FConfDxcc.Duplicates := dupIgnore;
  FConfDxccBand := TStringList.Create;
  FConfDxccBand.Sorted := True;
  FConfDxccBand.Duplicates := dupIgnore;
  FFilterTimer := TTimer.Create(Self);
  FFilterTimer.Enabled := False;
  FFilterTimer.Interval := 300;
  FFilterTimer.OnTimer := @FilterTick;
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
  BuildCluster;
  { everything above is laid out for 100 %; one pass scales it to UIScale }
  ScaleForm(Self);
  FSugg.ItemHeight := Sc(26);
  SpotGrid.DefaultRowHeight := Sc(30);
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
  CatOnChange := nil;
  WsjtOnMessage := nil;
  ClusterOnSpots := nil;
  ClusterOnState := nil;
  CatStop;
  WsjtStop;
  ClusterStop;
  NetShutdown;  { no more callbacks into this (soon freed) form }
  FStationIds.Free;
  FStationNames.Free;
  FStationGrids.Free;
  FSeenDxcc.Free;
  FSeenDxccBand.Free;
  FSeenGrid.Free;
  FSeenGridBand.Free;
  FCallIdx.Free;
  FCallHist.Free;
  FWsjtKeys.Free;
  FConfDxcc.Free;
  FConfDxccBand.Free;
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
  NavBtn[5] := MakeButton(pnlHeader, Tr('Cluster'), 816, 21, 88, 34, False, @NavClick);
  NavBtn[5].Tag := 5;

  { right: theme switch + settings }
  pnlClock := MakePanel(pnlHeader, 1);
  pnlClock.Align := alRight;
  pnlClock.Width := 148;  { theme, compact, settings: three icons }
  pnlClock.BorderSpacing.Right := 16;

  btnTheme := MakeButton(pnlClock, '', 0, 18, 44, 40, False, @ThemeClick);
  btnTheme.Icon := wiMoon;
  btnTheme.Hint := Tr('Theme');
  btnTheme.ShowHint := True;

  btnCompact := MakeButton(pnlClock, '', 52, 18, 44, 40, False, @CompactClick);
  btnCompact.Icon := wiCompact;
  btnCompact.Hint := Tr('Compact mode');
  btnCompact.ShowHint := True;

  NavBtn[2] := MakeButton(pnlClock, '', 104, 18, 44, 40, False, @SettingsClick);
  NavBtn[2].Tag := 2;
  NavBtn[2].Icon := wiGear;
  NavBtn[2].Hint := Tr('Settings');
  NavBtn[2].ShowHint := True;

  pnlBody := MakePanel(Self, 0);
  pnlBody.Align := alClient;

  for I := 0 to 5 do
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
  { contest: the exchange in the place of "Name" (ContestFields) }
  fStx := MakeField(Card, Tr('Sent'), 606, 18, 110);
  fStx.Edit.TabStop := False;
  fSrx := MakeField(Card, Tr('Received'), 728, 18, 108);
  fSrx.Edit.CharCase := ecUpperCase;
  fStx.Visible := False;
  fSrx.Visible := False;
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
  { modes chosen in Settings; the ones that do not fit go into a "..." button }
  chMode := MakeChips(Card, Tr('Mode'), ModeList('2m'), 20, 88, 816);
  chMode.Overflow := True;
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
  fComment := MakeField(Card, Tr('Comment'), 466, 228, 250);
  { propagation (SAT, ES, TR ...) and the satellite; LayoutEntry places them }
  fSat := MakeField(Card, Tr('Satellite'), 618, 228, 98);
  fSat.Edit.CharCase := ecUpperCase;
  fSat.Value := Cfg.SatName;
  chProp := MakeChips(Card, Tr('Propagation'), '-,SAT,ES,TR,EME,MS,AUR,F2,RPT,IRL,INTERNET',
    728, 228, 108);
  chProp.DropDown := True;
  I := chProp.Items.IndexOf(Cfg.PropMode);
  if I < 0 then I := 0;
  chProp.SelectSilent(I);
  chProp.OnChange := @PropChange;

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
  { QSOs that did not reach the server: visible only while there are some }
  btnQueue := MakeButton(Card, Format(Tr('Send the queue (%d)'), [0]), 314, 376, 230, 44,
    False, @QueueClick);
  btnQueue.Visible := False;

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
  RecentGrid.ColCount := 9;
  RecentGrid.RowCount := 1;
  RecentGrid.DefaultRowHeight := 30;
  RecentGrid.GridLineWidth := 0;
  RecentGrid.Options := [goRowSelect, goThumbTracking];
  RecentGrid.ScrollBars := ssAutoVertical;
  RecentGrid.DefaultDrawing := False;
  RecentGrid.ColWidths[0] := Sc(110);
  RecentGrid.ColWidths[1] := Sc(70);
  RecentGrid.ColWidths[2] := Sc(130);
  RecentGrid.ColWidths[3] := Sc(80);
  RecentGrid.ColWidths[4] := Sc(80);
  RecentGrid.ColWidths[5] := Sc(100);
  RecentGrid.ColWidths[6] := Sc(80);
  RecentGrid.ColWidths[7] := Sc(180);
  RecentGrid.ColWidths[8] := Sc(220);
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
  ContestFields(True);  { the exchange to send (contest on) }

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
  fCall.OnLeave := @CallLeave;

  { calls from the log that contain what is typed (Down / Up, Enter to take one) }
  FSugg := TListBox.Create(Self);
  FSugg.Parent := Card;
  FSugg.Visible := False;
  FSugg.Style := lbOwnerDrawFixed;
  FSugg.ItemHeight := 26;
  FSugg.BorderStyle := bsSingle;
  FSugg.TabStop := False;
  FSugg.Font.Size := 11;
  FSugg.Font.Style := [fsBold];
  FSugg.OnDrawItem := @SuggDraw;
  FSugg.OnMouseDown := @SuggMouseDown;
  fPower.OnLeave := @PowerExit;
  fFreq.OnLeave := @FreqLeave;
end;

procedure TMainForm.BuildLog;
var
  Bar, Wrap: TPanel;
begin
  Bar := MakePanel(Pages[1], 0);
  Bar.Align := alTop;
  Bar.Height := 80;

  btnRefresh := MakeButton(Bar, Tr('Refresh'), 20, 12, 120, 34, True, @RefreshClick);
  btnExport := MakeButton(Bar, Tr('Export ADIF'), 152, 12, 140, 34, False, @ExportClick);
  btnImport := MakeButton(Bar, Tr('Import ADIF'), 304, 12, 140, 34, False, @ImportClick);
  btnCsv := MakeButton(Bar, Tr('Export CSV'), 456, 12, 120, 34, False, @CsvClick);
  btnEdit := MakeButton(Bar, Tr('Edit'), 588, 12, 110, 34, False, @EditClick);
  btnDelete := MakeButton(Bar, Tr('Delete'), 710, 12, 110, 34, False, @DeleteClick);
  { local logbook -> the Wavelog server (after work in the field) }
  btnUpload := MakeButton(Bar, Tr('Send to Wavelog'), 832, 12, 160, 34, False, @UploadClick);
  btnUpload.Visible := False;

  { filter row: text, band, mode, period, only unconfirmed }
  Bar.Height := 140;
  fLogSearch := MakeField(Bar, Tr('Search'), 20, 52, 250);
  fLogSearch.Edit.TextHint := Tr('callsign, name, QTH, comment, country');
  fLogSearch.OnChange := @LogSearchChange;
  chLogBand := MakeChips(Bar, Tr('Band'), Tr('All'), 282, 52, 130);
  chLogBand.DropDown := True;
  chLogBand.OnChange := @LogFilterChange;
  chLogMode := MakeChips(Bar, Tr('Mode'), Tr('All'), 424, 52, 130);
  chLogMode.DropDown := True;
  chLogMode.OnChange := @LogFilterChange;
  chLogPeriod := MakeChips(Bar, Tr('Period'), Tr('All time') + ',' + Tr('Today') + ',' +
    Tr('7 days') + ',' + Tr('30 days') + ',' + Tr('This year'), 566, 52, 150);
  chLogPeriod.DropDown := True;
  chLogPeriod.OnChange := @LogFilterChange;
  cbLogUnconf := TWCheck.Create(Self);
  cbLogUnconf.Parent := Bar;
  cbLogUnconf.SetBounds(730, 76, 260, 30);
  cbLogUnconf.Title := Tr('Only unconfirmed');
  cbLogUnconf.OnChange := @LogFilterChange;

  lblLogInfo := MakeLabel(Bar, '', 1);
  lblLogInfo.AutoSize := False;
  lblLogInfo.SetBounds(20, 110, 700, 26);
  lblLogInfo.Layout := tlCenter;
  lblLogCount := MakeLabel(Bar, '', 1);
  lblLogCount.AutoSize := False;
  lblLogCount.SetBounds(730, 110, 330, 26);
  lblLogCount.Layout := tlCenter;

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
  Grid.ColCount := 9;
  Grid.RowCount := 1;
  Grid.DefaultRowHeight := 30;
  Grid.GridLineWidth := 0;
  { Shift / Ctrl + click: several rows (delete, export) }
  Grid.Options := [goRowSelect, goThumbTracking, goRangeSelect];
  Grid.RangeSelectMode := rsmMulti;
  Grid.ScrollBars := ssNone;  { we draw our own thin scrollbar (Scroll) }
  Grid.DefaultDrawing := False;
  Grid.OnMouseDown := @GridMouseDown;
  Grid.ColWidths[0] := Sc(110);
  Grid.ColWidths[1] := Sc(70);
  Grid.ColWidths[2] := Sc(130);
  Grid.ColWidths[3] := Sc(80);
  Grid.ColWidths[4] := Sc(80);
  Grid.ColWidths[5] := Sc(100);
  Grid.ColWidths[6] := Sc(80);   { QSL: P / L / E }
  Grid.ColWidths[7] := Sc(180);
  Grid.ColWidths[8] := Sc(220);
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
  if btnUpload <> nil then btnUpload.Visible := Cfg.Offline;
  UpdateQueueButton;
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
  P, X, Y, W, N: Integer;
  Segs: array[0..7] of string;
  Dots: array[0..7] of TColor;

  procedure AddSeg(const AText: string; AColor: TColor);
  begin
    if N > High(Segs) then Exit;
    Segs[N] := AText;
    Dots[N] := AColor;
    Inc(N);
  end;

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
          if Length(Outbox) > 0 then
          begin
            Dot := Theme.Warn;
            S := S + FootSep + Format(Tr('in the queue: %d'), [Length(Outbox)]);
          end;
        end;
      2:
        begin
          Dot := Theme.Bad;
          S := S + FootSep + Tr('no connection');
          if FNetErr <> '' then S := S + ' (' + FNetErr + ')';
          if FRetryIn > 0 then S := S + FootSep + Format(Tr('next try in %d s'), [FRetryIn]);
          if Length(Outbox) > 0 then
            S := S + FootSep + Format(Tr('in the queue: %d'), [Length(Outbox)]);
        end;
    else
      Dot := Theme.Dim;
      S := S + FootSep + Tr('connecting ...');
    end;
  end;
  { the server (or the local logbook) is the first part; the rig, WSJT-X, the
    cluster and the PC clock follow, each with its own dot: an orange CAT dot
    does not make the server look offline }
  N := 0;
  AddSeg(S, Dot);
  if CatActive then
  begin
    if FCatOnline then
      AddSeg('CAT ' + HzToMHzText(FCatHz) + ' ' + FCatMode, Theme.Good)
    else
      AddSeg(Tr('CAT: the rig does not answer'), Theme.Warn);
  end;
  if Cfg.WsjtOn then
  begin
    if WsjtErr <> '' then
      AddSeg('WSJT-X: ' + Tr('error'), Theme.Warn)
    else if WsjtFresh then
      AddSeg(WsjtLastId, Theme.Good)
    else
      AddSeg(Tr('WSJT-X: waiting'), Theme.Dim);
  end;
  if ClusterRunning then
  begin
    if ClusterOnline then
      AddSeg(Format(Tr('cluster: %d spots'), [Length(FSpots)]), Theme.Good)
    else
      AddSeg(Tr('cluster: no connection'), Theme.Warn);
  end;
  { the PC clock is off (seen in the server's answers) }
  if (not Cfg.Offline) and (ServerClockAt > 0) and (Abs(ServerClockDiff) > 2.5) then
  begin
    if ServerClockDiff > 0 then
      AddSeg(Format(Tr('PC clock behind by %d s'), [Round(ServerClockDiff)]), Theme.Warn)
    else
      AddSeg(Format(Tr('PC clock ahead by %d s'), [Round(-ServerClockDiff)]), Theme.Warn);
  end;
  { centred: dot + text, dot + text ... }
  W := 0;
  for P := 0 to N - 1 do
  begin
    Inc(W, Sc(14) + C.TextWidth(Segs[P]));
    if P > 0 then Inc(W, Sc(22));
  end;
  X := (FootBox.Width - W) div 2;
  if X < 0 then X := 0;
  Y := FootBox.Height div 2;
  for P := 0 to N - 1 do
  begin
    if P > 0 then Inc(X, Sc(22));
    C.Brush.Style := bsSolid;
    C.Pen.Color := Dots[P];
    C.Brush.Color := Dots[P];
    C.Ellipse(X, Y - Sc(4), X + Sc(8), Y + Sc(4));
    C.Brush.Style := bsClear;
    C.Font.Color := Theme.Dim;
    C.TextOut(X + Sc(14), Y - C.TextHeight(Segs[P]) div 2, Segs[P]);
    Inc(X, Sc(14) + C.TextWidth(Segs[P]));
  end;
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
  FSugg.Color := Theme.Field;
  FSugg.Font.Color := Theme.Text;
  SpotGrid.Color := Theme.Field;
  SpotGrid.Invalidate;
  Invalidate;
end;

procedure TMainForm.ShowPage(AIndex: Integer);
var
  I: Integer;
begin
  HideSugg;
  for I := 0 to 5 do
  begin
    Pages[I].Visible := (I = AIndex);
    NavBtn[I].Primary := (I = AIndex);
  end;
  if AIndex = 5 then SpotFilter(nil);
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
  StartRig;  { transceiver (CAT), WSJT-X }
  StartCluster;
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

{ ---------- the rest of the main window, one file per part ---------- }
{ (methods of TMainForm; the order of the files matters only for the few
  plain helper routines, which come before their first use) }

{$I uMainLocal.inc}
{$I uMainEntry.inc}
{$I uMainHints.inc}
{$I uMainWindow.inc}
{$I uMainRecent.inc}
{$I uMainSync.inc}
{$I uMainLog.inc}
{$I uMainCall.inc}
{$I uMainRig.inc}
{$I uMainCluster.inc}
{$I uMainStats.inc}
{$I uMainMap.inc}

end.
