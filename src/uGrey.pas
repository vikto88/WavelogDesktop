unit uGrey;

{ "Grey line": the whole world with day, twilight and night right now.
  The picture under it is the satellite layer when it is loaded, otherwise the
  country shapes. Your QTH, the correspondent and the short path between you
  are drawn on top. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Controls, Graphics, Math, DateUtils,
  IntfGraphics, GraphType, FPImage, LazUTF8, uTheme, uMap;

type
  TGreyLine = class(TCustomControl)
  private
    FBase: TBitmap;      { world without night, for the current size }
    FNight: TBitmap;     { the same with night shading }
    FBaseW, FBaseH: Integer;
    FBaseRelief, FBaseDark: Boolean;
    FNightAt: TDateTime;
    FMyLat, FMyLon, FHisLat, FHisLon: Double;
    FHaveMy, FHaveHis: Boolean;
    FTitle: string;
    FSolarText: string;
    FHisCall: string;
    FWorked: array of TPoint;  { lon / lat * 1000 of earlier QSOs with this callsign }
    FSpots: array of TPoint;   { DX cluster spots (lon / lat * 1000) }
    FSpotColors: array of TColor;
    procedure BuildBase;
    procedure BuildNight;
    function PX(ALon: Double): Integer;
    function PY(ALat: Double): Integer;
  protected
    procedure Paint; override;
    procedure Resize; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { call once a minute: the night moves }
    procedure UpdateNight;
    { the base picture is out of date (theme, map data, satellite layer) }
    procedure ResetBase;
    procedure SetMy(AHave: Boolean; ALat, ALon: Double);
    procedure SetHis(AHave: Boolean; ALat, ALon: Double);
    { label next to the correspondent's point }
    procedure SetHisCall(const ACall: string);
    { where you worked him before (locators from the log); ACount = 0 clears }
    procedure ClearWorked;
    procedure AddWorked(ALat, ALon: Double);
    { DX cluster: small coloured dots where the spotted stations are }
    procedure ClearSpots;
    procedure AddSpot(ALat, ALon: Double; AColor: TColor);
    property Title: string read FTitle write FTitle;
    { bottom left: "SFI 136  A 7  K 2" and the four HF band groups }
    property SolarText: string read FSolarText write FSolarText;
  public
    CondColors: array[0..3] of TColor;  { clNone = unknown }
  end;

{ the point where the sun is straight overhead now }
procedure SubSolarPoint(AUtc: TDateTime; out ALat, ALon: Double);

implementation

const
  HfShort: array[0..3] of string = ('80-40', '30-20', '17-15', '12-10');

procedure SubSolarPoint(AUtc: TDateTime; out ALat, ALon: Double);
var
  N, H: Double;
begin
  N := DayOfTheYear(AUtc);
  ALat := -23.44 * Cos(2 * Pi / 365 * (N + 10));
  H := Frac(AUtc) * 24;
  ALon := (12 - H) * 15;
  while ALon > 180 do ALon := ALon - 360;
  while ALon < -180 do ALon := ALon + 360;
end;

constructor TGreyLine.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csOpaque];
  FBase := TBitmap.Create;
  FNight := TBitmap.Create;
  Width := 400;
  Height := 200;
  CondColors[0] := clNone;
  CondColors[1] := clNone;
  CondColors[2] := clNone;
  CondColors[3] := clNone;
end;

destructor TGreyLine.Destroy;
begin
  FBase.Free;
  FNight.Free;
  inherited Destroy;
end;

function TGreyLine.PX(ALon: Double): Integer;
begin
  Result := Round((ALon + 180) / 360 * (Width - 1));
end;

function TGreyLine.PY(ALat: Double): Integer;
begin
  Result := Round((90 - ALat) / 180 * (Height - 1));
end;

procedure TGreyLine.ResetBase;
begin
  FBaseW := 0;
  Invalidate;
end;

procedure TGreyLine.Resize;
begin
  inherited Resize;
  Invalidate;
end;

procedure TGreyLine.SetMy(AHave: Boolean; ALat, ALon: Double);
begin
  if (AHave = FHaveMy) and (not AHave or ((ALat = FMyLat) and (ALon = FMyLon))) then Exit;
  FHaveMy := AHave;
  FMyLat := ALat;
  FMyLon := ALon;
  Invalidate;
end;

procedure TGreyLine.SetHis(AHave: Boolean; ALat, ALon: Double);
begin
  if (AHave = FHaveHis) and (not AHave or ((ALat = FHisLat) and (ALon = FHisLon))) then Exit;
  FHaveHis := AHave;
  FHisLat := ALat;
  FHisLon := ALon;
  Invalidate;
end;

procedure TGreyLine.SetHisCall(const ACall: string);
begin
  if ACall = FHisCall then Exit;
  FHisCall := ACall;
  Invalidate;
end;

procedure TGreyLine.ClearWorked;
begin
  if Length(FWorked) = 0 then Exit;
  SetLength(FWorked, 0);
  Invalidate;
end;

procedure TGreyLine.AddWorked(ALat, ALon: Double);
var
  N: Integer;
begin
  N := Length(FWorked);
  SetLength(FWorked, N + 1);
  FWorked[N].X := Round(ALon * 1000);
  FWorked[N].Y := Round(ALat * 1000);
  Invalidate;
end;

procedure TGreyLine.ClearSpots;
begin
  SetLength(FSpots, 0);
  SetLength(FSpotColors, 0);
  Invalidate;
end;

procedure TGreyLine.AddSpot(ALat, ALon: Double; AColor: TColor);
var
  N: Integer;
begin
  N := Length(FSpots);
  SetLength(FSpots, N + 1);
  SetLength(FSpotColors, N + 1);
  FSpots[N].X := Round(ALon * 1000);
  FSpots[N].Y := Round(ALat * 1000);
  FSpotColors[N] := AColor;
  Invalidate;
end;

procedure TGreyLine.UpdateNight;
begin
  FNightAt := 0;
  Invalidate;
end;

{ the world for the current size: satellite picture or country shapes }
procedure TGreyLine.BuildBase;
var
  W, H, I, P, X, Y, SX, SY: Integer;
  C: TCanvas;
  Pts: array of TPoint;
  Img: TLazIntfImage;
  O, K: Integer;
begin
  W := Width;
  H := Height;
  FBase.SetSize(W, H);
  C := FBase.Canvas;
  FBaseRelief := Relief <> nil;
  FBaseDark := ThemeDark;
  if ThemeDark then K := 170 else K := 257;  { satellite picture: dimmer in the dark theme }
  if FBaseRelief then
  begin
    Img := FBase.CreateIntfImage;
    try
      for Y := 0 to H - 1 do
      begin
        SY := Trunc(Y / H * Relief.Height);
        if SY >= Relief.Height then SY := Relief.Height - 1;
        for X := 0 to W - 1 do
        begin
          SX := Trunc(X / W * Relief.Width);
          if SX >= Relief.Width then SX := Relief.Width - 1;
          O := (SY * Relief.Width + SX) * 3;
          Img.Colors[X, Y] := FPColor(Relief.Data[O] * K, Relief.Data[O + 1] * K,
            Relief.Data[O + 2] * K);
        end;
      end;
      FBase.LoadFromIntfImage(Img);
    finally
      Img.Free;
    end;
  end
  else
  begin
    { daylight colours; the night is laid over them. Dark theme: muted }
    if ThemeDark then C.Brush.Color := RGBToColor(40, 70, 108)
    else C.Brush.Color := RGBToColor(120, 170, 214);
    C.FillRect(0, 0, W, H);
    if (Geo <> nil) and Geo.Loaded then
    begin
      if ThemeDark then
      begin
        C.Brush.Color := RGBToColor(112, 116, 108);
        C.Pen.Color := RGBToColor(76, 80, 76);
      end
      else
      begin
        C.Brush.Color := RGBToColor(226, 222, 200);
        C.Pen.Color := RGBToColor(160, 152, 130);
      end;
      for I := 0 to High(Geo.Rings) do
      begin
        if Length(Geo.Rings[I].Pts) < 3 then Continue;
        SetLength(Pts, Length(Geo.Rings[I].Pts));
        for P := 0 to High(Geo.Rings[I].Pts) do
        begin
          Pts[P].X := PX(Geo.Rings[I].Pts[P].X);
          Pts[P].Y := PY(Geo.Rings[I].Pts[P].Y);
        end;
        C.Polygon(Pts);
      end;
    end;
  end;
  FBaseW := W;
  FBaseH := H;
  FNightAt := 0;
end;

{ night over the base: full light while the sun is up, then a smooth
  twilight down to 12 degrees below the horizon, then night }
procedure TGreyLine.BuildNight;
const
  Dark = 0.36;
  Tw = 0.2079;   { sin 12 degrees }
var
  W, H, X, Y: Integer;
  Img: TLazIntfImage;
  U, SLat, SLon, SinD, CosD, Lat, S, F, T: Double;
  CosHA, RowA, RowB: array of Double;
  Cl: TFPColor;
begin
  W := Width;
  H := Height;
  U := LocalTimeToUniversal(Now);
  SubSolarPoint(U, SLat, SLon);
  SinD := Sin(SLat * Pi / 180);
  CosD := Cos(SLat * Pi / 180);
  SetLength(CosHA, W);
  for X := 0 to W - 1 do
    CosHA[X] := Cos(((X + 0.5) / W * 360 - 180 - SLon) * Pi / 180);
  SetLength(RowA, H);
  SetLength(RowB, H);
  for Y := 0 to H - 1 do
  begin
    Lat := (90 - (Y + 0.5) / H * 180) * Pi / 180;
    RowA[Y] := Sin(Lat) * SinD;
    RowB[Y] := Cos(Lat) * CosD;
  end;
  Img := FBase.CreateIntfImage;
  try
    for Y := 0 to H - 1 do
      for X := 0 to W - 1 do
      begin
        S := RowA[Y] + RowB[Y] * CosHA[X];   { sine of the sun's height }
        if S >= 0 then Continue;
        T := (S + Tw) / Tw;
        if T < 0 then T := 0;
        F := Dark + (1 - Dark) * T;
        Cl := Img.Colors[X, Y];
        Cl.Red := Round(Cl.Red * F);
        Cl.Green := Round(Cl.Green * F);
        { a touch of blue in the dark }
        Cl.Blue := Min(65535, Round(Cl.Blue * F + 9000 * (1 - F)));
        Img.Colors[X, Y] := Cl;
      end;
    FNight.LoadFromIntfImage(Img);
  finally
    Img.Free;
  end;
  FNightAt := Now;
end;

procedure TGreyLine.Paint;
var
  C: TCanvas;
  U, SLat, SLon, D, A, B, Fr, X1, Y1, Z1, X2, Y2, Z2, XX, YY, ZZ, Lat, Lon, Sn: Double;
  I, N, PrevX, X, Y, R: Integer;
  Sz: TSize;

  procedure Dot(AX, AY, AR: Integer; AFill: TColor);
  begin
    C.Pen.Color := clWhite;
    C.Pen.Width := Max(1, Sc(2));
    C.Brush.Color := AFill;
    C.Ellipse(AX - AR, AY - AR, AX + AR + 1, AY + AR + 1);
    C.Pen.Width := 1;
  end;

begin
  C := Canvas;
  if (Width < 20) or (Height < 10) then Exit;
  if (FBaseW <> Width) or (FBaseH <> Height) or (FBaseRelief <> (Relief <> nil)) or
    (FBaseDark <> ThemeDark) then
    BuildBase;
  if (FNightAt = 0) or (Now - FNightAt > 50 / 86400) then
    BuildNight;
  C.Draw(0, 0, FNight);

  { short path between you and him (great circle) }
  if FHaveMy and FHaveHis then
  begin
    A := FMyLat * Pi / 180;
    B := FMyLon * Pi / 180;
    X1 := Cos(A) * Cos(B); Y1 := Cos(A) * Sin(B); Z1 := Sin(A);
    A := FHisLat * Pi / 180;
    B := FHisLon * Pi / 180;
    X2 := Cos(A) * Cos(B); Y2 := Cos(A) * Sin(B); Z2 := Sin(A);
    D := ArcCos(Max(-1, Min(1, X1 * X2 + Y1 * Y2 + Z1 * Z2)));
    if D > 1E-6 then
    begin
      C.Pen.Color := RGBToColor(255, 196, 0);
      C.Pen.Width := Max(2, Sc(2));
      N := 96;
      PrevX := -10000;
      for I := 0 to N do
      begin
        Fr := I / N;
        Sn := Sin(D);
        A := Sin((1 - Fr) * D) / Sn;
        B := Sin(Fr * D) / Sn;
        XX := A * X1 + B * X2; YY := A * Y1 + B * Y2; ZZ := A * Z1 + B * Z2;
        Lat := ArcTan2(ZZ, Sqrt(XX * XX + YY * YY)) * 180 / Pi;
        Lon := ArcTan2(YY, XX) * 180 / Pi;
        X := PX(Lon);
        Y := PY(Lat);
        { across the date line: start a new piece }
        if (PrevX = -10000) or (Abs(X - PrevX) > Width div 2) then
          C.MoveTo(X, Y)
        else
          C.LineTo(X, Y);
        PrevX := X;
      end;
      C.Pen.Width := 1;
    end;
  end;

  { the sun }
  U := LocalTimeToUniversal(Now);
  SubSolarPoint(U, SLat, SLon);
  R := Sc(7);
  C.Pen.Color := RGBToColor(255, 170, 0);
  C.Brush.Color := RGBToColor(255, 214, 60);
  C.Ellipse(PX(SLon) - R, PY(SLat) - R, PX(SLon) + R + 1, PY(SLat) + R + 1);

  if FHaveMy then Dot(PX(FMyLon), PY(FMyLat), Sc(4), RGBToColor(37, 99, 235));

  { DX cluster spots }
  for I := 0 to High(FSpots) do
    Dot(PX(FSpots[I].X / 1000), PY(FSpots[I].Y / 1000), Sc(3), FSpotColors[I]);

  { where you worked him before: orange rings }
  C.Brush.Style := bsClear;
  for I := 0 to High(FWorked) do
  begin
    X := PX(FWorked[I].X / 1000);
    Y := PY(FWorked[I].Y / 1000);
    R := Sc(6);
    C.Pen.Width := 2;
    C.Pen.Color := RGBToColor(15, 23, 42);
    C.Ellipse(X - R - 1, Y - R - 1, X + R + 2, Y + R + 2);
    C.Pen.Width := Max(1, Sc(1)) + 1;
    C.Pen.Color := RGBToColor(255, 170, 40);
    C.Ellipse(X - R, Y - R, X + R + 1, Y + R + 1);
  end;
  C.Pen.Width := 1;
  C.Brush.Style := bsSolid;

  if FHaveHis then
  begin
    X := PX(FHisLon);
    Y := PY(FHisLat);
    Dot(X, Y, Sc(4), RGBToColor(217, 119, 6));
    { his callsign on a dark plate next to the point }
    if FHisCall <> '' then
    begin
      C.Font.Assign(Font);
      C.Font.Size := Sc(7);
      C.Font.Style := [fsBold];
      Sz := C.TextExtent(FHisCall);
      I := X + Sc(9);
      if I + Sz.cx + Sc(8) > Width then I := X - Sc(9) - Sz.cx - Sc(8);
      N := Y - Sz.cy div 2 - Sc(2);
      C.Brush.Color := RGBToColor(217, 119, 6);
      C.Pen.Color := RGBToColor(217, 119, 6);
      C.RoundRect(I, N, I + Sz.cx + Sc(8), N + Sz.cy + Sc(4), Sc(6), Sc(6));
      C.Brush.Style := bsClear;
      C.Font.Color := clWhite;
      C.TextOut(I + Sc(4), N + Sc(2), FHisCall);
      C.Brush.Style := bsSolid;
    end;
  end;

  { band conditions on a dark plate, bottom left }
  if FSolarText <> '' then
  begin
    C.Font.Assign(Font);
    C.Font.Style := [fsBold];
    Sz := C.TextExtent('Wg');
    N := Sz.cy;
    R := C.TextWidth('80-40') ;
    I := Max(C.TextWidth(FSolarText), 4 * (R + Sc(26))) + Sc(20);
    Y := Height - Sc(8) - (2 * N + Sc(16));
    C.Brush.Style := bsSolid;
    C.Brush.Color := RGBToColor(15, 23, 42);
    C.Pen.Color := RGBToColor(15, 23, 42);
    C.RoundRect(Sc(8), Y, Sc(8) + I, Height - Sc(8), Sc(10), Sc(10));
    C.Brush.Style := bsClear;
    C.Font.Color := clWhite;
    C.TextOut(Sc(18), Y + Sc(5), FSolarText);
    X := Sc(18);
    for I := 0 to 3 do
    begin
      C.Brush.Style := bsSolid;
      if CondColors[I] = clNone then C.Brush.Color := RGBToColor(100, 110, 130)
      else C.Brush.Color := CondColors[I];
      C.Pen.Color := C.Brush.Color;
      C.Ellipse(X, Y + Sc(9) + N + N div 2 - Sc(5), X + Sc(10), Y + Sc(9) + N + N div 2 + Sc(5));
      C.Brush.Style := bsClear;
      C.Font.Color := RGBToColor(220, 226, 236);
      C.TextOut(X + Sc(14), Y + Sc(9) + N, Copy(HfShort[I], 1, 10));
      Inc(X, R + Sc(26));
    end;
    C.Brush.Style := bsSolid;
  end;

  { title on a dark plate, top left }
  if FTitle <> '' then
  begin
    C.Font.Assign(Font);
    C.Font.Style := [fsBold];
    C.Font.Color := clWhite;
    Sz := C.TextExtent(FTitle);
    C.Brush.Style := bsSolid;
    C.Brush.Color := RGBToColor(15, 23, 42);
    C.Pen.Color := RGBToColor(15, 23, 42);
    C.RoundRect(Sc(8), Sc(8), Sc(8) + Sz.cx + Sc(20), Sc(8) + Sz.cy + Sc(10), Sc(10), Sc(10));
    C.Brush.Style := bsClear;
    C.TextOut(Sc(18), Sc(13), FTitle);
    C.Brush.Style := bsSolid;
  end;
end;

end.
