unit uTheme;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Graphics, Forms, uVersion;

type
  TThemeColors = record
    Bg, Header, Card, Field, Border, Text, Dim: TColor;
    Accent, AccentHover, AccentText, Hover, Good, Bad, Warn, RowAlt: TColor;
    { header is dark navy in BOTH themes, like WavelogDesk }
    HeadText, HeadDim, HeadBtn, HeadBtnHover, HeadBorder: TColor;
  end;

const
  { the version itself is in uVersion.pas }
  AppName = uVersion.AppName;
  AppVersion = uVersion.AppVersion;

var
  Theme: TThemeColors;
  ThemeDark: Boolean = True;
  UIFontName: string = 'default';
  MonoFontName: string = 'default';
  { interface scale in percent (100, 115, 130, 150); applied at start-up }
  UIScale: Integer = 100;

{ scales a pixel value by UIScale }
function Sc(V: Integer): Integer;
procedure ApplyTheme(ADark: Boolean);
function PickFontName: string;
function PickMonoFontName: string;

implementation

function Sc(V: Integer): Integer;
begin
  Result := (V * UIScale + 50) div 100;
end;

procedure ApplyTheme(ADark: Boolean);
begin
  ThemeDark := ADark;
  Theme.HeadText := RGBToColor(232, 237, 247);
  Theme.HeadDim := RGBToColor(150, 162, 190);
  Theme.HeadBtn := RGBToColor(27, 38, 68);
  Theme.HeadBtnHover := RGBToColor(40, 54, 92);
  Theme.HeadBorder := RGBToColor(52, 67, 104);
  if ADark then
  begin
    Theme.Bg := RGBToColor(18, 22, 30);
    Theme.Header := RGBToColor(14, 22, 44);
    Theme.Card := RGBToColor(27, 33, 45);
    Theme.Field := RGBToColor(17, 21, 29);
    Theme.Border := RGBToColor(48, 57, 75);
    Theme.Text := RGBToColor(230, 235, 244);
    Theme.Dim := RGBToColor(137, 148, 170);
    Theme.Accent := RGBToColor(56, 139, 253);
    Theme.AccentHover := RGBToColor(88, 160, 255);
    Theme.AccentText := RGBToColor(255, 255, 255);
    Theme.Hover := RGBToColor(40, 49, 66);
    Theme.Good := RGBToColor(63, 185, 120);
    Theme.Bad := RGBToColor(240, 98, 98);
    Theme.Warn := RGBToColor(235, 178, 60);
    Theme.RowAlt := RGBToColor(23, 28, 39);
  end
  else
  begin
    Theme.Bg := RGBToColor(238, 241, 246);
    Theme.Header := RGBToColor(14, 22, 44);
    Theme.Card := RGBToColor(255, 255, 255);
    Theme.Field := RGBToColor(244, 246, 250);
    Theme.Border := RGBToColor(205, 212, 224);
    Theme.Text := RGBToColor(28, 34, 46);
    Theme.Dim := RGBToColor(100, 112, 134);
    Theme.Accent := RGBToColor(30, 111, 235);
    Theme.AccentHover := RGBToColor(60, 134, 245);
    Theme.AccentText := RGBToColor(255, 255, 255);
    Theme.Hover := RGBToColor(225, 232, 244);
    Theme.Good := RGBToColor(26, 140, 80);
    Theme.Bad := RGBToColor(205, 60, 60);
    Theme.Warn := RGBToColor(190, 120, 0);
    Theme.RowAlt := RGBToColor(248, 249, 252);
  end;
end;

function HasFont(const AName: string): Boolean;
begin
  Result := Screen.Fonts.IndexOf(AName) >= 0;
end;

{ Segoe UI is missing on XP and Linux, so pick the nicest font that exists. }
function PickFontName: string;
begin
  if HasFont('Segoe UI') then Result := 'Segoe UI'
  else if HasFont('Noto Sans') then Result := 'Noto Sans'
  else if HasFont('Ubuntu') then Result := 'Ubuntu'
  else if HasFont('DejaVu Sans') then Result := 'DejaVu Sans'
  else if HasFont('Tahoma') then Result := 'Tahoma'
  else if HasFont('Arial') then Result := 'Arial'
  else Result := 'default';
end;

function PickMonoFontName: string;
begin
  if HasFont('Consolas') then Result := 'Consolas'
  else if HasFont('DejaVu Sans Mono') then Result := 'DejaVu Sans Mono'
  else if HasFont('Liberation Mono') then Result := 'Liberation Mono'
  else if HasFont('Courier New') then Result := 'Courier New'
  else Result := 'default';
end;

initialization
  ApplyTheme(True);

end.
