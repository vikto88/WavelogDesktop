unit uSingle;

{ Only one copy of the program per settings folder.
  Windows: a named mutex (its name is made from the settings folder); a second
  copy finds it, brings the first one to the front and quits.
  Linux: a lock (flock) on "instance.lock" in the settings folder.
  In both cases the system frees it when the program ends, even after a crash.
  Portable copies in different folders have their own settings folder, so they
  can run side by side. }

{$mode objfpc}{$H+}
{$Q-}{$R-}  { the hash below overflows on purpose }

interface

{ True = this is the only copy, go on; False = another copy is running }
function AcquireSingleInstance(const ALockFile: string): Boolean;
{ Windows: shows the window of the copy that is already running }
procedure ActivateOtherInstance(const ATitle: string);

implementation

uses
  SysUtils
  {$IFDEF WINDOWS}, Windows{$ELSE}, BaseUnix, Unix{$ENDIF};

{$IFDEF WINDOWS}
var
  MutexH: THandle = 0;
  RunMutexH: THandle = 0;
  FoundWnd: HWND;
  FindTitle: UnicodeString;

function AcquireSingleInstance(const ALockFile: string): Boolean;
var
  N, RunName: UnicodeString;
  H: LongWord;
  I: Integer;
  P: string;
begin
  { one more mutex with a fixed name, for any copy: the installer (Inno Setup
    AppMutex) finds it and asks to close the program before replacing the exe }
  if RunMutexH = 0 then
  begin
    RunName := 'WavelogDesktop_Running';
    RunMutexH := CreateMutexW(nil, False, PWideChar(RunName));
  end;
  { mutex name: "Local\WavelogDesktop_" + a hash of the settings folder
    (Local\ = this user's session; works on XP too) }
  P := LowerCase(ExtractFilePath(ALockFile));
  H := 2166136261;
  for I := 1 to Length(P) do
    H := (H xor Ord(P[I])) * 16777619;
  N := UnicodeString('Local\WavelogDesktop_' + IntToHex(H, 8));
  MutexH := CreateMutexW(nil, False, PWideChar(N));
  Result := not ((MutexH <> 0) and (GetLastError = ERROR_ALREADY_EXISTS));
end;

function EnumProc(W: HWND; L: LPARAM): BOOL; stdcall;
var
  Buf: array[0..255] of WideChar;
begin
  Result := True;
  if not IsWindowVisible(W) then Exit;
  if GetWindowTextW(W, @Buf[0], 255) = 0 then Exit;
  if UnicodeString(PWideChar(@Buf[0])) = FindTitle then
  begin
    FoundWnd := W;
    Result := False;
  end;
end;

procedure ActivateOtherInstance(const ATitle: string);
begin
  FoundWnd := 0;
  FindTitle := UnicodeString(ATitle);
  EnumWindows(@EnumProc, 0);
  if FoundWnd = 0 then Exit;
  if IsIconic(FoundWnd) then ShowWindow(FoundWnd, SW_RESTORE);
  SetForegroundWindow(FoundWnd);
end;

{$ELSE}
var
  LockFd: cint = -1;

function AcquireSingleInstance(const ALockFile: string): Boolean;
begin
  Result := True;
  ForceDirectories(ExtractFilePath(ALockFile));
  LockFd := FpOpen(ALockFile, O_RDWR or O_CREAT, &644);
  if LockFd < 0 then Exit;  { cannot even make the file: do not stop the program }
  Result := FpFlock(LockFd, LOCK_EX or LOCK_NB) = 0;
end;

procedure ActivateOtherInstance(const ATitle: string);
begin
  { the window manager decides; the first copy simply stays as it is }
end;
{$ENDIF}

end.
