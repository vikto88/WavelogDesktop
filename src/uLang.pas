unit uLang;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils;

procedure LoadLang(const ACode: string);
{ Tr returns the translation of an English key; the key itself if missing. }
function Tr(const AKey: string): string;

implementation

var
  Dict: TStringList;

procedure LoadLang(const ACode: string);
var
  F: string;
begin
  Dict.Clear;
  if (ACode = '') or (ACode = 'en') then Exit;
  F := ExtractFilePath(ParamStr(0)) + 'lang' + PathDelim + ACode + '.txt';
  if FileExists(F) then
    Dict.LoadFromFile(F);
end;

function Tr(const AKey: string): string;
begin
  Result := Dict.Values[AKey];
  if Result = '' then
    Result := AKey;
end;

initialization
  Dict := TStringList.Create;

finalization
  Dict.Free;

end.
