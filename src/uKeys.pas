unit uKeys;

{ Configurable hot keys. A key is stored as a Word: low byte = virtual key,
  $2000 = Shift, $4000 = Ctrl, $8000 = Alt (the same bits as LCL's TShortCut).
  In settings.ini they are written as text, e.g.  refresh=Ctrl+F5 }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, LCLType;

type
  THotAction = (haLog, haClear, haHelp, haCall, haFreq, haRefresh, haCompact,
    haTheme, haSettings, haPageQso, haPageLog, haPageStat, haPageMap, haBandPrev, haBandNext,
    haModePrev, haModeNext, haEdit, haDelete);

const
  KShift = $2000;
  KCtrl = $4000;
  KAlt = $8000;

  { names in settings.ini }
  HotIni: array[THotAction] of string = ('log', 'clear', 'help', 'callsign',
    'frequency', 'refresh', 'compact', 'theme', 'settings', 'page_qso', 'page_log',
    'page_stats', 'page_map', 'band_prev', 'band_next', 'mode_prev', 'mode_next', 'edit_qso',
    'delete_qso');

  { English captions = keys for the translation files }
  HotCaption: array[THotAction] of string = ('Log the QSO', 'Clear the form',
    'List of hot keys', 'Go to callsign', 'Go to frequency', 'Refresh the log',
    'Compact mode', 'Dark / light theme', 'Settings', 'Tab "QSO"', 'Tab "Log"',
    'Tab "Statistics"', 'Tab "Map"', 'Previous band', 'Next band', 'Previous mode', 'Next mode',
    'Log: edit QSO', 'Log: delete QSO');

var
  HotKeys: array[THotAction] of Word;

procedure DefaultHotKeys;
function KeyCode(AKey: Word; AShift: TShiftState): Word;
function KeyText(ACode: Word): string;
function TextToKey(const S: string): Word;
{ letters / digits / space without Ctrl or Alt would break typing }
function KeyAllowed(ACode: Word): Boolean;
function FindHotAction(ACode: Word; out A: THotAction): Boolean;

implementation

procedure DefaultHotKeys;
begin
  HotKeys[haLog] := VK_RETURN;
  HotKeys[haClear] := VK_ESCAPE;
  HotKeys[haHelp] := VK_F1;
  HotKeys[haCall] := VK_F2;
  HotKeys[haFreq] := VK_F3;
  HotKeys[haRefresh] := VK_F5;
  HotKeys[haCompact] := VK_F6;
  HotKeys[haTheme] := VK_F7;
  HotKeys[haSettings] := VK_F9;
  HotKeys[haPageQso] := KCtrl or VK_1;
  HotKeys[haPageLog] := KCtrl or VK_2;
  HotKeys[haPageStat] := KCtrl or VK_3;
  HotKeys[haPageMap] := KCtrl or VK_4;
  HotKeys[haBandPrev] := VK_PRIOR;
  HotKeys[haBandNext] := VK_NEXT;
  HotKeys[haModePrev] := KCtrl or VK_PRIOR;
  HotKeys[haModeNext] := KCtrl or VK_NEXT;
  HotKeys[haEdit] := VK_F4;
  HotKeys[haDelete] := VK_DELETE;
end;

function KeyCode(AKey: Word; AShift: TShiftState): Word;
begin
  Result := 0;
  { a modifier alone is not a hot key }
  if (AKey = 0) or (AKey > 255) or (Byte(AKey) in [VK_SHIFT, VK_CONTROL, VK_MENU,
    VK_LSHIFT, VK_RSHIFT, VK_LCONTROL, VK_RCONTROL, VK_LMENU, VK_RMENU,
    VK_LWIN, VK_RWIN, VK_CAPITAL]) then Exit;
  Result := AKey;
  if ssShift in AShift then Result := Result or KShift;
  if ssCtrl in AShift then Result := Result or KCtrl;
  if ssAlt in AShift then Result := Result or KAlt;
end;

function VkName(V: Integer): string;
begin
  case V of
    VK_F1..VK_F24: Result := 'F' + IntToStr(V - VK_F1 + 1);
    VK_0..VK_9: Result := Chr(V);
    VK_A..VK_Z: Result := Chr(V);
    VK_NUMPAD0..VK_NUMPAD9: Result := 'Num' + IntToStr(V - VK_NUMPAD0);
    VK_PRIOR: Result := 'PgUp';
    VK_NEXT: Result := 'PgDn';
    VK_RETURN: Result := 'Enter';
    VK_ESCAPE: Result := 'Esc';
    VK_DELETE: Result := 'Del';
    VK_INSERT: Result := 'Ins';
    VK_HOME: Result := 'Home';
    VK_END: Result := 'End';
    VK_UP: Result := 'Up';
    VK_DOWN: Result := 'Down';
    VK_LEFT: Result := 'Left';
    VK_RIGHT: Result := 'Right';
    VK_SPACE: Result := 'Space';
    VK_BACK: Result := 'Backspace';
    VK_TAB: Result := 'Tab';
    VK_ADD: Result := 'Num+';
    VK_SUBTRACT: Result := 'Num-';
    VK_MULTIPLY: Result := 'Num*';
    VK_DIVIDE: Result := 'Num/';
    VK_DECIMAL: Result := 'Num.';
    VK_PAUSE: Result := 'Pause';
  else
    Result := '#' + IntToStr(V);
  end;
end;

function KeyText(ACode: Word): string;
begin
  Result := '';
  if ACode = 0 then Exit;
  if ACode and KCtrl <> 0 then Result := Result + 'Ctrl+';
  if ACode and KAlt <> 0 then Result := Result + 'Alt+';
  if ACode and KShift <> 0 then Result := Result + 'Shift+';
  Result := Result + VkName(ACode and $FF);
end;

function TextToKey(const S: string): Word;
var
  T: string;
  Mods: Word;
  V: Integer;
  Again: Boolean;
begin
  Result := 0;
  T := Trim(S);
  Mods := 0;
  repeat
    Again := False;
    if SameText(Copy(T, 1, 5), 'Ctrl+') then
    begin
      Mods := Mods or KCtrl;
      Delete(T, 1, 5);
      Again := True;
    end
    else if SameText(Copy(T, 1, 4), 'Alt+') then
    begin
      Mods := Mods or KAlt;
      Delete(T, 1, 4);
      Again := True;
    end
    else if SameText(Copy(T, 1, 6), 'Shift+') then
    begin
      Mods := Mods or KShift;
      Delete(T, 1, 6);
      Again := True;
    end;
  until not Again;
  if T = '' then Exit;
  for V := 1 to 255 do
    if SameText(VkName(V), T) then
    begin
      Result := Mods or Word(V);
      Exit;
    end;
end;

function KeyAllowed(ACode: Word): Boolean;
var
  V: Integer;
begin
  V := ACode and $FF;
  Result := True;
  if ACode and (KCtrl or KAlt) <> 0 then Exit;
  if (V in [VK_0..VK_9, VK_A..VK_Z, VK_SPACE, VK_BACK, VK_TAB]) then Result := False;
end;

function FindHotAction(ACode: Word; out A: THotAction): Boolean;
var
  X: THotAction;
begin
  Result := False;
  A := haLog;
  if ACode = 0 then Exit;
  for X := Low(THotAction) to High(THotAction) do
    if HotKeys[X] = ACode then
    begin
      A := X;
      Result := True;
      Exit;
    end;
end;

initialization
  DefaultHotKeys;

end.
