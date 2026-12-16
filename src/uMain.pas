unit uMain;

{
  Magia i Miecz - okno gry: renderowanie (plansza, wieże, wrogowie, efekty,
  panel boczny) oraz obsługa myszy i klawiatury.
}

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, Graphics, Controls, ExtCtrls, Forms, Math, LCLType,
  uTypes, uGame;

type
  TMainForm = class(TForm)
  private
    FGame: TGame;
    FPB: TPaintBox;
    FTimer: TTimer;
    FBack: TBitmap;   { statyczne tło planszy }
    FBuf: TBitmap;    { bufor całej klatki }
    FHoverC, FHoverR: Integer;
    FHoverShop: Integer;
    FOverlayBtns: array[0..1] of TRect;
    FOverlayCount: Integer;
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure FormKeyPress(Sender: TObject; var Key: AnsiChar);
    procedure TimerTick(Sender: TObject);
    procedure PBPaint(Sender: TObject);
    procedure PBMouseDown(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
    procedure PBMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure BuildStatic;
    procedure RenderFrame;
    procedure DrawMap(C: TCanvas);
    procedure DrawEnemy(C: TCanvas; e: TEnemy);
    procedure DrawTower(C: TCanvas; t: TTower);
    procedure DrawTowerChar(C: TCanvas; cx, cy: Integer; k: TTowerKind;
      lvl: Integer; phase: Double);
    procedure DrawEffect(C: TCanvas; ef: TEffect);
    procedure DrawPanel(C: TCanvas);
    procedure DrawOverlay(C: TCanvas);
    procedure HandleMapClick(X, Y: Integer);
    procedure HandlePanelClick(X, Y: Integer);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    property Game: TGame read FGame;
  end;

var
  MainForm: TMainForm;

implementation

const
  PX0 = MAP_W + 12;
  PX1 = MAP_W + PANEL_W - 12;
  PMID = MAP_W + PANEL_W div 2;

{ ---------------- pomocnicze ---------------- }

function InRect(X, Y: Integer; const R: TRect): Boolean;
begin
  Result := (X >= R.Left) and (X < R.Right) and (Y >= R.Top) and (Y < R.Bottom);
end;

function RShop(i: Integer): TRect;
begin
  Result.Left := PX0;
  Result.Top := 166 + i * 46;
  Result.Right := PX1;
  Result.Bottom := Result.Top + 44;
end;

function RUpg: TRect;
begin
  Result.Left := PX0; Result.Top := 474;
  Result.Right := PMID - 3; Result.Bottom := 500;
end;

function RSell: TRect;
begin
  Result.Left := PMID + 3; Result.Top := 474;
  Result.Right := PX1; Result.Bottom := 500;
end;

function RStart: TRect;
begin
  Result.Left := PX0; Result.Top := 510;
  Result.Right := PX1; Result.Bottom := 538;
end;

function RPause: TRect;
begin
  Result.Left := PX0; Result.Top := 544;
  Result.Right := PMID - 3; Result.Bottom := 570;
end;

function RSpeed: TRect;
begin
  Result.Left := PMID + 3; Result.Top := 544;
  Result.Right := PX1; Result.Bottom := 570;
end;

procedure Txt(C: TCanvas; X, Y: Integer; const S: string; Size: Integer;
  Col: TColor; Bold: Boolean = False);
begin
  C.Font.Name := 'Segoe UI';
  C.Font.Size := Size;
  if Bold then
    C.Font.Style := [fsBold]
  else
    C.Font.Style := [];
  C.Font.Color := Col;
  C.Brush.Style := bsClear;
  C.TextOut(X, Y, S);
end;

procedure TxtRect(C: TCanvas; const R: TRect; const S: string; Size: Integer;
  Col: TColor; Bold: Boolean = False);
var
  tx, ty: Integer;
begin
  C.Font.Name := 'Segoe UI';
  C.Font.Size := Size;
  if Bold then
    C.Font.Style := [fsBold]
  else
    C.Font.Style := [];
  tx := R.Left + (R.Right - R.Left - C.TextWidth(S)) div 2;
  ty := R.Top + (R.Bottom - R.Top - C.TextHeight(S)) div 2;
  Txt(C, tx, ty, S, Size, Col, Bold);
end;

procedure TxtCenterMap(C: TCanvas; Y: Integer; const S: string; Size: Integer;
  Col: TColor; Bold: Boolean = False; CenterX: Integer = MAP_W div 2);
begin
  { najpierw ustaw czcionke, potem mierz - TextWidth z inna czcionka zle
    centruje napis }
  C.Font.Name := 'Segoe UI';
  C.Font.Size := Size;
  if Bold then
    C.Font.Style := [fsBold]
  else
    C.Font.Style := [];
  C.Brush.Style := bsClear;
  Txt(C, CenterX - C.TextWidth(S) div 2, Y, S, Size, Col, Bold);
end;

{ zawijanie wierszy; zwraca Y po ostatniej linii }
function WrapText(C: TCanvas; X, Y, W: Integer; const S: string; Size: Integer;
  Col: TColor): Integer;
var
  words: array of string;
  i, j, lineH: Integer;
  word, line: string;

  procedure AddWord(const w: string);
  begin
    SetLength(words, Length(words) + 1);
    words[High(words)] := w;
  end;

begin
  C.Font.Name := 'Segoe UI';
  C.Font.Size := Size;
  C.Font.Color := Col;
  C.Font.Style := [];
  C.Brush.Style := bsClear;
  SetLength(words, 0);
  word := '';
  for i := 1 to Length(S) do
    if S[i] = ' ' then
    begin
      if word <> '' then AddWord(word);
      word := '';
    end
    else
      word := word + S[i];
  if word <> '' then AddWord(word);

  line := '';
  j := Y;
  lineH := Size + 3;
  for i := 0 to High(words) do
  begin
    if line = '' then
      line := words[i]
    else if C.TextWidth(line + ' ' + words[i]) <= W then
      line := line + ' ' + words[i]
    else
    begin
      C.TextOut(X, j, line);
      Inc(j, lineH);
      line := words[i];
    end;
  end;
  if line <> '' then
  begin
    C.TextOut(X, j, line);
    Inc(j, lineH);
  end;
  Result := j;
end;

procedure ArcStroke(C: TCanvas; cx, cy, rad, a1, a2: Double);
var
  i, n: Integer;
  aa: Double;
begin
  n := 10;
  C.MoveTo(Round(cx + Cos(a1) * rad), Round(cy + Sin(a1) * rad));
  for i := 1 to n do
  begin
    aa := a1 + (a2 - a1) * i / n;
    C.LineTo(Round(cx + Cos(aa) * rad), Round(cy + Sin(aa) * rad));
  end;
end;

procedure BeamLine(C: TCanvas; x1, y1, x2, y2, seed: Double);
var
  i, n: Integer;
  dx, dy, len, nx, ny, off, px, py: Double;
begin
  dx := x2 - x1;
  dy := y2 - y1;
  len := Sqrt(dx * dx + dy * dy);
  if len < 1 then len := 1;
  nx := -dy / len;
  ny := dx / len;
  n := 8;
  C.MoveTo(Round(x1), Round(y1));
  for i := 1 to n - 1 do
  begin
    off := 5 * Sin(i * 2.7 + seed);
    px := x1 + dx * i / n + nx * off;
    py := y1 + dy * i / n + ny * off;
    C.LineTo(Round(px), Round(py));
  end;
  C.LineTo(Round(x2), Round(y2));
end;

procedure DrawButton(C: TCanvas; const R: TRect; const S: string;
  Enabled, Active: Boolean);
begin
  C.Brush.Style := bsSolid;
  if Enabled then
  begin
    if Active then
      C.Brush.Color := RGB(70, 110, 165)
    else
      C.Brush.Color := RGB(58, 58, 70);
    C.Pen.Color := RGB(96, 100, 118);
  end
  else
  begin
    C.Brush.Color := RGB(46, 46, 54);
    C.Pen.Color := RGB(64, 64, 74);
  end;
  C.Pen.Width := 1;
  C.RoundRect(R.Left, R.Top, R.Right, R.Bottom, 7, 7);
  if Enabled then
    TxtRect(C, R, S, 10, RGB(240, 240, 245), Active)
  else
    TxtRect(C, R, S, 10, RGB(122, 122, 132), False);
end;

procedure Coin(C: TCanvas; x, y: Integer);
begin
  C.Brush.Style := bsSolid;
  C.Pen.Color := RGB(180, 130, 20);
  C.Brush.Color := RGB(255, 205, 50);
  C.Ellipse(x - 6, y - 6, x + 6, y + 6);
  C.Pen.Color := RGB(200, 150, 30);
  C.Brush.Style := bsClear;
  C.Ellipse(x - 3, y - 3, x + 3, y + 3);
end;

{ ---------------- TMainForm ---------------- }

constructor TMainForm.Create(AOwner: TComponent);
begin
  inherited CreateNew(AOwner);
  ClientWidth := WIN_W;
  ClientHeight := WIN_H;
  Caption := 'Magia i Miecz - obrona królestwa';
  Position := poScreenCenter;
  BorderStyle := bsSingle;
  Color := clBlack;

  FGame := TGame.Create;
  FBuf := TBitmap.Create;
  FBuf.SetSize(WIN_W, WIN_H);
  BuildStatic;

  FHoverC := -1;
  FHoverR := -1;
  FHoverShop := -1;
  FOverlayCount := 0;

  FPB := TPaintBox.Create(Self);
  FPB.Parent := Self;
  FPB.Align := alClient;
  FPB.OnPaint := @PBPaint;
  FPB.OnMouseDown := @PBMouseDown;
  FPB.OnMouseMove := @PBMouseMove;

  FTimer := TTimer.Create(Self);
  FTimer.Interval := 16;
  FTimer.OnTimer := @TimerTick;
  FTimer.Enabled := True;

  OnKeyDown := @FormKeyDown;
  OnKeyPress := @FormKeyPress;
end;

destructor TMainForm.Destroy;
begin
  FTimer.Enabled := False;
  FGame.Free;
  FBack.Free;
  FBuf.Free;
  inherited Destroy;
end;

{ ---------------- statyczne tło ---------------- }

procedure TMainForm.BuildStatic;
var
  C: TCanvas;
  col, r, i, j, x, y, cc, rr, dc, dr: Integer;
  a, b: TCell;
  P: array of Boolean;
  px, py: Integer;
  FP: array[0..2] of TPoint;

  function PathCell(ac, ar: Integer): Boolean;
  begin
    Result := (ac >= 0) and (ac < GRID_W) and (ar >= 0) and (ar < GRID_H)
      and P[ar * GRID_W + ac];
  end;

begin
  FBack := TBitmap.Create;
  FBack.SetSize(MAP_W, MAP_H);
  C := FBack.Canvas;

  { siatka kratek ścieżki }
  SetLength(P, GRID_W * GRID_H);
  FillChar(P[0], SizeOf(Boolean) * Length(P), 0);
  for i := 0 to High(WAYPOINT_CELLS) - 1 do
  begin
    a := WAYPOINT_CELLS[i];
    b := WAYPOINT_CELLS[i + 1];
    cc := a.C;
    rr := a.R;
    if b.C > a.C then dc := 1 else if b.C < a.C then dc := -1 else dc := 0;
    if b.R > a.R then dr := 1 else if b.R < a.R then dr := -1 else dr := 0;
    j := 0;
    while (cc <> b.C) or (rr <> b.R) do
    begin
      if (cc >= 0) and (cc < GRID_W) and (rr >= 0) and (rr < GRID_H) then
        P[rr * GRID_W + cc] := True;
      Inc(cc, dc);
      Inc(rr, dr);
      Inc(j);
      if j > 100 then Break;
    end;
    if (b.C >= 0) and (b.C < GRID_W) and (b.R >= 0) and (b.R < GRID_H) then
      P[b.R * GRID_W + b.C] := True;
  end;

  { trawa }
  C.Brush.Style := bsSolid;
  C.Pen.Style := psClear;
  for r := 0 to GRID_H - 1 do
    for col := 0 to GRID_W - 1 do
    begin
      if (col + r) mod 2 = 0 then
        C.Brush.Color := RGB(106, 168, 79)
      else
        C.Brush.Color := RGB(98, 158, 74);
      C.Rectangle(col * CELL, r * CELL, (col + 1) * CELL - 1, (r + 1) * CELL - 1);
    end;

  { kłępotki trawy }
  C.Pen.Color := RGB(82, 138, 62);
  for r := 0 to GRID_H - 1 do
    for col := 0 to GRID_W - 1 do
      if ((col * 7 + r * 13) mod 11) = 0 then
      begin
        x := col * CELL + 8 + (col * 5) mod (CELL - 14);
        y := r * CELL + 10 + (r * 7) mod (CELL - 16);
        C.MoveTo(x, y);
        C.LineTo(x + 2, y - 5);
        C.MoveTo(x + 4, y);
        C.LineTo(x + 5, y - 4);
      end;

  { ścieżka }
  C.Pen.Style := psSolid;
  C.Brush.Style := bsSolid;
  for r := 0 to GRID_H - 1 do
    for col := 0 to GRID_W - 1 do
      if P[r * GRID_W + col] then
      begin
        C.Brush.Color := RGB(188, 146, 88);
        C.Rectangle(col * CELL, r * CELL, (col + 1) * CELL - 1, (r + 1) * CELL - 1);
      end;

  { krawędzie ścieżki }
  C.Pen.Color := RGB(138, 98, 52);
  C.Brush.Style := bsClear;
  for r := 0 to GRID_H - 1 do
    for col := 0 to GRID_W - 1 do
      if P[r * GRID_W + col] then
      begin
        x := col * CELL;
        y := r * CELL;
        if not PathCell(col, r - 1) then
        begin
          C.MoveTo(x, y);
          C.LineTo(x + CELL, y);
        end;
        if not PathCell(col, r + 1) then
        begin
          C.MoveTo(x, y + CELL - 1);
          C.LineTo(x + CELL, y + CELL - 1);
        end;
        if not PathCell(col - 1, r) then
        begin
          C.MoveTo(x, y);
          C.LineTo(x, y + CELL);
        end;
        if not PathCell(col + 1, r) then
        begin
          C.MoveTo(x + CELL - 1, y);
          C.LineTo(x + CELL - 1, y + CELL);
        end;
      end;

  { kamienie na ścieżce }
  C.Brush.Style := bsSolid;
  C.Pen.Style := psClear;
  C.Brush.Color := RGB(160, 122, 72);
  for r := 0 to GRID_H - 1 do
    for col := 0 to GRID_W - 1 do
      if P[r * GRID_W + col] and (((col * 13 + r * 5) mod 7) = 0) then
      begin
        x := col * CELL + 10 + (col * 3) mod 20;
        y := r * CELL + 12 + (r * 3) mod 18;
        C.Ellipse(x, y, x + 6, y + 4);
      end;
  C.Pen.Style := psSolid;

  { drzewa }
  for i := 0 to High(TREE_CELLS) do
  begin
    x := TREE_CELLS[i].C * CELL + CELL div 2;
    y := TREE_CELLS[i].R * CELL + CELL div 2;
    C.Pen.Style := psClear;
    C.Brush.Color := RGB(110, 78, 48);
    C.Rectangle(x - 3, y + 2, x + 3, y + 16);
    C.Brush.Color := RGB(52, 112, 48);
    C.Ellipse(x - 13, y - 16, x + 13, y + 6);
    C.Brush.Color := RGB(64, 130, 58);
    C.Ellipse(x - 15, y - 8, x + 1, y + 6);
    C.Ellipse(x - 1, y - 10, x + 15, y + 4);
    C.Pen.Style := psSolid;
  end;

  { portal (start wrogów) przy kratce (0,3) }
  px := CELL div 2;
  py := 3 * CELL + CELL div 2;
  C.Pen.Color := RGB(120, 120, 132);
  C.Pen.Width := 3;
  C.Brush.Style := bsClear;
  C.Ellipse(Round(px - 19), Round(py - 23), Round(px + 19), Round(py + 23));
  C.Pen.Width := 1;
  C.Pen.Style := psClear;
  C.Brush.Color := RGB(88, 40, 138);
  C.Ellipse(Round(px - 16), Round(py - 20), Round(px + 16), Round(py + 20));
  C.Brush.Color := RGB(158, 88, 218);
  C.Ellipse(Round(px - 10), Round(py - 13), Round(px + 10), Round(py + 13));
  C.Brush.Color := RGB(228, 190, 255);
  C.Ellipse(Round(px - 4), Round(py - 5), Round(px + 4), Round(py + 5));
  C.Pen.Style := psSolid;

  { zamek (koniec ścieżki, rząd 10) }
  py := 10 * CELL + CELL div 2;
  C.Pen.Style := psClear;
  { baszta }
  C.Brush.Color := RGB(140, 140, 152);
  C.Rectangle(MAP_W - 56, py - 28, MAP_W - 40, py + 34);
  for i := 0 to 1 do
    C.Rectangle(MAP_W - 56 + i * 10, py - 36, MAP_W - 49 + i * 10, py - 28);
  { główny gmach }
  C.Brush.Color := RGB(162, 162, 174);
  C.Rectangle(MAP_W - 44, py - 32, MAP_W, py + 34);
  for i := 0 to 2 do
    C.Rectangle(MAP_W - 42 + i * 15, py - 40, MAP_W - 33 + i * 15, py - 32);
  { brama }
  C.Brush.Color := RGB(74, 52, 34);
  C.Ellipse(MAP_W - 32, py + 2, MAP_W - 12, py + 22);
  C.Rectangle(MAP_W - 32, py + 12, MAP_W - 12, py + 34);
  { flaga }
  C.Pen.Style := psSolid;
  C.Pen.Color := RGB(90, 90, 100);
  C.MoveTo(MAP_W - 22, py - 40);
  C.LineTo(MAP_W - 22, py - 58);
  C.Pen.Style := psClear;
  C.Brush.Color := RGB(220, 60, 60);
  FP[0] := Point(MAP_W - 22, py - 58);
  FP[1] := Point(MAP_W - 6, py - 53);
  FP[2] := Point(MAP_W - 22, py - 48);
  C.Polygon(FP);
  C.Pen.Style := psSolid;
end;

{ ---------------- rysowanie gry ---------------- }

{ ---------------- izometryczne postacie wiez ---------------- }

{ platforma izometryczna - romb z boczna scianka }
procedure IsoPlatform(C: TCanvas; cx, cy: Integer);
var
  P: array[0..3] of TPoint;
begin
  C.Pen.Style := psClear;
  C.Brush.Style := bsSolid;
  { lewa scianka }
  C.Brush.Color := RGB(70, 70, 80);
  P[0] := Point(cx - 16, cy);
  P[1] := Point(cx, cy + 8);
  P[2] := Point(cx, cy + 14);
  P[3] := Point(cx - 16, cy + 6);
  C.Polygon(P);
  { prawa scianka }
  C.Brush.Color := RGB(92, 92, 104);
  P[0] := Point(cx, cy + 8);
  P[1] := Point(cx + 16, cy);
  P[2] := Point(cx + 16, cy + 6);
  P[3] := Point(cx, cy + 14);
  C.Polygon(P);
  { wierzch }
  C.Brush.Color := RGB(122, 122, 136);
  P[0] := Point(cx, cy - 8);
  P[1] := Point(cx + 16, cy);
  P[2] := Point(cx, cy + 8);
  P[3] := Point(cx - 16, cy);
  C.Polygon(P);
  C.Pen.Style := psSolid;
end;

procedure TMainForm.DrawTowerChar(C: TCanvas; cx, cy: Integer; k: TTowerKind;
  lvl: Integer; phase: Double);
var
  col, robe: TColor;
  P4: array[0..3] of TPoint;
  py, by, bob, fr: Integer;
  a, tx, ty: Double;
  i: Integer;
begin
  py := cy + 6;                 { srodek platformy }
  by := py - 2;                 { linia stopek }
  if phase <= 0 then
    bob := Round(Sin(FGame.Time * 2.2 + Ord(k) * 1.7))
  else
    bob := 0;
  Inc(by, bob);
  col := TowerTable[k].Color;
  if phase > 0 then col := Shade(col, 1.2);

  IsoPlatform(C, cx, py);

  C.Brush.Style := bsSolid;
  C.Pen.Style := psSolid;
  case k of
    tkRycerz:
      begin
        { peleryna od lvl 2 }
        if lvl >= 2 then
        begin
          C.Brush.Color := RGB(60, 80, 130);
          P4[0] := Point(cx - 6, by - 13);
          P4[1] := Point(cx + 6, by - 13);
          P4[2] := Point(cx + 7, by);
          P4[3] := Point(cx - 7, by);
          C.Polygon(P4);
        end;
        { nogi }
        C.Brush.Color := Shade(col, 0.55);
        C.Rectangle(cx - 4, by - 4, cx - 1, by);
        C.Rectangle(cx + 1, by - 4, cx + 4, by);
        { korpus }
        C.Brush.Color := col;
        C.Rectangle(cx - 5, by - 14, cx + 5, by - 3);
        { naramienniki od lvl 3 }
        if lvl >= 3 then
        begin
          C.Brush.Color := RGB(200, 205, 220);
          C.Ellipse(cx - 7, by - 15, cx - 2, by - 11);
          C.Ellipse(cx + 2, by - 15, cx + 7, by - 11);
        end;
        { helma z szpara }
        C.Brush.Color := Shade(col, 1.35);
        C.Ellipse(cx - 4, by - 21, cx + 4, by - 13);
        C.Brush.Color := RGB(30, 30, 36);
        C.Rectangle(cx, by - 18, cx + 4, by - 16);
        { pioro od lvl 3 }
        if lvl >= 3 then
        begin
          C.Brush.Color := RGB(220, 70, 70);
          P4[0] := Point(cx, by - 21);
          P4[1] := Point(cx - 2, by - 27);
          P4[2] := Point(cx + 3, by - 26);
          P4[3] := P4[0];
          C.Polygon(P4);
        end;
        { miecz: spoczywa pionowo, atak - ciecie po łuku }
        if phase > 0 then
          a := -2.0 + 3.0 * phase
        else
          a := -0.35;
        C.Pen.Color := RGB(232, 236, 245);
        C.Pen.Width := 2;
        C.MoveTo(cx + 6, by - 11);
        C.LineTo(Round(cx + 6 + Sin(a) * 13), Round(by - 11 - Cos(a) * 13));
        C.Pen.Width := 1;
        C.Pen.Color := RGB(150, 120, 60);
        C.MoveTo(Round(cx + 6 + Cos(a) * 3), Round(by - 11 + Sin(a) * 3));
        C.LineTo(Round(cx + 6 - Cos(a) * 3), Round(by - 11 - Sin(a) * 3));
      end;
    tkBerserk:
      begin
        { nogi }
        C.Brush.Color := RGB(90, 60, 40);
        C.Rectangle(cx - 4, by - 4, cx - 1, by);
        C.Rectangle(cx + 1, by - 4, cx + 4, by);
        { tors }
        C.Brush.Color := RGB(226, 178, 138);
        P4[0] := Point(cx - 6, by - 13);
        P4[1] := Point(cx + 6, by - 13);
        P4[2] := Point(cx + 5, by - 3);
        P4[3] := Point(cx - 5, by - 3);
        C.Polygon(P4);
        { malunek wojowniczy od lvl 3 }
        if lvl >= 3 then
        begin
          C.Pen.Color := RGB(180, 40, 40);
          C.MoveTo(cx - 3, by - 10);
          C.LineTo(cx + 1, by - 6);
          C.MoveTo(cx + 3, by - 10);
          C.LineTo(cx - 1, by - 6);
        end;
        { furo na barkach od lvl 2 }
        if lvl >= 2 then
        begin
          C.Brush.Color := RGB(110, 74, 44);
          P4[0] := Point(cx - 7, by - 14);
          P4[1] := Point(cx + 7, by - 14);
          P4[2] := Point(cx + 4, by - 9);
          P4[3] := Point(cx - 4, by - 9);
          C.Polygon(P4);
        end;
        { glowy; od lvl 3 helma z rogami }
        C.Brush.Color := RGB(226, 178, 138);
        C.Ellipse(cx - 4, by - 20, cx + 4, by - 12);
        if lvl >= 3 then
        begin
          C.Brush.Color := RGB(225, 220, 205);
          P4[0] := Point(cx - 4, by - 18);
          P4[1] := Point(cx - 8, by - 24);
          P4[2] := Point(cx - 2, by - 20);
          P4[3] := P4[0];
          C.Polygon(P4);
          P4[0] := Point(cx + 4, by - 18);
          P4[1] := Point(cx + 8, by - 24);
          P4[2] := Point(cx + 2, by - 20);
          P4[3] := P4[0];
          C.Polygon(P4);
        end;
        { topor: na barku; atak - pelny obrot wokół postaci }
        if phase > 0 then
          a := phase * 2 * Pi - 1.5
        else
          a := -0.9;
        tx := cx + Cos(a) * 12;
        ty := by - 9 + Sin(a) * 12;
        C.Pen.Color := RGB(150, 100, 60);
        C.Pen.Width := 2;
        C.MoveTo(cx, by - 9);
        C.LineTo(Round(tx), Round(ty));
        C.Pen.Width := 1;
        C.Brush.Color := RGB(225, 228, 238);
        C.Pen.Style := psClear;
        P4[0] := Point(Round(tx + Cos(a) * 5), Round(ty + Sin(a) * 5));
        P4[1] := Point(Round(tx + Cos(a) * 5 + Sin(a) * 3),
          Round(ty + Sin(a) * 5 - Cos(a) * 3));
        P4[2] := Point(Round(tx - Cos(a) * 5 + Sin(a) * 3),
          Round(ty - Sin(a) * 5 - Cos(a) * 3));
        P4[3] := Point(Round(tx - Cos(a) * 5), Round(ty - Sin(a) * 5));
        C.Polygon(P4);
        C.Pen.Style := psSolid;
      end;
    tkOgien:
      begin
        { szata }
        robe := col;
        if lvl >= 2 then robe := Shade(col, 0.8);
        C.Brush.Color := robe;
        P4[0] := Point(cx - 4, by - 14);
        P4[1] := Point(cx + 4, by - 14);
        P4[2] := Point(cx + 7, by);
        P4[3] := Point(cx - 7, by);
        C.Polygon(P4);
        { pas od lvl 2 }
        if lvl >= 2 then
        begin
          C.Brush.Color := RGB(120, 40, 20);
          C.Rectangle(cx - 6, by - 8, cx + 6, by - 6);
        end;
        { glowy i kaptur }
        C.Brush.Color := RGB(226, 178, 138);
        C.Ellipse(cx - 3, by - 20, cx + 3, by - 14);
        C.Brush.Color := Shade(robe, 0.7);
        P4[0] := Point(cx - 5, by - 14);
        P4[1] := Point(cx + 5, by - 14);
        P4[2] := Point(cx + 1, by - 24);
        P4[3] := P4[0];
        C.Polygon(P4);
        { korona plomieni od lvl 3 }
        if lvl >= 3 then
        begin
          C.Brush.Color := RGB(255, 200, 60);
          P4[0] := Point(cx - 3, by - 23);
          P4[1] := Point(cx - 1, by - 28);
          P4[2] := Point(cx + 1, by - 23);
          P4[3] := P4[0];
          C.Polygon(P4);
        end;
        { kij; przy ataku kula ognia rosnie }
        C.Pen.Color := RGB(110, 78, 48);
        C.Pen.Style := psSolid;
        C.MoveTo(cx + 7, by);
        C.LineTo(cx + 7, by - 16);
        C.Pen.Style := psClear;
        fr := 2;
        if phase > 0 then fr := Round(2 + 4 * Sin(phase * Pi));
        C.Brush.Color := RGB(255, 130, 25);
        C.Ellipse(cx + 7 - fr, by - 18 - fr, cx + 7 + fr, by - 18 + fr);
        C.Brush.Color := RGB(255, 230, 120);
        C.Ellipse(cx + 6, by - 19, cx + 8, by - 17);
      end;
    tkLod:
      begin
        { szata }
        robe := col;
        if lvl >= 2 then robe := Shade(col, 0.85);
        C.Brush.Color := robe;
        P4[0] := Point(cx - 4, by - 14);
        P4[1] := Point(cx + 4, by - 14);
        P4[2] := Point(cx + 7, by);
        P4[3] := Point(cx - 7, by);
        C.Polygon(P4);
        { bialy brzeg od lvl 2 }
        if lvl >= 2 then
        begin
          C.Brush.Color := RGB(235, 245, 255);
          C.Rectangle(cx - 7, by - 2, cx + 7, by);
        end;
        { glowy i kaptur }
        C.Brush.Color := RGB(226, 178, 138);
        C.Ellipse(cx - 3, by - 20, cx + 3, by - 14);
        C.Brush.Color := Shade(robe, 0.7);
        P4[0] := Point(cx - 5, by - 14);
        P4[1] := Point(cx + 5, by - 14);
        P4[2] := Point(cx + 1, by - 24);
        P4[3] := P4[0];
        C.Polygon(P4);
        { korona lodu od lvl 3 }
        if lvl >= 3 then
        begin
          C.Brush.Color := RGB(210, 240, 255);
          P4[0] := Point(cx - 4, by - 21);
          P4[1] := Point(cx - 2, by - 26);
          P4[2] := Point(cx, by - 21);
          P4[3] := P4[0];
          C.Polygon(P4);
          P4[0] := Point(cx, by - 22);
          P4[1] := Point(cx + 2, by - 27);
          P4[2] := Point(cx + 4, by - 21);
          P4[3] := P4[0];
          C.Polygon(P4);
        end;
        { krystal mrozu; przy ataku rosnie i iskry }
        fr := 2;
        if phase > 0 then fr := Round(3 + 3 * Sin(phase * Pi));
        C.Brush.Color := RGB(190, 235, 255);
        P4[0] := Point(cx + 7, by - 16 - fr);
        P4[1] := Point(cx + 7 + fr, by - 16);
        P4[2] := Point(cx + 7, by - 16 + fr);
        P4[3] := Point(cx + 7 - fr, by - 16);
        C.Polygon(P4);
        if phase > 0 then
        begin
          C.Pen.Color := RGB(240, 250, 255);
          C.Pen.Style := psSolid;
          C.MoveTo(cx + 7 - fr - 2, by - 16);
          C.LineTo(cx + 7 - fr - 5, by - 16);
          C.MoveTo(cx + 7 + fr + 2, by - 16);
          C.LineTo(cx + 7 + fr + 5, by - 16);
          C.Pen.Style := psClear;
        end;
      end;
    tkArch:
      begin
        { szata }
        robe := col;
        C.Brush.Color := robe;
        P4[0] := Point(cx - 4, by - 14);
        P4[1] := Point(cx + 4, by - 14);
        P4[2] := Point(cx + 7, by);
        P4[3] := Point(cx - 7, by);
        C.Polygon(P4);
        { zlote lamowanie od lvl 2 }
        if lvl >= 2 then
        begin
          C.Brush.Color := RGB(240, 210, 110);
          C.Rectangle(cx - 7, by - 2, cx + 7, by);
        end;
        { glowy; od lvl 3 dluga broda }
        C.Brush.Color := RGB(226, 178, 138);
        C.Ellipse(cx - 3, by - 20, cx + 3, by - 14);
        if lvl >= 3 then
        begin
          C.Brush.Color := RGB(235, 235, 240);
          P4[0] := Point(cx - 3, by - 15);
          P4[1] := Point(cx + 3, by - 15);
          P4[2] := Point(cx, by - 8);
          P4[3] := P4[0];
          C.Polygon(P4);
        end;
        { szeroki kaptur }
        C.Brush.Color := Shade(robe, 0.75);
        C.Ellipse(cx - 7, by - 17, cx + 7, by - 12);
        P4[0] := Point(cx - 4, by - 15);
        P4[1] := Point(cx + 4, by - 15);
        P4[2] := Point(cx + 1, by - 26);
        P4[3] := P4[0];
        C.Polygon(P4);
        { gwiazda na piersi od lvl 3 }
        if lvl >= 3 then
        begin
          C.Brush.Color := RGB(255, 230, 90);
          C.Ellipse(cx - 2, by - 11, cx + 2, by - 7);
        end;
        { kij z kula; przy ataku bolajka }
        C.Pen.Color := RGB(110, 78, 48);
        C.Pen.Style := psSolid;
        C.MoveTo(cx + 7, by);
        C.LineTo(cx + 7, by - 18);
        C.Brush.Color := RGB(220, 170, 255);
        C.Ellipse(cx + 5, by - 22, cx + 9, by - 18);
        if phase > 0 then
        begin
          C.Pen.Color := RGB(255, 250, 190);
          C.Pen.Width := 2;
          C.MoveTo(cx + 7, by - 22);
          C.LineTo(cx + 10, by - 26);
          C.LineTo(cx + 4, by - 29);
          C.LineTo(cx + 7, by - 30);
          C.Pen.Width := 1;
        end;
      end;
  end;

  { pipski poziomu na przedniej krawedzi platformy }
  C.Pen.Style := psClear;
  C.Brush.Color := RGB(255, 215, 70);
  for i := 1 to lvl do
    C.Ellipse(cx - 9 + i * 7, py + 9, cx - 5 + i * 7, py + 13);
  C.Brush.Style := bsClear;
end;

procedure TMainForm.DrawTower(C: TCanvas; t: TTower);
var
  cx, cy: Integer;
begin
  cx := Round(t.X);
  cy := Round(t.Y);
  if t.AttackAnim > 0 then
    DrawTowerChar(C, cx, cy, t.Kind, t.Level, 1 - t.AttackAnim / 0.25)
  else
    DrawTowerChar(C, cx, cy, t.Kind, t.Level, 0);
  if FGame.SelectedTower = t then
  begin
    C.Pen.Color := RGB(255, 255, 255);
    C.Pen.Width := 2;
    C.Brush.Style := bsClear;
    C.RoundRect(cx - 18, cy - 18, cx + 18, cy + 18, 7, 7);
    C.Pen.Width := 1;
  end;
end;

procedure TMainForm.DrawEnemy(C: TCanvas; e: TEnemy);
var
  info: TEnemyInfo;
  x, y, r, er, pr, ex, ey, bw, bx, by, i2: Integer;
  col, dark, light, col2: TColor;
  p: Double;
  TP: array[0..3] of TPoint;
  sx, sy: Integer;
begin
  info := EnemyInfo(e.Kind);
  x := Round(e.X);
  y := Round(e.Y);
  r := Round(e.Radius);
  col := info.Color;
  dark := Shade(col, 0.55);
  light := Shade(col, 1.4);

  C.Pen.Style := psSolid;
  C.Pen.Color := dark;
  C.Brush.Style := bsSolid;
  C.Brush.Color := col;

  case e.Kind of
    ecSmok:
      begin
        { skrzydła }
        C.Brush.Color := dark;
        TP[0] := Point(x - r - 12, y - 8);
        TP[1] := Point(x - r + 2, y - 14);
        TP[2] := Point(x - r + 2, y + 8);
        TP[3] := TP[0];
        C.Polygon(TP);
        TP[0] := Point(x + r + 12, y - 8);
        TP[1] := Point(x + r - 2, y - 14);
        TP[2] := Point(x + r - 2, y + 8);
        TP[3] := TP[0];
        C.Polygon(TP);
        C.Brush.Color := col;
        C.Ellipse(x - r, y - r, x + r, y + r);
        { rogi }
        C.Brush.Color := RGB(240, 230, 208);
        TP[0] := Point(x - r + 6, y - r + 4);
        TP[1] := Point(x - r - 1, y - r - 8);
        TP[2] := Point(x - r + 11, y - r + 1);
        TP[3] := TP[0];
        C.Polygon(TP);
        TP[0] := Point(x + r - 6, y - r + 4);
        TP[1] := Point(x + r + 1, y - r - 8);
        TP[2] := Point(x + r - 11, y - r + 1);
        TP[3] := TP[0];
        C.Polygon(TP);
      end;
    ecCien:
      begin
        C.Brush.Color := light;
        C.Ellipse(x - r, y - r, x + r, y + r);
        { ogonek ducha }
        TP[0] := Point(x - r + 3, y + r - 5);
        TP[1] := Point(x, y + r + 9);
        TP[2] := Point(x + r - 3, y + r - 5);
        TP[3] := TP[0];
        C.Polygon(TP);
      end;
    ecWilk:
      begin
        C.Ellipse(x - r, y - r, x + r, y + r);
        { uszy }
        C.Brush.Color := dark;
        TP[0] := Point(x - r + 3, y - r + 5);
        TP[1] := Point(x - r + 1, y - r - 6);
        TP[2] := Point(x - r + 9, y - r + 1);
        TP[3] := TP[0];
        C.Polygon(TP);
        TP[0] := Point(x + r - 3, y - r + 5);
        TP[1] := Point(x + r - 1, y - r - 6);
        TP[2] := Point(x + r - 9, y - r + 1);
        TP[3] := TP[0];
        C.Polygon(TP);
        { pysk }
        C.Brush.Color := light;
        sx := x + Round(Cos(e.Angle) * r * 0.85);
        sy := y + Round(Sin(e.Angle) * r * 0.85);
        C.Ellipse(sx - 5, sy - 3, sx + 5, sy + 4);
        C.Pen.Style := psClear;
        C.Brush.Color := clBlack;
        C.Ellipse(sx - 1, sy - 1, sx + 2, sy + 2);
        C.Pen.Style := psSolid;
      end;
    ecTrol:
      begin
        C.Ellipse(x - r, y - r, x + r, y + r);
        C.Brush.Color := light;
        C.Ellipse(x - Round(r * 0.55), y, x + Round(r * 0.55),
          y + Round(r * 0.85));
        C.Brush.Color := dark;
        TP[0] := Point(x - r + 4, y - r + 4);
        TP[1] := Point(x - r - 2, y - r - 4);
        TP[2] := Point(x - r + 10, y - r);
        TP[3] := TP[0];
        C.Polygon(TP);
        TP[0] := Point(x + r - 4, y - r + 4);
        TP[1] := Point(x + r + 2, y - r - 4);
        TP[2] := Point(x + r - 10, y - r);
        TP[3] := TP[0];
        C.Polygon(TP);
      end;
    ecOrk:
      begin
        C.Ellipse(x - r, y - r, x + r, y + r);
        { kły }
        C.Pen.Style := psClear;
        C.Brush.Color := RGB(245, 245, 232);
        TP[0] := Point(x - 6, y + Round(r * 0.45));
        TP[1] := Point(x - 3, y + r + 3);
        TP[2] := Point(x - 1, y + Round(r * 0.5));
        TP[3] := TP[0];
        C.Polygon(TP);
        TP[0] := Point(x + 6, y + Round(r * 0.45));
        TP[1] := Point(x + 3, y + r + 3);
        TP[2] := Point(x + 1, y + Round(r * 0.5));
        TP[3] := TP[0];
        C.Polygon(TP);
        C.Pen.Style := psSolid;
      end;
    ecGoblin:
      begin
        C.Ellipse(x - r, y - r, x + r, y + r);
        { ostre uszy }
        C.Brush.Color := dark;
        TP[0] := Point(x - r + 3, y - r + 6);
        TP[1] := Point(x - r - 6, y - r - 2);
        TP[2] := Point(x - r + 8, y - r + 1);
        TP[3] := TP[0];
        C.Polygon(TP);
        TP[0] := Point(x + r - 3, y - r + 6);
        TP[1] := Point(x + r + 6, y - r - 2);
        TP[2] := Point(x + r - 8, y - r + 1);
        TP[3] := TP[0];
        C.Polygon(TP);
      end;
  end;

  { oczy }
  er := Max(2, Round(r * 0.20));
  pr := Max(1, er div 2);
  ex := x + Round(Cos(e.Angle) * r * 0.35);
  ey := y + Round(Sin(e.Angle) * r * 0.35) - Round(r * 0.15);
  C.Pen.Style := psClear;
  C.Brush.Color := RGB(255, 255, 255);
  C.Ellipse(ex - Round(r * 0.38) - er, ey - er,
    ex - Round(r * 0.38) + er, ey + er);
  C.Ellipse(ex + Round(r * 0.38) - er, ey - er,
    ex + Round(r * 0.38) + er, ey + er);
  C.Brush.Color := clBlack;
  C.Ellipse(ex - Round(r * 0.38) - pr, ey - pr,
    ex - Round(r * 0.38) + pr, ey + pr);
  C.Ellipse(ex + Round(r * 0.38) - pr, ey - pr,
    ex + Round(r * 0.38) + pr, ey + pr);

  { statusy }
  if e.SlowTime > 0 then
  begin
    C.Pen.Color := RGB(140, 210, 255);
    C.Pen.Width := 2;
    C.Brush.Style := bsClear;
    C.Ellipse(x - r - 3, y - r - 3, x + r + 3, y + r + 3);
    C.Pen.Width := 1;
    C.Brush.Style := bsSolid;
  end;
  if e.BurnTime > 0 then
  begin
    i2 := Round(1.5 * Sin(FGame.Time * 18 + e.Dist));
    C.Pen.Style := psClear;
    C.Brush.Color := RGB(255, 140, 25);
    TP[0] := Point(x, y - r - 8 + i2);
    TP[1] := Point(x - 4, y - r - 1 + i2);
    TP[2] := Point(x + 4, y - r - 1 + i2);
    TP[3] := TP[0];
    C.Polygon(TP);
    C.Brush.Color := RGB(255, 230, 120);
    TP[0] := Point(x, y - r - 5 + i2);
    TP[1] := Point(x - 2, y - r - 1 + i2);
    TP[2] := Point(x + 2, y - r - 1 + i2);
    TP[3] := TP[0];
    C.Polygon(TP);
    C.Pen.Style := psSolid;
  end;

  { pasek zdrowia }
  if e.Hp < e.MaxHp then
  begin
    bw := r * 2 + 8;
    bx := x - bw div 2;
    by := y - r - 11;
    C.Pen.Style := psClear;
    C.Brush.Color := RGB(28, 28, 28);
    C.Rectangle(bx - 1, by - 1, bx + bw + 1, by + 6);
    p := e.Hp / e.MaxHp;
    if p > 0.6 then
      col2 := RGB(90, 220, 90)
    else if p > 0.3 then
      col2 := RGB(250, 210, 60)
    else
      col2 := RGB(240, 70, 70);
    C.Brush.Color := col2;
    C.Rectangle(bx, by, bx + Max(1, Round(bw * p)), by + 5);
    C.Pen.Style := psSolid;
  end;
end;

procedure TMainForm.DrawEffect(C: TCanvas; ef: TEffect);
var
  p: Double;
  rad: Integer;
  a0: Double;
  k: Integer;
  ang, ln: Double;
begin
  p := ef.Age / ef.Life;
  if p > 1 then p := 1;
  C.Brush.Style := bsClear;
  case ef.Kind of
    efSlash:
      begin
        a0 := -0.9 + p * 2.4;
        C.Pen.Color := RGB(240, 245, 255);
        C.Pen.Width := 3;
        ArcStroke(C, ef.X, ef.Y, 15, a0, a0 + 1.3);
        C.Pen.Color := RGB(170, 200, 250);
        C.Pen.Width := 1;
        ArcStroke(C, ef.X, ef.Y, 10, a0 + 0.2, a0 + 1.1);
      end;
    efSpin:
      begin
        rad := Round(10 + p * 46);
        C.Pen.Color := RGB(255, 150, 50);
        C.Pen.Width := 3;
        C.Ellipse(Round(ef.X) - rad, Round(ef.Y) - rad,
          Round(ef.X) + rad, Round(ef.Y) + rad);
        C.Pen.Color := RGB(255, 225, 120);
        C.Pen.Width := 2;
        C.Ellipse(Round(ef.X) - rad div 2, Round(ef.Y) - rad div 2,
          Round(ef.X) + rad div 2, Round(ef.Y) + rad div 2);
        C.Pen.Width := 1;
      end;
    efExplosion:
      begin
        rad := Round(8 + p * 26);
        C.Brush.Style := bsSolid;
        C.Pen.Style := psClear;
        C.Brush.Color := RGB(255, 110, 20);
        C.Ellipse(Round(ef.X) - rad, Round(ef.Y) - rad,
          Round(ef.X) + rad, Round(ef.Y) + rad);
        C.Brush.Color := RGB(255, 220, 90);
        C.Ellipse(Round(ef.X) - rad div 2, Round(ef.Y) - rad div 2,
          Round(ef.X) + rad div 2, Round(ef.Y) + rad div 2);
        C.Pen.Style := psSolid;
      end;
    efBeam:
      begin
        C.Pen.Color := RGB(190, 120, 255);
        C.Pen.Width := 4;
        BeamLine(C, ef.X, ef.Y, ef.X2, ef.Y2, ef.X * 0.13 + ef.Y * 0.07);
        C.Pen.Color := RGB(255, 255, 255);
        C.Pen.Width := 2;
        BeamLine(C, ef.X, ef.Y, ef.X2, ef.Y2, ef.X * 0.13 + ef.Y * 0.07);
        C.Pen.Width := 1;
        rad := Round(7 * (1 - p)) + 2;
        C.Brush.Style := bsSolid;
        C.Brush.Color := RGB(240, 220, 255);
        C.Ellipse(Round(ef.X2) - rad, Round(ef.Y2) - rad,
          Round(ef.X2) + rad, Round(ef.Y2) + rad);
      end;
    efText:
      begin
        C.Font.Name := 'Segoe UI';
        C.Font.Size := 10;
        C.Font.Style := [fsBold];
        C.Font.Color := RGB(20, 20, 20);
        C.TextOut(Round(ef.X) - C.TextWidth(ef.Text) div 2 + 1,
          Round(ef.Y - p * 26) + 1, ef.Text);
        C.Font.Color := ef.Color;
        C.TextOut(Round(ef.X) - C.TextWidth(ef.Text) div 2,
          Round(ef.Y - p * 26), ef.Text);
        C.Font.Style := [];
      end;
    efPuff:
      begin
        rad := Round(4 + p * 14);
        C.Pen.Color := RGB(235, 235, 235);
        C.Pen.Width := 2;
        C.Ellipse(Round(ef.X) - rad, Round(ef.Y) - rad,
          Round(ef.X) + rad, Round(ef.Y) + rad);
        C.Pen.Width := 1;
      end;
    efIce:
      begin
        C.Pen.Color := RGB(170, 225, 255);
        C.Pen.Width := 2;
        for k := 0 to 5 do
        begin
          ang := k * Pi / 3 + 0.3;
          ln := 6 + p * 10;
          C.MoveTo(Round(ef.X), Round(ef.Y));
          C.LineTo(Round(ef.X + Cos(ang) * ln), Round(ef.Y + Sin(ang) * ln));
        end;
        C.Pen.Width := 1;
        C.Brush.Style := bsSolid;
        C.Brush.Color := RGB(240, 250, 255);
        C.Ellipse(Round(ef.X) - 2, Round(ef.Y) - 2,
          Round(ef.X) + 2, Round(ef.Y) + 2);
      end;
    efHit:
      begin
        C.Pen.Color := ef.Color;
        C.Pen.Width := 2;
        for k := 0 to 2 do
        begin
          ang := 0.5 + k * 2.1;
          ln := 3 + p * 9;
          C.MoveTo(Round(ef.X + Cos(ang) * 3), Round(ef.Y + Sin(ang) * 3));
          C.LineTo(Round(ef.X + Cos(ang) * ln), Round(ef.Y + Sin(ang) * ln));
        end;
        C.Pen.Width := 1;
      end;
  end;
  C.Brush.Style := bsClear;
end;

procedure TMainForm.DrawMap(C: TCanvas);
var
  i, n, j: Integer;
  arr: array of TEnemy;
  e: TEnemy;
  t: TTower;
  p: TProjectile;
  valid: Boolean;
  col: TColor;
  cc: TPathPoint;
  IP: array[0..3] of TPoint;
begin
  { podświetlenie kratki pod budowę }
  if FGame.HasBuild and (FHoverC >= 0) then
  begin
    valid := FGame.CanBuild(FHoverC, FHoverR);
    if valid then
      col := RGB(140, 255, 140)
    else
      col := RGB(255, 100, 100);
    C.Pen.Color := col;
    C.Pen.Width := 2;
    C.Brush.Style := bsClear;
    C.Rectangle(FHoverC * CELL, FHoverR * CELL,
      (FHoverC + 1) * CELL - 1, (FHoverR + 1) * CELL - 1);
    cc := CellCenter(FHoverC, FHoverR);
    C.Pen.Color := Shade(col, 0.8);
    C.Pen.Style := psDash;
    C.Ellipse(Round(cc.X - TowerInfo(FGame.BuildKind).Range),
      Round(cc.Y - TowerInfo(FGame.BuildKind).Range),
      Round(cc.X + TowerInfo(FGame.BuildKind).Range),
      Round(cc.Y + TowerInfo(FGame.BuildKind).Range));
    C.Pen.Style := psSolid;
    C.Pen.Width := 1;
  end;

  { zasięg wybranej wieży }
  t := FGame.SelectedTower;
  if t <> nil then
  begin
    C.Pen.Color := RGB(255, 220, 80);
    C.Pen.Width := 2;
    C.Brush.Style := bsClear;
    C.Ellipse(Round(t.X - t.Range), Round(t.Y - t.Range),
      Round(t.X + t.Range), Round(t.Y + t.Range));
    C.Pen.Width := 1;
    C.Rectangle(t.Col * CELL, t.Row * CELL,
      (t.Col + 1) * CELL - 1, (t.Row + 1) * CELL - 1);
  end;

  { wieże }
  for i := 0 to FGame.TowerCount - 1 do
    DrawTower(C, FGame.GetTower(i));

  { wrogowie sortowani po Y }
  n := FGame.EnemyCount;
  SetLength(arr, n);
  for i := 0 to n - 1 do
    arr[i] := FGame.EnemyAt(i);
  for i := 1 to n - 1 do
  begin
    e := arr[i];
    j := i - 1;
    while (j >= 0) and (arr[j].Y > e.Y) do
    begin
      arr[j + 1] := arr[j];
      Dec(j);
    end;
    arr[j + 1] := e;
  end;
  for i := 0 to n - 1 do
    DrawEnemy(C, arr[i]);

  { pociski }
  C.Brush.Style := bsSolid;
  C.Pen.Style := psClear;
  for i := 0 to FGame.ProjCount - 1 do
  begin
    p := FGame.ProjAt(i);
    if p.Dead then Continue;
    if p.Kind = tkOgien then
    begin
      C.Brush.Color := RGB(255, 150, 40);
      C.Ellipse(Round(p.X) - 6, Round(p.Y) - 6, Round(p.X) + 6, Round(p.Y) + 6);
      C.Brush.Color := RGB(255, 235, 130);
      C.Ellipse(Round(p.X) - 3, Round(p.Y) - 3, Round(p.X) + 3, Round(p.Y) + 3);
    end
    else
    begin
      C.Brush.Color := RGB(160, 220, 255);
      IP[0] := Point(Round(p.X), Round(p.Y) - 6);
      IP[1] := Point(Round(p.X) + 4, Round(p.Y));
      IP[2] := Point(Round(p.X), Round(p.Y) + 6);
      IP[3] := Point(Round(p.X) - 4, Round(p.Y));
      C.Polygon(IP);
    end;
  end;
  C.Pen.Style := psSolid;

  { efekty }
  for i := 0 to FGame.EffectCount - 1 do
    DrawEffect(C, FGame.EffectAt(i));
  C.Brush.Style := bsClear;
end;

{ ---------------- panel boczny ---------------- }

procedure TMainForm.DrawPanel(C: TCanvas);
var
  k: Integer;
  info: TTowerInfo;
  R: TRect;
  sel, hov, afford: Boolean;
  t: TTower;
  cost: Integer;
  sy: Integer;
  waveTxt: string;
begin
  C.Brush.Style := bsSolid;
  C.Pen.Style := psSolid;
  C.Brush.Color := RGB(38, 38, 46);
  C.Rectangle(MAP_W, 0, WIN_W, WIN_H);
  C.Pen.Color := RGB(18, 18, 24);
  C.Pen.Width := 2;
  C.Line(MAP_W + 1, 0, MAP_W + 1, WIN_H);
  C.Pen.Width := 1;

  Txt(C, PX0, 10, 'MAGIA I MIECZ', 14, RGB(245, 220, 150), True);
  Txt(C, PX0, 29, 'Broń biała i magia bronią królestwa', 8,
    RGB(168, 168, 178), False);

  { statystyki }
  sy := 44;
  Coin(C, PX0 + 7, sy + 6);
  Txt(C, PX0 + 18, sy, Format('Złoto: %d', [FGame.Gold]), 10,
    RGB(255, 225, 120), True);
  Inc(sy, 19);
  if FGame.Wave > MAX_WAVE then
    waveTxt := Format('Fala: %d (nieskończona)', [FGame.Wave])
  else
    waveTxt := Format('Fala: %d/%d', [FGame.Wave, MAX_WAVE]);
  Txt(C, PX0, sy, waveTxt, 10, RGB(170, 210, 255), True);
  Inc(sy, 19);
  if FGame.WaveActive then
    Txt(C, PX0, sy, 'Wrogowie: ' + IntS(FGame.WaveRemaining), 10,
      RGB(255, 190, 120), False)
  else
    Txt(C, PX0, sy, 'Wrogowie: -', 10, RGB(150, 150, 160), False);
  Inc(sy, 19);
  Txt(C, PX0, sy, 'Punkty: ' + IntS(FGame.Score), 10,
    RGB(200, 200, 210), False);

  { separator }
  C.Pen.Color := RGB(70, 70, 82);
  C.Line(PX0, 142, PX1, 142);

  Txt(C, PX0, 147, 'Wieże (klawisze 1-5):', 10, RGB(225, 225, 235), True);

  { sklep }
  for k := 0 to Ord(tkArch) do
  begin
    info := TowerInfo(TTowerKind(k));
    R := RShop(k);
    sel := FGame.HasBuild and (FGame.BuildKind = TTowerKind(k));
    hov := FHoverShop = k;
    afford := FGame.Gold >= info.Cost;
    C.Brush.Style := bsSolid;
    if sel then
      C.Brush.Color := RGB(62, 84, 118)
    else if hov then
      C.Brush.Color := RGB(52, 52, 62)
    else
      C.Brush.Color := RGB(46, 46, 56);
    C.Pen.Color := RGB(84, 88, 104);
    C.RoundRect(R.Left, R.Top, R.Right, R.Bottom, 6, 6);
    if sel then
    begin
      C.Pen.Color := RGB(140, 180, 240);
      C.RoundRect(R.Left, R.Top, R.Right, R.Bottom, 6, 6);
    end;
    DrawTowerChar(C, R.Left + 22, (R.Top + R.Bottom) div 2, TTowerKind(k), 1, 0);
    Txt(C, R.Left + 44, R.Top + 4, info.Name, 10, RGB(235, 235, 242), sel);
    { koszt }
    Coin(C, R.Right - 46, R.Top + 11);
    if afford then
      Txt(C, R.Right - 36, R.Top + 5, IntS(info.Cost), 9,
        RGB(255, 225, 120), False)
    else
      Txt(C, R.Right - 36, R.Top + 5, IntS(info.Cost), 9,
        RGB(255, 110, 110), False);
    { opis }
    WrapText(C, R.Left + 44, R.Top + 19, R.Right - R.Left - 50, info.Desc, 8,
      RGB(165, 165, 178));
    Txt(C, R.Right - 12, R.Bottom - 13, IntS(k + 1), 7,
      RGB(130, 130, 142), False);
  end;

  { separator }
  C.Pen.Color := RGB(70, 70, 82);
  C.Line(PX0, 400, PX1, 400);

  { informacje o wybranej / budowanej wieży }
  t := FGame.SelectedTower;
  if t <> nil then
  begin
    info := TowerInfo(t.Kind);
    Txt(C, PX0, 404, info.Name + ' - poziom ' + IntS(t.Level), 10,
      RGB(245, 225, 150), True);
    Txt(C, PX0, 421,
      Format('Obrażenia: %d   Zasięg: %d', [t.Damage, Round(t.Range)]),
      9, RGB(212, 212, 222), False);
    Txt(C, PX0, 435,
      Format('Atak co: %.2f s   Sprzedaż: %d', [t.CooldownMax, t.SellValue]),
      9, RGB(212, 212, 222), False);
    cost := t.UpgradeCost;
    if cost < 0 then
      DrawButton(C, RUpg, 'Poziom maksymalny', False, False)
    else
      DrawButton(C, RUpg, 'Ulepsz (' + IntS(cost) + ')',
        FGame.Gold >= cost, False);
    DrawButton(C, RSell, 'Sprzedaj (+' + IntS(t.SellValue) + ')',
      True, False);
  end
  else if FGame.HasBuild then
  begin
    info := TowerInfo(FGame.BuildKind);
    Txt(C, PX0, 404, 'Budujesz: ' + info.Name, 10, RGB(180, 220, 255), True);
    WrapText(C, PX0, 420, PX1 - PX0, info.Desc, 8, RGB(190, 190, 202));
    Txt(C, PX0, 452, 'Kliknij na mapie, aby postawić. PPM - anuluj.', 8,
      RGB(150, 150, 162), False);
    DrawButton(C, RUpg, 'Ulepsz (-)', False, False);
    DrawButton(C, RSell, 'Sprzedaj (-)', False, False);
  end
  else
  begin
    Txt(C, PX0, 404, 'Wybierz wieżę z listy lub', 9, RGB(192, 192, 204), False);
    Txt(C, PX0, 418, 'kliknij wieżę na mapie.', 9, RGB(192, 192, 204), False);
    Txt(C, PX0, 436, 'SPACJA - pauza,   F - prędkość,', 8,
      RGB(150, 150, 162), False);
    Txt(C, PX0, 448, 'ENTER - nowa fala,   1-5 - budowa.', 8,
      RGB(150, 150, 162), False);
    DrawButton(C, RUpg, 'Ulepsz (-)', False, False);
    DrawButton(C, RSell, 'Sprzedaj (-)', False, False);
  end;

  { separator }
  C.Pen.Color := RGB(70, 70, 82);
  C.Line(PX0, 504, PX1, 504);

  { przyciski główne }
  if FGame.WaveActive then
    DrawButton(C, RStart, 'Fala w toku...', False, False)
  else
    DrawButton(C, RStart,
      'Start fali ' + IntS(FGame.Wave + 1) + '  [ENTER]',
      not FGame.GameOver and not FGame.Victory, False);

  if FGame.Paused then
    DrawButton(C, RPause, 'Wznów [SPACJA]',
      not FGame.GameOver and not FGame.Victory, True)
  else
    DrawButton(C, RPause, 'Pauza [SPACJA]',
      not FGame.GameOver and not FGame.Victory, False);

  if FGame.SpeedUp then
    DrawButton(C, RSpeed, 'Prędkość: 2x [F]',
      not FGame.GameOver and not FGame.Victory, True)
  else
    DrawButton(C, RSpeed, 'Prędkość: 1x [F]',
      not FGame.GameOver and not FGame.Victory, False);

  { komunikat }
  if (FGame.MessageTime > 0) and (FGame.Message <> '') then
    WrapText(C, PX0, 580, PX1 - PX0, FGame.Message, 9, RGB(255, 235, 160));
end;

{ ---------------- nakładki (koniec / zwycięstwo / pauza) ---------------- }

procedure TMainForm.DrawOverlay(C: TCanvas);
var
  cx, cy: Integer;
  R: TRect;
begin
  FOverlayCount := 0;

  if FGame.Paused and (not FGame.GameOver) and (not FGame.Victory) then
  begin
    C.Brush.Style := bsSolid;
    C.Pen.Style := psSolid;
    C.Brush.Color := RGB(28, 28, 36);
    C.Pen.Color := RGB(245, 220, 150);
    C.RoundRect(MAP_W div 2 - 60, 8, MAP_W div 2 + 60, 40, 8, 8);
    TxtCenterMap(C, 15, 'PAUZA', 14, RGB(245, 220, 150), True);
    Exit;
  end;

  if not FGame.GameOver and not FGame.Victory then Exit;

  cx := WIN_W div 2;
  cy := MAP_H div 2;
  C.Brush.Style := bsSolid;
  C.Pen.Style := psSolid;
  C.Brush.Color := RGB(28, 28, 36);
  C.Pen.Color := RGB(245, 220, 150);
  C.Pen.Width := 2;
  C.RoundRect(cx - 230, cy - 120, cx + 230, cy + 120, 14, 14);
  C.Pen.Width := 1;

  if FGame.GameOver then
  begin
    TxtCenterMap(C, cy - 100, 'KONIEC GRY', 22, RGB(255, 110, 110), True, cx);
    TxtCenterMap(C, cy - 64, Format('Przetrwałeś fal: %d', [FGame.Wave]), 12,
      RGB(225, 225, 235), False, cx);
    TxtCenterMap(C, cy - 42, 'Pokonani wrogowie: ' + IntS(FGame.Kills), 12,
      RGB(225, 225, 235), False, cx);
    TxtCenterMap(C, cy - 20,
      Format('Za wrogów: %d   Bonusy fal: %d',
        [FGame.ScoreKills, FGame.ScoreWaves]), 11, RGB(190, 190, 202), False, cx);
    TxtCenterMap(C, cy + 6, 'PUNKTY: ' + IntS(FGame.Score), 16,
      RGB(255, 220, 80), True, cx);
    R.Left := cx - 90; R.Top := cy + 48; R.Right := cx + 90; R.Bottom := cy + 82;
    DrawButton(C, R, 'Zagraj ponownie', True, True);
    FOverlayBtns[0] := R;
    FOverlayCount := 1;
  end
  else
  begin
    TxtCenterMap(C, cy - 100, 'ZWYCIĘSTWO!', 22, RGB(140, 255, 140), True, cx);
    TxtCenterMap(C, cy - 64, Format('Ukończono fal: %d', [MAX_WAVE]), 12,
      RGB(225, 225, 235), False, cx);
    TxtCenterMap(C, cy - 42, 'Pokonani wrogowie: ' + IntS(FGame.Kills), 12,
      RGB(225, 225, 235), False, cx);
    TxtCenterMap(C, cy - 20,
      Format('Za wrogów: %d   Bonusy fal: %d',
        [FGame.ScoreKills, FGame.ScoreWaves]), 11, RGB(190, 190, 202), False, cx);
    TxtCenterMap(C, cy + 6, 'PUNKTY: ' + IntS(FGame.Score), 16,
      RGB(255, 220, 80), True, cx);
    R.Left := cx - 215; R.Top := cy + 48; R.Right := cx - 10; R.Bottom := cy + 82;
    DrawButton(C, R, 'Zagraj ponownie', True, False);
    FOverlayBtns[0] := R;
    R.Left := cx + 10; R.Top := cy + 48; R.Right := cx + 215; R.Bottom := cy + 82;
    DrawButton(C, R, 'Graj dalej (endless)', True, True);
    FOverlayBtns[1] := R;
    FOverlayCount := 2;
  end;
end;

{ ---------------- ramka ---------------- }

procedure TMainForm.RenderFrame;
var
  C: TCanvas;
begin
  C := FBuf.Canvas;
  C.Draw(0, 0, FBack);
  DrawMap(C);
  DrawPanel(C);
  DrawOverlay(C);
  FPB.Canvas.Draw(0, 0, FBuf);
end;

procedure TMainForm.PBPaint(Sender: TObject);
begin
  RenderFrame;
end;

procedure TMainForm.TimerTick(Sender: TObject);
begin
  FGame.Update((1 / 60) * (1 + Ord(FGame.SpeedUp)));
  FPB.Invalidate;
end;

{ ---------------- wejście ---------------- }

procedure TMainForm.HandleMapClick(X, Y: Integer);
var
  c, r: Integer;
  tw: TTower;
begin
  if FGame.GameOver or FGame.Victory then Exit;
  if not FGame.CellAt(X, Y, c, r) then Exit;
  tw := FGame.TowerAt(c, r);
  if tw <> nil then
  begin
    FGame.SelectedTower := tw;
    FGame.HasBuild := False;
  end
  else if FGame.HasBuild then
    FGame.PlaceTower(FGame.BuildKind, c, r)
  else
    FGame.SelectedTower := nil;
end;

procedure TMainForm.HandlePanelClick(X, Y: Integer);
var
  k: Integer;
begin
  if FGame.GameOver or FGame.Victory then Exit;

  if InRect(X, Y, RStart) then
    FGame.StartNextWave
  else if InRect(X, Y, RPause) then
    FGame.Paused := not FGame.Paused
  else if InRect(X, Y, RSpeed) then
    FGame.SpeedUp := not FGame.SpeedUp
  else if InRect(X, Y, RUpg) then
    FGame.UpgradeSelected
  else if InRect(X, Y, RSell) then
    FGame.SellSelected
  else
    for k := 0 to Ord(tkArch) do
      if InRect(X, Y, RShop(k)) then
      begin
        FGame.HasBuild := True;
        FGame.BuildKind := TTowerKind(k);
        FGame.SelectedTower := nil;
        Exit;
      end;
end;

procedure TMainForm.PBMouseDown(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
var
  k: Integer;
begin
  { przyciski nakładek - priorytet, działają w każdej części okna }
  if (Button = mbLeft) and (FOverlayCount > 0) then
    for k := 0 to FOverlayCount - 1 do
      if InRect(X, Y, FOverlayBtns[k]) then
      begin
        if FGame.GameOver or (k = 0) then
          FGame.Reset
        else
          FGame.ContinueEndless;
        Exit;
      end;

  if Button = mbRight then
  begin
    FGame.HasBuild := False;
    FGame.SelectedTower := nil;
    Exit;
  end;
  if Button <> mbLeft then Exit;
  if X >= MAP_W then
    HandlePanelClick(X, Y)
  else
    HandleMapClick(X, Y);
end;

procedure TMainForm.PBMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
var
  k: Integer;
begin
  FPB.Cursor := crDefault;
  for k := 0 to FOverlayCount - 1 do
    if InRect(X, Y, FOverlayBtns[k]) then
      FPB.Cursor := crHandPoint;
  if X >= MAP_W then
  begin
    FHoverC := -1;
    FHoverShop := -1;
    for k := 0 to Ord(tkArch) do
      if InRect(X, Y, RShop(k)) then
      begin
        FHoverShop := k;
        FPB.Cursor := crHandPoint;
        Exit;
      end;
    if InRect(X, Y, RStart) or InRect(X, Y, RPause) or InRect(X, Y, RSpeed)
      or InRect(X, Y, RUpg) or InRect(X, Y, RSell) then
      FPB.Cursor := crHandPoint;
    for k := 0 to FOverlayCount - 1 do
      if InRect(X, Y, FOverlayBtns[k]) then
        FPB.Cursor := crHandPoint;
  end
  else
  begin
    FHoverShop := -1;
    if not FGame.CellAt(X, Y, FHoverC, FHoverR) then
      FHoverC := -1;
  end;
end;

procedure TMainForm.FormKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  case Key of
    VK_ESCAPE:
      begin
        FGame.HasBuild := False;
        FGame.SelectedTower := nil;
      end;
    VK_RETURN:
      FGame.StartNextWave;
  end;
end;

procedure TMainForm.FormKeyPress(Sender: TObject; var Key: AnsiChar);
begin
  case Key of
    '1' .. '5':
      begin
        FGame.HasBuild := True;
        FGame.BuildKind := TTowerKind(Ord(Key) - Ord('1'));
        FGame.SelectedTower := nil;
      end;
    ' ', 'p', 'P':
      if not FGame.GameOver and not FGame.Victory then
        FGame.Paused := not FGame.Paused;
    'f', 'F':
      if not FGame.GameOver and not FGame.Victory then
        FGame.SpeedUp := not FGame.SpeedUp;
    'n', 'N':
      FGame.StartNextWave;
    'u', 'U':
      FGame.UpgradeSelected;
    's', 'S':
      FGame.SellSelected;
  end;
end;

end.
