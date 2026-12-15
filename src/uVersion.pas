unit uVersion;

{ The name and the version of the program. A unit of its own (no LCL), so the
  tests and the non-visual units can use it; uTheme repeats both for the rest.
  pack-release.bat and the GitHub builds read the version from the line
  with AppVersion below - keep it as it is: two spaces, the name, the number. }

{$mode objfpc}{$H+}

interface

const
  AppName = 'Wavelog Desktop';
  AppVersion = '0.9.1';

implementation

end.
