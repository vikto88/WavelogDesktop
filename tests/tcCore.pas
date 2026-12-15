unit tcCore;

{ Tests of the parts that do not need a window: ADIF, bands, WPX prefixes,
  locators, the log view (filter / order) and the DX cluster lines. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpcunit, testregistry, uApi, uSettings, uLogView, uCluster, uSecret;

type
  TCoreTests = class(TTestCase)
  protected
    procedure SetUp; override;
  published
    procedure WpxPrefixes;
    procedure Grids;
    procedure BandsFromFrequency;
    procedure AdifSubmodeIn;
    procedure AdifSubmodeOut;
    procedure AdifConfirmations;
    procedure AdifContestAndSatellite;
    procedure ViewFilterAndOrder;
    procedure ClusterLiveSpot;
    procedure ClusterShowDx;
    procedure ClusterNoise;
    procedure ModeListByBand;
    procedure KeyProtection;
  end;

implementation

procedure TCoreTests.SetUp;
begin
  DefaultBands;
  DefaultModes;
end;

procedure TCoreTests.WpxPrefixes;
begin
  AssertEquals('UK8', WpxPrefix('UK8APK'));
  AssertEquals('UK8', WpxPrefix('uk8apk/p'));
  AssertEquals('UK3', WpxPrefix('UK8APK/3'));
  AssertEquals('F0', WpxPrefix('F/UK8APK'));
  AssertEquals('KH6', WpxPrefix('KH6/N2ABC'));
  AssertEquals('3DA0', WpxPrefix('3DA0ABC'));
  AssertEquals('4X4', WpxPrefix('4X4ABC'));
  AssertEquals('E77', WpxPrefix('E77ABC'));
  AssertEquals('', WpxPrefix(''));
end;

procedure TCoreTests.Grids;
begin
  AssertTrue(IsGrid4('MN41'));
  AssertTrue(IsGrid4('mn41'));
  AssertFalse(IsGrid4('ZZ11'));
  AssertFalse(IsGrid4('MN4'));
  AssertFalse(IsGrid4('MN4A'));
end;

procedure TCoreTests.BandsFromFrequency;
begin
  AssertEquals('160m', BandFromFreq(1.840));
  AssertEquals('40m', BandFromFreq(7.074));
  AssertEquals('20m', BandFromFreq(14.200));
  AssertEquals('2m', BandFromFreq(145.500));
  AssertEquals('23cm', BandFromFreq(1296.2));
  AssertEquals('13cm', BandFromFreq(2400.25));
  AssertEquals('3cm', BandFromFreq(10489.75));
end;

{ Wavelog sends FT4 as MODE MFSK + SUBMODE FT4; SSB + USB stays SSB }
procedure TCoreTests.AdifSubmodeIn;
var
  L: TQsoArray;
begin
  L := ParseAdif('<CALL:6>UK8APK<QSO_DATE:8>20261215<TIME_ON:4>1200<BAND:3>20m' +
    '<MODE:4>MFSK<SUBMODE:3>FT4<EOR>' +
    '<CALL:5>R9ABC<QSO_DATE:8>20261215<TIME_ON:4>1210<BAND:3>20m' +
    '<SUBMODE:3>USB<MODE:3>SSB<EOR>');
  AssertEquals(2, Length(L));
  AssertEquals('FT4', L[0].Mode);
  AssertEquals('SSB', L[1].Mode);
end;

procedure TCoreTests.AdifSubmodeOut;
var
  Q: TQso;
  S: string;
  L: TQsoArray;
begin
  L := ParseAdif('<CALL:6>UK8APK<QSO_DATE:8>20261215<TIME_ON:6>120000<BAND:3>20m<MODE:3>FT4<EOR>');
  AssertEquals(1, Length(L));
  Q := L[0];
  S := BuildAdif(Q);
  AssertTrue('MODE MFSK', Pos('<MODE:4>MFSK', S) > 0);
  AssertTrue('SUBMODE FT4', Pos('<SUBMODE:3>FT4', S) > 0);
  L := ParseAdif(S);
  AssertEquals('FT4', L[0].Mode);
end;

procedure TCoreTests.AdifConfirmations;
var
  L: TQsoArray;
begin
  L := ParseAdif('<CALL:6>UK8APK<QSO_DATE:8>20261215<TIME_ON:4>1200<BAND:3>40m<MODE:2>CW' +
    '<QSL_RCVD:1>Y<LOTW_QSL_RCVD:1>Y<EQSL_QSL_RCVD:1>N<EOR>');
  AssertTrue(L[0].Confirmed);
  AssertTrue('paper', Pos('P', L[0].Qsl) > 0);
  AssertTrue('LoTW', Pos('L', L[0].Qsl) > 0);
  AssertFalse('eQSL', Pos('E', L[0].Qsl) > 0);
end;

procedure TCoreTests.AdifContestAndSatellite;
var
  L: TQsoArray;
  S: string;
begin
  L := ParseAdif('<CALL:6>UK8APK<QSO_DATE:8>20261215<TIME_ON:4>1200<BAND:4>13cm<MODE:3>SSB' +
    '<PROP_MODE:3>SAT<SAT_NAME:6>QO-100<CONTEST_ID:4>RDXC<STX:2>17<SRX_STRING:2>UA<CQZ:2>17<EOR>');
  AssertEquals('SAT', L[0].PropMode);
  AssertEquals('QO-100', L[0].SatName);
  AssertEquals('RDXC', L[0].ContestId);
  AssertEquals('17', L[0].Stx);
  AssertEquals('UA', L[0].Srx);
  AssertEquals('17', L[0].Cqz);
  S := BuildAdif(L[0]);
  AssertTrue('STX', Pos('<STX:2>17', S) > 0);
  AssertTrue('SRX_STRING', Pos('<SRX_STRING:2>UA', S) > 0);
  AssertTrue('PROP_MODE', Pos('<PROP_MODE:3>SAT', S) > 0);
end;

procedure TCoreTests.ViewFilterAndOrder;
var
  L: TQsoArray;
  F: TLogFilter;
  V: TIdxArray;
begin
  { newest first, as the log is kept }
  L := ParseAdif(
    '<CALL:5>R9ABC<QSO_DATE:8>20261215<TIME_ON:4>1300<BAND:3>20m<MODE:3>SSB<EOR>' +
    '<CALL:5>DL1AA<QSO_DATE:8>20261215<TIME_ON:4>1200<BAND:3>40m<MODE:2>CW<EOR>' +
    '<CALL:5>UA3AA<QSO_DATE:8>20261214<TIME_ON:4>1100<BAND:3>20m<MODE:2>CW<EOR>');
  ClearFilter(F);
  AssertFalse(FilterActive(F));
  V := BuildView(L, F, lcDate, True);
  AssertEquals(3, Length(V));
  AssertEquals(0, V[0]);
  F.Band := '20m';
  V := BuildView(L, F, lcDate, True);
  AssertEquals(2, Length(V));
  F.Band := '';
  F.Mode := 'CW';
  F.Text := 'ua3';
  V := BuildView(L, F, lcDate, True);
  AssertEquals(1, Length(V));
  AssertEquals(2, V[0]);
  { by callsign A..Z }
  ClearFilter(F);
  V := BuildView(L, F, lcCall, False);
  AssertEquals('DL1AA', L[V[0]].Call);
  AssertEquals('UA3AA', L[V[2]].Call);
  AssertEquals('ViewPos', 1, ViewPos(V, 0));
end;

procedure TCoreTests.ClusterLiveSpot;
var
  S: TSpot;
begin
  AssertTrue(ClusterParse('DX de UA9XXX:    14025.0  RK3ABC       CW 599                         1234Z', S));
  AssertEquals('RK3ABC', S.Call);
  AssertEquals('UA9XXX', S.Spotter);
  AssertEquals('1234', S.Utc);
  AssertEquals('CW 599', S.Comment);
  AssertEquals(14025.0, S.FreqKHz, 0.01);
  AssertTrue(ClusterParse('DX de KM3T-3-#:   7074.0  W6ACT        FT8 -16 dB CM97 CQ        1140Z', S));
  AssertEquals('W6ACT', S.Call);
  AssertEquals('KM3T-3-#', S.Spotter);
end;

procedure TCoreTests.ClusterShowDx;
var
  S: TSpot;
begin
  AssertTrue(ClusterParse('  14025.0  RK3ABC      15-Dec-2026 1234Z CW 599                  <UA9XXX>', S));
  AssertEquals('RK3ABC', S.Call);
  AssertEquals('UA9XXX', S.Spotter);
  AssertEquals('1234', S.Utc);
  AssertEquals('CW 599', S.Comment);
end;

procedure TCoreTests.ClusterNoise;
var
  S: TSpot;
begin
  AssertFalse(ClusterParse('', S));
  AssertFalse(ClusterParse('Hello UK8APK, this is N2KI-6', S));
  AssertFalse(ClusterParse('UK8APK de N2KI-6 15-Dec-2026 1145Z dxspider >', S));
end;

procedure TCoreTests.ModeListByBand;
begin
  { FM and AM only from 6m up }
  AssertTrue(Pos('FM', ModeList('2m')) > 0);
  AssertFalse(Pos('FM', ModeList('20m')) > 0);
  AssertEquals('59', ModeRst('SSB'));
  AssertEquals('-10', ModeRst('FT8'));
end;

procedure TCoreTests.KeyProtection;
const
  Key = 'wl2_TestKey_0123456789abcdef';
var
  P, Back: string;
  Ok: Boolean;
begin
  P := ProtectText(Key);
  {$IFDEF WINDOWS}
  { DPAPI: not the key itself, and it comes back }
  AssertTrue('DPAPI gave nothing', P <> '');
  AssertTrue('the key is visible', Pos('TestKey', P) = 0);
  Back := UnprotectText(P, Ok);
  AssertTrue('cannot unprotect', Ok);
  AssertEquals(Key, Back);
  { a broken value is not a key }
  UnprotectText('AAAA' + P, Ok);
  AssertFalse(Ok);
  {$ELSE}
  { Linux: no DPAPI - the key is hidden, the file gets chmod 600 }
  AssertEquals('', P);
  Back := UnprotectText('x', Ok);
  AssertFalse(Ok);
  AssertEquals('', Back);
  {$ENDIF}
  { hidden (portable copy, Linux): works anywhere, not readable at a glance }
  P := HideText(Key);
  AssertTrue('the key is visible', Pos('TestKey', P) = 0);
  AssertEquals(Key, UnhideText(P, Ok));
  AssertTrue(Ok);
  AssertEquals('', HideText(''));
  { a damaged value or a plain key is not taken as a hidden one }
  UnhideText(Copy(P, 1, Length(P) - 4) + 'AAAA', Ok);
  AssertFalse('damaged value', Ok);
  UnhideText(Key, Ok);
  AssertFalse('plain key', Ok);
end;

initialization
  RegisterTest(TCoreTests);
end.
