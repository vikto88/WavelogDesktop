unit uControls;

{ Self-drawn controls: they look identical on Windows XP ... Windows 11 and Linux,
  because everything is painted by our own code with colors from uTheme. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Controls, Graphics, StdCtrls, ExtCtrls, Types, LazUTF8, LCLType, Menus, uTheme;

const
  CardPad = 0;  { extra room around a card (0 = no shadow) }

type
  { what may be typed into a TWField }
  TWNumMode = (nmNone, nmFreq, nmList, nmInt, nmRst, nmDate, nmTime, nmCall, nmLoc);

  TWIcon = (wiNone, wiGear, wiMoon, wiSun, wiCompact);

  { TWCard - rounded card with a soft shadow. Children are placed
    CardPad pixels from the control edge (the shadow lives in the padding). }
  TWCard = class(TPanel)
  protected
    procedure Paint; override;
  public
    constructor Create(AOwner: TComponent); override;
  end;

  { TWButton - flat rounded button, optional self-drawn icon + caption }
  TWButton = class(TCustomControl)
  private
    FTitle: string;
    FPrimary: Boolean;
    FHover: Boolean;
    FDown: Boolean;
    FIcon: TWIcon;
    FOnHeader: Boolean;
    FPicture: TGraphic;  { not owned }
    procedure SetTitle(const AValue: string);
    procedure SetPrimary(AValue: Boolean);
    procedure SetIcon(AValue: TWIcon);
  protected
    procedure Paint; override;
    procedure MouseEnter; override;
    procedure MouseLeave; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
  public
    constructor Create(AOwner: TComponent); override;
    property Title: string read FTitle write SetTitle;
    property Primary: Boolean read FPrimary write SetPrimary;
    { True = button sits on the dark header and uses header colors }
    property OnHeader: Boolean read FOnHeader write FOnHeader;
    { Icon is drawn with lines/circles (no image files, no icon fonts) }
    property Icon: TWIcon read FIcon write SetIcon;
    { a small picture in the middle (square icon buttons); the caller keeps it }
    property Picture: TGraphic read FPicture write FPicture;
    property OnClick;
  end;

  { TWField - caption on top + rounded box with a borderless TEdit inside }
  TWField = class(TCustomControl)
  private
    FTitle: string;
    FEdit: TEdit;
    FFocused: Boolean;
    FNumMode: TWNumMode;
    FBold: Boolean;
    FOnChange, FOnLeave: TNotifyEvent;
    procedure SetBold(AValue: Boolean);
    procedure EditEnter(Sender: TObject);
    procedure EditExit(Sender: TObject);
    procedure EditChange(Sender: TObject);
    procedure EditKeyPress(Sender: TObject; var Key: Char);
    procedure EditUtf8KeyPress(Sender: TObject; var UTF8Key: TUTF8Char);
    function GetValue: string;
    procedure SetValue(const AValue: string);
    procedure SetTitle(const AValue: string);
    procedure LayoutEdit;
  protected
    procedure Paint; override;
    procedure Resize; override;
  public
    constructor Create(AOwner: TComponent); override;
    procedure ApplyColors;
    property Edit: TEdit read FEdit;
    property Title: string read FTitle write SetTitle;
    property Value: string read GetValue write SetValue;
    { numeric fields drop letters (typed or pasted); comma becomes a dot }
    property NumMode: TWNumMode read FNumMode write FNumMode;
    { bold title and text (main window); set before ScaleForm }
    property Bold: Boolean read FBold write SetBold;
    { OnChange gets the inner TEdit as Sender }
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    property OnLeave: TNotifyEvent read FOnLeave write FOnLeave;
  end;

  { TWChips - a row of mutually exclusive buttons (mode, theme, language) }
  TWChips = class(TCustomControl)
  private
    FTitle: string;
    FItems: TStringList;
    FIndex: Integer;
    FRects: array of TRect;
    FOnChange: TNotifyEvent;
    FFireSame: Boolean;
    FDropDown: Boolean;
    FTitleBold: Boolean;
    FMenu: TPopupMenu;
    FMarks: TStringList;  { item=colour: a coloured bar under the item text }
    FVertical: Boolean;
    FOverflow: Boolean;
    FMoreAt: Integer;     { first item that went into the "..." menu, -1 = none }
    FMoreRect: TRect;
    procedure SetIndex(AValue: Integer);
    procedure PaintVertical;
    procedure ShowMenu(AFrom: Integer; const AAt: TPoint);
    procedure SetDropDown(AValue: Boolean);
    procedure MenuClick(Sender: TObject);
    procedure PaintDrop;
    procedure SetTitle(const AValue: string);
  protected
    procedure Paint; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    property Items: TStringList read FItems;
    property ItemIndex: Integer read FIndex write SetIndex;
    { change the selection WITHOUT firing OnChange; -1 = nothing selected }
    procedure SelectSilent(AValue: Integer);
    { True = clicking the already selected chip fires OnChange again (presets) }
    property FireSame: Boolean read FFireSame write FFireSame;
    { True = one button with the selected item and a list on click
      (for long lists, e.g. station profiles) }
    property DropDown: Boolean read FDropDown write SetDropDown;
    { bold, slightly larger title (main window) }
    property TitleBold: Boolean read FTitleBold write FTitleBold;
    { coloured bar under an item (e.g. band conditions); clNone removes it }
    procedure SetMark(const AItem: string; AColor: TColor);
    procedure ClearMarks;
    property Title: string read FTitle write SetTitle;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    { width the chips (and the title) need, measured without a window handle }
    function ContentWidth: Integer;
    { items one under another (the tab list of the settings window) }
    property Vertical: Boolean read FVertical write FVertical;
    { items that do not fit go into a "..." chip with a list (the modes) }
    property Overflow: Boolean read FOverflow write FOverflow;
  end;

  { TWPills - a pale strip with coloured rounded "pills" (callsign information),
    wraps into several rows }
  TPillKind = (pkInfo, pkNeutral, pkNew, pkBad, pkGood);

  TWPills = class(TCustomControl)
  private
    FTexts: array of string;
    FKinds: array of TPillKind;
    FHint: string;
  protected
    procedure Paint; override;
    procedure Resize; override;
  public
    constructor Create(AOwner: TComponent); override;
    procedure Clear;
    procedure Add(const AText: string; AKind: TPillKind);
    { shown dimmed when there are no pills }
    property EmptyText: string read FHint write FHint;
  end;

  { TWCheck - self-drawn check box with a caption }
  TWCheck = class(TCustomControl)
  private
    FTitle: string;
    FChecked: Boolean;
    FOnChange: TNotifyEvent;
    procedure SetChecked(AValue: Boolean);
    procedure SetTitle(const AValue: string);
  protected
    procedure Paint; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
  public
    constructor Create(AOwner: TComponent); override;
    property Checked: Boolean read FChecked write SetChecked;
    property Title: string read FTitle write SetTitle;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

  { TWNote - status message: tinted rounded bar (info / success / error) }
  TWNote = class(TCustomControl)
  private
    FText: string;
    FKind: Integer;   { 0 = info, 1 = success, 2 = error }
    FAge: Integer;
    FIdle: string;
    procedure SetText(const AValue: string);
  protected
    procedure Paint; override;
    procedure Resize; override;
  public
    constructor Create(AOwner: TComponent); override;
    procedure ShowMsg(const AText: string; AKind: Integer);
    { call once a second: success messages disappear after 10 s }
    procedure Tick;
    property Text: string read FText write SetText;
    property Kind: Integer read FKind;
    { shown (dimmed) when there is no message }
    property IdleText: string read FIdle write FIdle;
  end;

  { TWScroll - thin self-drawn vertical scrollbar (the system one cannot be themed) }
  TWScroll = class(TCustomControl)
  private
    FTotal, FPage, FPos: Integer;
    FDrag: Boolean;
    FDragOff: Integer;
    FOnChange: TNotifyEvent;
    function MaxPos: Integer;
    function ThumbRect: TRect;
    procedure SetTotal(AValue: Integer);
    procedure SetPage(AValue: Integer);
    procedure SetPos(AValue: Integer);
  protected
    procedure Paint; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
  public
    constructor Create(AOwner: TComponent); override;
    property Total: Integer read FTotal write SetTotal;
    property Page: Integer read FPage write SetPage;
    property Position: Integer read FPos write SetPos;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

{ Cyrillic letters typed on the Russian layout -> Latin letters on the same keys }
function CyrToLat(const S: string): string;
{ keeps only the characters allowed by AMode }
function CleanNum(const S: string; AMode: TWNumMode): string;
{ scales positions, sizes, spacings and own fonts of a whole form by UIScale }
{ scales one control and everything inside it (for controls added later) }
procedure ScaleTree(C: TControl);
procedure ScaleForm(AForm: TWinControl);

implementation

type
  TControlAccess = class(TControl);

function CyrToLat(const S: string): string;
const
  Cyr: array[0..25] of Word = (
    $0439, $0446, $0443, $043A, $0435, $043D, $0433, $0448, $0449, $0437,
    $0444, $044B, $0432, $0430, $043F, $0440, $043E, $043B, $0434,
    $044F, $0447, $0441, $043C, $0438, $0442, $044C);
  Lat = 'QWERTYUIOPASDFGHJKLZXCVBNM';
var
  I, J, Found, Cp: Integer;
  B: Byte;
begin
  Result := '';
  I := 1;
  while I <= Length(S) do
  begin
    B := Ord(S[I]);
    if (B >= $C0) and (B <= $DF) and (I < Length(S)) then
    begin
      Cp := ((B and $1F) shl 6) or (Ord(S[I + 1]) and $3F);
      if (Cp >= $0410) and (Cp <= $042F) then Cp := Cp + $20;  { capital -> small }
      Found := -1;
      for J := 0 to 25 do
        if Cyr[J] = Cp then
        begin
          Found := J;
          Break;
        end;
      if Found >= 0 then
        Result := Result + Lat[Found + 1]
      else
        Result := Result + Copy(S, I, 2);
      Inc(I, 2);
    end
    else
    begin
      Result := Result + S[I];
      Inc(I);
    end;
  end;
end;

function CleanNum(const S: string; AMode: TWNumMode): string;
var
  I: Integer;
  Ch: Char;
  Dot: Boolean;
  Src: string;
begin
  Result := '';
  Dot := False;
  Src := S;
  { callsign / locator: Russian layout -> Latin first, then letters and digits only }
  if AMode in [nmCall, nmLoc] then
  begin
    Src := UpperCase(CyrToLat(S));
    for I := 1 to Length(Src) do
      if (Src[I] in ['A'..'Z', '0'..'9']) or ((AMode = nmCall) and (Src[I] = '/')) then
        Result := Result + Src[I];
    Exit;
  end;
  for I := 1 to Length(Src) do
  begin
    Ch := Src[I];
    if Ch in ['0'..'9'] then
      Result := Result + Ch
    else
      case AMode of
        nmFreq:
          if (Ch in ['.', ',']) and not Dot then
          begin
            Result := Result + '.';
            Dot := True;
          end;
        nmList: if Ch in ['.', ',', ';', ' '] then Result := Result + Ch;
        nmRst: if Ch in ['+', '-'] then Result := Result + Ch;
        nmDate: if Ch = '-' then Result := Result + Ch;
        nmTime: if Ch = ':' then Result := Result + Ch;
      else
        if AMode = nmNone then Result := Result + Ch;
      end;
  end;
end;

procedure ScaleTree(C: TControl);
var
  I: Integer;
begin
  if C is TWinControl then
    for I := 0 to TWinControl(C).ControlCount - 1 do
      ScaleTree(TWinControl(C).Controls[I]);
  C.SetBounds(Sc(C.Left), Sc(C.Top), Sc(C.Width), Sc(C.Height));
  C.BorderSpacing.Around := Sc(C.BorderSpacing.Around);
  C.BorderSpacing.Left := Sc(C.BorderSpacing.Left);
  C.BorderSpacing.Top := Sc(C.BorderSpacing.Top);
  C.BorderSpacing.Right := Sc(C.BorderSpacing.Right);
  C.BorderSpacing.Bottom := Sc(C.BorderSpacing.Bottom);
  { a control that inherits its parent's font gets the scaled one anyway }
  if not TControlAccess(C).ParentFont then
  begin
    if TControlAccess(C).Font.Size = 0 then
      TControlAccess(C).Font.Size := Sc(9)
    else
      TControlAccess(C).Font.Size := Sc(TControlAccess(C).Font.Size);
  end;
end;

procedure ScaleForm(AForm: TWinControl);
var
  I: Integer;
begin
  if UIScale = 100 then Exit;
  AForm.DisableAlign;
  try
    for I := 0 to AForm.ControlCount - 1 do
      ScaleTree(AForm.Controls[I]);
    if TControlAccess(TControl(AForm)).Font.Size = 0 then
      TControlAccess(TControl(AForm)).Font.Size := Sc(9)
    else
      TControlAccess(TControl(AForm)).Font.Size := Sc(TControlAccess(TControl(AForm)).Font.Size);
  finally
    AForm.EnableAlign;
  end;
end;

function ParentBg(AControl: TControl): TColor;
begin
  if AControl.Parent <> nil then
    Result := AControl.Parent.Color
  else
    Result := Theme.Bg;
end;

procedure SetupFont(AFont: TFont; ASize: Integer);
begin
  if UIFontName <> 'default' then
    AFont.Name := UIFontName;
  AFont.Size := ASize;
end;

{ TWButton }

constructor TWButton.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Width := 120;
  Height := 36;
  Cursor := crHandPoint;
  SetupFont(Font, 10);
end;

procedure TWButton.SetTitle(const AValue: string);
begin
  FTitle := AValue;
  Invalidate;
end;

procedure TWButton.SetPrimary(AValue: Boolean);
begin
  if FPrimary = AValue then Exit;
  FPrimary := AValue;
  Invalidate;
end;

procedure TWButton.SetIcon(AValue: TWIcon);
begin
  if FIcon = AValue then Exit;
  FIcon := AValue;
  Invalidate;
end;

{ A gear drawn with plain lines and circles, so it needs no icon font or image. }
procedure DrawGear(ACanvas: TCanvas; CX, CY: Integer; AColor, ABg: TColor);
var
  I: Integer;
  A: Double;
begin
  ACanvas.Pen.Color := AColor;
  ACanvas.Pen.Width := 3;
  for I := 0 to 7 do
  begin
    A := I * Pi / 4;
    ACanvas.Line(CX + Round(Cos(A) * 6), CY + Round(Sin(A) * 6),
      CX + Round(Cos(A) * 10), CY + Round(Sin(A) * 10));
  end;
  ACanvas.Pen.Width := 1;
  ACanvas.Brush.Color := AColor;
  ACanvas.Ellipse(CX - 7, CY - 7, CX + 8, CY + 8);
  ACanvas.Brush.Color := ABg;
  ACanvas.Pen.Color := ABg;
  ACanvas.Ellipse(CX - 3, CY - 3, CX + 4, CY + 4);
end;

procedure DrawMoon(ACanvas: TCanvas; CX, CY: Integer; AColor, ABg: TColor);
begin
  ACanvas.Brush.Color := AColor;
  ACanvas.Pen.Color := AColor;
  ACanvas.Ellipse(CX - 8, CY - 8, CX + 9, CY + 9);
  ACanvas.Brush.Color := ABg;
  ACanvas.Pen.Color := ABg;
  ACanvas.Ellipse(CX - 2, CY - 10, CX + 13, CY + 5);
end;

procedure DrawCompact(ACanvas: TCanvas; CX, CY: Integer; AColor, ABg: TColor);
begin
  { a tiny "window" with a title bar }
  ACanvas.Pen.Color := AColor;
  ACanvas.Pen.Width := 2;
  ACanvas.Brush.Style := bsClear;
  ACanvas.Rectangle(CX - 9, CY - 7, CX + 10, CY + 8);
  ACanvas.Line(CX - 9, CY - 2, CX + 10, CY - 2);
  ACanvas.Pen.Width := 1;
  ACanvas.Brush.Style := bsSolid;
end;

procedure DrawSun(ACanvas: TCanvas; CX, CY: Integer; AColor, ABg: TColor);
var
  I: Integer;
  A: Double;
begin
  ACanvas.Pen.Color := AColor;
  ACanvas.Pen.Width := 2;
  for I := 0 to 7 do
  begin
    A := I * Pi / 4;
    ACanvas.Line(CX + Round(Cos(A) * 7), CY + Round(Sin(A) * 7),
      CX + Round(Cos(A) * 10), CY + Round(Sin(A) * 10));
  end;
  ACanvas.Pen.Width := 1;
  ACanvas.Brush.Color := AColor;
  ACanvas.Ellipse(CX - 5, CY - 5, CX + 6, CY + 6);
end;

procedure TWButton.MouseEnter;
begin
  inherited MouseEnter;
  FHover := True;
  Invalidate;
end;

procedure TWButton.MouseLeave;
begin
  inherited MouseLeave;
  FHover := False;
  FDown := False;
  Invalidate;
end;

procedure TWButton.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  FDown := True;
  Invalidate;
end;

procedure TWButton.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseUp(Button, Shift, X, Y);
  FDown := False;
  Invalidate;
end;

procedure TWButton.Paint;
var
  Bg, Fg, Bd: TColor;
  Sz: TSize;
  IX, TX: Integer;
begin
  if FPrimary then
  begin
    Bg := Theme.Accent;
    if FHover then Bg := Theme.AccentHover;
    Fg := Theme.AccentText;
    Bd := Bg;
  end
  else if FOnHeader then
  begin
    Bg := Theme.HeadBtn;
    if FHover then Bg := Theme.HeadBtnHover;
    Fg := Theme.HeadText;
    Bd := Theme.HeadBorder;
  end
  else
  begin
    Bg := Theme.Card;
    if FHover then Bg := Theme.Hover;
    Fg := Theme.Text;
    Bd := Theme.Border;
  end;
  if FDown then
  begin
    if FOnHeader and not FPrimary then Bg := Theme.HeadBtnHover else Bg := Theme.Hover;
  end;

  Canvas.Brush.Color := ParentBg(Self);
  Canvas.FillRect(ClientRect);
  Canvas.Brush.Color := Bg;
  Canvas.Pen.Color := Bd;
  Canvas.RoundRect(0, 0, Width, Height, Sc(10), Sc(10));

  if (FPicture <> nil) and not FPicture.Empty then
  begin
    { square icon, a little smaller than the button }
    if Width < Height then IX := Width - Sc(12) else IX := Height - Sc(12);
    Canvas.StretchDraw(Rect((Width - IX) div 2, (Height - IX) div 2,
      (Width - IX) div 2 + IX, (Height - IX) div 2 + IX), FPicture);
    Exit;
  end;

  Canvas.Font.Assign(Font);
  Canvas.Font.Color := Fg;
  Sz := Canvas.TextExtent(FTitle);

  if FIcon <> wiNone then
  begin
    if FTitle = '' then
      IX := Width div 2
    else
      IX := Sc(22);
    case FIcon of
      wiGear: DrawGear(Canvas, IX, Height div 2, Fg, Bg);
      wiMoon: DrawMoon(Canvas, IX, Height div 2, Fg, Bg);
      wiSun: DrawSun(Canvas, IX, Height div 2, Fg, Bg);
      wiCompact: DrawCompact(Canvas, IX, Height div 2, Fg, Bg);
    end;
    TX := Sc(36) + (Width - Sc(36) - Sz.cx) div 2;
  end
  else
    TX := (Width - Sz.cx) div 2;

  if FTitle <> '' then
  begin
    Canvas.Brush.Style := bsClear;
    Canvas.TextOut(TX, (Height - Sz.cy) div 2, FTitle);
    Canvas.Brush.Style := bsSolid;
  end;
end;

{ TWCard }

constructor TWCard.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  BevelOuter := bvNone;
  Caption := '';
  ParentBackground := False;
  DoubleBuffered := True;
end;

function MixColor(A, B: TColor; P: Integer): TColor;
begin
  A := ColorToRGB(A);
  B := ColorToRGB(B);
  Result := RGBToColor(
    (Red(A) * (100 - P) + Red(B) * P) div 100,
    (Green(A) * (100 - P) + Green(B) * P) div 100,
    (Blue(A) * (100 - P) + Blue(B) * P) div 100);
end;

procedure TWCard.Paint;
begin
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := Theme.Bg;
  Canvas.Pen.Style := psClear;
  Canvas.FillRect(ClientRect);
  Canvas.Pen.Style := psSolid;
  Canvas.Pen.Color := Theme.Border;
  Canvas.Brush.Color := Theme.Card;
  Canvas.RoundRect(CardPad, CardPad, Width - CardPad + 1, Height - CardPad + 1, Sc(20), Sc(20));
end;

{ TWField }

constructor TWField.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Width := 200;
  Height := 54;
  SetupFont(Font, 8);
  FEdit := TEdit.Create(Self);
  FEdit.Parent := Self;
  FEdit.BorderStyle := bsNone;
  SetupFont(FEdit.Font, 11);
  FEdit.OnEnter := @EditEnter;
  FEdit.OnExit := @EditExit;
  FEdit.OnChange := @EditChange;
  FEdit.OnKeyPress := @EditKeyPress;
  FEdit.OnUTF8KeyPress := @EditUtf8KeyPress;
  ApplyColors;
  LayoutEdit;
end;

procedure TWField.SetBold(AValue: Boolean);
begin
  FBold := AValue;
  if AValue then
  begin
    Font.Size := 9;
    Font.Style := [fsBold];
    FEdit.Font.Style := [fsBold];
  end
  else
  begin
    Font.Size := 8;
    Font.Style := [];
    FEdit.Font.Style := [];
  end;
  LayoutEdit;
  Invalidate;
end;

procedure TWField.ApplyColors;
begin
  FEdit.Color := Theme.Field;
  FEdit.Font.Color := Theme.Text;
  Invalidate;
end;

procedure TWField.EditEnter(Sender: TObject);
begin
  FFocused := True;
  Invalidate;
end;

procedure TWField.EditExit(Sender: TObject);
begin
  FFocused := False;
  Invalidate;
  if Assigned(FOnLeave) then FOnLeave(FEdit);
end;

procedure TWField.EditChange(Sender: TObject);
var
  T: string;
  P: Integer;
begin
  if FNumMode <> nmNone then
  begin
    T := CleanNum(FEdit.Text, FNumMode);
    if T <> FEdit.Text then
    begin
      P := FEdit.SelStart - (Length(FEdit.Text) - Length(T));
      if P < 0 then P := 0;
      if FNumMode in [nmCall, nmLoc] then P := Length(T);
      FEdit.Text := T;   { comes back here once more, then OnChange fires }
      FEdit.SelStart := P;
      Exit;
    end;
  end;
  if Assigned(FOnChange) then FOnChange(FEdit);
end;

{ callsign / locator: the typed character is replaced BEFORE it reaches the
  edit, so the Russian layout gives Latin letters right away (works the same
  with an empty field) }
procedure TWField.EditUtf8KeyPress(Sender: TObject; var UTF8Key: TUTF8Char);
var
  S: string;
begin
  if not (FNumMode in [nmCall, nmLoc]) then Exit;
  if (Length(UTF8Key) = 1) and (UTF8Key[1] < #32) then Exit;  { Backspace, Ctrl+V ... }
  S := CleanNum(UTF8Key, FNumMode);
  UTF8Key := S;
end;

procedure TWField.EditKeyPress(Sender: TObject; var Key: Char);
begin
  if FNumMode in [nmCall, nmLoc] then Exit;  { handled in EditUtf8KeyPress }
  { control keys and non-ASCII bytes (Russian layout) pass: the change handler
    converts / cleans the text afterwards }
  if (FNumMode = nmNone) or (Key < #32) or (Key > #127) then Exit;
  if (FNumMode = nmFreq) and (Key = ',') then Key := '.';
  if CleanNum(Key, FNumMode) = '' then Key := #0
  else if (FNumMode = nmFreq) and (Key = '.') and (Pos('.', FEdit.Text) > 0) and
    (Pos('.', FEdit.SelText) = 0) then Key := #0;
end;

function TWField.GetValue: string;
begin
  Result := FEdit.Text;
end;

procedure TWField.SetValue(const AValue: string);
begin
  FEdit.Text := AValue;
end;

procedure TWField.SetTitle(const AValue: string);
begin
  FTitle := AValue;
  LayoutEdit;
  Invalidate;
end;

{ a field without a title is just the box (used in tables, e.g. band settings) }
function FieldBoxTop(const ATitle: string): Integer;
begin
  if ATitle = '' then Result := 0 else Result := Sc(20);
end;

procedure TWField.LayoutEdit;
var
  BoxTop, BoxH: Integer;
begin
  if FEdit = nil then Exit;  { Resize can fire before the edit is created }
  BoxTop := FieldBoxTop(FTitle);
  BoxH := Height - BoxTop;
  FEdit.SetBounds(Sc(10), BoxTop + (BoxH - FEdit.Height) div 2, Width - Sc(20), FEdit.Height);
end;

procedure TWField.Resize;
begin
  inherited Resize;
  LayoutEdit;
end;

procedure TWField.Paint;
var
  Bd: TColor;
begin
  Canvas.Brush.Color := ParentBg(Self);
  Canvas.FillRect(ClientRect);

  Canvas.Font.Assign(Font);
  Canvas.Font.Color := Theme.Dim;
  Canvas.Brush.Style := bsClear;
  Canvas.TextOut(2, 0, FTitle);
  Canvas.Brush.Style := bsSolid;

  if FFocused then Bd := Theme.Accent else Bd := Theme.Border;
  Canvas.Brush.Color := Theme.Field;
  Canvas.Pen.Color := Bd;
  Canvas.RoundRect(0, FieldBoxTop(FTitle), Width, Height, Sc(10), Sc(10));
end;

{ TWChips }

constructor TWChips.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FItems := TStringList.Create;
  FIndex := 0;
  FMoreAt := -1;
  Width := 400;
  Height := 54;
  Cursor := crHandPoint;
  SetupFont(Font, 10);
end;

destructor TWChips.Destroy;
begin
  FItems.Free;
  FMarks.Free;
  inherited Destroy;
end;

procedure TWChips.SetTitle(const AValue: string);
begin
  FTitle := AValue;
  Invalidate;
end;

procedure TWChips.SetIndex(AValue: Integer);
begin
  if (AValue < 0) or (AValue >= FItems.Count) then Exit;
  if (AValue = FIndex) and not FFireSame then Exit;
  FIndex := AValue;
  Invalidate;
  if Assigned(FOnChange) then FOnChange(Self);
end;

procedure TWChips.SelectSilent(AValue: Integer);
begin
  if (AValue < -1) or (AValue >= FItems.Count) then Exit;
  if AValue = FIndex then Exit;
  FIndex := AValue;
  Invalidate;
end;

procedure TWChips.SetMark(const AItem: string; AColor: TColor);
var
  I: Integer;
begin
  if FMarks = nil then FMarks := TStringList.Create;
  I := FMarks.IndexOfName(AItem);
  if I >= 0 then FMarks.Delete(I);
  if AColor <> clNone then FMarks.Add(AItem + '=' + IntToStr(Integer(AColor)));
  Invalidate;
end;

procedure TWChips.ClearMarks;
begin
  if FMarks <> nil then FMarks.Clear;
  Invalidate;
end;

procedure TWChips.SetDropDown(AValue: Boolean);
begin
  FDropDown := AValue;
  Invalidate;
end;

procedure TWChips.PaintDrop;
var
  R: TRect;
  S: string;
  Sz: TSize;
  AX, AY, A: Integer;
begin
  Canvas.Font.Assign(Font);
  R := Rect(0, Sc(20), Width, Height);
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := Theme.Field;
  Canvas.Pen.Color := Theme.Border;
  Canvas.RoundRect(R.Left, R.Top, R.Right, R.Bottom, Sc(10), Sc(10));
  if (FIndex >= 0) and (FIndex < FItems.Count) then S := FItems[FIndex] else S := '';
  Canvas.Brush.Style := bsClear;
  Canvas.Font.Color := Theme.Text;
  Sz := Canvas.TextExtent('Wg');
  Canvas.TextRect(Rect(R.Left + Sc(12), R.Top, R.Right - Sc(30), R.Bottom),
    R.Left + Sc(12), R.Top + (R.Bottom - R.Top - Sz.cy) div 2, S);
  { the arrow }
  A := Sc(5);
  AX := R.Right - Sc(18);
  AY := R.Top + (R.Bottom - R.Top) div 2 - A div 2;
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := Theme.Dim;
  Canvas.Pen.Color := Theme.Dim;
  Canvas.Polygon([Point(AX - A, AY), Point(AX + A, AY), Point(AX, AY + A)]);
  SetLength(FRects, 0);
end;

procedure TWChips.MenuClick(Sender: TObject);
begin
  SetIndex((Sender as TMenuItem).Tag);
end;

procedure TWChips.ShowMenu(AFrom: Integer; const AAt: TPoint);
var
  I: Integer;
  M: TMenuItem;
  P: TPoint;
begin
  if FMenu = nil then FMenu := TPopupMenu.Create(Self);
  FMenu.Items.Clear;
  for I := AFrom to FItems.Count - 1 do
  begin
    M := TMenuItem.Create(FMenu);
    M.Caption := FItems[I];
    M.Tag := I;
    M.RadioItem := True;
    M.Checked := (I = FIndex);
    M.OnClick := @MenuClick;
    FMenu.Items.Add(M);
  end;
  P := ClientToScreen(AAt);
  FMenu.PopUp(P.X, P.Y);
end;

procedure TWChips.PaintVertical;
var
  I, Y, H: Integer;
  Sz: TSize;
begin
  Canvas.Font.Assign(Font);
  SetLength(FRects, FItems.Count);
  H := Sc(38);
  if FTitle <> '' then Y := Sc(22) else Y := 0;
  for I := 0 to FItems.Count - 1 do
  begin
    FRects[I] := Rect(0, Y, Width, Y + H);
    if I = FIndex then
    begin
      Canvas.Brush.Style := bsSolid;
      Canvas.Brush.Color := Theme.Accent;
      Canvas.Pen.Color := Theme.Accent;
      Canvas.RoundRect(FRects[I].Left, FRects[I].Top, FRects[I].Right, FRects[I].Bottom,
        Sc(10), Sc(10));
      Canvas.Font.Color := Theme.AccentText;
    end
    else
      Canvas.Font.Color := Theme.Text;
    Canvas.Brush.Style := bsClear;
    Sz := Canvas.TextExtent(FItems[I]);
    Canvas.TextRect(Rect(FRects[I].Left + Sc(12), FRects[I].Top, FRects[I].Right - Sc(6),
      FRects[I].Bottom), FRects[I].Left + Sc(14), Y + (H - Sz.cy) div 2, FItems[I]);
    Inc(Y, H + Sc(4));
  end;
  Canvas.Brush.Style := bsSolid;
end;

procedure TWChips.Paint;
var
  I, X, W, Y, MoreW: Integer;
  S: string;
  Sz: TSize;
begin
  Canvas.Brush.Color := ParentBg(Self);
  Canvas.FillRect(ClientRect);

  Canvas.Font.Assign(Font);
  if FTitleBold then
  begin
    Canvas.Font.Size := Sc(9);
    Canvas.Font.Style := [fsBold];
  end
  else
    Canvas.Font.Size := Sc(8);
  Canvas.Font.Color := Theme.Dim;
  Canvas.Brush.Style := bsClear;
  Canvas.TextOut(2, 0, FTitle);
  if FDropDown then
  begin
    PaintDrop;
    Canvas.Brush.Style := bsSolid;
    Exit;
  end;
  if FVertical then
  begin
    PaintVertical;
    Exit;
  end;

  Canvas.Font.Assign(Font);
  SetLength(FRects, FItems.Count);
  { too many items for the width: the rest goes into a "..." chip }
  FMoreAt := -1;
  MoreW := 0;
  if FOverflow and (FItems.Count > 1) then
  begin
    X := 0;
    for I := 0 to FItems.Count - 1 do
    begin
      W := Canvas.TextWidth(FItems[I]) + Sc(28);
      if W + Sc(16) > MoreW then MoreW := W + Sc(16);
      Inc(X, W + Sc(8));
    end;
    if X - Sc(8) > Width then
    begin
      X := 0;
      FMoreAt := 0;
      for I := 0 to FItems.Count - 1 do
      begin
        W := Canvas.TextWidth(FItems[I]) + Sc(28);
        if X + W + Sc(8) + MoreW > Width then Break;
        Inc(X, W + Sc(8));
        FMoreAt := I + 1;
      end;
      if FMoreAt >= FItems.Count then FMoreAt := -1;
    end;
  end;
  X := 0;
  for I := 0 to FItems.Count - 1 do
  begin
    S := FItems[I];
    if (FMoreAt >= 0) and (I >= FMoreAt) then
    begin
      FRects[I] := Rect(0, 0, 0, 0);
      Continue;
    end;
    W := Canvas.TextWidth(S) + Sc(28);
    FRects[I] := Rect(X, Sc(20), X + W, Height);
    if I = FIndex then
    begin
      Canvas.Brush.Style := bsSolid;
      Canvas.Brush.Color := Theme.Accent;
      Canvas.Pen.Color := Theme.Accent;
      Canvas.Font.Color := Theme.AccentText;
    end
    else
    begin
      Canvas.Brush.Style := bsSolid;
      Canvas.Brush.Color := Theme.Field;
      Canvas.Pen.Color := Theme.Border;
      Canvas.Font.Color := Theme.Text;
    end;
    Canvas.RoundRect(FRects[I].Left, FRects[I].Top, FRects[I].Right, FRects[I].Bottom, Sc(10), Sc(10));
    Canvas.Brush.Style := bsClear;
    Sz := Canvas.TextExtent(S);
    Canvas.TextOut(FRects[I].Left + (W - Sz.cx) div 2,
      FRects[I].Top + (FRects[I].Bottom - FRects[I].Top - Sz.cy) div 2, S);
    if (FMarks <> nil) and (FMarks.IndexOfName(S) >= 0) then
    begin
      Canvas.Brush.Style := bsSolid;
      Canvas.Brush.Color := TColor(StrToIntDef(FMarks.Values[S], 0));
      Canvas.Pen.Color := Canvas.Brush.Color;
      Canvas.RoundRect(FRects[I].Left + Sc(9), FRects[I].Bottom - Sc(7),
        FRects[I].Right - Sc(9), FRects[I].Bottom - Sc(3), Sc(4), Sc(4));
    end;
    X := X + W + Sc(8);
  end;
  { the "..." chip: shows the chosen item when it is one of the hidden ones }
  if FMoreAt >= 0 then
  begin
    FMoreRect := Rect(X, Sc(20), X + MoreW, Height);
    if FIndex >= FMoreAt then
    begin
      S := FItems[FIndex];
      Canvas.Brush.Color := Theme.Accent;
      Canvas.Pen.Color := Theme.Accent;
      Canvas.Font.Color := Theme.AccentText;
    end
    else
    begin
      S := '...';
      Canvas.Brush.Color := Theme.Field;
      Canvas.Pen.Color := Theme.Border;
      Canvas.Font.Color := Theme.Text;
    end;
    Canvas.Brush.Style := bsSolid;
    Canvas.RoundRect(FMoreRect.Left, FMoreRect.Top, FMoreRect.Right, FMoreRect.Bottom,
      Sc(10), Sc(10));
    Canvas.Brush.Style := bsClear;
    Sz := Canvas.TextExtent(S);
    Canvas.TextOut(FMoreRect.Left + (MoreW - Sc(16) - Sz.cx) div 2,
      FMoreRect.Top + (FMoreRect.Bottom - FMoreRect.Top - Sz.cy) div 2, S);
    { the arrow }
    W := Sc(4);
    X := FMoreRect.Right - Sc(14);
    Y := FMoreRect.Top + (FMoreRect.Bottom - FMoreRect.Top) div 2 - W div 2;
    Canvas.Brush.Style := bsSolid;
    Canvas.Brush.Color := Canvas.Font.Color;
    Canvas.Pen.Color := Canvas.Font.Color;
    Canvas.Polygon([Point(X - W, Y), Point(X + W, Y), Point(X, Y + W)]);
  end;
  Canvas.Brush.Style := bsSolid;
end;

function TWChips.ContentWidth: Integer;
var
  B: TBitmap;
  I, T: Integer;
begin
  Result := 0;
  B := TBitmap.Create;
  try
    B.SetSize(4, 4);
    B.Canvas.Font.Assign(Font);
    for I := 0 to FItems.Count - 1 do
      Inc(Result, B.Canvas.TextWidth(FItems[I]) + Sc(28) + Sc(8));
    if Result > 0 then Dec(Result, Sc(8));
    if FTitleBold then
    begin
      B.Canvas.Font.Size := Sc(9);
      B.Canvas.Font.Style := [fsBold];
    end
    else
      B.Canvas.Font.Size := Sc(8);
    T := B.Canvas.TextWidth(FTitle) + 4;
    if T > Result then Result := T;
  finally
    B.Free;
  end;
  Inc(Result, 2);
end;

{ TWPills }

constructor TWPills.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Width := 400;
  Height := 70;
  SetupFont(Font, 9);
  Font.Style := [fsBold];
end;

{ the rounded corners move with the size: repaint all of it (gtk2 repaints
  only the new strip and leaves the old corner there) }
procedure TWPills.Resize;
begin
  inherited Resize;
  Invalidate;
end;

procedure TWPills.Clear;
begin
  SetLength(FTexts, 0);
  SetLength(FKinds, 0);
end;

procedure TWPills.Add(const AText: string; AKind: TPillKind);
var
  N: Integer;
begin
  N := Length(FTexts);
  SetLength(FTexts, N + 1);
  SetLength(FKinds, N + 1);
  FTexts[N] := AText;
  FKinds[N] := AKind;
end;

procedure TWPills.Paint;
var
  I, X, Y, W, H, Pad, Gap: Integer;
  Bg, Fill: TColor;
  Sz: TSize;
begin
  Canvas.Brush.Color := ParentBg(Self);
  Canvas.FillRect(ClientRect);
  if ThemeDark then Bg := RGBToColor(30, 41, 64) else Bg := RGBToColor(233, 241, 253);
  Canvas.Brush.Color := Bg;
  Canvas.Pen.Color := Bg;
  Canvas.RoundRect(0, 0, Width, Height, Sc(12), Sc(12));
  Canvas.Font.Assign(Font);
  Pad := Sc(8);
  Gap := Sc(6);
  H := Sc(26);
  if Length(FTexts) = 0 then
  begin
    Canvas.Font.Style := [];
    Canvas.Font.Color := Theme.Dim;
    Canvas.Brush.Style := bsClear;
    Sz := Canvas.TextExtent(FHint);
    Canvas.TextOut(Sc(14), Pad + (H - Sz.cy) div 2, FHint);
    Canvas.Brush.Style := bsSolid;
    Exit;
  end;
  X := Pad;
  Y := Pad;
  for I := 0 to High(FTexts) do
  begin
    Sz := Canvas.TextExtent(FTexts[I]);
    W := Sz.cx + Sc(24);
    if (X > Pad) and (X + W > Width - Pad) then
    begin
      X := Pad;
      Inc(Y, H + Gap);
    end;
    if Y + H > Height then Break;  { no room for one more row }
    case FKinds[I] of
      pkInfo: Fill := RGBToColor(37, 99, 235);
      pkNew: Fill := RGBToColor(217, 119, 6);
      pkBad: Fill := RGBToColor(220, 38, 38);
      pkGood: Fill := RGBToColor(22, 163, 74);
    else
      Fill := RGBToColor(90, 104, 128);
    end;
    Canvas.Brush.Style := bsSolid;
    Canvas.Brush.Color := Fill;
    Canvas.Pen.Color := Fill;
    Canvas.RoundRect(X, Y, X + W, Y + H, H, H);
    Canvas.Brush.Style := bsClear;
    Canvas.Font.Color := clWhite;
    Canvas.TextOut(X + Sc(12), Y + (H - Sz.cy) div 2, FTexts[I]);
    Inc(X, W + Gap);
  end;
  Canvas.Brush.Style := bsSolid;
end;

{ TWCheck }

constructor TWCheck.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Width := 120;
  Height := 32;
  Cursor := crHandPoint;
  SetupFont(Font, 10);
end;

procedure TWCheck.SetChecked(AValue: Boolean);
begin
  if FChecked = AValue then Exit;
  FChecked := AValue;
  Invalidate;
  if Assigned(FOnChange) then FOnChange(Self);
end;

procedure TWCheck.SetTitle(const AValue: string);
begin
  FTitle := AValue;
  Invalidate;
end;

procedure TWCheck.Paint;
var
  Y: Integer;
  Sz: TSize;
begin
  Canvas.Brush.Color := ParentBg(Self);
  Canvas.FillRect(ClientRect);
  Y := (Height - Sc(20)) div 2;
  if FChecked then
  begin
    Canvas.Brush.Color := Theme.Accent;
    Canvas.Pen.Color := Theme.Accent;
  end
  else
  begin
    Canvas.Brush.Color := Theme.Field;
    Canvas.Pen.Color := Theme.Border;
  end;
  Canvas.RoundRect(0, Y, Sc(20), Y + Sc(20), Sc(6), Sc(6));
  if FChecked then
  begin
    Canvas.Pen.Color := Theme.AccentText;
    Canvas.Pen.Width := 2;
    Canvas.Line(Sc(5), Y + Sc(10), Sc(9), Y + Sc(14));
    Canvas.Line(Sc(9), Y + Sc(14), Sc(15), Y + Sc(6));
    Canvas.Pen.Width := 1;
  end;
  Canvas.Font.Assign(Font);
  Canvas.Font.Color := Theme.Text;
  Canvas.Brush.Style := bsClear;
  Sz := Canvas.TextExtent(FTitle);
  Canvas.TextOut(Sc(30), (Height - Sz.cy) div 2, FTitle);
  Canvas.Brush.Style := bsSolid;
end;

procedure TWCheck.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  if Button = mbLeft then Checked := not FChecked;
end;

procedure TWChips.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  I: Integer;
begin
  inherited MouseDown(Button, Shift, X, Y);
  if FDropDown then
  begin
    if (Button <> mbLeft) or (Y < Sc(20)) or (FItems.Count = 0) then Exit;
    ShowMenu(0, Point(0, Height + 2));
    Exit;
  end;
  if (FMoreAt >= 0) and (Button = mbLeft) and PtInRect(FMoreRect, Point(X, Y)) then
  begin
    ShowMenu(FMoreAt, Point(FMoreRect.Left, Height + 2));
    Exit;
  end;
  for I := 0 to High(FRects) do
    if PtInRect(FRects[I], Point(X, Y)) then
    begin
      SetIndex(I);
      Break;
    end;
end;

{ TWScroll }

constructor TWScroll.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Width := 12;
  Height := 200;
  FTotal := 0;
  FPage := 1;
  FPos := 0;
end;

function TWScroll.MaxPos: Integer;
begin
  Result := FTotal - FPage;
  if Result < 0 then Result := 0;
end;

function TWScroll.ThumbRect: TRect;
var
  Th, Rng, Tp: Integer;
begin
  if (FTotal <= 0) or (FPage >= FTotal) or (Height <= 0) then
  begin
    Result := Rect(0, 0, 0, 0);
    Exit;
  end;
  Th := Height * FPage div FTotal;
  if Th < 28 then Th := 28;
  if Th > Height then Th := Height;
  Rng := Height - Th;
  Tp := 0;
  if MaxPos > 0 then Tp := Rng * FPos div MaxPos;
  Result := Rect(0, Tp, Width, Tp + Th);
end;

procedure TWScroll.SetTotal(AValue: Integer);
begin
  FTotal := AValue;
  if FPos > MaxPos then FPos := MaxPos;
  Invalidate;
end;

procedure TWScroll.SetPage(AValue: Integer);
begin
  if AValue < 1 then AValue := 1;
  FPage := AValue;
  if FPos > MaxPos then FPos := MaxPos;
  Invalidate;
end;

procedure TWScroll.SetPos(AValue: Integer);
begin
  if AValue > MaxPos then AValue := MaxPos;
  if AValue < 0 then AValue := 0;
  if AValue = FPos then Exit;
  FPos := AValue;
  Invalidate;
  if Assigned(FOnChange) then FOnChange(Self);
end;

procedure TWScroll.Paint;
var
  T: TRect;
begin
  Canvas.Brush.Color := ParentBg(Self);
  Canvas.FillRect(ClientRect);
  Canvas.Brush.Color := Theme.Card;
  Canvas.Pen.Color := Theme.Card;
  Canvas.RoundRect(0, 0, Width, Height, 8, 8);
  T := ThumbRect;
  if T.Bottom > T.Top then
  begin
    Canvas.Brush.Color := Theme.Dim;
    Canvas.Pen.Color := Theme.Dim;
    Canvas.RoundRect(T.Left, T.Top, T.Right, T.Bottom, 8, 8);
  end;
end;

procedure TWScroll.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  T: TRect;
begin
  inherited MouseDown(Button, Shift, X, Y);
  T := ThumbRect;
  if T.Bottom <= T.Top then Exit;
  if PtInRect(T, Point(X, Y)) then
  begin
    FDrag := True;
    FDragOff := Y - T.Top;
  end
  else if Y < T.Top then
    SetPos(FPos - FPage)
  else
    SetPos(FPos + FPage);
end;

procedure TWScroll.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  T: TRect;
  Rng: Integer;
begin
  inherited MouseMove(Shift, X, Y);
  if not FDrag then Exit;
  T := ThumbRect;
  Rng := Height - (T.Bottom - T.Top);
  if Rng > 0 then
    SetPos((Y - FDragOff) * MaxPos div Rng);
end;

procedure TWScroll.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseUp(Button, Shift, X, Y);
  FDrag := False;
end;

{ TWNote }

constructor TWNote.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Height := 36;
  SetupFont(Font, 10);
end;

procedure TWNote.SetText(const AValue: string);
begin
  FText := AValue;
  FAge := 0;
  Invalidate;
end;

procedure TWNote.ShowMsg(const AText: string; AKind: Integer);
begin
  FKind := AKind;
  SetText(AText);
end;

procedure TWNote.Tick;
begin
  if (FText = '') or (FKind <> 1) then Exit;
  Inc(FAge);
  if FAge >= 10 then SetText('');
end;

procedure TWNote.Resize;
begin
  inherited Resize;
  Invalidate;
end;

procedure TWNote.Paint;
var
  C, Bg: TColor;
  Sz: TSize;
  R: Integer;
begin
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := ParentBg(Self);
  Canvas.FillRect(ClientRect);
  if FText = '' then
  begin
    if FIdle = '' then Exit;
    Canvas.Pen.Color := Theme.Border;
    Canvas.Brush.Style := bsClear;
    Canvas.RoundRect(0, 0, Width, Height, Sc(10), Sc(10));
    Canvas.Font.Assign(Font);
    Canvas.Font.Color := Theme.Dim;
    Sz := Canvas.TextExtent(FIdle);
    Canvas.TextOut(Sc(14), (Height - Sz.cy) div 2, FIdle);
    Canvas.Brush.Style := bsSolid;
    Exit;
  end;
  case FKind of
    1: C := Theme.Good;
    2: C := Theme.Bad;
  else
    C := Theme.Accent;
  end;
  if ThemeDark then Bg := MixColor(Theme.Card, C, 22) else Bg := MixColor(Theme.Card, C, 12);
  R := Sc(10);
  Canvas.Pen.Color := MixColor(Bg, C, 45);
  Canvas.Brush.Color := Bg;
  Canvas.RoundRect(0, 0, Width, Height, R, R);
  { coloured mark on the left }
  Canvas.Pen.Color := C;
  Canvas.Brush.Color := C;
  Canvas.Ellipse(Sc(14), Height div 2 - Sc(5), Sc(14) + Sc(10), Height div 2 + Sc(5));
  Canvas.Font.Assign(Font);
  Canvas.Font.Color := Theme.Text;
  Canvas.Brush.Style := bsClear;
  Sz := Canvas.TextExtent(FText);
  Canvas.TextOut(Sc(34), (Height - Sz.cy) div 2, FText);
  Canvas.Brush.Style := bsSolid;
end;

end.
