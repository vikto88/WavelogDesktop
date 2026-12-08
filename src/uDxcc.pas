unit uDxcc;

{ Callsign -> DXCC entity without a server, from the Club Log country file
  (cty.xml, the same data Wavelog uses; mirrored by the Wavelog project on
  GitHub). Downloaded once, refreshed when older than 30 days, converted to a
  small text file (cty.txt) and loaded in a background thread. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, StrUtils, fphttpclient, opensslsockets, zstream;

type
  TCtyRule = record
    Key: string;        { prefix or full call }
    Adif: Integer;
    DFrom, DTo: string; { yyyymmdd, '' = open }
  end;

  TCtyData = class
  public
    Names: array of string;      { index = ADIF number }
    Deleted: array of Boolean;
    Prefixes, Exceptions: array of TCtyRule;
    PrefIdx, ExcIdx: TStringList; { sorted keys -> rule index }
    Error: string;
    constructor Create;
    destructor Destroy; override;
    procedure LoadFrom(const AFile: string);
    { ADate = yyyymmdd ('' = today). False = unknown / maritime mobile }
    function Lookup(const ACall, ADate: string; out AAdif: Integer; out AName: string): Boolean;
  end;

var
  Cty: TCtyData;          { nil until loaded }
  CtyBusy: Boolean;

procedure CtyStartLoading(const ADir: string; AOnDone: TNotifyEvent);

implementation

const
  CtyUrl = 'https://github.com/wavelog/dxcc_data/raw/refs/heads/master/cty.xml.gz';

{ ---------- data ---------- }

constructor TCtyData.Create;
begin
  inherited Create;
  PrefIdx := TStringList.Create;
  PrefIdx.Sorted := True;
  PrefIdx.Duplicates := dupAccept;
  PrefIdx.CaseSensitive := True;
  ExcIdx := TStringList.Create;
  ExcIdx.Sorted := True;
  ExcIdx.Duplicates := dupAccept;
  ExcIdx.CaseSensitive := True;
end;

destructor TCtyData.Destroy;
begin
  PrefIdx.Free;
  ExcIdx.Free;
  inherited Destroy;
end;

procedure TCtyData.LoadFrom(const AFile: string);
var
  L: TStringList;
  I, P, A, NP, NE: Integer;
  S, Kind: string;

  function Fld: string;
  var
    Q: Integer;
  begin
    Q := PosEx(#9, S, P);
    if Q = 0 then Q := Length(S) + 1;
    Result := Copy(S, P, Q - P);
    P := Q + 1;
  end;

begin
  SetLength(Names, 1000);
  SetLength(Deleted, 1000);
  L := TStringList.Create;
  try
    L.LoadFromFile(AFile);
    SetLength(Prefixes, L.Count);
    SetLength(Exceptions, L.Count);
    NP := 0;
    NE := 0;
    PrefIdx.BeginUpdate;
    ExcIdx.BeginUpdate;
    try
      for I := 0 to L.Count - 1 do
      begin
        S := L[I];
        if (S = '') or (S[1] = ';') then Continue;
        P := 1;
        Kind := Fld;
        if Kind = 'E' then
        begin
          A := StrToIntDef(Fld, 0);
          if (A > 0) and (A < Length(Names)) then
          begin
            Names[A] := Fld;
            Deleted[A] := (Fld = '1');
          end;
        end
        else if (Kind = 'P') or (Kind = 'X') then
        begin
          if Kind = 'P' then
          begin
            Prefixes[NP].Key := Fld;
            Prefixes[NP].Adif := StrToIntDef(Fld, 0);
            Prefixes[NP].DFrom := Fld;
            Prefixes[NP].DTo := Fld;
            PrefIdx.AddObject(Prefixes[NP].Key, TObject(PtrInt(NP)));
            Inc(NP);
          end
          else
          begin
            Exceptions[NE].Key := Fld;
            Exceptions[NE].Adif := StrToIntDef(Fld, 0);
            Exceptions[NE].DFrom := Fld;
            Exceptions[NE].DTo := Fld;
            ExcIdx.AddObject(Exceptions[NE].Key, TObject(PtrInt(NE)));
            Inc(NE);
          end;
        end;
      end;
    finally
      PrefIdx.EndUpdate;
      ExcIdx.EndUpdate;
    end;
    SetLength(Prefixes, NP);
    SetLength(Exceptions, NE);
  finally
    L.Free;
  end;
end;

function Valid(const R: TCtyRule; const ADate: string): Boolean;
begin
  Result := ((R.DFrom = '') or (R.DFrom <= ADate)) and ((R.DTo = '') or (R.DTo >= ADate));
end;

{ rule for exactly AKey, valid at ADate; -1 if none }
function FindRule(AIdx: TStringList; const ARules: array of TCtyRule; const AKey, ADate: string): Integer;
var
  X, K: Integer;
begin
  Result := -1;
  if not AIdx.Find(AKey, X) then Exit;
  { Find gives one of the equal keys: go back to the first }
  while (X > 0) and (AIdx[X - 1] = AKey) do Dec(X);
  while (X < AIdx.Count) and (AIdx[X] = AKey) do
  begin
    K := PtrInt(AIdx.Objects[X]);
    if Valid(ARules[K], ADate) then
    begin
      Result := ARules[K].Adif;
      Exit;
    end;
    Inc(X);
  end;
end;

function TCtyData.Lookup(const ACall, ADate: string; out AAdif: Integer; out AName: string): Boolean;
var
  C, D, Base, A, B: string;
  Parts: TStringList;
  I, R: Integer;

  function IsSuffix(const S: string): Boolean;
  begin
    Result := (S = 'P') or (S = 'M') or (S = 'A') or (S = 'QRP') or (S = 'LH') or
      (S = 'B') or (S = 'J') or (S = 'R') or ((Length(S) = 1) and (S[1] in ['0'..'9']));
  end;

  function ByPrefix(const S: string): Integer;
  var
    L: Integer;
  begin
    Result := -1;
    for L := Length(S) downto 1 do
    begin
      Result := FindRule(PrefIdx, Prefixes, Copy(S, 1, L), D);
      if Result >= 0 then Exit;
    end;
  end;

begin
  Result := False;
  AAdif := 0;
  AName := '';
  C := UpperCase(Trim(ACall));
  if C = '' then Exit;
  D := ADate;
  if D = '' then D := FormatDateTime('yyyymmdd', Now);

  R := FindRule(ExcIdx, Exceptions, C, D);
  if R < 0 then
  begin
    Parts := TStringList.Create;
    try
      Parts.Delimiter := '/';
      Parts.StrictDelimiter := True;
      Parts.DelimitedText := C;
      { maritime / aeronautical mobile: no DXCC entity }
      for I := Parts.Count - 1 downto 0 do
      begin
        if (Parts[I] = 'MM') or (Parts[I] = 'AM') then Exit;
        if (Parts[I] = '') or ((I > 0) and IsSuffix(Parts[I])) then Parts.Delete(I);
      end;
      if Parts.Count = 0 then Exit;
      if Parts.Count = 1 then
        Base := Parts[0]
      else
      begin
        { UA/UK8APK or UK8APK/UA9: the short part is the prefix that counts }
        A := Parts[0];
        B := Parts[1];
        if Length(B) < Length(A) then Base := B else Base := A;
      end;
    finally
      Parts.Free;
    end;
    R := FindRule(ExcIdx, Exceptions, Base, D);
    if R < 0 then R := ByPrefix(Base);
  end;
  if (R <= 0) or (R >= Length(Names)) then Exit;
  AAdif := R;
  AName := Names[R];
  Result := AName <> '';
end;

{ ---------- download + conversion ---------- }

type
  TCtyLoader = class(TThread)
  private
    FDir: string;
    FOnDone: TNotifyEvent;
    FData: TCtyData;
    procedure Done;
    procedure Convert(const AGz, AOut: string);
  protected
    procedure Execute; override;
  end;

function Tag(const S, AName: string; AFrom, ATo: Integer): string;
var
  P, Q: Integer;
begin
  Result := '';
  P := PosEx('<' + AName + '>', S, AFrom);
  if (P = 0) or (P > ATo) then Exit;
  Inc(P, Length(AName) + 2);
  Q := PosEx('</' + AName + '>', S, P);
  if (Q = 0) or (Q > ATo) then Exit;
  Result := Copy(S, P, Q - P);
end;

function XmlText(const S: string): string;
begin
  Result := StringReplace(S, '&amp;', '&', [rfReplaceAll]);
  Result := StringReplace(Result, '&apos;', '''', [rfReplaceAll]);
  Result := StringReplace(Result, '&quot;', '"', [rfReplaceAll]);
  Result := StringReplace(Result, '&lt;', '<', [rfReplaceAll]);
  Result := StringReplace(Result, '&gt;', '>', [rfReplaceAll]);
end;

{ 2005-03-31T23:59:59+00:00 -> 20050331 }
function XmlDate(const S: string): string;
begin
  if Length(S) >= 10 then
    Result := Copy(S, 1, 4) + Copy(S, 6, 2) + Copy(S, 9, 2)
  else
    Result := '';
end;

procedure TCtyLoader.Convert(const AGz, AOut: string);
var
  Z: TGZFileStream;
  M: TStringStream;
  Buf: array[0..65535] of Byte;
  N, P, Q: Integer;
  S: string;
  Out_: TStringList;

  procedure Section(const AOpen, AClose, AKind: string);
  var
    E: Integer;
  begin
    P := Pos(AOpen, S);
    while P > 0 do
    begin
      E := PosEx(AClose, S, P);
      if E = 0 then Break;
      if AKind = 'E' then
        Out_.Add('E'#9 + Tag(S, 'adif', P, E) + #9 + XmlText(Tag(S, 'name', P, E)) + #9 +
          IfThen(Tag(S, 'deleted', P, E) = 'true', '1', '0'))
      else
        Out_.Add(AKind + #9 + XmlText(Tag(S, 'call', P, E)) + #9 + Tag(S, 'adif', P, E) + #9 +
          XmlDate(Tag(S, 'start', P, E)) + #9 + XmlDate(Tag(S, 'end', P, E)));
      P := PosEx(AOpen, S, E);
    end;
  end;

begin
  M := TStringStream.Create('');
  try
    Z := TGZFileStream.Create(AGz, gzOpenRead);
    try
      repeat
        N := Z.Read(Buf, SizeOf(Buf));
        if N > 0 then M.WriteBuffer(Buf, N);
      until N <= 0;
    finally
      Z.Free;
    end;
    S := M.DataString;
  finally
    M.Free;
  end;
  Q := Pos('<entities>', S);
  if Q = 0 then raise Exception.Create('cty.xml: unexpected file');
  Out_ := TStringList.Create;
  try
    Out_.Add('; Club Log country file (via the Wavelog dxcc_data mirror)');
    Section('<entity>', '</entity>', 'E');
    Section('<exception ', '</exception>', 'X');
    Section('<prefix ', '</prefix>', 'P');
    if Out_.Count < 1000 then raise Exception.Create('cty.xml: file looks incomplete');
    Out_.SaveToFile(AOut);
  finally
    Out_.Free;
  end;
end;

procedure TCtyLoader.Execute;
var
  Txt, Gz: string;
  H: TFPHTTPClient;
  Need: Boolean;
begin
  FData := TCtyData.Create;
  Txt := FDir + 'cty.txt';
  try
    ForceDirectories(FDir);
    { refresh about once a month (new DXpeditions, new prefixes) }
    Need := not FileExists(Txt) or (Now - FileDateToDateTime(FileAge(Txt)) > 30);
    if Need then
    begin
      Gz := FDir + 'cty.xml.gz';
      try
        H := TFPHTTPClient.Create(nil);
        try
          H.AllowRedirect := True;
          H.IOTimeout := 30000;
          H.AddHeader('User-Agent', 'WavelogDesktop (dxcc data)');
          H.Get(CtyUrl, Gz);
        finally
          H.Free;
        end;
        Convert(Gz, Txt);
      except
        { no internet: an older file is still good enough }
        on E: Exception do
          if not FileExists(Txt) then raise;
      end;
      if FileExists(Gz) then DeleteFile(Gz);
    end;
    FData.LoadFrom(Txt);
  except
    on E: Exception do FData.Error := E.Message;
  end;
  Synchronize(@Done);
end;

procedure TCtyLoader.Done;
begin
  CtyBusy := False;
  if FData.Error = '' then
  begin
    FreeAndNil(Cty);
    Cty := FData;
  end
  else if Cty = nil then
    Cty := FData
  else
    FData.Free;
  if Assigned(FOnDone) then FOnDone(nil);
end;

procedure CtyStartLoading(const ADir: string; AOnDone: TNotifyEvent);
var
  T: TCtyLoader;
begin
  if CtyBusy then Exit;
  CtyBusy := True;
  T := TCtyLoader.Create(True);
  T.FDir := IncludeTrailingPathDelimiter(ADir);
  T.FOnDone := AOnDone;
  T.FreeOnTerminate := True;
  T.Start;
end;

finalization
  FreeAndNil(Cty);

end.
