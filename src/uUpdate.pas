unit uUpdate;

(* Update check in a background thread.
   The address is either a JSON file  "version": "0.7.3", "url": "https://...", "notes": "..."
   or the GitHub Releases API (https://api.github.com/repos/OWNER/REPO/releases/latest). *)

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils;

type
  TUpdResult = record
    Ok: Boolean;        { the address answered and a version was found }
    Newer: Boolean;     { that version is newer than ours }
    Version, Url, Notes, Err: string;
  end;

  TUpdDone = procedure(const R: TUpdResult) of object;

{ AOnDone runs in the main thread }
procedure UpdStartCheck(const AUrl, ACurVersion: string; AOnDone: TUpdDone);
{ checks still running will not call back (the window that started them is closing) }
procedure UpdCancel;
{ -1, 0, 1; "v0.7.10" > "0.7.9" }
function CompareVersions(const A, B: string): Integer;

implementation

uses
  fphttpclient, opensslsockets, fpjson, jsonparser;

var
  Gen: Integer = 0;

type
  TUpdThread = class(TThread)
  private
    FUrl, FCur: string;
    FDone: TUpdDone;
    FRes: TUpdResult;
    FGen: Integer;
    procedure Deliver;
  protected
    procedure Execute; override;
  public
    constructor Create(const AUrl, ACur: string; ADone: TUpdDone);
  end;

function CompareVersions(const A, B: string): Integer;

  function Part(var S: string): Integer;
  var
    P: Integer;
    T: string;
  begin
    while (S <> '') and not (S[1] in ['0'..'9']) do Delete(S, 1, 1);
    P := 1;
    while (P <= Length(S)) and (S[P] in ['0'..'9']) do Inc(P);
    T := Copy(S, 1, P - 1);
    Delete(S, 1, P - 1);
    Result := StrToIntDef(T, 0);
  end;

var
  X, Y: string;
  I, PA, PB: Integer;
begin
  X := A;
  Y := B;
  Result := 0;
  for I := 1 to 4 do
  begin
    PA := Part(X);
    PB := Part(Y);
    if PA > PB then Exit(1);
    if PA < PB then Exit(-1);
  end;
end;

constructor TUpdThread.Create(const AUrl, ACur: string; ADone: TUpdDone);
begin
  FUrl := AUrl;
  FCur := ACur;
  FDone := ADone;
  FGen := Gen;
  FreeOnTerminate := True;
  inherited Create(False);
end;

procedure TUpdThread.Execute;
var
  H: TFPHTTPClient;
  Body: string;
  J: TJSONData;
  O: TJSONObject;
begin
  FRes.Ok := False;
  FRes.Newer := False;
  try
    H := TFPHTTPClient.Create(nil);
    try
      H.AllowRedirect := True;
      H.IOTimeout := 15000;
      H.AddHeader('User-Agent', 'WavelogDesktop');
      H.AddHeader('Accept', 'application/json');
      Body := H.Get(FUrl);
    finally
      H.Free;
    end;
    J := GetJSON(Body);
    try
      if not (J is TJSONObject) then raise Exception.Create('not a JSON object');
      O := TJSONObject(J);
      if O.Find('tag_name') <> nil then
      begin
        { GitHub Releases API }
        FRes.Version := O.Get('tag_name', '');
        FRes.Url := O.Get('html_url', '');
        FRes.Notes := O.Get('body', '');
      end
      else
      begin
        FRes.Version := O.Get('version', '');
        FRes.Url := O.Get('url', '');
        FRes.Notes := O.Get('notes', '');
      end;
    finally
      J.Free;
    end;
    if FRes.Version = '' then raise Exception.Create('no version in the answer');
    while (FRes.Version <> '') and not (FRes.Version[1] in ['0'..'9']) do
      Delete(FRes.Version, 1, 1);
    FRes.Ok := True;
    FRes.Newer := CompareVersions(FRes.Version, FCur) > 0;
  except
    on E: Exception do FRes.Err := E.Message;
  end;
  Synchronize(@Deliver);
end;

procedure TUpdThread.Deliver;
begin
  if Assigned(FDone) and (FGen = Gen) then FDone(FRes);
end;

procedure UpdCancel;
begin
  Inc(Gen);
end;

procedure UpdStartCheck(const AUrl, ACurVersion: string; AOnDone: TUpdDone);
begin
  TUpdThread.Create(Trim(AUrl), ACurVersion, AOnDone);
end;

end.
