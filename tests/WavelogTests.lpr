program WavelogTests;

{ Console tests (fpcunit), run by GitHub Actions on every push:
    lazbuild tests/WavelogTests.lpi && tests/bin/WavelogTests
  The exit code is 1 when a test fails. }

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Classes, SysUtils, fpcunit, testregistry, tcCore;

var
  R: TTestResult;
  I: Integer;
begin
  R := TTestResult.Create;
  try
    GetTestRegistry.Run(R);
    for I := 0 to R.Failures.Count - 1 do
      WriteLn('FAIL  ', TTestFailure(R.Failures[I]).AsString);
    for I := 0 to R.Errors.Count - 1 do
      WriteLn('ERROR ', TTestFailure(R.Errors[I]).AsString);
    WriteLn(Format('Tests: %d, failures: %d, errors: %d',
      [R.RunTests, R.NumberOfFailures, R.NumberOfErrors]));
    if (R.NumberOfFailures > 0) or (R.NumberOfErrors > 0) then ExitCode := 1;
  finally
    R.Free;
  end;
end.
