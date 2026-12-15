program MagiaIObrona;

{
  MAGIA I MIECZ - obrona krolestwa
  ---------------------------------
  Taktyczna gra strategiczna typu tower defense: wrogowie meczaja trase,
  a obrona krolestwa prowadzona jest bronia biala (Rycerz, Berserker)
  oraz magia (Mag Ognia, Mag Lodu, Archimago).

  Srodowisko: Lazarus / Free Pascal (LCL, widgetset Win32), Windows.
}

{$mode objfpc}{$H+}
{$APPTYPE GUI}

uses
  Interfaces, Forms, uMain;

{ wylacza automatyczne skalowanie bitmapowe Windows (ostra grafika na HiDPI) }
procedure SetProcessDPIAware; stdcall;
  external 'user32.dll' name 'SetProcessDPIAware';

begin
  SetProcessDPIAware;
  Application.Initialize;
  Application.Title := 'Magia i Miecz';
  Application.CreateForm(TMainForm, MainForm);
  Application.Run;
end.
