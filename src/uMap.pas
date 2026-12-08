unit uMap;

{ World map: country borders (Natural Earth), cities (GeoNames), Maidenhead
  locator grid, worked squares. Data files are in <exe folder>/data and are
  loaded once in a background thread.

  Projection: plain longitude/latitude (equirectangular) - Maidenhead squares
  stay rectangles, which suits a locator map. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, StrUtils, Math, Graphics, Controls, Types, LCLType, FPImage, FPReadJPEG, IntfGraphics, GraphType,
  uTheme, uApi,
  fphttpclient, opensslsockets, fpjson, jsonparser, zipper;

type
  TGeoPt = record
    X, Y: Single;   { lon, lat }
  end;

  TGeoRing = record
    Pts: array of TGeoPt;
    MinX, MinY, MaxX, MaxY: Single;
    Country: Integer;
  end;

  TGeoCountry = record
    Iso, Name, NameRu: string;
    LabX, LabY: Single;
    Rank: Integer;
    Color: Integer;   { 1..7 - neighbours never share a colour (Natural Earth MAPCOLOR7) }
    FirstRing, RingCount: Integer;
    MinX, MinY, MaxX, MaxY: Single;
    Worked: Boolean;
  end;

  TGeoCity = record
    Lat, Lon: Single;
    Pop: Integer;
    CC: string[3];
    Name, Ascii: string;
  end;

  TGeoData = class
  public
    Countries: array of TGeoCountry;
    Rings: array of TGeoRing;
    Cities: array of TGeoCity;
    CellStart: array of Integer;  { 360 x 180 one-degree cells -> CellItems }
    CellItems: array of Integer;  { city indices, biggest first inside a cell }
    Loaded: Boolean;
    Error: string;
    procedure LoadFrom(const ADir: string);
    function CountryAt(ALat, ALon: Double): Integer;
    function CountryName(AIndex: Integer; ARussian: Boolean): string;
    function NearestCity(ALat, ALon, AMaxKm: Double; out AKm: Double): Integer;
    function BiggestCityIn(ALat0, ALon0, ALat1, ALon1: Double): Integer;
    { the place a locator points to: 6 chars -> nearest town, 4 chars -> biggest town in the square }
    function CityForGrid(const AGrid: string): Integer;
  end;

  { the relief picture: plain RGB bytes (3 per pixel) - 44 MB instead of the
    ~120 MB a generic TFPMemoryImage would need }
  TReliefImage = class(TFPCustomImage)
  protected
    procedure SetInternalColor(X, Y: Integer; const Value: TFPColor); override;
    function GetInternalColor(X, Y: Integer): TFPColor; override;
    procedure SetInternalPixel(X, Y: Integer; Value: Integer); override;
    function GetInternalPixel(X, Y: Integer): Integer; override;
  public
    Data: array of Byte;
    procedure SetSize(AWidth, AHeight: Integer); override;
  end;

  { one worked square for the map }
  TMapSquare = record
    Grid: string[4];
    Count: Integer;
  end;

  TMapView = class(TCustomControl)
  private
    FBmp: TBitmap;
    FCLat, FCLon, FScale: Double;
    FSquares: array of TMapSquare;
    FHome: string;
    FShowGrid, FShowNames, FShowRelief: Boolean;
    FDragging, FMoved: Boolean;
    FDragX, FDragY: Integer;
    FDragLat, FDragLon: Double;
    FHoverGrid, FSelGrid: string;
    FHoverLat, FHoverLon: Double;
    FHasHover: Boolean;
    FOnHover, FOnSelect: TNotifyEvent;
    FPts: array of TPoint;
    FLabels: array of TRect;
    function MinScale: Double;
    procedure Clamp;
    function PX(ALon: Double): Integer;
    function PY(ALat: Double): Integer;
    function FreeSpot(const R: TRect): Boolean;
    procedure Render;
  protected
    procedure Paint; override;
    procedure Resize; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseLeave; override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { worked squares from the log (ABand = '' for all bands); also marks worked countries }
    procedure SetQsos(const Q: TQsoArray; const ABand: string);
    procedure ZoomBy(AFactor: Double);
    procedure ShowWorld;
    procedure CenterOn(const AGrid: string);
    function SquareCount: Integer;
    function WorkedCountries: Integer;
    property Home: string read FHome write FHome;
    property ShowGrid: Boolean read FShowGrid write FShowGrid;
    property ShowNames: Boolean read FShowNames write FShowNames;
    property ShowRelief: Boolean read FShowRelief write FShowRelief;
    property HoverGrid: string read FHoverGrid;
    property HoverLat: Double read FHoverLat;
    property HoverLon: Double read FHoverLon;
    property HasHover: Boolean read FHasHover;
    property SelGrid: string read FSelGrid write FSelGrid;
    property OnHover: TNotifyEvent read FOnHover write FOnHover;
    property OnSelect: TNotifyEvent read FOnSelect write FOnSelect;
  end;

var
  Geo: TGeoData;
  { country names in Russian (set from the program language) }
  MapRussian: Boolean;
  { text shown while the data loads / downloads (main thread only) }
  MapLoadingText: string = 'Loading map data ...';
  { message templates, set from the program language before loading }
  MapTxtBorders: string = 'Downloading country borders: %d%%';
  MapTxtTowns: string = 'Downloading towns: %d%%';
  MapTxtPrepare: string = 'Preparing map data ...';
  MapTxtLoading: string = 'Loading map data ...';
  { a loader thread is running }
  GeoBusy: Boolean;
  { satellite / relief picture (nil until loaded) }
  Relief: TReliefImage;
  ReliefBusy: Boolean;
  ReliefStatus: string;
  MapTxtRelief: string = 'Downloading the relief layer: %d%%';
  MapTxtReliefPrepare: string = 'Preparing the relief layer ...';
  MapTxtReliefFail: string = 'Relief layer not available';

{ loads the map data from ADir in a background thread; on the first start the
  data is downloaded (Natural Earth borders, GeoNames towns) and converted.
  AOnDone / AOnProgress run in the main thread. }
procedure GeoStartLoading(const ADir: string; AOnDone, AOnProgress: TNotifyEvent);
{ the relief picture (NASA Blue Marble): downloaded once, kept as relief.jpg }
procedure ReliefStartLoading(const ADir: string; AOnDone, AOnProgress: TNotifyEvent);
{ frees the 44 MB when the layer is switched off }
procedure ReliefFree;
function LatLonToGrid(ALat, ALon: Double; AChars: Integer): string;
function GridBounds(const AGrid: string; out ALat0, ALon0, ALat1, ALon1: Double): Boolean;
function GridCenter(const AGrid: string; out ALat, ALon: Double): Boolean;
function DistanceKm(ALat1, ALon1, ALat2, ALon2: Double): Double;
function BearingDeg(ALat1, ALon1, ALat2, ALon2: Double): Double;

implementation

{ ---------- Maidenhead ---------- }

function LatLonToGrid(ALat, ALon: Double; AChars: Integer): string;
var
  Lo, La: Double;
  A, B: Integer;
begin
  Lo := ALon + 180;
  La := ALat + 90;
  if Lo < 0 then Lo := 0;
  if Lo >= 360 then Lo := 359.9999;
  if La < 0 then La := 0;
  if La >= 180 then La := 179.9999;
  A := Trunc(Lo / 20);
  B := Trunc(La / 10);
  Result := Chr(65 + A) + Chr(65 + B);
  Lo := Lo - A * 20;
  La := La - B * 10;
  A := Trunc(Lo / 2);
  B := Trunc(La);
  Result := Result + Chr(48 + A) + Chr(48 + B);
  if AChars >= 6 then
  begin
    Lo := Lo - A * 2;
    La := La - B;
    A := Trunc(Lo * 12);
    B := Trunc(La * 24);
    if A > 23 then A := 23;
    if B > 23 then B := 23;
    Result := Result + Chr(97 + A) + Chr(97 + B);
  end;
end;

function GridBounds(const AGrid: string; out ALat0, ALon0, ALat1, ALon1: Double): Boolean;
var
  G: string;
begin
  Result := False;
  ALat0 := 0;
  ALon0 := 0;
  ALat1 := 0;
  ALon1 := 0;
  G := UpperCase(Trim(AGrid));
  if Length(G) < 4 then Exit;
  if not ((G[1] in ['A'..'R']) and (G[2] in ['A'..'R']) and
    (G[3] in ['0'..'9']) and (G[4] in ['0'..'9'])) then Exit;
  ALon0 := -180 + (Ord(G[1]) - 65) * 20 + (Ord(G[3]) - 48) * 2;
  ALat0 := -90 + (Ord(G[2]) - 65) * 10 + (Ord(G[4]) - 48);
  ALon1 := ALon0 + 2;
  ALat1 := ALat0 + 1;
  if (Length(G) >= 6) and (G[5] in ['A'..'X']) and (G[6] in ['A'..'X']) then
  begin
    ALon0 := ALon0 + (Ord(G[5]) - 65) / 12;
    ALat0 := ALat0 + (Ord(G[6]) - 65) / 24;
    ALon1 := ALon0 + 1 / 12;
    ALat1 := ALat0 + 1 / 24;
  end;
  Result := True;
end;

function GridCenter(const AGrid: string; out ALat, ALon: Double): Boolean;
var
  A0, O0, A1, O1: Double;
begin
  Result := GridBounds(AGrid, A0, O0, A1, O1);
  ALat := (A0 + A1) / 2;
  ALon := (O0 + O1) / 2;
end;

function DistanceKm(ALat1, ALon1, ALat2, ALon2: Double): Double;
var
  P1, P2, DP, DL, A: Double;
begin
  P1 := DegToRad(ALat1);
  P2 := DegToRad(ALat2);
  DP := P2 - P1;
  DL := DegToRad(ALon2 - ALon1);
  A := Sqr(Sin(DP / 2)) + Cos(P1) * Cos(P2) * Sqr(Sin(DL / 2));
  if A > 1 then A := 1;
  Result := 6371 * 2 * ArcTan2(Sqrt(A), Sqrt(1 - A));
end;

function BearingDeg(ALat1, ALon1, ALat2, ALon2: Double): Double;
var
  P1, P2, DL: Double;
begin
  P1 := DegToRad(ALat1);
  P2 := DegToRad(ALat2);
  DL := DegToRad(ALon2 - ALon1);
  Result := RadToDeg(ArcTan2(Sin(DL) * Cos(P2), Cos(P1) * Sin(P2) - Sin(P1) * Cos(P2) * Cos(DL)));
  if Result < 0 then Result := Result + 360;
end;

{ ---------- data ---------- }

function NextField(const S: string; var P: Integer; ASep: Char): string;
var
  Q: Integer;
begin
  Q := P;
  while (Q <= Length(S)) and (S[Q] <> ASep) do Inc(Q);
  Result := Copy(S, P, Q - P);
  P := Q + 1;
end;

procedure TGeoData.LoadFrom(const ADir: string);
var
  L: TStringList;
  I, P, Sp, NC, NR, NP, C, Cell, X, Y: Integer;
  S, Item: string;
  FS: TFormatSettings;
  R: ^TGeoRing;
  Counts: array of Integer;
begin
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  L := TStringList.Create;
  try
    { --- countries --- }
    L.LoadFromFile(ADir + 'countries.txt');
    SetLength(Countries, 300);
    SetLength(Rings, 2000);
    NC := 0;
    NR := 0;
    for I := 0 to L.Count - 1 do
    begin
      S := L[I];
      if (S = '') or (S[1] = ';') then Continue;
      if Copy(S, 1, 2) = 'C|' then
      begin
        if NC >= Length(Countries) then SetLength(Countries, NC + 100);
        P := 3;
        Countries[NC].Iso := NextField(S, P, '|');
        Countries[NC].Name := NextField(S, P, '|');
        Countries[NC].NameRu := NextField(S, P, '|');
        Countries[NC].LabX := StrToFloatDef(NextField(S, P, '|'), 0, FS);
        Countries[NC].LabY := StrToFloatDef(NextField(S, P, '|'), 0, FS);
        Countries[NC].Rank := StrToIntDef(NextField(S, P, '|'), 5);
        Countries[NC].Color := StrToIntDef(NextField(S, P, '|'), NC mod 7 + 1);
        Countries[NC].FirstRing := NR;
        Countries[NC].RingCount := 0;
        Countries[NC].MinX := 999;
        Countries[NC].MinY := 999;
        Countries[NC].MaxX := -999;
        Countries[NC].MaxY := -999;
        Countries[NC].Worked := False;
        Inc(NC);
        Continue;
      end;
      if NC = 0 then Continue;
      if NR >= Length(Rings) then SetLength(Rings, NR + 1000);
      R := @Rings[NR];
      SetLength(R^.Pts, Length(S) div 8 + 4);
      NP := 0;
      R^.MinX := 999;
      R^.MinY := 999;
      R^.MaxX := -999;
      R^.MaxY := -999;
      P := 1;
      while P <= Length(S) do
      begin
        Item := NextField(S, P, ' ');
        Sp := Pos(',', Item);
        if Sp = 0 then Continue;
        if NP >= Length(R^.Pts) then SetLength(R^.Pts, NP + 64);
        R^.Pts[NP].X := StrToFloatDef(Copy(Item, 1, Sp - 1), 0, FS);
        R^.Pts[NP].Y := StrToFloatDef(Copy(Item, Sp + 1, 20), 0, FS);
        R^.MinX := Min(R^.MinX, R^.Pts[NP].X);
        R^.MaxX := Max(R^.MaxX, R^.Pts[NP].X);
        R^.MinY := Min(R^.MinY, R^.Pts[NP].Y);
        R^.MaxY := Max(R^.MaxY, R^.Pts[NP].Y);
        Inc(NP);
      end;
      SetLength(R^.Pts, NP);
      if NP < 3 then Continue;
      R^.Country := NC - 1;
      with Countries[NC - 1] do
      begin
        Inc(RingCount);
        MinX := Min(MinX, Rings[NR].MinX);
        MaxX := Max(MaxX, Rings[NR].MaxX);
        MinY := Min(MinY, Rings[NR].MinY);
        MaxY := Max(MaxY, Rings[NR].MaxY);
      end;
      Inc(NR);
    end;
    SetLength(Countries, NC);
    SetLength(Rings, NR);

    { --- cities (file is sorted biggest first) --- }
    L.Clear;
    L.LoadFromFile(ADir + 'cities.txt');
    SetLength(Cities, L.Count);
    C := 0;
    for I := 0 to L.Count - 1 do
    begin
      S := L[I];
      if (S = '') or (S[1] = ';') then Continue;
      P := 1;
      Cities[C].Lat := StrToFloatDef(NextField(S, P, #9), 0, FS);
      Cities[C].Lon := StrToFloatDef(NextField(S, P, #9), 0, FS);
      Cities[C].Pop := StrToIntDef(NextField(S, P, #9), 0);
      Cities[C].CC := NextField(S, P, #9);
      Cities[C].Name := NextField(S, P, #9);
      Cities[C].Ascii := NextField(S, P, #9);
      Inc(C);
    end;
    SetLength(Cities, C);
  finally
    L.Free;
  end;

  { one-degree cell index (counting sort keeps the "biggest first" order) }
  SetLength(Counts, 360 * 180 + 1);
  SetLength(CellStart, 360 * 180 + 1);
  for I := 0 to High(Counts) do Counts[I] := 0;
  for I := 0 to High(Cities) do
  begin
    X := EnsureRange(Floor(Cities[I].Lon) + 180, 0, 359);
    Y := EnsureRange(Floor(Cities[I].Lat) + 90, 0, 179);
    Inc(Counts[Y * 360 + X]);
  end;
  CellStart[0] := 0;
  for Cell := 1 to 360 * 180 do
    CellStart[Cell] := CellStart[Cell - 1] + Counts[Cell - 1];
  for I := 0 to High(Counts) do Counts[I] := 0;
  SetLength(CellItems, Length(Cities));
  for I := 0 to High(Cities) do
  begin
    X := EnsureRange(Floor(Cities[I].Lon) + 180, 0, 359);
    Y := EnsureRange(Floor(Cities[I].Lat) + 90, 0, 179);
    Cell := Y * 360 + X;
    CellItems[CellStart[Cell] + Counts[Cell]] := I;
    Inc(Counts[Cell]);
  end;
end;

function PointInRing(const R: TGeoRing; X, Y: Double): Boolean;
var
  I, J: Integer;
begin
  Result := False;
  if (X < R.MinX) or (X > R.MaxX) or (Y < R.MinY) or (Y > R.MaxY) then Exit;
  J := High(R.Pts);
  for I := 0 to High(R.Pts) do
  begin
    if ((R.Pts[I].Y > Y) <> (R.Pts[J].Y > Y)) and
       (X < (R.Pts[J].X - R.Pts[I].X) * (Y - R.Pts[I].Y) / (R.Pts[J].Y - R.Pts[I].Y) + R.Pts[I].X) then
      Result := not Result;
    J := I;
  end;
end;

function TGeoData.CountryAt(ALat, ALon: Double): Integer;
var
  C, K: Integer;
begin
  Result := -1;
  if not Loaded then Exit;
  for C := 0 to High(Countries) do
    with Countries[C] do
    begin
      if (ALon < MinX) or (ALon > MaxX) or (ALat < MinY) or (ALat > MaxY) then Continue;
      for K := FirstRing to FirstRing + RingCount - 1 do
        if PointInRing(Rings[K], ALon, ALat) then
        begin
          Result := C;
          Exit;
        end;
    end;
end;

function TGeoData.CountryName(AIndex: Integer; ARussian: Boolean): string;
begin
  Result := '';
  if (AIndex < 0) or (AIndex > High(Countries)) then Exit;
  if ARussian and (Countries[AIndex].NameRu <> '') then
    Result := Countries[AIndex].NameRu
  else
    Result := Countries[AIndex].Name;
end;

function TGeoData.NearestCity(ALat, ALon, AMaxKm: Double; out AKm: Double): Integer;
var
  DLat, DLon, CY, CX, X, Y, K, I: Integer;
  D, Best, CosL: Double;
begin
  Result := -1;
  AKm := 0;
  if not Loaded then Exit;
  DLat := Ceil(AMaxKm / 111) + 0;
  CosL := Cos(DegToRad(ALat));
  if CosL < 0.05 then CosL := 0.05;
  DLon := Ceil(AMaxKm / (111 * CosL));
  if DLon > 30 then DLon := 30;
  CY := Floor(ALat) + 90;
  CX := Floor(ALon) + 180;
  Best := AMaxKm;
  for Y := CY - DLat to CY + DLat do
  begin
    if (Y < 0) or (Y > 179) then Continue;
    for X := CX - DLon to CX + DLon do
    begin
      K := ((X mod 360) + 360) mod 360;
      for I := CellStart[Y * 360 + K] to CellStart[Y * 360 + K + 1] - 1 do
        with Cities[CellItems[I]] do
        begin
          D := DistanceKm(ALat, ALon, Lat, Lon);
          if D < Best then
          begin
            Best := D;
            Result := CellItems[I];
          end;
        end;
    end;
  end;
  AKm := Best;
end;

function TGeoData.BiggestCityIn(ALat0, ALon0, ALat1, ALon1: Double): Integer;
var
  X, Y, I, BestPop: Integer;
begin
  Result := -1;
  if not Loaded then Exit;
  BestPop := -1;
  for Y := Floor(ALat0) + 90 to Ceil(ALat1) + 90 - 1 do
  begin
    if (Y < 0) or (Y > 179) then Continue;
    for X := Floor(ALon0) + 180 to Ceil(ALon1) + 180 - 1 do
    begin
      if (X < 0) or (X > 359) then Continue;
      for I := CellStart[Y * 360 + X] to CellStart[Y * 360 + X + 1] - 1 do
        with Cities[CellItems[I]] do
          if (Lat >= ALat0) and (Lat < ALat1) and (Lon >= ALon0) and (Lon < ALon1) then
          begin
            { biggest first inside a cell: the first hit is the cell's best }
            if Pop > BestPop then
            begin
              BestPop := Pop;
              Result := CellItems[I];
            end;
            Break;
          end;
    end;
  end;
end;

function TGeoData.CityForGrid(const AGrid: string): Integer;
var
  A0, O0, A1, O1, Km: Double;
begin
  Result := -1;
  if not Loaded then Exit;
  if not GridBounds(AGrid, A0, O0, A1, O1) then Exit;
  if Length(Trim(AGrid)) >= 6 then
  begin
    Result := NearestCity((A0 + A1) / 2, (O0 + O1) / 2, 25, Km);
    if Result >= 0 then Exit;
    { nothing close: the biggest town of the whole square }
    GridBounds(Copy(Trim(AGrid), 1, 4), A0, O0, A1, O1);
  end;
  Result := BiggestCityIn(A0, O0, A1, O1);
end;

{ ---------- download + conversion (first start) ---------- }

const
  UrlBorders = 'https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson/ne_50m_admin_0_countries.geojson';
  UrlTowns = 'https://download.geonames.org/export/dump/cities1000.zip';

type
  TGeoLoader = class(TThread)
  private
    FDir, FMsg: string;
    FOnDone, FOnProgress: TNotifyEvent;
    FTmp: TGeoData;
    FTemplate: string;
    FLastPct: Integer;
    procedure Done;
    procedure Progress;
    procedure Say(const AMsg: string);
    procedure DataReceived(Sender: TObject; const ContentLength, CurrentPos: Int64);
    procedure Download(const AUrl, AFile, ATemplate: string);
    procedure MakeCountries(const AJsonFile, AOutFile: string);
    procedure MakeCities(const AZipFile, AOutFile: string);
  protected
    procedure Execute; override;
  end;

procedure TGeoLoader.Progress;
begin
  MapLoadingText := FMsg;
  if Assigned(FOnProgress) then FOnProgress(nil);
end;

procedure TGeoLoader.Say(const AMsg: string);
begin
  FMsg := AMsg;
  Synchronize(@Progress);
end;

procedure TGeoLoader.DataReceived(Sender: TObject; const ContentLength, CurrentPos: Int64);
var
  Pct: Integer;
begin
  if ContentLength > 0 then
    Pct := CurrentPos * 100 div ContentLength
  else
    Pct := CurrentPos div (1024 * 1024);  { unknown size: megabytes }
  if Pct = FLastPct then Exit;
  FLastPct := Pct;
  Say(Format(FTemplate, [Pct]));
end;

procedure TGeoLoader.Download(const AUrl, AFile, ATemplate: string);
var
  H: TFPHTTPClient;
begin
  FTemplate := ATemplate;
  FLastPct := -1;
  Say(Format(ATemplate, [0]));
  H := TFPHTTPClient.Create(nil);
  try
    H.AllowRedirect := True;
    H.IOTimeout := 30000;
    H.AddHeader('User-Agent', 'WavelogDesktop (map data)');
    H.OnDataReceived := @DataReceived;
    H.Get(AUrl, AFile);
  finally
    H.Free;
  end;
end;

{ GeoJSON (Natural Earth) -> countries.txt }
procedure TGeoLoader.MakeCountries(const AJsonFile, AOutFile: string);
var
  F: TFileStream;
  D: TJSONData;
  Feats, Geom, Coords, Poly, Ring, Pt: TJSONData;
  Props: TJSONObject;
  Out_: TStringList;
  I, J, K, M: Integer;
  S, Iso, Line, Last, Cur: string;
  FS: TFormatSettings;

  function PStr(const AName: string): string;
  var
    V: TJSONData;
  begin
    Result := '';
    V := Props.Find(AName);
    if (V <> nil) and not (V.JSONType in [jtNull, jtObject, jtArray]) then Result := V.AsString;
    Result := StringReplace(Result, '|', '/', [rfReplaceAll]);
  end;

  procedure AddPolygon(APoly: TJSONData);
  var
    R, P: Integer;
  begin
    for R := 0 to APoly.Count - 1 do
    begin
      Ring := APoly.Items[R];
      Line := '';
      Last := '';
      M := 0;
      for P := 0 to Ring.Count - 1 do
      begin
        Pt := Ring.Items[P];
        if Pt.Count < 2 then Continue;
        Cur := FormatFloat('0.###', Pt.Items[0].AsFloat, FS) + ',' +
          FormatFloat('0.###', Pt.Items[1].AsFloat, FS);
        if Cur = Last then Continue;
        if Line <> '' then Line := Line + ' ';
        Line := Line + Cur;
        Last := Cur;
        Inc(M);
      end;
      if M >= 4 then Out_.Add(Line);
    end;
  end;

begin
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  F := TFileStream.Create(AJsonFile, fmOpenRead or fmShareDenyNone);
  try
    D := GetJSON(F);
  finally
    F.Free;
  end;
  Out_ := TStringList.Create;
  try
    Out_.Add('; Natural Earth 1:50m admin-0 countries (public domain), naturalearthdata.com');
    Feats := TJSONObject(D).Find('features');
    if not (Feats is TJSONArray) then raise Exception.Create('countries: unexpected file');
    for I := 0 to Feats.Count - 1 do
    begin
      Props := TJSONObject(TJSONObject(Feats.Items[I]).Find('properties'));
      Geom := TJSONObject(Feats.Items[I]).Find('geometry');
      if (Props = nil) or not (Geom is TJSONObject) then Continue;
      Iso := PStr('ISO_A2');
      if Iso = '-99' then Iso := '';
      S := PStr('LABEL_X');
      if S = '' then S := '0';
      Out_.Add('C|' + Iso + '|' + PStr('NAME') + '|' + PStr('NAME_RU') + '|' + S + '|' +
        PStr('LABEL_Y') + '|' + PStr('LABELRANK') + '|' + PStr('MAPCOLOR7'));
      Coords := TJSONObject(Geom).Find('coordinates');
      if Coords = nil then Continue;
      if TJSONObject(Geom).Get('type', '') = 'MultiPolygon' then
      begin
        for J := 0 to Coords.Count - 1 do
        begin
          Poly := Coords.Items[J];
          AddPolygon(Poly);
        end;
      end
      else
        AddPolygon(Coords);
    end;
    K := Out_.Count;
    if K < 100 then raise Exception.Create('countries: file looks incomplete');
    Out_.SaveToFile(AOutFile);
  finally
    Out_.Free;
    D.Free;
  end;
end;

{ GeoNames cities1000.zip -> cities.txt (biggest first) }
procedure TGeoLoader.MakeCities(const AZipFile, AOutFile: string);
type
  TRow = record
    Pop: Integer;
    Line: string;
  end;
var
  Z: TUnZipper;
  L, Out_: TStringList;
  Rows: array of TRow;
  I, N, P, Q, Fld: Integer;
  S, Txt: string;
  F: array[0..14] of string;

  procedure Sort(ALo, AHi: Integer);
  var
    A, B, Mid: Integer;
    T: TRow;
  begin
    A := ALo;
    B := AHi;
    Mid := Rows[(ALo + AHi) div 2].Pop;
    repeat
      while Rows[A].Pop > Mid do Inc(A);
      while Rows[B].Pop < Mid do Dec(B);
      if A <= B then
      begin
        T := Rows[A];
        Rows[A] := Rows[B];
        Rows[B] := T;
        Inc(A);
        Dec(B);
      end;
    until A > B;
    if ALo < B then Sort(ALo, B);
    if A < AHi then Sort(A, AHi);
  end;

begin
  Txt := ExtractFilePath(AZipFile) + 'cities1000.txt';
  Z := TUnZipper.Create;
  try
    Z.FileName := AZipFile;
    Z.OutputPath := ExtractFilePath(AZipFile);
    Z.Examine;
    Z.UnZipAllFiles;
  finally
    Z.Free;
  end;
  if not FileExists(Txt) then raise Exception.Create('towns: cities1000.txt not in the archive');
  L := TStringList.Create;
  Out_ := TStringList.Create;
  try
    L.LoadFromFile(Txt);
    SetLength(Rows, L.Count);
    N := 0;
    for I := 0 to L.Count - 1 do
    begin
      S := L[I];
      { the first 15 tab separated fields are enough }
      P := 1;
      for Fld := 0 to 14 do
      begin
        Q := PosEx(#9, S, P);
        if Q = 0 then Q := Length(S) + 1;
        if Fld = 3 then F[Fld] := ''  { alternate names: long and not needed }
        else F[Fld] := Copy(S, P, Q - P);
        P := Q + 1;
      end;
      if (F[1] = '') or (F[4] = '') then Continue;
      Rows[N].Pop := StrToIntDef(F[14], 0);
      if F[2] = F[1] then F[2] := '';
      Rows[N].Line := F[4] + #9 + F[5] + #9 + IntToStr(Rows[N].Pop) + #9 + F[8] + #9 +
        F[1] + #9 + F[2];
      Inc(N);
    end;
    SetLength(Rows, N);
    L.Clear;
    if N > 1 then Sort(0, N - 1);
    Out_.Add('; GeoNames cities1000 (CC BY 4.0, geonames.org): lat lon population country name ascii_name');
    for I := 0 to N - 1 do Out_.Add(Rows[I].Line);
    if N < 10000 then raise Exception.Create('towns: file looks incomplete');
    Out_.SaveToFile(AOutFile);
  finally
    L.Free;
    Out_.Free;
    DeleteFile(Txt);
  end;
end;

procedure TGeoLoader.Execute;
var
  Tmp: string;
begin
  FTmp := TGeoData.Create;
  try
    ForceDirectories(FDir);
    { first start (or the files were deleted): fetch and convert }
    { data made by an older version (other file format): make it again }
    if not FileExists(FDir + 'format.txt') then DeleteFile(FDir + 'countries.txt');
    if not FileExists(FDir + 'countries.txt') then
    begin
      Tmp := FDir + 'countries.geojson';
      Download(UrlBorders, Tmp, MapTxtBorders);
      Say(MapTxtPrepare);
      MakeCountries(Tmp, FDir + 'countries.txt');
      DeleteFile(Tmp);
    end;
    if not FileExists(FDir + 'cities.txt') then
    begin
      Tmp := FDir + 'cities1000.zip';
      Download(UrlTowns, Tmp, MapTxtTowns);
      Say(MapTxtPrepare);
      MakeCities(Tmp, FDir + 'cities.txt');
      DeleteFile(Tmp);
    end;
    with TStringList.Create do
    try
      Text := '2';
      SaveToFile(FDir + 'format.txt');
    finally
      Free;
    end;
    Say(MapTxtLoading);
    FTmp.LoadFrom(FDir);
  except
    on E: Exception do FTmp.Error := E.Message;
  end;
  Synchronize(@Done);
end;

procedure TGeoLoader.Done;
begin
  { main thread: swap the finished data in }
  GeoBusy := False;
  FreeAndNil(Geo);
  Geo := FTmp;
  Geo.Loaded := (Geo.Error = '') and (Length(Geo.Countries) > 0);
  if Assigned(FOnDone) then FOnDone(nil);
end;

procedure GeoStartLoading(const ADir: string; AOnDone, AOnProgress: TNotifyEvent);
var
  T: TGeoLoader;
begin
  if GeoBusy then Exit;
  GeoBusy := True;
  T := TGeoLoader.Create(True);
  T.FDir := IncludeTrailingPathDelimiter(ADir);
  T.FOnDone := AOnDone;
  T.FOnProgress := AOnProgress;
  T.FreeOnTerminate := True;
  T.Start;
end;

{ ---------- satellite / relief layer (NASA Blue Marble, 5400 x 2700) ---------- }

const
  ReliefUrls: array[0..1] of string = (
    'https://assets.science.nasa.gov/content/dam/science/esd/eo/images/bmng/bmng-topography-bathymetry/july/world.topo.bathy.200407.3x5400x2700.jpg',
    'https://eoimages.gsfc.nasa.gov/images/imagerecords/73000/73751/world.topo.bathy.200407.3x5400x2700.jpg');

procedure TReliefImage.SetSize(AWidth, AHeight: Integer);
begin
  inherited SetSize(AWidth, AHeight);
  SetLength(Data, AWidth * AHeight * 3);
end;

procedure TReliefImage.SetInternalColor(X, Y: Integer; const Value: TFPColor);
var
  O: Integer;
begin
  O := (Y * Width + X) * 3;
  Data[O] := Value.Red shr 8;
  Data[O + 1] := Value.Green shr 8;
  Data[O + 2] := Value.Blue shr 8;
end;

function TReliefImage.GetInternalColor(X, Y: Integer): TFPColor;
var
  O: Integer;
begin
  O := (Y * Width + X) * 3;
  Result.Red := Data[O] * 257;
  Result.Green := Data[O + 1] * 257;
  Result.Blue := Data[O + 2] * 257;
  Result.Alpha := $FFFF;
end;

procedure TReliefImage.SetInternalPixel(X, Y: Integer; Value: Integer);
begin
  { no palette }
end;

function TReliefImage.GetInternalPixel(X, Y: Integer): Integer;
begin
  Result := 0;
end;

type
  TReliefLoader = class(TThread)
  private
    FDir, FMsg: string;
    FOnDone, FOnProgress: TNotifyEvent;
    FImg: TReliefImage;
    FErr: string;
    FLastPct: Integer;
    procedure Done;
    procedure Progress;
    procedure DataReceived(Sender: TObject; const ContentLength, CurrentPos: Int64);
  protected
    procedure Execute; override;
  end;

procedure TReliefLoader.Progress;
begin
  ReliefStatus := FMsg;
  if Assigned(FOnProgress) then FOnProgress(nil);
end;

procedure TReliefLoader.DataReceived(Sender: TObject; const ContentLength, CurrentPos: Int64);
var
  Pct: Integer;
begin
  if ContentLength > 0 then Pct := CurrentPos * 100 div ContentLength
  else Pct := CurrentPos div (1024 * 1024);
  if Pct = FLastPct then Exit;
  FLastPct := Pct;
  FMsg := Format(MapTxtRelief, [Pct]);
  Synchronize(@Progress);
end;

procedure TReliefLoader.Execute;
var
  F, Tmp: string;
  H: TFPHTTPClient;
  I: Integer;
  Rd: TFPReaderJPEG;
begin
  F := FDir + 'relief.jpg';
  try
    ForceDirectories(FDir);
    if not FileExists(F) then
    begin
      Tmp := F + '.part';
      FErr := '';
      for I := 0 to High(ReliefUrls) do
      begin
        FLastPct := -1;
        H := TFPHTTPClient.Create(nil);
        try
          H.AllowRedirect := True;
          H.IOTimeout := 30000;
          H.AddHeader('User-Agent', 'WavelogDesktop (map data)');
          H.OnDataReceived := @DataReceived;
          try
            H.Get(ReliefUrls[I], Tmp);
            FErr := '';
            Break;
          except
            on E: Exception do FErr := E.Message;
          end;
        finally
          H.Free;
        end;
      end;
      if FErr <> '' then raise Exception.Create(FErr);
      RenameFile(Tmp, F);
    end;
    FMsg := MapTxtReliefPrepare;
    Synchronize(@Progress);
    FImg := TReliefImage.Create(0, 0);
    Rd := TFPReaderJPEG.Create;
    try
      FImg.LoadFromFile(F, Rd);
    finally
      Rd.Free;
    end;
    if (FImg.Width < 100) or (FImg.Height < 50) then raise Exception.Create('relief: bad image');
  except
    on E: Exception do
    begin
      FErr := E.Message;
      FreeAndNil(FImg);
      { a broken download must not stay in the folder }
      if FileExists(F) and (Pos('relief: bad', FErr) > 0) then DeleteFile(F);
    end;
  end;
  Synchronize(@Done);
end;

procedure TReliefLoader.Done;
begin
  ReliefBusy := False;
  FreeAndNil(Relief);
  Relief := FImg;
  if Relief = nil then ReliefStatus := MapTxtReliefFail + ': ' + FErr
  else ReliefStatus := '';
  if Assigned(FOnDone) then FOnDone(nil);
end;

procedure ReliefStartLoading(const ADir: string; AOnDone, AOnProgress: TNotifyEvent);
var
  T: TReliefLoader;
begin
  if ReliefBusy or (Relief <> nil) then Exit;
  ReliefBusy := True;
  ReliefStatus := Format(MapTxtRelief, [0]);
  T := TReliefLoader.Create(True);
  T.FDir := IncludeTrailingPathDelimiter(ADir);
  T.FOnDone := AOnDone;
  T.FOnProgress := AOnProgress;
  T.FreeOnTerminate := True;
  T.Start;
end;

procedure ReliefFree;
begin
  if not ReliefBusy then FreeAndNil(Relief);
end;

{ ---------- map view ---------- }

function Mix(A, B: TColor; P: Integer): TColor;
begin
  A := ColorToRGB(A);
  B := ColorToRGB(B);
  Result := RGBToColor(
    (Red(A) * (100 - P) + Red(B) * P) div 100,
    (Green(A) * (100 - P) + Green(B) * P) div 100,
    (Blue(A) * (100 - P) + Blue(B) * P) div 100);
end;

{ atlas colours for countries (index = MAPCOLOR7 - 1) }
function CountryFill(AColor: Integer): TColor;
const
  Pal: array[0..6] of array[0..2] of Byte = (
    (244, 236, 212), (226, 238, 210), (247, 226, 212), (233, 228, 243),
    (247, 241, 202), (218, 236, 230), (243, 225, 231));
var
  K: Integer;
begin
  K := (AColor - 1) mod 7;
  if K < 0 then K := 0;
  Result := RGBToColor(Pal[K][0], Pal[K][1], Pal[K][2]);
  if ThemeDark then Result := Mix(RGBToColor(40, 52, 74), Result, 16);
end;

{ semi-transparent fill: the map stays visible under a worked square }
procedure BlendRect(Img: TLazIntfImage; R: TRect; ACol: TColor; AAlpha: Integer);
var
  X, Y: Integer;
  Cl: TFPColor;
  CR, CG, CB: Integer;
begin
  if R.Left < 0 then R.Left := 0;
  if R.Top < 0 then R.Top := 0;
  if R.Right > Img.Width then R.Right := Img.Width;
  if R.Bottom > Img.Height then R.Bottom := Img.Height;
  ACol := ColorToRGB(ACol);
  CR := Red(ACol) * 257;
  CG := Green(ACol) * 257;
  CB := Blue(ACol) * 257;
  for Y := R.Top to R.Bottom - 1 do
    for X := R.Left to R.Right - 1 do
    begin
      Cl := Img.Colors[X, Y];
      Cl.Red := (Cl.Red * (255 - AAlpha) + CR * AAlpha) div 255;
      Cl.Green := (Cl.Green * (255 - AAlpha) + CG * AAlpha) div 255;
      Cl.Blue := (Cl.Blue * (255 - AAlpha) + CB * AAlpha) div 255;
      Img.Colors[X, Y] := Cl;
    end;
end;

constructor TMapView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FBmp := TBitmap.Create;
  ControlStyle := ControlStyle + [csOpaque];  { we paint every pixel - no flicker }
  FShowGrid := True;
  FShowNames := True;
  FScale := 3;
  FCLat := 20;
  FCLon := 10;
  Cursor := crHandPoint;
end;

destructor TMapView.Destroy;
begin
  FBmp.Free;
  inherited Destroy;
end;

function TMapView.MinScale: Double;
begin
  Result := Width / 360;
  if Height / 170 > Result then Result := Height / 170;
  if Result < 0.5 then Result := 0.5;
end;

procedure TMapView.Clamp;
var
  HalfW, HalfH: Double;
begin
  if FScale < MinScale then FScale := MinScale;
  if FScale > 400 then FScale := 400;
  HalfW := Width / 2 / FScale;
  HalfH := Height / 2 / FScale;
  if HalfW >= 180 then FCLon := 0
  else FCLon := EnsureRange(FCLon, -180 + HalfW, 180 - HalfW);
  if HalfH >= 85 then FCLat := 0
  else FCLat := EnsureRange(FCLat, -85 + HalfH, 85 - HalfH);
end;

function TMapView.PX(ALon: Double): Integer;
begin
  Result := Round(Width / 2 + (ALon - FCLon) * FScale);
end;

function TMapView.PY(ALat: Double): Integer;
begin
  Result := Round(Height / 2 - (ALat - FCLat) * FScale);
end;

procedure TMapView.Resize;
begin
  inherited Resize;
  Clamp;
  Invalidate;
end;

procedure TMapView.ShowWorld;
begin
  FScale := MinScale;
  FCLat := 15;
  FCLon := 0;
  Clamp;
  Invalidate;
end;

procedure TMapView.CenterOn(const AGrid: string);
var
  La, Lo: Double;
begin
  if not GridCenter(AGrid, La, Lo) then Exit;
  if FScale < 12 then FScale := 12;
  FCLat := La;
  FCLon := Lo;
  Clamp;
  Invalidate;
end;

procedure TMapView.ZoomBy(AFactor: Double);
begin
  FScale := FScale * AFactor;
  Clamp;
  Invalidate;
end;

function TMapView.SquareCount: Integer;
begin
  Result := Length(FSquares);
end;

function TMapView.WorkedCountries: Integer;
var
  I: Integer;
begin
  Result := 0;
  if (Geo = nil) or not Geo.Loaded then Exit;
  for I := 0 to High(Geo.Countries) do
    if Geo.Countries[I].Worked then Inc(Result);
end;

procedure TMapView.SetQsos(const Q: TQsoArray; const ABand: string);
var
  L, Fine: TStringList;
  I, X: Integer;
  G: string;
  La, Lo: Double;
begin
  L := TStringList.Create;
  Fine := TStringList.Create;
  try
    L.Sorted := True;
    Fine.Sorted := True;
    Fine.Duplicates := dupIgnore;
    for I := 0 to High(Q) do
    begin
      if (ABand <> '') and not SameText(Q[I].Band, ABand) then Continue;
      G := UpperCase(Trim(Q[I].Locator));
      if Length(G) < 4 then Continue;
      if not GridCenter(G, La, Lo) then Continue;
      Fine.Add(Copy(G, 1, 6));
      G := Copy(G, 1, 4);
      X := L.IndexOf(G);
      if X < 0 then L.AddObject(G, TObject(PtrInt(1)))
      else L.Objects[X] := TObject(PtrInt(L.Objects[X]) + 1);
    end;
    SetLength(FSquares, L.Count);
    for I := 0 to L.Count - 1 do
    begin
      FSquares[I].Grid := L[I];
      FSquares[I].Count := PtrInt(L.Objects[I]);
    end;
    { countries with at least one QSO locator inside }
    if (Geo <> nil) and Geo.Loaded then
    begin
      for I := 0 to High(Geo.Countries) do Geo.Countries[I].Worked := False;
      for I := 0 to Fine.Count - 1 do
        if GridCenter(Fine[I], La, Lo) then
        begin
          X := Geo.CountryAt(La, Lo);
          if X >= 0 then Geo.Countries[X].Worked := True;
        end;
    end;
  finally
    L.Free;
    Fine.Free;
  end;
  Invalidate;
end;

function TMapView.FreeSpot(const R: TRect): Boolean;
var
  I: Integer;
  T: TRect;
begin
  Result := False;
  for I := 0 to High(FLabels) do
    if IntersectRect(T, R, FLabels[I]) then Exit;
  SetLength(FLabels, Length(FLabels) + 1);
  FLabels[High(FLabels)] := R;
  Result := True;
end;

procedure TMapView.Render;
var
  C: TCanvas;
  W, H, I, K, N, X0, Y0, X1, Y1, MinRank, X, Y, Lv, MinPop, Cx0, Cx1, Cy0, Cy1, J, CI: Integer;
  ViewL, ViewR, ViewT, ViewB, A0, O0, A1, O1, Step: Double;
  Sea, Land, LandW, Border, GridC, GridC2, LabelC, Accent: TColor;
  S: string;
  Img: TLazIntfImage;
  OnPhoto: Boolean;
  R: TRect;
  Sz: TSize;

  procedure DrawRing(AIndex: Integer; AFill: Boolean);
  var
    P: Integer;
  begin
    with Geo.Rings[AIndex] do
    begin
      if (MaxX < ViewL) or (MinX > ViewR) or (MaxY < ViewB) or (MinY > ViewT) then Exit;
      if Length(FPts) < Length(Pts) then SetLength(FPts, Length(Pts) + 64);
      for P := 0 to High(Pts) do
      begin
        FPts[P].X := PX(Pts[P].X);
        FPts[P].Y := PY(Pts[P].Y);
      end;
      if AFill then
        C.Polygon(@FPts[0], Length(Pts))
      else
        C.Polyline(@FPts[0], Length(Pts));
    end;
  end;


  { relief picture -> screen (nearest pixel, written straight into the image lines) }
  procedure DrawRelief;
  var
    Img: TLazIntfImage;
    D: TRawImageDescription;
    SX: array of Integer;
    PX_, RW, RH, SY, Row, O, XX, YY: Integer;
    Lo, La: Double;
    Fast: Boolean;
    Line: PLongWord;
    AMask: LongWord;
  begin
    RW := Relief.Width;
    RH := Relief.Height;
    SetLength(SX, W);
    for XX := 0 to W - 1 do
    begin
      Lo := FCLon + (XX - W / 2) / FScale;
      PX_ := Trunc((Lo + 180) / 360 * RW);
      if PX_ < 0 then PX_ := 0;
      if PX_ >= RW then PX_ := RW - 1;
      SX[XX] := PX_ * 3;
    end;
    Img := FBmp.CreateIntfImage;
    try
      D := Img.DataDescription;
      Fast := (D.BitsPerPixel = 32) and (D.RedPrec = 8) and (D.GreenPrec = 8) and
        (D.BluePrec = 8) and (D.ByteOrder = riboLSBFirst);
      AMask := 0;
      if Fast and (D.AlphaPrec = 8) then AMask := LongWord($FF) shl D.AlphaShift;
      for YY := 0 to H - 1 do
      begin
        La := FCLat - (YY - H / 2) / FScale;
        SY := Trunc((90 - La) / 180 * RH);
        if SY < 0 then SY := 0;
        if SY >= RH then SY := RH - 1;
        Row := SY * RW * 3;
        if Fast then
        begin
          Line := PLongWord(Img.GetDataLineStart(YY));
          for XX := 0 to W - 1 do
          begin
            O := Row + SX[XX];
            Line[XX] := (LongWord(Relief.Data[O]) shl D.RedShift) or
              (LongWord(Relief.Data[O + 1]) shl D.GreenShift) or
              (LongWord(Relief.Data[O + 2]) shl D.BlueShift) or AMask;
          end;
        end
        else
          for XX := 0 to W - 1 do
          begin
            O := Row + SX[XX];
            Img.Colors[XX, YY] := FPColor(Relief.Data[O] * 257, Relief.Data[O + 1] * 257,
              Relief.Data[O + 2] * 257);
          end;
      end;
      FBmp.LoadFromIntfImage(Img);
    finally
      Img.Free;
    end;
  end;

  { text that stays readable on the satellite picture: dark outline first }
  procedure Txt(AX, AY: Integer; const AText: string; AColor: TColor);
  var
    Old: TColor;
  begin
    C.Brush.Style := bsClear;
    if OnPhoto then
    begin
      Old := C.Font.Color;
      C.Font.Color := RGBToColor(10, 16, 28);
      C.TextOut(AX - 1, AY, AText);
      C.TextOut(AX + 1, AY, AText);
      C.TextOut(AX, AY - 1, AText);
      C.TextOut(AX, AY + 1, AText);
      C.Font.Color := Old;
    end;
    C.Font.Color := AColor;
    C.TextOut(AX, AY, AText);
  end;

begin
  W := Width;
  H := Height;
  if (W < 10) or (H < 10) then Exit;
  if (FBmp.Width <> W) or (FBmp.Height <> H) then FBmp.SetSize(W, H);
  C := FBmp.Canvas;
  OnPhoto := False;
  { an atlas look: blue water, pastel countries, thin grey borders }
  if ThemeDark then
  begin
    Sea := RGBToColor(17, 33, 58);
    Land := RGBToColor(44, 56, 78);
    Border := RGBToColor(96, 110, 140);
    GridC := RGBToColor(78, 104, 150);
    GridC2 := RGBToColor(50, 68, 100);
    LabelC := RGBToColor(176, 188, 210);
  end
  else
  begin
    Sea := RGBToColor(166, 206, 227);
    Land := RGBToColor(244, 240, 230);
    Border := RGBToColor(150, 146, 140);
    GridC := RGBToColor(118, 146, 186);
    GridC2 := RGBToColor(150, 178, 208);
    LabelC := RGBToColor(64, 72, 90);
  end;
  Accent := Theme.Accent;
  LandW := Land;
  SetLength(FLabels, 0);

  C.Brush.Style := bsSolid;
  C.Brush.Color := Sea;
  C.FillRect(0, 0, W, H);
  C.Font.Name := UIFontName;
  if UIFontName = 'default' then C.Font.Name := 'default';

  if (Geo = nil) or not Geo.Loaded then
  begin
    C.Font.Size := Sc(11);
    C.Font.Color := LabelC;
    C.Brush.Style := bsClear;
    if GeoBusy or (Geo = nil) then
      S := MapLoadingText
    else
      S := Geo.Error;
    C.TextOut(Sc(20), Sc(20), S);
    C.Brush.Style := bsSolid;
    Exit;
  end;

  ViewL := FCLon - W / 2 / FScale;
  ViewR := FCLon + W / 2 / FScale;
  ViewT := FCLat + H / 2 / FScale;
  ViewB := FCLat - H / 2 / FScale;

  OnPhoto := FShowRelief and (Relief <> nil);
  if OnPhoto then
  begin
    { satellite picture as the background, thin light borders over it }
    DrawRelief;
    C := FBmp.Canvas;
    C.Font.Name := UIFontName;
    Border := RGBToColor(232, 232, 220);
    GridC := RGBToColor(214, 224, 244);
    GridC2 := RGBToColor(140, 160, 196);
    LabelC := clWhite;
    C.Pen.Color := Border;
    C.Pen.Width := 1;
    for I := 0 to High(Geo.Rings) do DrawRing(I, False);
  end
  else
  begin
    { land }
    C.Pen.Color := Border;
    C.Pen.Width := 1;
    for I := 0 to High(Geo.Countries) do
      with Geo.Countries[I] do
      begin
        if (MaxX < ViewL) or (MinX > ViewR) or (MaxY < ViewB) or (MinY > ViewT) then Continue;
        C.Brush.Color := CountryFill(Color);
        for K := FirstRing to FirstRing + RingCount - 1 do DrawRing(K, True);
      end;
  end;

  { locator grid: fields (20 x 10 deg), squares (2 x 1 deg) when zoomed in }
  if FShowGrid then
  begin
    if FScale >= 14 then
    begin
      C.Pen.Color := GridC2;
      Step := Floor(ViewL / 2) * 2;
      while Step <= ViewR do
      begin
        C.Line(PX(Step), 0, PX(Step), H);
        Step := Step + 2;
      end;
      Step := Floor(ViewB);
      while Step <= ViewT do
      begin
        C.Line(0, PY(Step), W, PY(Step));
        Step := Step + 1;
      end;
    end;
    C.Pen.Color := GridC;
    Step := Floor((ViewL + 180) / 20) * 20 - 180;
    while Step <= ViewR do
    begin
      C.Line(PX(Step), 0, PX(Step), H);
      Step := Step + 20;
    end;
    Step := Floor((ViewB + 90) / 10) * 10 - 90;
    while Step <= ViewT do
    begin
      C.Line(0, PY(Step), W, PY(Step));
      Step := Step + 10;
    end;

    C.Brush.Style := bsClear;
    C.Font.Color := GridC;
    if FScale < 14 then
    begin
      { field letters }
      C.Font.Size := Sc(9);
      C.Font.Style := [fsBold];
      for X := 0 to 17 do
        for Y := 0 to 17 do
        begin
          O0 := -180 + X * 20;
          A0 := -90 + Y * 10;
          if (O0 + 20 < ViewL) or (O0 > ViewR) or (A0 + 10 < ViewB) or (A0 > ViewT) then Continue;
          S := Chr(65 + X) + Chr(65 + Y);
          Txt(PX(O0) + Sc(3), PY(A0 + 10) + Sc(2), S, C.Font.Color);
        end;
    end
    else if FScale >= 34 then
    begin
      { square names }
      C.Font.Size := Sc(8);
      C.Font.Style := [];
      Step := Floor(ViewB);
      while Step <= ViewT do
      begin
        O0 := Floor(ViewL / 2) * 2;
        while O0 <= ViewR do
        begin
          S := LatLonToGrid(Step + 0.5, O0 + 1, 4);
          Txt(PX(O0) + Sc(3), PY(Step + 1) + Sc(2), S, C.Font.Color);
          O0 := O0 + 2;
        end;
        Step := Step + 1;
      end;
    end;
    C.Font.Style := [];
    C.Brush.Style := bsSolid;
  end;

  { worked squares: see-through colour (stronger = more QSOs) + outline }
  N := 0;
  for I := 0 to High(FSquares) do
    if GridBounds(FSquares[I].Grid, A0, O0, A1, O1) and
       not ((O1 < ViewL) or (O0 > ViewR) or (A1 < ViewB) or (A0 > ViewT)) then Inc(N);
  if N > 0 then
  begin
    Img := FBmp.CreateIntfImage;
    try
      for I := 0 to High(FSquares) do
      begin
        if not GridBounds(FSquares[I].Grid, A0, O0, A1, O1) then Continue;
        if (O1 < ViewL) or (O0 > ViewR) or (A1 < ViewB) or (A0 > ViewT) then Continue;
        if FSquares[I].Count >= 10 then Lv := 175
        else if FSquares[I].Count >= 3 then Lv := 135
        else Lv := 95;
        BlendRect(Img, Rect(PX(O0), PY(A1), PX(O1) + 1, PY(A0) + 1), Accent, Lv);
      end;
      FBmp.LoadFromIntfImage(Img);
    finally
      Img.Free;
    end;
    C := FBmp.Canvas;
    C.Brush.Style := bsClear;
    C.Pen.Color := Accent;
    for I := 0 to High(FSquares) do
    begin
      if not GridBounds(FSquares[I].Grid, A0, O0, A1, O1) then Continue;
      if (O1 < ViewL) or (O0 > ViewR) or (A1 < ViewB) or (A0 > ViewT) then Continue;
      C.Rectangle(PX(O0), PY(A1), PX(O1) + 1, PY(A0) + 1);
    end;
    C.Brush.Style := bsSolid;
    C.Font.Name := UIFontName;
  end;

  { home }
  if GridCenter(FHome, A0, O0) then
  begin
    X := PX(O0);
    Y := PY(A0);
    C.Pen.Color := clWhite;
    C.Pen.Width := 2;
    C.Brush.Color := Theme.Good;
    C.Ellipse(X - Sc(7), Y - Sc(7), X + Sc(7), Y + Sc(7));
    C.Pen.Width := 1;
  end;

  { cities when zoomed in (biggest first, labels must not overlap) }
  if FScale >= 30 then
  begin
    if FScale >= 200 then MinPop := 3000
    else if FScale >= 110 then MinPop := 15000
    else if FScale >= 60 then MinPop := 60000
    else MinPop := 250000;
    C.Font.Size := Sc(8);
    Cy0 := Max(0, Floor(ViewB) + 90);
    Cy1 := Min(179, Floor(ViewT) + 90);
    Cx0 := Max(0, Floor(ViewL) + 180);
    Cx1 := Min(359, Floor(ViewR) + 180);
    N := 0;
    for Y := Cy0 to Cy1 do
      for X := Cx0 to Cx1 do
        for J := Geo.CellStart[Y * 360 + X] to Geo.CellStart[Y * 360 + X + 1] - 1 do
        begin
          CI := Geo.CellItems[J];
          if Geo.Cities[CI].Pop < MinPop then Break;  { biggest first in a cell }
          X0 := PX(Geo.Cities[CI].Lon);
          Y0 := PY(Geo.Cities[CI].Lat);
          S := Geo.Cities[CI].Name;
          Sz := C.TextExtent(S);
          R := Rect(X0 - 3, Y0 - Sz.cy div 2 - 1, X0 + Sz.cx + 8, Y0 + Sz.cy div 2 + 1);
          if not FreeSpot(R) then Continue;
          C.Pen.Color := LabelC;
          C.Brush.Color := LabelC;
          C.Ellipse(X0 - 2, Y0 - 2, X0 + 3, Y0 + 3);
          C.Brush.Style := bsClear;
          C.Font.Color := LabelC;
          Txt(X0 + 6, Y0 - Sz.cy div 2, S, LabelC);
          C.Brush.Style := bsSolid;
          Inc(N);
          if N > 400 then Break;
        end;
  end;

  { country names }
  if FShowNames then
  begin
    if FScale < 2.5 then MinRank := 2
    else if FScale < 5 then MinRank := 3
    else if FScale < 9 then MinRank := 4
    else if FScale < 18 then MinRank := 6
    else MinRank := 10;
    for I := 0 to High(Geo.Countries) do
      with Geo.Countries[I] do
      begin
        if Rank > MinRank then Continue;
        if (LabX < ViewL) or (LabX > ViewR) or (LabY < ViewB) or (LabY > ViewT) then Continue;
        if MapRussian and (NameRu <> '') then S := NameRu else S := Name;
        if Worked then C.Font.Style := [fsBold] else C.Font.Style := [];
        if Rank <= 2 then C.Font.Size := Sc(10) else C.Font.Size := Sc(8);
        Sz := C.TextExtent(S);
        { only if the country is wide enough on screen }
        if (MaxX - MinX) * FScale < Sz.cx * 0.6 then Continue;
        X0 := PX(LabX) - Sz.cx div 2;
        Y0 := PY(LabY) - Sz.cy div 2;
        R := Rect(X0 - 2, Y0, X0 + Sz.cx + 2, Y0 + Sz.cy);
        if not FreeSpot(R) then Continue;
        C.Brush.Style := bsClear;
        if OnPhoto then
        begin
          if Worked then C.Font.Color := RGBToColor(255, 228, 140) else C.Font.Color := clWhite;
        end
        else if Worked then C.Font.Color := Theme.Text
        else C.Font.Color := LabelC;
        Txt(X0, Y0, S, C.Font.Color);
        C.Brush.Style := bsSolid;
      end;
    C.Font.Style := [];
  end;

  { selected and hovered square }
  C.Brush.Style := bsClear;
  if (FSelGrid <> '') and GridBounds(Copy(FSelGrid, 1, 4), A0, O0, A1, O1) then
  begin
    C.Pen.Color := Accent;
    C.Pen.Width := 3;
    C.Rectangle(PX(O0), PY(A1), PX(O1) + 1, PY(A0) + 1);
  end;
  if FHasHover and GridBounds(Copy(FHoverGrid, 1, 4), A0, O0, A1, O1) then
  begin
    if ThemeDark then C.Pen.Color := clWhite else C.Pen.Color := RGBToColor(30, 40, 60);
    C.Pen.Width := 1;
    C.Rectangle(PX(O0), PY(A1), PX(O1) + 1, PY(A0) + 1);
  end;
  C.Pen.Width := 1;
  C.Brush.Style := bsSolid;

  { attribution }
  C.Font.Size := Sc(7);
  C.Font.Color := LabelC;
  S := 'Natural Earth, GeoNames';
  if OnPhoto then S := 'NASA Blue Marble, ' + S;
  Sz := C.TextExtent(S);
  Txt(W - Sz.cx - Sc(6), H - Sz.cy - Sc(4), S, LabelC);
  { relief layer still downloading / failed }
  if FShowRelief and (Relief = nil) and (ReliefStatus <> '') then
  begin
    C.Font.Size := Sc(9);
    Txt(Sc(10), H - C.TextHeight('Wg') - Sc(6), ReliefStatus, LabelC);
  end;
  C.Brush.Style := bsSolid;
end;

procedure TMapView.Paint;
begin
  Render;
  Canvas.Draw(0, 0, FBmp);
end;

procedure TMapView.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  if Button <> mbLeft then Exit;
  FDragging := True;
  FMoved := False;
  FDragX := X;
  FDragY := Y;
  FDragLat := FCLat;
  FDragLon := FCLon;
end;

procedure TMapView.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  G: string;
  La, Lo: Double;
begin
  inherited MouseMove(Shift, X, Y);
  if FDragging then
  begin
    if (Abs(X - FDragX) > 3) or (Abs(Y - FDragY) > 3) then FMoved := True;
    if FMoved then
    begin
      FCLon := FDragLon - (X - FDragX) / FScale;
      FCLat := FDragLat + (Y - FDragY) / FScale;
      Clamp;
      Invalidate;
    end;
    Exit;
  end;
  Lo := FCLon + (X - Width / 2) / FScale;
  La := FCLat - (Y - Height / 2) / FScale;
  if (Lo < -180) or (Lo >= 180) or (La < -90) or (La >= 90) then Exit;
  G := LatLonToGrid(La, Lo, 6);
  FHoverLat := La;
  FHoverLon := Lo;
  if (G <> FHoverGrid) or not FHasHover then
  begin
    FHasHover := True;
    if Copy(G, 1, 4) <> Copy(FHoverGrid, 1, 4) then
    begin
      FHoverGrid := G;
      Invalidate;
    end
    else
      FHoverGrid := G;
    if Assigned(FOnHover) then FOnHover(Self);
  end;
end;

procedure TMapView.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseUp(Button, Shift, X, Y);
  if Button <> mbLeft then Exit;
  FDragging := False;
  if not FMoved and FHasHover then
  begin
    FSelGrid := Copy(FHoverGrid, 1, 4);
    Invalidate;
    if Assigned(FOnSelect) then FOnSelect(Self);
  end;
end;

procedure TMapView.MouseLeave;
begin
  inherited MouseLeave;
  FDragging := False;
  if FHasHover then
  begin
    FHasHover := False;
    Invalidate;
    if Assigned(FOnHover) then FOnHover(Self);
  end;
end;

function TMapView.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean;
var
  P: TPoint;
  La, Lo, F: Double;
begin
  Result := True;
  P := ScreenToClient(Mouse.CursorPos);
  { keep the point under the cursor where it is }
  Lo := FCLon + (P.X - Width / 2) / FScale;
  La := FCLat - (P.Y - Height / 2) / FScale;
  if WheelDelta > 0 then F := 1.25 else F := 0.8;
  FScale := FScale * F;
  Clamp;
  FCLon := Lo - (P.X - Width / 2) / FScale;
  FCLat := La + (P.Y - Height / 2) / FScale;
  Clamp;
  Invalidate;
end;

finalization
  FreeAndNil(Geo);

end.
