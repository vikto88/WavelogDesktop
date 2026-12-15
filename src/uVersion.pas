unit uVersion;

{ The name and the version of the program. A unit of its own (no LCL), so the
  tests and the non-visual units can use it; uTheme repeats both for the rest.
  The release scripts read the version from this line: AppVersion = 'x.y.z'; }

{$mode objfpc}{$H+}

interface

const
  AppName = 'Wavelog Desktop';
  AppVersion = '0.9.0';

implementation

end.
