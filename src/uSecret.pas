unit uSecret;

{ The API key is not kept in settings.ini as plain text.
  Windows (XP ... 11), installed: DPAPI - CryptProtectData of crypt32.dll,
  tied to the Windows user (another user or another PC cannot read it).
  Portable (settings.ini next to the exe, e.g. on a flash drive) and Linux:
  the key is hidden (HideText), so it is not readable at a glance and does not
  leak when settings.ini is sent to somebody; it is NOT encryption - the program
  has to read it on any PC without a password. On Linux settings.ini is also
  made readable for its owner only (chmod 600). }

{$mode objfpc}{$H+}

interface

{ '' when it cannot be protected (Linux): then the key is written as it is }
function ProtectText(const S: string): string;
function UnprotectText(const S: string; out AOk: Boolean): string;
{ hidden, not encrypted: works on any PC (portable mode, Linux) }
function HideText(const S: string): string;
function UnhideText(const S: string; out AOk: Boolean): string;
{ Linux: rw for the owner only; Windows: nothing to do }
procedure PrivateFile(const AFile: string);

implementation

uses
  SysUtils, base64 {$IFDEF WINDOWS}, Windows{$ELSE}, BaseUnix{$ENDIF};

{$IFDEF WINDOWS}
type
  TDataBlob = record
    cbData: DWORD;
    pbData: PByte;
  end;
  PDataBlob = ^TDataBlob;

const
  CRYPTPROTECT_UI_FORBIDDEN = 1;

function CryptProtectData(pDataIn: PDataBlob; szDataDescr: PWideChar;
  pOptionalEntropy: PDataBlob; pvReserved: Pointer; pPromptStruct: Pointer;
  dwFlags: DWORD; pDataOut: PDataBlob): BOOL; stdcall; external 'crypt32.dll';
function CryptUnprotectData(pDataIn: PDataBlob; ppszDataDescr: Pointer;
  pOptionalEntropy: PDataBlob; pvReserved: Pointer; pPromptStruct: Pointer;
  dwFlags: DWORD; pDataOut: PDataBlob): BOOL; stdcall; external 'crypt32.dll';

function BlobToStr(const B: TDataBlob): string;
begin
  SetLength(Result, B.cbData);
  if B.cbData > 0 then Move(B.pbData^, Result[1], B.cbData);
end;
{$ENDIF}

function ProtectText(const S: string): string;
{$IFDEF WINDOWS}
var
  InB, OutB: TDataBlob;
{$ENDIF}
begin
  Result := '';
  {$IFDEF WINDOWS}
  if S = '' then Exit;
  InB.cbData := Length(S);
  InB.pbData := PByte(PChar(S));
  FillChar(OutB, SizeOf(OutB), 0);
  if not CryptProtectData(@InB, nil, nil, nil, nil, CRYPTPROTECT_UI_FORBIDDEN, @OutB) then Exit;
  try
    Result := EncodeStringBase64(BlobToStr(OutB));
  finally
    LocalFree(HLOCAL(PtrUInt(OutB.pbData)));
  end;
  {$ENDIF}
end;

function UnprotectText(const S: string; out AOk: Boolean): string;
{$IFDEF WINDOWS}
var
  InB, OutB: TDataBlob;
  Raw: string;
{$ENDIF}
begin
  Result := '';
  AOk := False;
  {$IFDEF WINDOWS}
  if S = '' then Exit;
  try
    Raw := DecodeStringBase64(S);
  except
    Exit;
  end;
  if Raw = '' then Exit;
  InB.cbData := Length(Raw);
  InB.pbData := PByte(PChar(Raw));
  FillChar(OutB, SizeOf(OutB), 0);
  if not CryptUnprotectData(@InB, nil, nil, nil, nil, CRYPTPROTECT_UI_FORBIDDEN, @OutB) then Exit;
  try
    Result := BlobToStr(OutB);
    AOk := True;
  finally
    LocalFree(HLOCAL(PtrUInt(OutB.pbData)));
  end;
  {$ENDIF}
end;

const
  HideMagic = 'WavelogDesktop/hidden-key';

{ XOR with a fixed key stream: the same call hides and shows }
function HideMix(const S: string): string;
var
  I, K: Integer;
begin
  Result := S;
  K := 167;
  for I := 1 to Length(Result) do
  begin
    K := (K * 31 + Ord(HideMagic[(I - 1) mod Length(HideMagic) + 1]) + I) and $FF;
    Result[I] := Chr(Ord(Result[I]) xor K);
  end;
end;

function HideSum(const S: string): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 1 to Length(S) do
    Result := (Result + Ord(S[I]) * (I mod 7 + 1)) and $FF;
end;

function HideText(const S: string): string;
begin
  Result := '';
  if S = '' then Exit;
  Result := EncodeStringBase64(HideMix(Chr(HideSum(S)) + S));
end;

function UnhideText(const S: string; out AOk: Boolean): string;
var
  Raw: string;
  I: Integer;
begin
  Result := '';
  AOk := False;
  if S = '' then Exit;
  try
    Raw := DecodeStringBase64(S);
  except
    Exit;
  end;
  if Length(Raw) < 2 then Exit;
  Raw := HideMix(Raw);
  Result := Copy(Raw, 2, MaxInt);
  { a key is plain ASCII; the check sum catches a damaged value }
  for I := 1 to Length(Result) do
    if (Result[I] < #32) or (Result[I] > #126) then
    begin
      Result := '';
      Exit;
    end;
  if Ord(Raw[1]) <> HideSum(Result) then
  begin
    Result := '';
    Exit;
  end;
  AOk := True;
end;

procedure PrivateFile(const AFile: string);
begin
  {$IFDEF UNIX}
  if FileExists(AFile) then fpChmod(PChar(AFile), &600);
  {$ENDIF}
end;

end.
