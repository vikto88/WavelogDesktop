unit uSound;

{ Short beeps without sound files: the WAV is generated in memory.
  Windows (XP ... 11): PlaySound from memory, asynchronous.
  Linux: the WAV is written to the temp folder and played with
  paplay / pw-play / aplay (whichever is installed), without waiting. }

{$mode objfpc}{$H+}

interface

type
  TBeep = (bpNewDxcc, bpDupe);

procedure PlayBeep(AKind: TBeep);

implementation

uses
  Classes, SysUtils
  {$IFDEF WINDOWS}, Windows, MMSystem{$ELSE}, Process, FileUtil{$ENDIF};

const
  Rate = 22050;

type
  TTone = record
    Hz, Ms: Integer;  { Hz = 0 - silence }
  end;

var
  Wav: array[TBeep] of string;  { kept alive: PlaySound reads it asynchronously }
  {$IFNDEF WINDOWS}
  Player: string = '?';
  Proc: TProcess = nil;
  {$ENDIF}

function T(AHz, AMs: Integer): TTone;
begin
  Result.Hz := AHz;
  Result.Ms := AMs;
end;

function MakeWav(const ATones: array of TTone): string;
var
  Pcm: string;
  I, J, N, P, Fade: Integer;
  V, Env: Double;
  S: SmallInt;

  procedure W32(AVal: LongWord);
  begin
    Result := Result + Chr(AVal and $FF) + Chr((AVal shr 8) and $FF) +
      Chr((AVal shr 16) and $FF) + Chr((AVal shr 24) and $FF);
  end;

  procedure W16(AVal: Word);
  begin
    Result := Result + Chr(AVal and $FF) + Chr(AVal shr 8);
  end;

begin
  Pcm := '';
  for I := 0 to High(ATones) do
  begin
    N := Rate * ATones[I].Ms div 1000;
    Fade := Rate * 8 div 1000;  { 8 ms in and out: no clicks }
    P := Length(Pcm);
    SetLength(Pcm, P + N * 2);
    for J := 0 to N - 1 do
    begin
      if ATones[I].Hz = 0 then
        V := 0
      else
      begin
        Env := 1;
        if J < Fade then Env := J / Fade
        else if J > N - Fade then Env := (N - J) / Fade;
        V := Sin(2 * Pi * ATones[I].Hz * J / Rate) * Env * 0.45;
      end;
      S := Round(V * 32767);
      Pcm[P + J * 2 + 1] := Chr(Word(S) and $FF);
      Pcm[P + J * 2 + 2] := Chr(Word(S) shr 8);
    end;
  end;
  Result := 'RIFF';
  W32(36 + Length(Pcm));
  Result := Result + 'WAVEfmt ';
  W32(16);
  W16(1);            { PCM }
  W16(1);            { mono }
  W32(Rate);
  W32(Rate * 2);
  W16(2);
  W16(16);
  Result := Result + 'data';
  W32(Length(Pcm));
  Result := Result + Pcm;
end;

procedure Prepare;
begin
  if Wav[bpNewDxcc] <> '' then Exit;
  { new country: three rising tones }
  Wav[bpNewDxcc] := MakeWav([T(880, 90), T(0, 20), T(1175, 90), T(0, 20), T(1568, 160)]);
  { dupe: two low tones }
  Wav[bpDupe] := MakeWav([T(330, 150), T(0, 70), T(330, 150)]);
end;

{$IFDEF WINDOWS}
procedure PlayBeep(AKind: TBeep);
begin
  Prepare;
  PlaySound(PChar(Wav[AKind]), 0, SND_MEMORY or SND_ASYNC or SND_NODEFAULT);
end;
{$ELSE}
procedure PlayBeep(AKind: TBeep);
const
  Names: array[TBeep] of string = ('wld_newdxcc.wav', 'wld_dupe.wav');
var
  F: string;
  FS: TFileStream;
begin
  try
    Prepare;
    if Player = '?' then
    begin
      Player := FindDefaultExecutablePath('paplay');
      if Player = '' then Player := FindDefaultExecutablePath('pw-play');
      if Player = '' then Player := FindDefaultExecutablePath('aplay');
    end;
    if Player = '' then Exit;
    F := IncludeTrailingPathDelimiter(GetTempDir) + Names[AKind];
    if not FileExists(F) then
    begin
      FS := TFileStream.Create(F, fmCreate);
      try
        FS.WriteBuffer(Wav[AKind][1], Length(Wav[AKind]));
      finally
        FS.Free;
      end;
    end;
    if (Proc <> nil) and Proc.Running then Exit;
    FreeAndNil(Proc);
    Proc := TProcess.Create(nil);
    Proc.Executable := Player;
    if ExtractFileName(Player) = 'aplay' then Proc.Parameters.Add('-q');
    Proc.Parameters.Add(F);
    Proc.Options := [];
    Proc.Execute;  { no waiting }
  except
    { no sound is not worth an error message }
  end;
end;
{$ENDIF}

finalization
  {$IFNDEF WINDOWS}
  Proc.Free;
  {$ENDIF}
end.
