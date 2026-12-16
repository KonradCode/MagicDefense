# Parametry wież — referencja do modernizacji

Wszystko ze źródła: `src/uTypes.pas` (statystyki), `src/uGame.pas` (walka),
`src/uMain.pas` (renderowanie). Odległości w pikselach, czasy w sekundach.

## 1. Stałe globalne (uTypes.pas)

| Stała | Wartość | Znaczenie |
|---|---|---|
| CELL | 48 | rozmiar kratki |
| GRID_W / GRID_H | 20 / 13 | plansza w kratkach |
| MAP_W / MAP_H | 960 / 624 | plansza w px |
| PANEL_W | 260 | panel boczny |
| WIN_W / WIN_H | 1220 / 624 | okno |
| MAX_LEVEL | 3 | maks. poziom wieży |
| START_GOLD | 120 | złoto na start |
| MAX_WAVE | 20 | fal do zwycięstwa |

## 2. Statystyki bazowe (uTypes.pas, InitTables)

| Wieża | Koszt | Obrażenia | Zasięg |Cooldown| Kolor |
|---|---|---|---|---|---|
| Rycerz | 50 | 14 | 75 | 0.55 | RGB(110,140,190) |
| Berserker | 90 | 22 | 85 | 1.50 | RGB(190,80,60) |
| Mag Ognia | 80 | 20 | 180 | 1.00 | RGB(240,120,30) |
| Mag Lodu | 70 | 9 | 165 | 0.90 | RGB(90,180,240) |
| Archimago | 150 | 60 | 230 | 2.30 | RGB(160,90,220) |

## 3. Skalowanie poziomem (uGame.pas, TTower)

| Wielkość | Wzór |
|---|---|
| Obrażenia | `base * (1 + 0.45 * (lvl-1))` |
| Zasięg | `base * (1 + 0.08 * (lvl-1))` |
|Cooldown| `base * (1 - 0.10 * (lvl-1))` |
| Koszt ulepszenia | `Round(Cost * 0.9 * lvl)` (przy MAX_LEVEL = -1) |
| Wartość sprzedaży | `Round(Invested * 0.6)` |

## 4. Walka (uGame.pas)

Wspólne: `AttackAnim := 0.25` dla wszystkich; cel = wróg z największym `Dist`
w zasięgu (`FirstTarget`); obrót wieży `t.Angle := ArcTan2(...)`.

| Wieża | Typ ataku | Detale |
|---|---|---|
| Rycerz | wręcz | efSlash 0.18 + efHit 0.15 |
| Berserker | wręcz, AoE | promień **60 px** wokół celu; efSpin 0.30 |
| Mag Ognia | pocisk **320 px/s** | start (t.X, t.Y−10); trafienie: efExplosion 0.30, odłamki **45 px** (50% obrażeń), podpalenie 2.0 s / 6 dps |
| Mag Lodu | pocisk **380 px/s** | trafienie: efIce 0.25, spowolnienie 2.0 s, mnożnik **0.55** |
| Archimago | beam | efBeam 0.18 + efHit 0.20 (fiolet) |

Inne efekty: efText 0.8/0.9 (złoto/ulepszenie), efPuff 0.35 (zgon wroga).

## 5. Renderowanie — geometria ogólna (uMain.pas)

Punkt odniesienia: `(cx, cy)` = środek kratki wieży.

| Parametr | Wartość |
|---|---|
| Środek platformy `py` | cy + 6 |
| Linia stopek `by` | py − 2 (= cy + 4) |
| Platforma (romb) | poł. szerokość **16**, poł. wysokość **8**, głębokość ścianek **6** (py…py+14) |
| Kolory platformy | wierzch RGB(122,122,136); lewa ściana RGB(70,70,80); prawa RGB(92,92,104) |
| Idle-bob | `Round(Sin(Time*2.2 + Ord(k)*1.7))` → ±1 px |
| Faza ataku `phase` | `1 - AttackAnim/0.25`, czyli 0→1 w czasie 0.25 s |
| Rozjaśnienie w ataku | `Shade(col, 1.2)` |
| Pipski poziomu | elipsy 4×4 px na (cx−9+i*7, py+9)…(cx−5+i*7, py+13), RGB(255,215,70) |

Poniżej współrzędne względem `(cx, by)` (oda sięgają do cy−26…cy−30).

## 6. Rycerz

| Element | Wymiary / kolory | Warunek |
|---|---|---|
| Nogi | prost. (−4,−4)…(−1,0) i (1,−4)…(4,0), `Shade(col,0.55)` | zawsze |
| Korpus | prost. (−5,−14)…(5,−3), `col` | zawsze |
| Miecz | pivot (+6,−11), długość **13**, szerokość 2, RGB(232,236,245); jelecze ±3, RGB(150,120,60) | zawsze |
| Kąt miecza | idle a = −0.35 rad; atak a = −2.0 + 3.0·phase (od góry do przodu) | — |
| Peleryna | romb (−6,−13)(6,−13)(7,0)(−7,0), RGB(60,80,130) | lvl ≥ 2 |
| Naramienniki | elipsy 5×4 (−7,−15)…(−2,−11) i lustrzanie, RGB(200,205,220) | lvl ≥ 3 |
| Hełm | elipsa (−4,−21)…(4,−13), `Shade(col,1.35)`; szpara (0,−18)…(4,−16) RGB(30,30,36) | zawsze |
| Pióro | trójkąt (0,−21)(−2,−27)(3,−26), RGB(220,70,70) | lvl ≥ 3 |

## 7. Berserker

| Element | Wymiary / kolory | Warunek |
|---|---|---|
| Nogi | prost. jak u Rycerza, RGB(90,60,40) | zawsze |
| Tors | czworokąt (−6,−13)(6,−13)(5,−3)(−5,−3), skóra RGB(226,178,138) | zawsze |
| Głowa | elipsa (−4,−20)…(4,−12) | zawsze |
| Topór | pivot (0,−9), trzonek długość **12**, szerokość 2, RGB(150,100,60); głowica: prostokąt ±5 prostopadle + 3 na zewnątrz, RGB(225,228,238) | zawsze |
| Kąt topora | idle a = −0.9 rad; atak a = phase·2π − 1.5 (**pełny obrót**) | — |
| Futro | czworokąt (−7,−14)(7,−14)(4,−9)(−4,−9), RGB(110,74,44) | lvl ≥ 2 |
| Malunek | krzyżowanie linii (−3,−10)(1,−6) i (3,−10)(−1,−6), RGB(180,40,40) | lvl ≥ 3 |
| Rogi | trójkąty (−4,−18)(−8,−24)(−2,−20) + lustrzanie, RGB(225,220,205) | lvl ≥ 3 |

## 8. Mag Ognia

| Element | Wymiary / kolory | Warunek |
|---|---|---|
| Szata | czworokąt (−4,−14)(4,−14)(7,0)(−7,0); lvl≥2 ciemniejsza `Shade(col,0.8)` | zawsze |
| Pas | prost. (−6,−8)…(6,−6), RGB(120,40,20) | lvl ≥ 2 |
| Głowa | elipsa (−3,−20)…(3,−14), skóra | zawsze |
| Kaptur | trójkąt (−5,−14)(5,−14)(1,−24), `Shade(robe,0.7)` | zawsze |
| Kij | linia (+7,0)…(+7,−16), RGB(110,78,48) | zawsze |
| Kula ognia | środek (+7,−18); promień idle **2**, atak `Round(2 + 4·Sin(phase·π))`; RGB(255,130,25) + inner RGB(255,230,120) | zawsze |
| Korona płomieni | trójkąt (−3,−23)(−1,−28)(1,−23), RGB(255,200,60) | lvl ≥ 3 |

## 9. Mag Lodu

| Element | Wymiary / kolory | Warunek |
|---|---|---|
| Szata | jak Mag Ognia; lvl≥2 `Shade(col,0.85)` | zawsze |
| Biały brzeg | prost. (−7,−2)…(7,0), RGB(235,245,255) | lvl ≥ 2 |
| Głowa / kaptur | jak u Maga Ognia | zawsze |
| Kryształ | romb, środek (+7,−16); promień idle **2**, atak `Round(3 + 3·Sin(phase·π))`, RGB(190,235,255) | zawsze |
| Iskry | linie poziome ±(fr+2…fr+5) od kryształ, RGB(240,250,255), tylko w ataku | atak |
| Korona lodu | dwa trójkąty (−4,−21)(−2,−26)(0,−21) i (0,−22)(2,−27)(4,−21), RGB(210,240,255) | lvl ≥ 3 |

## 10. Archimago

| Element | Wymiary / kolory | Warunek |
|---|---|---|
| Szata | jak inni magowie; lvl≥2 złote lamowanie (−7,−2)…(7,0), RGB(240,210,110) | zawsze |
| Głowa | elipsa (−3,−20)…(3,−14) | zawsze |
| Broda | trójkąt (−3,−15)(3,−15)(0,−8), RGB(235,235,240) | lvl ≥ 3 |
| Kaptur | elipsa (−7,−17)…(7,−12) + czopek (−4,−15)(4,−15)(1,−26), `Shade(robe,0.75)` | zawsze |
| Gwiazda | elipsa (−2,−11)…(2,−7), RGB(255,230,90) | lvl ≥ 3 |
| Kij + kula | linia (+7,0)…(+7,−18); kula elipsa (5,−22)…(9,−18), RGB(220,170,255) | zawsze |
| Błyskawica | polilinia (+7,−22)→(+10,−26)→(+4,−29)→(+7,−30), szerokość 2, RGB(255,250,190), tylko w ataku | atak |

## 11. Ikony w sklepie

`DrawTowerChar(..., lvl=1, phase=0)` w punkcie `(R.Left+22, (R.Top+R.Bottom) div 2)`;
wiersz sklepu: wysokość **44 px** (RShop: top = 166 + i*46).