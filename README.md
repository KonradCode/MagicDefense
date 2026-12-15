# Magia i Miecz — obrona królestwa

Taktyczna gra strategiczna typu **tower defense** dla Windows, napisana w
**Pascalu (Lazarus / Free Pascal, LCL, widgetset Win32)**.

Wrogowie (gobliny, orki, wilki, trole, cienie i smoki) maszerują wyznaczoną
trasą od portalu do zamka. Bronią królestwa są **wieże broni białej**
(rycerz, berserker) oraz **wieże magii** (mag ognia, mag lodu, archimago).

## Wymagania

- Windows 7/8/10/11 (64-bit)
- Środowisko deweloperskie: **Lazarus 4 + FPC 3.2.2** w `C:\lazarus4`
  (wykorzystane skompilowane jednostki LCL; gra nie potrzebuje zewnętrznych
  bibliotek ani zasobów graficznych — cała grafika rysowana jest kodem)

## Budowanie

### Szybko (bez IDE)

```
build.bat
```

lub w PowerShellu:

```
powershell -ExecutionPolicy Bypass -File build.ps1
```

Skrypt używa kompilatora `C:\lazarus4\fpc\3.2.2\bin\x86_64-win64\fpc.exe`
i skompilowanych jednostek LCL z `C:\lazarus4\lcl\units\x86_64-win64`.
Wynik: `MagiaIObrona.exe` w katalogu projektu.

### W Lazarus IDE

Otwórz `MagiaIObrona.lpi` w Lazarusie (Menu: Project > Open Project)
i naciśnij Run/Compile.

## Uruchamianie

```
MagiaIObrona.exe
```

## Zasady gry

- Start: 120 złota, 20 żyć, 20 fal do zwycięstwa (potem tryb endless).
- Wróg, który dojdzie do zamku, zabiera życie (smok: 5).
- Za każdego pokonano wroga dostajesz złoto + punkty; co odpartą falę
  dostajesz bonus złota.
- Wieże można **ulepszać** (3 poziomy) i **sprzedawać** (60% inwestycji).

### Wieże

| Wieża      | Koszt | Rodzaj     | Charakterystyka                          |
|------------|-------|------------|------------------------------------------|
| Rycerz     | 50    | broń biała | szybki atak mieczem, wysoki DPS          |
| Berserker  | 90    | broń biała | rotacja toporem — obrażenia obszarowe    |
| Mag Ognia  | 80    | magia      | kule ognia, podpalenie + odłamki (splash)|
| Mag Lodu   | 70    | magia      | krywały mrozu — mocno spowalnia wrogów   |
| Archimago  | 150   | magia      | potężne błyskawice, długi zasięg         |

### Wrogowie

Goblin, Ork, Wilk, Trol, Cień oraz Smok (boss co 5. falę).
Każda fala ma rosnące HP i przyspieszenie; skład fal jest mieszaniny
losowanej, więc gra nie jest przewidywalna.

## Sterowanie

| Akcja                        | Sterowanie                      |
|------------------------------|---------------------------------|
| Wybór wieży do budowy        | klik w panelu lub klawisze 1-5  |
| Postawienie wieży            | lewy klik na wolnej kracie      |
| Wybór wieży (info/ulepsz.)   | lewy klik na wieży              |
| Ulepsz / sprzedaj            | przyciski w panelu lub U / S    |
| Anulowanie                   | prawy klik lub ESC              |
| Pauza                        | SPACJA                          |
| Prędkość 1x/2x               | F                               |
| Start następnej fali         | ENTER lub N                     |

Na kratkach ze ścieżką i z drzewami nie można budować.

## Struktura projektu

```
MagiaIObrona.lpr    - program główny (GUI, DPI aware)
MagiaIObrona.lpi    - projekt Lazarus IDE
src/uTypes.pas      - typy, tabele wież/wrogów, trasa, drzewa
src/uGame.pas       - logika: wrogowie, wieże, pociski, fale, ekonomia
src/uMain.pas       - okno, renderowanie (canvas), wejście
build.bat/.ps1      - skrypty kompilacji z narzędzi c:\lazarus4
build*/             - katalogi pośrednie kompilatora (ppu/obj)
```

## Uwagi techniczne

- Pliki źródłowe w UTF-8 z BOM; `string` = AnsiString zgodne z LCL,
  polskie znaki rendered via codepage systemu (na tym komputerze CP1250 —
  sprawdzone round-tripem). Teksty liczbowe formatowane przez `Format`,
  dzięki czemu build jest w 100% wolny od ostrzeżeń o konwersjach stringów.
- Cała grafika (mapa, wieże, wrogowie, efekty: slash, rotacja, wybuchy,
  błyskawice, liczby obrażeń) rysowana jest prymitywami canvasu — brak
  zewnętrznych plików zasobów.
- Pętla gry: TTimer 16 ms, krok logiki 1/60 s (tryb 2x = podwójny krok),
  render do bufora bitmapy (brak migotania).
