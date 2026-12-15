unit uGame;

{
  Magia i Miecz - logika gry: wrogowie idący trasą, wieże (broń biała i magia),
  pociski, efekty, fale, ekonomia.
}

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, Math, Graphics, uTypes;

type
  TEnemy = class(TObject)
  public
    Kind: TEnemyClass;
    X, Y: Double;
    Hp, MaxHp: Integer;
    Speed: Double;
    WpIndex: Integer;
    Dist: Double;          { dystans przebyty po trasie (celowanie "pierwszy") }
    Gold: Integer;
    Radius: Double;
    SlowTime, SlowFactor: Double;
    BurnTime, BurnDps, BurnAcc: Double;
    Dead: Boolean;
    Angle: Double;
  end;

  TTower = class(TObject)
  public
    Kind: TTowerKind;
    Col, Row: Integer;
    X, Y: Double;
    Level: Integer;
    Invested: Integer;     { złoto zainwestowane (do ceny sprzedaży) }
    Cooldown: Double;
    Angle: Double;
    AttackAnim: Double;    { pozostały czas animacji ataku }
    function Damage: Integer;
    function Range: Double;
    function CooldownMax: Double;
    function UpgradeCost: Integer;
    function SellValue: Integer;
  end;

  TProjectile = class(TObject)
  public
    Kind: TTowerKind;      { tkOgien lub tkLod }
    X, Y: Double;
    Target: TEnemy;
    Tx, Ty: Double;        { ostatnia znana pozycja celu }
    Speed: Double;
    Damage: Integer;
    Dead: Boolean;
  end;

  TEffectKind = (efSlash, efSpin, efExplosion, efBeam, efText, efPuff,
    efIce, efHit);

  TEffect = class(TObject)
  public
    Kind: TEffectKind;
    X, Y, X2, Y2: Double;
    Age, Life: Double;
    Radius: Double;
    Text: string;
    Color: TColor;
  end;

  TSpawnEntry = record
    Kind: TEnemyClass;
    Delay: Double;
  end;

  TGame = class(TObject)
  private
    FEnemies: TList;
    FTowers: TList;
    FProjectiles: TList;
    FFEffects: TList;
    FPath: array of TPathPoint;
    FBlocked: array of Boolean;   { ścieżka + drzewa }
    FOccupied: array of Boolean;  { wieże }
    FQueue: array of TSpawnEntry;
    FSpawnTimer: Double;
    FWaveActive: Boolean;
    FEndless: Boolean;
    FTime: Double;
    procedure BuildPath;
    procedure BuildWave(n: Integer);
    procedure SpawnEnemy(k: TEnemyClass);
    procedure UpdateEnemies(dt: Double);
    procedure UpdateTowers(dt: Double);
    procedure UpdateProjectiles(dt: Double);
    procedure UpdateEffects(dt: Double);
    procedure Cleanup;
    function FirstTarget(t: TTower; rng: Double): TEnemy;
    procedure DamageEnemy(e: TEnemy; dmg: Integer);
    procedure KillEnemy(e: TEnemy);
    procedure LeakEnemy(e: TEnemy);
    procedure AddEffect(kind: TEffectKind; x, y, x2, y2, life, radius: Double;
      const txt: string = ''; col: TColor = 0);
    procedure MeleeAttack(t: TTower; e: TEnemy);
    procedure FireProjectile(t: TTower; e: TEnemy);
    function WaveMul: Double;
    function SpeedMul: Double;
  public
    Gold, Wave, Score, Kills: Integer;
    ScoreKills, ScoreWaves: Integer; { rozbicie punktów do podsumowania końcowego }
    Paused, SpeedUp: Boolean;
    GameOver, Victory: Boolean;
    HasBuild: Boolean;
    BuildKind: TTowerKind;
    SelectedTower: TTower;
    Message: string;
    MessageTime: Double;

    property Time: Double read FTime;

    constructor Create;
    destructor Destroy; override;
    procedure Reset;
    procedure Update(dt: Double);
    function CellAt(px, py: Double; out c, r: Integer): Boolean;
    function CanBuild(c, r: Integer): Boolean;
    function TowerAt(c, r: Integer): TTower;
    function PlaceTower(k: TTowerKind; c, r: Integer): Boolean;
    procedure UpgradeSelected;
    procedure SellSelected;
    procedure StartNextWave;
    procedure ContinueEndless;
    procedure SetMessage(const s: string);
    function WaveRemaining: Integer;

    { dostęp tylko do odczytu dla warstwy rysowania }
    function EnemyCount: Integer;
    function EnemyAt(i: Integer): TEnemy;
    function TowerCount: Integer;
    function GetTower(i: Integer): TTower;
    function ProjCount: Integer;
    function ProjAt(i: Integer): TProjectile;
    function EffectCount: Integer;
    function EffectAt(i: Integer): TEffect;
    property WaveActive: Boolean read FWaveActive;
  end;

implementation

{ ---------------- TTower ---------------- }

function TTower.Damage: Integer;
begin
  Result := Round(TowerTable[Kind].Damage * (1 + 0.45 * (Level - 1)));
end;

function TTower.Range: Double;
begin
  Result := TowerTable[Kind].Range * (1 + 0.08 * (Level - 1));
end;

function TTower.CooldownMax: Double;
begin
  Result := TowerTable[Kind].Cooldown * (1 - 0.10 * (Level - 1));
end;

function TTower.UpgradeCost: Integer;
begin
  if Level >= MAX_LEVEL then
    Result := -1
  else
    Result := Round(TowerTable[Kind].Cost * 0.9 * Level);
end;

function TTower.SellValue: Integer;
begin
  Result := Round(Invested * 0.6);
end;

{ ---------------- TGame ---------------- }

constructor TGame.Create;
begin
  inherited Create;
  FEnemies := TList.Create;
  FTowers := TList.Create;
  FProjectiles := TList.Create;
  FFEffects := TList.Create;
  BuildPath;
  Randomize;
  Reset;
end;

destructor TGame.Destroy;
begin
  Reset;
  FFEffects.Free;
  FProjectiles.Free;
  FTowers.Free;
  FEnemies.Free;
  inherited Destroy;
end;

procedure TGame.BuildPath;
var
  i, j, c, r, dc, dr: Integer;
  a, b: TCell;
  idx: Integer;
begin
  SetLength(FPath, High(WAYPOINT_CELLS) + 1);
  for i := 0 to High(WAYPOINT_CELLS) do
    FPath[i] := CellCenter(WAYPOINT_CELLS[i].C, WAYPOINT_CELLS[i].R);

  SetLength(FBlocked, GRID_W * GRID_H);
  SetLength(FOccupied, GRID_W * GRID_H);
  FillChar(FBlocked[0], SizeOf(Boolean) * Length(FBlocked), 0);
  FillChar(FOccupied[0], SizeOf(Boolean) * Length(FOccupied), 0);

  { kratki ścieżki między punktami trasy }
  for i := 0 to High(WAYPOINT_CELLS) - 1 do
  begin
    a := WAYPOINT_CELLS[i];
    b := WAYPOINT_CELLS[i + 1];
    c := a.C;
    r := a.R;
    if b.C >= a.C then dc := 1 else dc := -1;
    if b.R >= a.R then dr := 1 else dr := -1;
    if b.C = a.C then dc := 0;
    if b.R = a.R then dr := 0;
    j := 0;
    while (c <> b.C) or (r <> b.R) do
    begin
      if (c >= 0) and (c < GRID_W) and (r >= 0) and (r < GRID_H) then
      begin
        idx := r * GRID_W + c;
        FBlocked[idx] := True;
      end;
      Inc(c, dc);
      Inc(r, dr);
      Inc(j);
      if j > 100 then Break;
    end;
    if (b.C >= 0) and (b.C < GRID_W) and (b.R >= 0) and (b.R < GRID_H) then
      FBlocked[b.R * GRID_W + b.C] := True;
  end;

  { drzewa }
  for i := 0 to High(TREE_CELLS) do
  begin
    c := TREE_CELLS[i].C;
    r := TREE_CELLS[i].R;
    if (c >= 0) and (c < GRID_W) and (r >= 0) and (r < GRID_H) then
      FBlocked[r * GRID_W + c] := True;
  end;
end;

procedure TGame.Reset;
var
  i: Integer;
begin
  for i := FEnemies.Count - 1 downto 0 do
  begin
    TObject(FEnemies[i]).Free;
    FEnemies.Delete(i);
  end;
  for i := FTowers.Count - 1 downto 0 do
  begin
    TObject(FTowers[i]).Free;
    FTowers.Delete(i);
  end;
  for i := FProjectiles.Count - 1 downto 0 do
  begin
    TObject(FProjectiles[i]).Free;
    FProjectiles.Delete(i);
  end;
  for i := FFEffects.Count - 1 downto 0 do
  begin
    TObject(FFEffects[i]).Free;
    FFEffects.Delete(i);
  end;
  FillChar(FOccupied[0], SizeOf(Boolean) * Length(FOccupied), 0);
  SetLength(FQueue, 0);
  FSpawnTimer := 0;
  FWaveActive := False;
  FEndless := False;
  FTime := 0;
  Gold := START_GOLD;
  Wave := 0;
  Score := 0;
  ScoreKills := 0;
  ScoreWaves := 0;
  Kills := 0;
  Paused := False;
  SpeedUp := False;
  GameOver := False;
  Victory := False;
  HasBuild := False;
  BuildKind := tkRycerz;
  SelectedTower := nil;
  Message := 'Zbuduj wieże i rozpocznij falę!';
  MessageTime := 6;
end;

function TGame.WaveMul: Double;
begin
  Result := 1 + 0.22 * (Wave - 1);
end;

function TGame.SpeedMul: Double;
begin
  Result := Min(1.25, 1 + 0.012 * (Wave - 1));
end;

procedure TGame.SetMessage(const s: string);
begin
  Message := s;
  MessageTime := 4;
end;

procedure TGame.AddEffect(kind: TEffectKind; x, y, x2, y2, life, radius: Double;
  const txt: string = ''; col: TColor = 0);
var
  ef: TEffect;
begin
  ef := TEffect.Create;
  ef.Kind := kind;
  ef.X := x;
  ef.Y := y;
  ef.X2 := x2;
  ef.Y2 := y2;
  ef.Age := 0;
  ef.Life := life;
  ef.Radius := radius;
  ef.Text := txt;
  ef.Color := col;
  FFEffects.Add(ef);
end;

procedure TGame.BuildWave(n: Integer);
var
  kinds: array of TEnemyClass;
  nk: Integer;
  i, j: Integer;
  tmp: TEnemyClass;
  base, gob, ork, wilk, tro, cie, smok: Double;

  procedure Push(k: TEnemyClass);
  begin
    SetLength(kinds, nk + 1);
    kinds[nk] := k;
    Inc(nk);
  end;

begin
  SetLength(FQueue, 0);
  SetLength(kinds, 0);
  nk := 0;

  gob := 6 + n;
  ork := 0;
  wilk := 0;
  tro := 0;
  cie := 0;
  smok := 0;
  if n >= 2 then ork := n div 2;
  if n >= 4 then wilk := (n - 2) div 3;
  if n >= 6 then tro := (n - 4) div 4;
  if n >= 8 then cie := (n - 6) div 4;
  if (n mod 5 = 0) then smok := 1 + n div 15;

  for i := 1 to Round(gob) do Push(ecGoblin);
  for i := 1 to Round(ork) do Push(ecOrk);
  for i := 1 to Round(wilk) do Push(ecWilk);
  for i := 1 to Round(tro) do Push(ecTrol);
  for i := 1 to Round(cie) do Push(ecCien);
  for i := 1 to Round(smok) do Push(ecSmok);

  { tasowanie (by fale nie były przewidywalne) }
  for i := nk - 1 downto 1 do
  begin
    j := Random(i + 1);
    tmp := kinds[i];
    kinds[i] := kinds[j];
    kinds[j] := tmp;
  end;

  base := Max(0.35, 1.05 - 0.03 * n);
  SetLength(FQueue, nk);
  for i := 0 to nk - 1 do
  begin
    FQueue[i].Kind := kinds[i];
    if kinds[i] = ecSmok then
      FQueue[i].Delay := 1.6
    else
      FQueue[i].Delay := base;
  end;
  if nk > 0 then
    FQueue[0].Delay := 0.6;
  FWaveActive := True;
  FSpawnTimer := 0.6;
end;

procedure TGame.StartNextWave;
begin
  if FWaveActive or GameOver or Victory then Exit;
  Inc(Wave);
  BuildWave(Wave);
  SetMessage(Format('Fala %d następuje!', [Wave]));
end;

procedure TGame.ContinueEndless;
begin
  FEndless := True;
  Victory := False;
  SetMessage('Tryb nieskończony - przetrwaj ile się da!');
end;

procedure TGame.SpawnEnemy(k: TEnemyClass);
var
  e: TEnemy;
  info: TEnemyInfo;
begin
  info := EnemyInfo(k);
  e := TEnemy.Create;
  e.Kind := k;
  e.MaxHp := Round(info.Hp * WaveMul);
  e.Hp := e.MaxHp;
  e.Speed := info.Speed * SpeedMul;
  e.Gold := info.Gold;
  e.Radius := info.Radius;
  e.X := FPath[0].X;
  e.Y := FPath[0].Y;
  e.WpIndex := 1;
  e.Dist := 0;
  e.Angle := 0;
  FEnemies.Add(e);
end;

function TGame.FirstTarget(t: TTower; rng: Double): TEnemy;
var
  i: Integer;
  e: TEnemy;
  dx, dy, best: Double;
begin
  Result := nil;
  best := -1.0;
  for i := 0 to FEnemies.Count - 1 do
  begin
    e := TEnemy(FEnemies[i]);
    if e.Dead then Continue;
    dx := e.X - t.X;
    dy := e.Y - t.Y;
    if (dx * dx + dy * dy) <= rng * rng then
      if e.Dist > best then
      begin
        best := e.Dist;
        Result := e;
      end;
  end;
end;

procedure TGame.DamageEnemy(e: TEnemy; dmg: Integer);
begin
  if (e = nil) or e.Dead or (dmg <= 0) then Exit;
  e.Hp := e.Hp - dmg;
  if e.Hp <= 0 then
    KillEnemy(e);
end;

procedure TGame.KillEnemy(e: TEnemy);
begin
  if e.Dead then Exit;
  e.Dead := True;
  Gold := Gold + e.Gold;
  ScoreKills := ScoreKills + e.Gold * 2;
  Score := Score + e.Gold * 2;
  Inc(Kills);
  AddEffect(efText, e.X, e.Y - e.Radius - 6, 0, 0, 0.8, 0,
    '+' + IntS(e.Gold), RGB(255, 220, 80));
  AddEffect(efPuff, e.X, e.Y, 0, 0, 0.35, e.Radius);
end;

procedure TGame.LeakEnemy(e: TEnemy);
begin
  { jedno przedarcie wroga natychmiast kończy grę;
    osiągnięcia pokaże ekran podsumowania }
  e.Dead := True;
  GameOver := True;
  SetMessage('Wróg przedarł się do zamku! Koniec gry.');
end;

procedure TGame.MeleeAttack(t: TTower; e: TEnemy);
begin
  AddEffect(efSlash, e.X, e.Y, 0, 0, 0.18, 0);
  AddEffect(efHit, e.X, e.Y, 0, 0, 0.15, 0, '', RGB(255, 255, 255));
  DamageEnemy(e, t.Damage);
end;

procedure TGame.FireProjectile(t: TTower; e: TEnemy);
var
  p: TProjectile;
begin
  p := TProjectile.Create;
  p.Kind := t.Kind;
  p.X := t.X;
  p.Y := t.Y - 10;
  p.Target := e;
  p.Tx := e.X;
  p.Ty := e.Y;
  if t.Kind = tkOgien then
    p.Speed := 320
  else
    p.Speed := 380;
  p.Damage := t.Damage;
  FProjectiles.Add(p);
end;

procedure TGame.UpdateEnemies(dt: Double);
var
  i: Integer;
  e: TEnemy;
  spd, step, dx, dy, dist, tx, ty: Double;
begin
  for i := 0 to FEnemies.Count - 1 do
  begin
    e := TEnemy(FEnemies[i]);
    if e.Dead then Continue;

    { obrżenia od podpalenia }
    if e.BurnTime > 0 then
    begin
      e.BurnTime := e.BurnTime - dt;
      e.BurnAcc := e.BurnAcc + e.BurnDps * dt;
      if e.BurnAcc >= 1 then
      begin
        step := Trunc(e.BurnAcc);
        e.BurnAcc := e.BurnAcc - step;
        DamageEnemy(e, Round(step));
      end;
      if e.Dead then Continue;
    end;

    { ruch po trasie }
    spd := e.Speed;
    if e.SlowTime > 0 then
    begin
      e.SlowTime := e.SlowTime - dt;
      spd := spd * e.SlowFactor;
    end;
    step := spd * dt;
    while (step > 0) and (e.WpIndex <= High(FPath)) do
    begin
      tx := FPath[e.WpIndex].X;
      ty := FPath[e.WpIndex].Y;
      dx := tx - e.X;
      dy := ty - e.Y;
      dist := Sqrt(dx * dx + dy * dy);
      if dist < 0.0001 then
      begin
        Inc(e.WpIndex);
        Continue;
      end;
      e.Angle := ArcTan2(dy, dx);
      if dist <= step then
      begin
        e.X := tx;
        e.Y := ty;
        e.Dist := e.Dist + dist;
        step := step - dist;
        Inc(e.WpIndex);
      end
      else
      begin
        e.X := e.X + dx / dist * step;
        e.Y := e.Y + dy / dist * step;
        e.Dist := e.Dist + step;
        step := 0;
      end;
    end;
    if e.WpIndex > High(FPath) then
      LeakEnemy(e);
  end;
end;

procedure TGame.UpdateTowers(dt: Double);
var
  i, j: Integer;
  t: TTower;
  e, en: TEnemy;
  dx, dy: Double;
begin
  for i := 0 to FTowers.Count - 1 do
  begin
    t := TTower(FTowers[i]);
    if t.Cooldown > 0 then t.Cooldown := t.Cooldown - dt;
    if t.AttackAnim > 0 then t.AttackAnim := t.AttackAnim - dt;
    if t.Cooldown > 0 then Continue;

    e := FirstTarget(t, t.Range);
    if e = nil then Continue;

    t.Angle := ArcTan2(e.Y - t.Y, e.X - t.X);
    t.Cooldown := t.CooldownMax;
    t.AttackAnim := 0.25;

    case t.Kind of
      tkRycerz:
        MeleeAttack(t, e);
      tkBerserk:
        begin
          AddEffect(efSpin, e.X, e.Y, 0, 0, 0.30, 0);
          {rażenie obszarowe wokół celu}
          for j := 0 to FEnemies.Count - 1 do
          begin
            en := TEnemy(FEnemies[j]);
            if en.Dead then Continue;
            dx := en.X - e.X;
            dy := en.Y - e.Y;
            if (dx * dx + dy * dy) <= 60 * 60 then
              DamageEnemy(en, t.Damage);
          end;
        end;
      tkOgien, tkLod:
        FireProjectile(t, e);
      tkArch:
        begin
          AddEffect(efBeam, t.X, t.Y - 12, e.X, e.Y, 0.18, 0);
          AddEffect(efHit, e.X, e.Y, 0, 0, 0.20, 0, '', RGB(200, 140, 255));
          DamageEnemy(e, t.Damage);
        end;
    end;
  end;
end;

procedure TGame.UpdateProjectiles(dt: Double);
var
  i, j: Integer;
  p: TProjectile;
  e: TEnemy;
  dx, dy, dist, step: Double;
begin
  for i := 0 to FProjectiles.Count - 1 do
  begin
    p := TProjectile(FProjectiles[i]);
    if p.Dead then Continue;
    if (p.Target <> nil) and (not p.Target.Dead) then
    begin
      p.Tx := p.Target.X;
      p.Ty := p.Target.Y;
    end;
    dx := p.Tx - p.X;
    dy := p.Ty - p.Y;
    dist := Sqrt(dx * dx + dy * dy);
    step := p.Speed * dt;
    if dist <= step + 6 then
    begin
      p.Dead := True;
      if p.Kind = tkOgien then
      begin
        AddEffect(efExplosion, p.Tx, p.Ty, 0, 0, 0.30, 0);
        if (p.Target <> nil) and (not p.Target.Dead) then
        begin
          DamageEnemy(p.Target, p.Damage);
          if not p.Target.Dead then
          begin
            p.Target.BurnTime := 2.0;
            p.Target.BurnDps := 6;
          end;
        end;
        { odłamki - połowa obrażeń w pobliżu }
        for j := 0 to FEnemies.Count - 1 do
        begin
          e := TEnemy(FEnemies[j]);
          if (e = p.Target) or e.Dead then Continue;
          dx := e.X - p.Tx;
          dy := e.Y - p.Ty;
          if (dx * dx + dy * dy) <= 45 * 45 then
            DamageEnemy(e, Round(p.Damage * 0.5));
        end;
      end
      else
      begin
        AddEffect(efIce, p.Tx, p.Ty, 0, 0, 0.25, 0);
        if (p.Target <> nil) and (not p.Target.Dead) then
        begin
          DamageEnemy(p.Target, p.Damage);
          if not p.Target.Dead then
          begin
            p.Target.SlowTime := 2.0;
            p.Target.SlowFactor := 0.55;
          end;
        end;
      end;
    end
    else
    begin
      p.X := p.X + dx / dist * step;
      p.Y := p.Y + dy / dist * step;
    end;
  end;
end;

procedure TGame.UpdateEffects(dt: Double);
var
  i: Integer;
  ef: TEffect;
begin
  for i := 0 to FFEffects.Count - 1 do
  begin
    ef := TEffect(FFEffects[i]);
    ef.Age := ef.Age + dt;
  end;
end;

procedure TGame.Cleanup;
var
  i, j: Integer;
  o: TObject;
  e: TEnemy;
begin
  { najpierw pociski i efekty, potem wrogowie (pociski trzymają wskaźniki) }
  for i := FProjectiles.Count - 1 downto 0 do
    if TProjectile(FProjectiles[i]).Dead then
    begin
      o := TObject(FProjectiles[i]);
      FProjectiles.Delete(i);
      o.Free;
    end;
  for i := FFEffects.Count - 1 downto 0 do
    if TEffect(FFEffects[i]).Age >= TEffect(FFEffects[i]).Life then
    begin
      o := TObject(FFEffects[i]);
      FFEffects.Delete(i);
      o.Free;
    end;
  for i := FEnemies.Count - 1 downto 0 do
    if TEnemy(FEnemies[i]).Dead then
    begin
      e := TEnemy(FEnemies[i]);
      { najpierw odłącz wskaźniki pocisków, żeby nie wisiały w powietrzu }
      for j := 0 to FProjectiles.Count - 1 do
        if TProjectile(FProjectiles[j]).Target = e then
          TProjectile(FProjectiles[j]).Target := nil;
      o := TObject(FEnemies[i]);
      FEnemies.Delete(i);
      o.Free;
    end;
end;

procedure TGame.Update(dt: Double);
var
  bonus: Integer;
begin
  if GameOver or Victory then Exit;
  if Paused then Exit;

  FTime := FTime + dt;
  if MessageTime > 0 then
  begin
    MessageTime := MessageTime - dt;
    if MessageTime < 0 then MessageTime := 0;
  end;

  { spawnowanie wrogów }
  if FWaveActive and (Length(FQueue) > 0) then
  begin
    FSpawnTimer := FSpawnTimer - dt;
    while (FSpawnTimer <= 0) and (Length(FQueue) > 0) do
    begin
      SpawnEnemy(FQueue[0].Kind);
      Delete(FQueue, 0, 1);
      if Length(FQueue) > 0 then
        FSpawnTimer := FSpawnTimer + FQueue[0].Delay;
    end;
  end;

  UpdateEnemies(dt);
  UpdateTowers(dt);
  UpdateProjectiles(dt);
  UpdateEffects(dt);

  { koniec fali? }
  if FWaveActive and (Length(FQueue) = 0) and (FEnemies.Count = 0) then
  begin
    FWaveActive := False;
    bonus := 20 + 5 * Wave;
    Gold := Gold + bonus;
    ScoreWaves := ScoreWaves + bonus;
    Score := Score + bonus;
    SetMessage(Format('Fala %d odparta! Bonus: %d złota.', [Wave, bonus]));
    if (Wave >= MAX_WAVE) and (not FEndless) then
      Victory := True;
  end;

  Cleanup;
end;

function TGame.CellAt(px, py: Double; out c, r: Integer): Boolean;
begin
  c := Floor(px / CELL);
  r := Floor(py / CELL);
  Result := (c >= 0) and (c < GRID_W) and (r >= 0) and (r < GRID_H);
end;

function TGame.CanBuild(c, r: Integer): Boolean;
var
  idx: Integer;
begin
  if (c < 0) or (c >= GRID_W) or (r < 0) or (r >= GRID_H) then
    Exit(False);
  idx := r * GRID_W + c;
  Result := (not FBlocked[idx]) and (not FOccupied[idx]);
end;

function TGame.TowerAt(c, r: Integer): TTower;
var
  i: Integer;
  t: TTower;
begin
  Result := nil;
  for i := 0 to FTowers.Count - 1 do
  begin
    t := TTower(FTowers[i]);
    if (t.Col = c) and (t.Row = r) then
      Exit(t);
  end;
end;

function TGame.PlaceTower(k: TTowerKind; c, r: Integer): Boolean;
var
  t: TTower;
  info: TTowerInfo;
  idx: Integer;
begin
  Result := False;
  if not CanBuild(c, r) then
  begin
    SetMessage('Nie można tu budować!');
    Exit;
  end;
  info := TowerTable[k];
  if Gold < info.Cost then
  begin
    SetMessage('Za mało złota!');
    Exit;
  end;
  t := TTower.Create;
  t.Kind := k;
  t.Col := c;
  t.Row := r;
  t.X := c * CELL + CELL / 2;
  t.Y := r * CELL + CELL / 2;
  t.Level := 1;
  t.Invested := info.Cost;
  t.Cooldown := 0;
  t.Angle := 0;
  t.AttackAnim := 0;
  idx := r * GRID_W + c;
  FOccupied[idx] := True;
  FTowers.Add(t);
  Gold := Gold - info.Cost;
  Result := True;
end;

procedure TGame.UpgradeSelected;
var
  t: TTower;
  cost: Integer;
begin
  t := SelectedTower;
  if t = nil then Exit;
  if t.Level >= MAX_LEVEL then
  begin
    SetMessage('Osiągnięto maksymalny poziom!');
    Exit;
  end;
  cost := t.UpgradeCost;
  if Gold < cost then
  begin
    SetMessage('Za mało złota na ulepszenie!');
    Exit;
  end;
  Gold := Gold - cost;
  t.Invested := t.Invested + cost;
  Inc(t.Level);
  AddEffect(efText, t.X, t.Y - 24, 0, 0, 0.9, 0, 'Ulepszenie!',
    RGB(140, 255, 140));
end;

procedure TGame.SellSelected;
var
  t: TTower;
  i: Integer;
begin
  t := SelectedTower;
  if t = nil then Exit;
  Gold := Gold + t.SellValue;
  FOccupied[t.Row * GRID_W + t.Col] := False;
  for i := 0 to FTowers.Count - 1 do
    if TObject(FTowers[i]) = t then
    begin
      FTowers.Delete(i);
      Break;
    end;
  t.Free;
  SelectedTower := nil;
  SetMessage('Wieża sprzedana.');
end;

function TGame.WaveRemaining: Integer;
var
  i: Integer;
  e: TEnemy;
begin
  Result := Length(FQueue);
  for i := 0 to FEnemies.Count - 1 do
  begin
    e := TEnemy(FEnemies[i]);
    if not e.Dead then Inc(Result);
  end;
end;

function TGame.EnemyCount: Integer;
begin
  Result := FEnemies.Count;
end;

function TGame.EnemyAt(i: Integer): TEnemy;
begin
  Result := TEnemy(FEnemies[i]);
end;

function TGame.TowerCount: Integer;
begin
  Result := FTowers.Count;
end;

function TGame.GetTower(i: Integer): TTower;
begin
  Result := TTower(FTowers[i]);
end;

function TGame.ProjCount: Integer;
begin
  Result := FProjectiles.Count;
end;

function TGame.ProjAt(i: Integer): TProjectile;
begin
  Result := TProjectile(FProjectiles[i]);
end;

function TGame.EffectCount: Integer;
begin
  Result := FFEffects.Count;
end;

function TGame.EffectAt(i: Integer): TEffect;
begin
  Result := TEffect(FFEffects[i]);
end;

end.
