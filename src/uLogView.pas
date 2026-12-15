unit uLogView;

{ The "Log" tab shows a view of the log: the rows that pass the filter, in the
  chosen order. The view is a list of indexes into the log array (newest first),
  so the log itself is never copied or reordered. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, DateUtils, LazUTF8, uApi, uSettings;

type
  TIdxArray = array of Integer;

  TLogFilter = record
    Text: string;          { part of the callsign, name, QTH, locator, comment or country }
    Band, Mode: string;    { '' = all }
    Period: Integer;       { 0 = all time, 1 = today, 2 = 7 days, 3 = 30 days, 4 = this year }
    Unconfirmed: Boolean;  { only QSOs without a QSL / LoTW / eQSL confirmation }
  end;

  { columns of the log table (the same order as on the screen) }
  TLogCol = (lcDate, lcTime, lcCall, lcBand, lcMode, lcRst, lcQsl, lcName, lcCountry);

procedure ClearFilter(out F: TLogFilter);
function FilterActive(const F: TLogFilter): Boolean;
{ the rows of AQ that pass AF, sorted by ACol (ties keep the newest-first order) }
function BuildView(const AQ: TQsoArray; const AF: TLogFilter; ACol: TLogCol;
  ADesc: Boolean): TIdxArray;
{ position of a log index in the view, -1 = filtered out }
function ViewPos(const AView: TIdxArray; AIndex: Integer): Integer;
{ bands and modes that occur in the log: bands in frequency order }
procedure LogBandsModes(const AQ: TQsoArray; ABands, AModes: TStrings);
{ the WPX prefix of a callsign: UK8APK -> UK8, 3DA0ABC -> 3DA0, UK8APK/3 -> UK3,
  F/UK8APK -> F0 }
function WpxPrefix(const ACall: string): string;
{ AA00 .. RR99 }
function IsGrid4(const S: string): Boolean;

implementation

procedure ClearFilter(out F: TLogFilter);
begin
  F.Text := '';
  F.Band := '';
  F.Mode := '';
  F.Period := 0;
  F.Unconfirmed := False;
end;

function FilterActive(const F: TLogFilter): Boolean;
begin
  Result := (F.Text <> '') or (F.Band <> '') or (F.Mode <> '') or (F.Period <> 0) or
    F.Unconfirmed;
end;

function BandRank(const ABand: string): Integer;
var
  X: Integer;
begin
  X := BandIndex(ABand);
  if X < 0 then Result := 1000 else Result := X;
end;

{ <0: A before B in ascending order }
function CompareRows(const A, B: TQso; ACol: TLogCol): Integer;
begin
  case ACol of
    lcDate, lcTime:
      begin
        Result := CompareStr(A.QDate, B.QDate);
        if Result = 0 then Result := CompareStr(A.QTime, B.QTime);
      end;
    lcCall: Result := CompareStr(A.Call, B.Call);
    lcBand: Result := BandRank(A.Band) - BandRank(B.Band);
    lcMode: Result := CompareText(A.Mode, B.Mode);
    lcRst: Result := CompareText(A.RstS + '/' + A.RstR, B.RstS + '/' + B.RstR);
    lcQsl:
      begin
        { more confirmations = "more"; then LoTW, eQSL, paper alike }
        Result := Length(A.Qsl) - Length(B.Qsl);
        if Result = 0 then Result := CompareStr(A.Qsl, B.Qsl);
      end;
    lcName: Result := UTF8CompareText(A.Name, B.Name);
    lcCountry: Result := UTF8CompareText(A.Country, B.Country);
  else
    Result := 0;
  end;
end;

function FromDate(APeriod: Integer): string;
var
  U: TDateTime;
begin
  Result := '';
  U := LocalTimeToUniversal(Now);
  case APeriod of
    1: Result := FormatDateTime('yyyymmdd', U);
    2: Result := FormatDateTime('yyyymmdd', U - 6);
    3: Result := FormatDateTime('yyyymmdd', U - 29);
    4: Result := FormatDateTime('yyyy', U) + '0101';
  end;
end;

function Passes(const Q: TQso; const AF: TLogFilter; const AFrom: string): Boolean;
var
  T: string;
begin
  Result := False;
  if (AF.Band <> '') and not SameText(Q.Band, AF.Band) then Exit;
  if (AF.Mode <> '') and not SameText(Q.Mode, AF.Mode) then Exit;
  if (AFrom <> '') and (Q.QDate < AFrom) then Exit;
  if AF.Unconfirmed and Q.Confirmed then Exit;
  if AF.Text <> '' then
  begin
    T := AF.Text;
    if (Pos(T, Q.Call) = 0) and (Pos(T, UpperCase(Q.Locator)) = 0) and
       (Pos(T, UTF8UpperCase(Q.Name)) = 0) and (Pos(T, UTF8UpperCase(Q.Qth)) = 0) and
       (Pos(T, UTF8UpperCase(Q.Comment)) = 0) and (Pos(T, UTF8UpperCase(Q.Country)) = 0) then
      Exit;
  end;
  Result := True;
end;

function BuildView(const AQ: TQsoArray; const AF: TLogFilter; ACol: TLogCol;
  ADesc: Boolean): TIdxArray;
var
  N, I, W, Lo, Mid, Hi, A, B, K: Integer;
  Tmp: TIdxArray;
  F: TLogFilter;
  From: string;
  C: Integer;
begin
  F := AF;
  F.Text := UTF8UpperCase(Trim(F.Text));
  From := FromDate(F.Period);
  SetLength(Result, Length(AQ));
  N := 0;
  for I := 0 to High(AQ) do
    if Passes(AQ[I], F, From) then
    begin
      Result[N] := I;
      Inc(N);
    end;
  SetLength(Result, N);
  { the log is newest first already: nothing to sort for "date, descending" }
  if ((ACol = lcDate) or (ACol = lcTime)) and ADesc then Exit;
  if N < 2 then Exit;
  { bottom-up merge sort: stable, so equal rows stay newest first }
  SetLength(Tmp, N);
  W := 1;
  while W < N do
  begin
    Lo := 0;
    while Lo < N do
    begin
      Mid := Lo + W;
      if Mid > N then Mid := N;
      Hi := Lo + 2 * W;
      if Hi > N then Hi := N;
      A := Lo;
      B := Mid;
      K := Lo;
      while (A < Mid) and (B < Hi) do
      begin
        C := CompareRows(AQ[Result[A]], AQ[Result[B]], ACol);
        if ADesc then C := -C;
        if C <= 0 then
        begin
          Tmp[K] := Result[A];
          Inc(A);
        end
        else
        begin
          Tmp[K] := Result[B];
          Inc(B);
        end;
        Inc(K);
      end;
      while A < Mid do
      begin
        Tmp[K] := Result[A];
        Inc(A);
        Inc(K);
      end;
      while B < Hi do
      begin
        Tmp[K] := Result[B];
        Inc(B);
        Inc(K);
      end;
      Inc(Lo, 2 * W);
    end;
    for I := 0 to N - 1 do Result[I] := Tmp[I];
    W := W * 2;
  end;
end;

function ViewPos(const AView: TIdxArray; AIndex: Integer): Integer;
var
  I: Integer;
begin
  Result := -1;
  for I := 0 to High(AView) do
    if AView[I] = AIndex then
    begin
      Result := I;
      Exit;
    end;
end;

function IsGrid4(const S: string): Boolean;
begin
  Result := (Length(S) = 4) and (UpCase(S[1]) in ['A'..'R']) and (UpCase(S[2]) in ['A'..'R']) and
    (S[3] in ['0'..'9']) and (S[4] in ['0'..'9']);
end;

function WpxPrefix(const ACall: string): string;
var
  C, Base, Area, P: string;
  Parts: TStringList;
  I, LastD: Integer;
begin
  Result := '';
  C := UpperCase(Trim(ACall));
  if C = '' then Exit;
  Area := '';
  Parts := TStringList.Create;
  try
    Parts.Delimiter := '/';
    Parts.StrictDelimiter := True;
    Parts.DelimitedText := C;
    for I := Parts.Count - 1 downto 0 do
    begin
      P := Parts[I];
      if (P = '') or ((I > 0) and ((P = 'P') or (P = 'M') or (P = 'MM') or (P = 'AM') or
        (P = 'QRP') or (P = 'A') or (P = 'B') or (P = 'LH') or (P = 'J') or (P = 'R'))) then
        Parts.Delete(I)
      else if (I > 0) and (Length(P) = 1) and (P[1] in ['0'..'9']) then
      begin
        Area := P;  { UK8APK/3: the call area }
        Parts.Delete(I);
      end;
    end;
    if Parts.Count = 0 then Exit;
    if Parts.Count >= 2 then
    begin
      { F/UK8APK or UK8APK/UA9: the shorter part is the prefix }
      if Length(Parts[1]) < Length(Parts[0]) then P := Parts[1] else P := Parts[0];
      LastD := 0;
      for I := 1 to Length(P) do
        if P[I] in ['0'..'9'] then LastD := I;
      if LastD = 0 then Result := P + '0' else Result := P;
      Exit;
    end;
    Base := Parts[0];
  finally
    Parts.Free;
  end;
  LastD := 0;
  for I := 1 to Length(Base) do
    if Base[I] in ['0'..'9'] then LastD := I;
  if LastD = 0 then
    Result := Copy(Base, 1, 2) + '0'
  else
    Result := Copy(Base, 1, LastD);
  if Area <> '' then
  begin
    { the digits of the prefix are replaced by the area: UK8 -> UK3 }
    while (Length(Result) > 1) and (Result[Length(Result)] in ['0'..'9']) do
      Delete(Result, Length(Result), 1);
    Result := Result + Area;
  end;
end;

procedure LogBandsModes(const AQ: TQsoArray; ABands, AModes: TStrings);
var
  B, M: TStringList;
  I, K: Integer;
  Done: Boolean;
  S: string;
begin
  B := TStringList.Create;
  M := TStringList.Create;
  try
    B.Sorted := True;
    B.Duplicates := dupIgnore;
    M.Sorted := True;
    M.Duplicates := dupIgnore;
    for I := 0 to High(AQ) do
    begin
      if AQ[I].Band <> '' then B.Add(LowerCase(AQ[I].Band));
      if AQ[I].Mode <> '' then M.Add(UpperCase(AQ[I].Mode));
    end;
    { bands: frequency order (simple insertion by rank) }
    ABands.Clear;
    for I := 0 to B.Count - 1 do
    begin
      S := B[I];
      Done := False;
      for K := 0 to ABands.Count - 1 do
        if BandRank(S) < BandRank(ABands[K]) then
        begin
          ABands.Insert(K, S);
          Done := True;
          Break;
        end;
      if not Done then ABands.Add(S);
    end;
    AModes.Assign(M);
  finally
    B.Free;
    M.Free;
  end;
end;

end.
