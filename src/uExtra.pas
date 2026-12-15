unit uExtra;

{ Extras that need no network: frequency presets, Maidenhead locators,
  log statistics and a small self-drawn world map. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, StrUtils, Graphics, Types, uTheme, uSettings, uApi;

const
  PresetBands = BandNames;

type
  { TStatsData - numbers about the loaded log (for one period) }
  TStatsData = class
  public
    Total, Calls, Dxccs, Grids, Days, BestDay: Integer;
    BestDate, FirstDate, LastDate: string;
    { name -> count (count stored in Objects) }
    Bands, Modes, Countries: TStringList;
    { activity timeline: label -> count, in time order }
    Act: TStringList;
    ActTitle: string;           { English key for Tr }
    Hours: array[0..23] of Integer;
    constructor Create;
    destructor Destroy; override;
    { APeriod: 0 = all time, 1 = 12 months, 2 = 30 days, 3 = 7 days, 4 = today }
    procedure Compute(const Q: TQsoArray; APeriod: Integer; ANowUtc: TDateTime);
  end;

{ default calling frequency (MHz, as text) for a band + mode, '' if unknown }
function PresetFreq(const ABand, AMode: string): string;
{ Maidenhead locator (4 or 6 chars) -> center of the square }
function GridToLatLon(const AGrid: string; out Lat, Lon: Double): Boolean;
function CountOf(L: TStringList; AIndex: Integer): Integer;
{ draws the map inside R (keeps the 360:145 proportions, centered) }
procedure DrawWorldMap(ACanvas: TCanvas; const R: TRect; const Q: TQsoArray;
  const AHome: string; out APoints: Integer);

implementation

{ ---------- presets ---------- }

{ band|CW|SSB/AM|FM|FT8|FT4|other digital }
const
  PresetTbl: array[0..15] of string = (
    '160m|1.830|1.850|1.850|1.840|1.840|1.838',
    '80m|3.530|3.700|3.700|3.573|3.575|3.580',
    '60m|5.354|5.357|5.357|5.357|5.357|5.357',
    '40m|7.030|7.150|7.150|7.074|7.0475|7.040',
    '30m|10.120|10.120|10.120|10.136|10.140|10.142',
    '20m|14.030|14.200|14.200|14.074|14.080|14.070',
    '17m|18.080|18.130|18.130|18.100|18.104|18.100',
    '15m|21.030|21.300|21.300|21.074|21.140|21.080',
    '12m|24.910|24.950|24.950|24.915|24.919|24.920',
    '10m|28.030|28.500|29.600|28.074|28.180|28.080',
    '6m|50.090|50.150|51.000|50.313|50.318|50.305',
    '2m|144.050|144.300|145.500|144.174|144.170|144.140',
    '70cm|432.050|432.200|433.500|432.174|432.176|432.100',
    '23cm|1296.050|1296.200|1297.500|1296.174|1296.176|1296.100',
    '13cm|2320.050|2320.200|2320.200|2320.174|2320.176|2320.100',
    '3cm|10368.050|10368.200|10368.200|10368.174|10368.176|10368.100');

function NthField(const S: string; N: Integer): string;
var
  I, P, Start: Integer;
begin
  Start := 1;
  for I := 1 to N do
  begin
    P := PosEx('|', S, Start);
    if P = 0 then
    begin
      Result := '';
      Exit;
    end;
    Start := P + 1;
  end;
  P := PosEx('|', S, Start);
  if P = 0 then
    Result := Copy(S, Start, MaxInt)
  else
    Result := Copy(S, Start, P - Start);
end;

function PresetFreq(const ABand, AMode: string): string;
var
  I, Col: Integer;
  M: string;
begin
  Result := '';
  M := UpperCase(AMode);
  if M = 'CW' then Col := 1
  else if (M = 'SSB') or (M = 'AM') then Col := 2
  else if M = 'FM' then Col := 3
  else if M = 'FT8' then Col := 4
  else if M = 'FT4' then Col := 5
  else Col := 6;
  for I := Low(PresetTbl) to High(PresetTbl) do
    if SameText(NthField(PresetTbl[I], 0), ABand) then
    begin
      Result := NthField(PresetTbl[I], Col);
      Exit;
    end;
end;

{ ---------- locator ---------- }

function GridToLatLon(const AGrid: string; out Lat, Lon: Double): Boolean;
var
  G: string;
begin
  Result := False;
  Lat := 0;
  Lon := 0;
  G := UpperCase(Trim(AGrid));
  if Length(G) < 4 then Exit;
  if not (G[1] in ['A'..'R']) then Exit;
  if not (G[2] in ['A'..'R']) then Exit;
  if not (G[3] in ['0'..'9']) then Exit;
  if not (G[4] in ['0'..'9']) then Exit;
  Lon := -180 + (Ord(G[1]) - 65) * 20 + (Ord(G[3]) - 48) * 2;
  Lat := -90 + (Ord(G[2]) - 65) * 10 + (Ord(G[4]) - 48);
  if (Length(G) >= 6) and (G[5] in ['A'..'X']) and (G[6] in ['A'..'X']) then
  begin
    Lon := Lon + (Ord(G[5]) - 65) / 12 + 1 / 24;
    Lat := Lat + (Ord(G[6]) - 65) / 24 + 1 / 48;
  end
  else
  begin
    Lon := Lon + 1;
    Lat := Lat + 0.5;
  end;
  Result := True;
end;

{ ---------- statistics ---------- }

function IncMonthSafe(ADate: TDateTime; AMonths: Integer): TDateTime;
begin
  Result := IncMonth(ADate, AMonths);
end;


constructor TStatsData.Create;
begin
  inherited Create;
  Bands := TStringList.Create;
  Modes := TStringList.Create;
  Countries := TStringList.Create;
  Act := TStringList.Create;
end;

destructor TStatsData.Destroy;
begin
  Bands.Free;
  Modes.Free;
  Countries.Free;
  Act.Free;
  inherited Destroy;
end;

function CountOf(L: TStringList; AIndex: Integer): Integer;
begin
  Result := PtrInt(L.Objects[AIndex]);
end;

procedure Bump(L: TStringList; const AKey: string);
var
  X: Integer;
begin
  if AKey = '' then Exit;
  X := L.IndexOf(AKey);
  if X < 0 then
    L.AddObject(AKey, TObject(PtrInt(1)))
  else
    L.Objects[X] := TObject(PtrInt(L.Objects[X]) + 1);
end;

{ biggest first (selection sort - the lists are small) }
procedure SortByCount(L: TStringList);
var
  I, J: Integer;
begin
  for I := 0 to L.Count - 2 do
    for J := I + 1 to L.Count - 1 do
      if CountOf(L, J) > CountOf(L, I) then
        L.Exchange(I, J);
end;

procedure TStatsData.Compute(const Q: TQsoArray; APeriod: Integer; ANowUtc: TDateTime);
var
  I, K, Y, Y0, NDays: Integer;
  SCalls, SDxcc, SGrid, Raw, Ordered, DayCnt, Keys: TStringList;
  FromDate, D, Key, C: string;
  T: TDateTime;
begin
  Total := 0;
  Calls := 0;
  Dxccs := 0;
  Grids := 0;
  Days := 0;
  BestDay := 0;
  BestDate := '';
  FirstDate := '';
  LastDate := '';
  Bands.Clear;
  Modes.Clear;
  Countries.Clear;
  Act.Clear;
  for I := 0 to 23 do Hours[I] := 0;

  case APeriod of
    1: FromDate := FormatDateTime('yyyymmdd', IncMonthSafe(ANowUtc, -12) + 1);
    2: FromDate := FormatDateTime('yyyymmdd', ANowUtc - 29);
    3: FromDate := FormatDateTime('yyyymmdd', ANowUtc - 6);
    4: FromDate := FormatDateTime('yyyymmdd', ANowUtc);
  else
    FromDate := '';
  end;

  SCalls := TStringList.Create;
  SDxcc := TStringList.Create;
  SGrid := TStringList.Create;
  Raw := TStringList.Create;
  Ordered := TStringList.Create;
  DayCnt := TStringList.Create;
  Keys := TStringList.Create;
  try
    SCalls.Sorted := True;
    SCalls.Duplicates := dupIgnore;
    SDxcc.Sorted := True;
    SDxcc.Duplicates := dupIgnore;
    SGrid.Sorted := True;
    SGrid.Duplicates := dupIgnore;
    DayCnt.Sorted := True;

    for I := 0 to High(Q) do
    begin
      D := Q[I].QDate;
      if (FromDate <> '') and (D < FromDate) then Continue;
      Inc(Total);
      SCalls.Add(UpperCase(Q[I].Call));
      if Q[I].Dxcc <> '' then SDxcc.Add(Q[I].Dxcc)
      else if Q[I].Country <> '' then SDxcc.Add(Q[I].Country);
      if Length(Q[I].Locator) >= 4 then SGrid.Add(UpperCase(Copy(Q[I].Locator, 1, 4)));
      if Length(D) = 8 then
      begin
        if (FirstDate = '') or (D < FirstDate) then FirstDate := D;
        if (LastDate = '') or (D > LastDate) then LastDate := D;
        Bump(DayCnt, D);
      end;
      Bump(Raw, LowerCase(Q[I].Band));
      Bump(Modes, UpperCase(Q[I].Mode));
      C := Q[I].Country;
      if (C = '') and (Q[I].Dxcc <> '') and (Q[I].Dxcc <> '0') then C := 'DXCC ' + Q[I].Dxcc;
      Bump(Countries, C);
      K := StrToIntDef(Copy(Q[I].QTime, 1, 2), -1);
      if (K >= 0) and (K <= 23) then Inc(Hours[K]);
    end;
    Calls := SCalls.Count;
    Dxccs := SDxcc.Count;
    Grids := SGrid.Count;
    Days := DayCnt.Count;
    for I := 0 to DayCnt.Count - 1 do
      if CountOf(DayCnt, I) > BestDay then
      begin
        BestDay := CountOf(DayCnt, I);
        BestDate := DayCnt[I];
      end;

    { bands in frequency order first, then anything unusual }
    Ordered.CommaText := PresetBands;
    for I := 0 to Ordered.Count - 1 do
    begin
      K := Raw.IndexOf(Ordered[I]);
      if K >= 0 then
      begin
        Bands.AddObject(Raw[K], Raw.Objects[K]);
        Raw.Objects[K] := TObject(PtrInt(-1));
      end;
    end;
    for I := 0 to Raw.Count - 1 do
      if PtrInt(Raw.Objects[I]) >= 0 then
        Bands.AddObject(Raw[I], Raw.Objects[I]);

    { timeline buckets (empty ones too, so gaps are visible) }
    case APeriod of
      0:
        begin
          Y0 := StrToIntDef(Copy(FirstDate, 1, 4), 0);
          Y := StrToIntDef(FormatDateTime('yyyy', ANowUtc), 0);
          if (Y0 > 0) and (Y - Y0 >= 2) then
          begin
            { a long log: by year }
            ActTitle := 'QSOs by year';
            if Y - Y0 > 40 then Y0 := Y - 40;
            for K := Y0 to Y do
            begin
              Keys.Add(IntToStr(K));
              Act.AddObject(IntToStr(K), TObject(PtrInt(0)));
            end;
          end
          else if Y0 > 0 then
          begin
            { a young log: by month, from the first QSO until now }
            ActTitle := 'QSOs by month';
            T := EncodeDate(Y0, StrToIntDef(Copy(FirstDate, 5, 2), 1), 1);
            while FormatDateTime('yyyymm', T) <= FormatDateTime('yyyymm', ANowUtc) do
            begin
              Keys.Add(FormatDateTime('yyyymm', T));
              Act.AddObject(FormatDateTime('mm.yy', T), TObject(PtrInt(0)));
              T := IncMonthSafe(T, 1);
            end;
          end;
        end;
      1:
        begin
          ActTitle := 'QSOs by month';
          for K := 11 downto 0 do
          begin
            T := IncMonthSafe(ANowUtc, -K);
            Keys.Add(FormatDateTime('yyyymm', T));
            Act.AddObject(FormatDateTime('mm.yy', T), TObject(PtrInt(0)));
          end;
        end;
      2, 3:
        begin
          ActTitle := 'QSOs by day';
          if APeriod = 2 then NDays := 30 else NDays := 7;
          for K := NDays - 1 downto 0 do
          begin
            T := ANowUtc - K;
            Keys.Add(FormatDateTime('yyyymmdd', T));
            if APeriod = 2 then
              Act.AddObject(FormatDateTime('dd', T), TObject(PtrInt(0)))
            else
              Act.AddObject(FormatDateTime('dd.mm', T), TObject(PtrInt(0)));
          end;
        end;
    else
      ActTitle := '';  { today: the hour chart says it all }
    end;
    if Keys.Count > 0 then
      for I := 0 to DayCnt.Count - 1 do
      begin
        D := DayCnt[I];
        if ActTitle = 'QSOs by year' then
          Key := Copy(D, 1, 4)
        else if ActTitle = 'QSOs by month' then
          Key := Copy(D, 1, 6)
        else
          Key := D;
        K := Keys.IndexOf(Key);
        if K >= 0 then
          Act.Objects[K] := TObject(PtrInt(Act.Objects[K]) + CountOf(DayCnt, I));
      end;
  finally
    SCalls.Free;
    SDxcc.Free;
    SGrid.Free;
    Raw.Free;
    Ordered.Free;
    DayCnt.Free;
    Keys.Free;
  end;
  SortByCount(Modes);
  SortByCount(Countries);
end;

{ ---------- world map ---------- }

{ coarse continent outlines, "lon lat, lon lat, ..." }
function WorldPoly(AIndex: Integer): string;
begin
  case AIndex of
    0: Result :=  { North America }
      '-168 65,-162 70,-141 70,-124 70,-108 68,-94 70,-82 69,-82 63,-93 60,-94 57,' +
      '-82 52,-79 55,-77 62,-70 60,-64 60,-61 56,-56 52,-60 47,-66 45,-70 42,' +
      '-74 40,-76 35,-81 31,-80 26,-82 26,-84 30,-90 30,-95 29,-97 26,-97 21,' +
      '-94 18,-91 19,-87 21,-88 16,-84 15,-83 10,-80 9,-78 8,-80 7,-84 9,-86 12,' +
      '-92 14,-96 16,-105 20,-110 24,-113 31,-117 32,-121 35,-124 40,-124 47,' +
      '-128 51,-133 56,-140 60,-148 60,-152 58,-160 56,-165 54,-162 59,-166 62';
    1: Result :=  { Greenland }
      '-73 78,-60 82,-30 83,-20 80,-20 72,-30 68,-43 60,-50 63,-55 68,-60 76';
    2: Result :=  { South America }
      '-80 8,-77 9,-72 12,-62 10,-52 5,-50 0,-44 -2,-35 -5,-35 -9,-39 -15,-41 -22,' +
      '-48 -26,-53 -34,-58 -38,-62 -39,-65 -42,-66 -47,-69 -51,-68 -54,-72 -53,' +
      '-75 -47,-73 -40,-71 -30,-70 -18,-76 -14,-81 -6,-80 -2,-78 2,-77 8';
    3: Result :=  { Europe + Asia }
      '-9 43,-2 43.5,-4 48,2 51,8 54,9 57,10 58,5 59,5 62,14 67,20 70,30 71,40 67,' +
      '44 68,60 69,70 73,80 73,100 77,112 74,130 72,142 72,160 70,170 70,180 69,' +
      '180 65,170 60,163 60,162 56,156 51,155 57,142 59,135 54,141 52,140 48,' +
      '135 43,130 42,129 35,126 35,126 38,125 40,121 40,122 37,119 37,122 31,' +
      '121 28,117 23,110 21,108 16,109 13,107 10,105 9,103 10,100 13,100 8,103 2,' +
      '101 3,98 8,98 16,94 17,92 21,88 22,80 15,78 8,73 16,72 21,67 24,62 25,' +
      '57 26,56 27,52 28,48 30,50 26,56 25,59 22,52 17,44 12,43 16,35 28,34 31,' +
      '36 35,30 37,27 37,26 40,23 40,23 37,20 40,19 42,13 45,16 41,18 40,15 38,' +
      '10 44,6 43,3 43,0 39,-2 37,-6 36,-9 37';
    4: Result :=  { Africa }
      '-17 21,-16 28,-10 30,-6 36,10 37,11 33,20 31,25 32,32 31,34 28,37 22,43 12,' +
      '51 12,51 10,42 -2,40 -10,40 -16,35 -22,32 -29,27 -34,20 -35,18 -32,14 -23,' +
      '12 -17,13 -9,9 -1,9 4,5 6,-4 5,-8 4,-13 8,-17 14';
    5: Result :=  { Australia }
      '114 -22,122 -18,130 -12,137 -12,136 -15,141 -17,142 -11,146 -19,153 -26,' +
      '151 -34,147 -38,141 -38,136 -35,131 -31,124 -33,115 -34,114 -26';
    6: Result := '-5 50,1 51,2 53,-2 56,-2 58,-5 58.5,-6 56,-3 54,-5 52';       { UK }
    7: Result := '-10 52,-6 52,-6 55,-8 55,-10 54';                              { Ireland }
    8: Result := '130 31,132 34,136 34,140 35,142 40,142 44,145 44,141 45,140 41,137 37,132 35,130 33'; { Japan }
    9: Result := '44 -25,47 -25,50 -15,49 -12,44 -17';                           { Madagascar }
    10: Result := '173 -35,178 -38,175 -41,173 -39';                             { NZ north }
    11: Result := '172 -41,174 -41,171 -45,167 -46';                             { NZ south }
    12: Result := '-24 65,-14 66,-14 64,-22 63';                                 { Iceland }
  else
    Result := '';
  end;
end;

procedure DrawWorldMap(ACanvas: TCanvas; const R: TRect; const Q: TQsoArray;
  const AHome: string; out APoints: Integer);
const
  LatTop = 85;
  LatSpan = 145;
var
  W, H, OX, OY, I, P, P2, Sp, N: Integer;
  Lat, Lon, HLat, HLon: Double;
  FS: TFormatSettings;
  S, Item: string;
  Poly: array of TPoint;
  Seen: TStringList;
  G: string;

  function MX(ALon: Double): Integer;
  begin
    Result := OX + Round((ALon + 180) / 360 * W);
  end;

  function MY(ALat: Double): Integer;
  begin
    Result := OY + Round((LatTop - ALat) / LatSpan * H);
  end;

begin
  APoints := 0;
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';

  W := R.Right - R.Left;
  H := Round(W * LatSpan / 360);
  if H > R.Bottom - R.Top then
  begin
    H := R.Bottom - R.Top;
    W := Round(H * 360 / LatSpan);
  end;
  if (W < 40) or (H < 20) then Exit;
  OX := R.Left + ((R.Right - R.Left) - W) div 2;
  OY := R.Top + ((R.Bottom - R.Top) - H) div 2;

  { sea }
  ACanvas.Brush.Style := bsSolid;
  ACanvas.Brush.Color := Theme.Field;
  ACanvas.Pen.Color := Theme.Border;
  ACanvas.Pen.Style := psSolid;
  ACanvas.Rectangle(OX, OY, OX + W + 1, OY + H + 1);

  { graticule every 30 degrees }
  ACanvas.Pen.Style := psDot;
  ACanvas.Pen.Color := Theme.Border;
  ACanvas.Brush.Style := bsClear;
  I := -150;
  while I <= 150 do
  begin
    ACanvas.Line(MX(I), OY, MX(I), OY + H);
    Inc(I, 30);
  end;
  I := -60;
  while I <= 60 do
  begin
    ACanvas.Line(OX, MY(I), OX + W, MY(I));
    Inc(I, 30);
  end;
  ACanvas.Pen.Style := psSolid;
  ACanvas.Brush.Style := bsSolid;

  { land }
  ACanvas.Brush.Color := Theme.Hover;
  ACanvas.Pen.Color := Theme.Border;
  for I := 0 to 12 do
  begin
    S := WorldPoly(I);
    SetLength(Poly, 0);
    N := 0;
    P := 1;
    while P <= Length(S) do
    begin
      P2 := PosEx(',', S, P);
      if P2 = 0 then P2 := Length(S) + 1;
      Item := Trim(Copy(S, P, P2 - P));
      P := P2 + 1;
      Sp := Pos(' ', Item);
      if Sp > 0 then
      begin
        Lon := StrToFloatDef(Copy(Item, 1, Sp - 1), 0, FS);
        Lat := StrToFloatDef(Copy(Item, Sp + 1, 20), 0, FS);
        SetLength(Poly, N + 1);
        Poly[N] := Point(MX(Lon), MY(Lat));
        Inc(N);
      end;
    end;
    if N > 2 then ACanvas.Polygon(Poly);
  end;

  { one dot per 4-character locator square }
  Seen := TStringList.Create;
  try
    Seen.Sorted := True;
    Seen.Duplicates := dupIgnore;
    ACanvas.Brush.Color := Theme.Accent;
    ACanvas.Pen.Color := Theme.Card;
    for I := 0 to High(Q) do
    begin
      G := UpperCase(Copy(Q[I].Locator, 1, 4));
      if (Length(G) = 4) and (Seen.IndexOf(G) < 0) and
         GridToLatLon(G, Lat, Lon) then
      begin
        Seen.Add(G);
        ACanvas.Ellipse(MX(Lon) - 3, MY(Lat) - 3, MX(Lon) + 4, MY(Lat) + 4);
      end;
    end;
    APoints := Seen.Count;
  finally
    Seen.Free;
  end;

  { home station }
  if GridToLatLon(AHome, HLat, HLon) then
  begin
    ACanvas.Brush.Color := Theme.Good;
    ACanvas.Pen.Color := Theme.Card;
    ACanvas.Ellipse(MX(HLon) - 5, MY(HLat) - 5, MX(HLon) + 6, MY(HLat) + 6);
  end;
end;

end.
