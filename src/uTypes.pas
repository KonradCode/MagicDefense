unit uTypes;

{
  Magia i Miecz - obrona królestwa
  Typy i tablice danych gry (wieże, wrogowie, mapa).
}

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Graphics;

const
  CELL      = 48;                 { rozmiar jednej kratki mapsy w pikselach }
  GRID_W    = 20;                 { szerokość planszy w kratkach }
  GRID_H    = 13;                 { wysokość planszy w kratkach }
  MAP_W     = GRID_W * CELL;      { 960 }
  MAP_H     = GRID_H * CELL;      { 624 }
  PANEL_W   = 260;                { panel boczny }
  WIN_W     = MAP_W + PANEL_W;
  WIN_H     = MAP_H;
  MAX_WAVE  = 20;                 { liczba fal do zwycięstwa }
  START_GOLD = 120;
  MAX_LEVEL = 3;

type
  TTowerKind = (tkRycerz, tkBerserk, tkOgien, tkLod, tkArch);
  TEnemyClass = (ecGoblin, ecOrk, ecWilk, ecTrol, ecCien, ecSmok);

  TTowerInfo = record
    Name: string;
    Cost: Integer;
    Damage: Integer;
    Range: Double;       { piksele }
    Cooldown: Double;    { sekundy między strzałami }
    Desc: string;
    Color: TColor;
  end;

  TEnemyInfo = record
    Name: string;
    Hp: Integer;
    Speed: Double;       { piksele na sekundę }
    Gold: Integer;
    Radius: Double;
    Color: TColor;
  end;

  TPathPoint = record
    X, Y: Double;
  end;

  TCell = record
    C, R: Integer;
  end;

{ Punkty trasy wrogów (kratki; -1 / GRID_W oznaczają wjazd/wyjazd poza mapę) }
const
  WAYPOINT_CELLS: array[0..7] of TCell = (
    (C: -1; R: 3),
    (C: 4;  R: 3),
    (C: 4;  R: 8),
    (C: 9;  R: 8),
    (C: 9;  R: 2),
    (C: 14; R: 2),
    (C: 14; R: 10),
    (C: 20; R: 10));

{ Drzewa - blokują budowę }
const
  TREE_CELLS: array[0..9] of TCell = (
    (C: 1;  R: 6),
    (C: 2;  R: 10),
    (C: 2;  R: 1),
    (C: 6;  R: 5),
    (C: 7;  R: 1),
    (C: 11; R: 11),
    (C: 12; R: 7),
    (C: 16; R: 6),
    (C: 17; R: 3),
    (C: 18; R: 8));

var
  TowerTable: array[TTowerKind] of TTowerInfo;
  EnemyTable: array[TEnemyClass] of TEnemyInfo;

function RGB(r, g, b: Byte): TColor;
function Shade(c: TColor; f: Double): TColor;
function TowerInfo(k: TTowerKind): TTowerInfo;
function EnemyInfo(k: TEnemyClass): TEnemyInfo;
function CellCenter(c, r: Integer): TPathPoint;
{ konwersje liczb na UnicodeString (bez ostrzeżeń o konwersji) }
function IntS(v: Int64): string;
function FloatS(v: Double; digits: Integer): string;

implementation

function RGB(r, g, b: Byte): TColor;
begin
  { TColor w LCL to format $00BBGGRR }
  Result := TColor(Integer(b) * 65536 + Integer(g) * 256 + Integer(r));
end;

function Shade(c: TColor; f: Double): TColor;
  function Scale(v: Integer): Integer;
  begin
    Result := Round(v * f);
    if Result < 0 then Result := 0;
    if Result > 255 then Result := 255;
  end;
var
  r, g, b: Integer;
begin
  r := Scale(c and $FF);
  g := Scale((c shr 8) and $FF);
  b := Scale((c shr 16) and $FF);
  Result := RGB(r, g, b);
end;

function TowerInfo(k: TTowerKind): TTowerInfo;
begin
  Result := TowerTable[k];
end;

function EnemyInfo(k: TEnemyClass): TEnemyInfo;
begin
  Result := EnemyTable[k];
end;

function CellCenter(c, r: Integer): TPathPoint;
begin
  Result.X := c * CELL + CELL / 2;
  Result.Y := r * CELL + CELL / 2;
end;

function IntS(v: Int64): string;
begin
  Result := IntToStr(v);
end;

function FloatS(v: Double; digits: Integer): string;
begin
  Result := FloatToStrF(v, ffFixed, 8, digits);
end;

procedure InitTables;
var
  ti: TTowerInfo;
  ei: TEnemyInfo;
begin
  { ---------------- WIEśE (broń biała + magia) ---------------- }
  ti.Name := 'Rycerz';
  ti.Cost := 50;
  ti.Damage := 14;
  ti.Range := 75;
  ti.Cooldown := 0.55;
  ti.Desc := 'Broń biała: szybki atak mieczem na wrogów obok wieży.';
  ti.Color := RGB(110, 140, 190);
  TowerTable[tkRycerz] := ti;

  ti.Name := 'Berserker';
  ti.Cost := 90;
  ti.Damage := 22;
  ti.Range := 85;
  ti.Cooldown := 1.50;
  ti.Desc := 'Broń biała: rotacja toporem razi wszystkich wokół celu.';
  ti.Color := RGB(190, 80, 60);
  TowerTable[tkBerserk] := ti;

  ti.Name := 'Mag Ognia';
  ti.Cost := 80;
  ti.Damage := 20;
  ti.Range := 180;
  ti.Cooldown := 1.00;
  ti.Desc := 'Magia: kule ognia, podpalają wrogów i rażą obszarowo.';
  ti.Color := RGB(240, 120, 30);
  TowerTable[tkOgien] := ti;

  ti.Name := 'Mag Lodu';
  ti.Cost := 70;
  ti.Damage := 9;
  ti.Range := 165;
  ti.Cooldown := 0.90;
  ti.Desc := 'Magia: krywały mrozu mocno spowalniają wrogów.';
  ti.Color := RGB(90, 180, 240);
  TowerTable[tkLod] := ti;

  ti.Name := 'Archimago';
  ti.Cost := 150;
  ti.Damage := 60;
  ti.Range := 230;
  ti.Cooldown := 2.30;
  ti.Desc := 'Magia: potężne błyskawice z dużego zasięgu.';
  ti.Color := RGB(160, 90, 220);
  TowerTable[tkArch] := ti;

  { ---------------- WROGOWIE ---------------- }
  ei.Name := 'Goblin';
  ei.Hp := 32;   ei.Speed := 55; ei.Gold := 4;   ei.Radius := 9;
  ei.Color := RGB(96, 190, 84);
  EnemyTable[ecGoblin] := ei;

  ei.Name := 'Ork';
  ei.Hp := 95;   ei.Speed := 40; ei.Gold := 8;   ei.Radius := 13;
  ei.Color := RGB(46, 125, 50);
  EnemyTable[ecOrk] := ei;

  ei.Name := 'Wilk';
  ei.Hp := 60;   ei.Speed := 88; ei.Gold := 6;   ei.Radius := 11;
  ei.Color := RGB(158, 158, 158);
  EnemyTable[ecWilk] := ei;

  ei.Name := 'Trol';
  ei.Hp := 340;  ei.Speed := 28; ei.Gold := 20;  ei.Radius := 17;
  ei.Color := RGB(141, 110, 99);
  EnemyTable[ecTrol] := ei;

  ei.Name := 'Cień';
  ei.Hp := 75;   ei.Speed := 78; ei.Gold := 10;  ei.Radius := 12;
  ei.Color := RGB(149, 117, 205);
  EnemyTable[ecCien] := ei;

  ei.Name := 'Smok';
  ei.Hp := 1500; ei.Speed := 24; ei.Gold := 120; ei.Radius := 22;
  ei.Color := RGB(198, 40, 40);
  EnemyTable[ecSmok] := ei;
end;

initialization
  InitTables;

end.
