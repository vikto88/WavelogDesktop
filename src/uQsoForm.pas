unit uQsoForm;

{ "Edit QSO" window. Returns the edited QSO, or asks for deletion. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, LCLType,
  uTheme, uControls, uLang, uApi;

type
  TQsoAction = (qaNone, qaSave, qaDelete);

{ AOnTop: the main window is "always on top" (Linux uses fsStayOnTop) }
function EditQso(AOwner: TForm; var Q: TQso; AOnTop: Boolean): TQsoAction;

implementation

type
  TQsoForm = class(TForm)
  private
    Card: TWCard;
    fCall, fDate, fTime, fFreq, fMode, fRstS, fRstR: TWField;
    fName, fQth, fLoc, fPower, fComment: TWField;
    lblErr: TLabel;
    FAction: TQsoAction;
    FFS: TFormatSettings;
    function Fld(const ATitle: string; AX, AY, AW: Integer; AMode: TWNumMode): TWField;
    function Btn(const ATitle: string; AX, AY, AW: Integer; APrimary: Boolean;
      AClick: TNotifyEvent): TWButton;
    procedure SaveClick(Sender: TObject);
    procedure DeleteClick(Sender: TObject);
    procedure CancelClick(Sender: TObject);
    procedure KeyDownEv(Sender: TObject; var Key: Word; Shift: TShiftState);
  public
    Q: TQso;
    constructor CreateFor(AOwner: TComponent; const AQ: TQso);
  end;

function EditQso(AOwner: TForm; var Q: TQso; AOnTop: Boolean): TQsoAction;
var
  F: TQsoForm;
begin
  F := TQsoForm.CreateFor(AOwner, Q);
  try
    if AOnTop then F.FormStyle := fsStayOnTop;
    F.ShowModal;
    Result := F.FAction;
    if Result = qaSave then Q := F.Q;
  finally
    F.Free;
  end;
end;

function TQsoForm.Fld(const ATitle: string; AX, AY, AW: Integer;
  AMode: TWNumMode): TWField;
begin
  Result := TWField.Create(Self);
  Result.Parent := Card;
  Result.SetBounds(AX, AY, AW, 54);
  Result.Title := ATitle;
  Result.NumMode := AMode;
end;

function TQsoForm.Btn(const ATitle: string; AX, AY, AW: Integer; APrimary: Boolean;
  AClick: TNotifyEvent): TWButton;
begin
  Result := TWButton.Create(Self);
  Result.Parent := Self;
  Result.SetBounds(AX, AY, AW, 40);
  Result.Title := ATitle;
  Result.Primary := APrimary;
  Result.OnClick := AClick;
end;

constructor TQsoForm.CreateFor(AOwner: TComponent; const AQ: TQso);
var
  B: TWButton;
begin
  inherited CreateNew(AOwner);
  Q := AQ;
  FFS := DefaultFormatSettings;
  FFS.DecimalSeparator := '.';
  Caption := AppName + ' - ' + Tr('Edit QSO');
  BorderStyle := bsDialog;
  Position := poOwnerFormCenter;
  ClientWidth := 720;
  ClientHeight := 420;
  Color := Theme.Bg;
  if UIFontName <> 'default' then Font.Name := UIFontName;
  Font.Size := 10;
  KeyPreview := True;
  OnKeyDown := @KeyDownEv;

  Card := TWCard.Create(Self);
  Card.Parent := Self;
  Card.Color := Theme.Card;
  Card.SetBounds(20, 20, 680, 300);

  fCall := Fld(Tr('Callsign'), 20, 18, 200, nmNone);
  fCall.Edit.CharCase := ecUpperCase;
  fDate := Fld(Tr('Date (UTC)'), 232, 18, 120, nmDate);
  fTime := Fld(Tr('Time'), 364, 18, 100, nmTime);
  fFreq := Fld(Tr('Frequency, MHz'), 476, 18, 184, nmFreq);

  fMode := Fld(Tr('Mode'), 20, 88, 120, nmNone);
  fMode.Edit.CharCase := ecUpperCase;
  fRstS := Fld(Tr('RST sent'), 152, 88, 90, nmRst);
  fRstR := Fld(Tr('RST rcvd'), 254, 88, 90, nmRst);
  fPower := Fld(Tr('Power, W'), 356, 88, 100, nmFreq);
  fLoc := Fld(Tr('Locator'), 468, 88, 192, nmNone);
  fLoc.Edit.CharCase := ecUpperCase;

  fName := Fld(Tr('Name'), 20, 158, 300, nmNone);
  fQth := Fld(Tr('QTH'), 332, 158, 328, nmNone);
  fComment := Fld(Tr('Comment'), 20, 228, 640, nmNone);

  fCall.Value := Q.Call;
  if Length(Q.QDate) = 8 then
    fDate.Value := Copy(Q.QDate, 1, 4) + '-' + Copy(Q.QDate, 5, 2) + '-' + Copy(Q.QDate, 7, 2)
  else
    fDate.Value := Q.QDate;
  if Length(Q.QTime) >= 4 then
  begin
    fTime.Value := Copy(Q.QTime, 1, 2) + ':' + Copy(Q.QTime, 3, 2);
    if Length(Q.QTime) >= 6 then fTime.Value := fTime.Value + ':' + Copy(Q.QTime, 5, 2);
  end;
  fFreq.Value := Q.Freq;
  fMode.Value := Q.Mode;
  fRstS.Value := Q.RstS;
  fRstR.Value := Q.RstR;
  fPower.Value := Q.Power;
  fLoc.Value := Q.Locator;
  fName.Value := Q.Name;
  fQth.Value := Q.Qth;
  fComment.Value := Q.Comment;

  lblErr := TLabel.Create(Self);
  lblErr.Parent := Self;
  lblErr.AutoSize := False;
  lblErr.WordWrap := True;
  lblErr.SetBounds(24, 326, 670, 26);
  lblErr.Font.Color := Theme.Bad;

  B := Btn(Tr('Delete QSO'), 20, 360, 150, False, @DeleteClick);
  B.Hint := 'Del';
  Btn(Tr('Cancel'), 452, 360, 116, False, @CancelClick);
  Btn(Tr('Save'), 580, 360, 120, True, @SaveClick);
  ScaleForm(Self);
  ClientWidth := Sc(720);
  ClientHeight := Sc(420);
end;

procedure TQsoForm.KeyDownEv(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_ESCAPE then
  begin
    Key := 0;
    ModalResult := mrCancel;
  end
  else if Key = VK_RETURN then
  begin
    Key := 0;
    SaveClick(nil);
  end;
end;

procedure TQsoForm.CancelClick(Sender: TObject);
begin
  FAction := qaNone;
  ModalResult := mrCancel;
end;

procedure TQsoForm.DeleteClick(Sender: TObject);
begin
  FAction := qaDelete;
  ModalResult := mrOk;
end;

procedure TQsoForm.SaveClick(Sender: TObject);
var
  D, T: string;
  F: Double;
begin
  D := StringReplace(Trim(fDate.Value), '-', '', [rfReplaceAll]);
  T := StringReplace(Trim(fTime.Value), ':', '', [rfReplaceAll]);
  if Length(T) = 4 then T := T + '00';
  if (Length(D) <> 8) or (Length(T) <> 6) or (StrToIntDef(D, 0) < 19000101) or
     (StrToIntDef(Copy(T, 1, 2), 99) > 23) or (StrToIntDef(Copy(T, 3, 2), 99) > 59) then
  begin
    lblErr.Caption := Tr('Invalid date or time');
    Exit;
  end;
  if Trim(fCall.Value) = '' then
  begin
    lblErr.Caption := Tr('Enter a callsign');
    Exit;
  end;
  F := StrToFloatDef(Trim(fFreq.Value), 0, FFS);
  if (Trim(fFreq.Value) <> '') and (F <= 0) then
  begin
    lblErr.Caption := Tr('Enter the frequency in MHz');
    Exit;
  end;
  Q.Call := UpperCase(Trim(fCall.Value));
  Q.QDate := D;
  Q.QTime := T;
  Q.Freq := Trim(fFreq.Value);
  if (F > 0) and (BandFromFreq(F) <> '') then Q.Band := BandFromFreq(F);
  Q.Mode := UpperCase(Trim(fMode.Value));
  Q.RstS := Trim(fRstS.Value);
  Q.RstR := Trim(fRstR.Value);
  Q.Power := Trim(fPower.Value);
  Q.Locator := UpperCase(Trim(fLoc.Value));
  Q.Name := Trim(fName.Value);
  Q.Qth := Trim(fQth.Value);
  Q.Comment := Trim(fComment.Value);
  FAction := qaSave;
  ModalResult := mrOk;
end;

end.
