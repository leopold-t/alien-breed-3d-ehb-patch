# Alien Breed 3D — EHB patch for OCS/ECS

Runs the full AGA release of **Alien Breed 3D** (Team 17, 1995) on OCS/ECS
Amigas with a 68020 or better, using the Extra-Half-Brite (64 colour) mode.

Tested on a real Amiga 600 (ECS) with a Furia 68EC020 accelerator, in WinUAE,
and in an emulator with Kickstart 3.1 (A600 ECS + 68020, 1 MB Chip + 8 MB Fast).

[Polski opis niżej](#polski)

## Requirements

* OCS or ECS Amiga with a **68020+** (the original game already needs one)
* Fast RAM recommended (works with 1 MB Chip RAM when Fast RAM is present)
* Kickstart 2.04 or newer
* your own copy of Alien Breed 3D (AGA) — e.g. the `data` directory of the
  WHDLoad install
* Python 3 on a PC to apply the patch

## Installation

```
python3 abpatch.py [--skip-code] <game data directory> <output directory>
```

On Windows use `py` (or `python`) instead of `python3`, e.g.
`py abpatch.py --skip-code C:\Games\AlienBreed3DAGA\data C:\Games\AB3D_EHB`.

* `<game data directory>` contains `ABD.PK`, `includes/`, `levels/`,
  `sounds/` (for the WHDLoad install: its `data` folder; the install folder
  itself also works). RNC ProPack packed files are unpacked automatically. If
  `ABD.PK` is packed with another packer, unpack it first (e.g. with
  xfdDecrunch).
* `<output directory>` must be new or empty. It receives an unpacked copy of
  the game, the patched executable `AB3D_EHB`, the start script `Start_EHB`
  and its icon.
* `--skip-code` skips the manual code check, as the WHDLoad version does — for
  owners of the original game who don't have the manual at hand. Without it the
  check works as in the original.

Copy the output directory to the Amiga and double-click **Start_EHB** (it runs
the script with IconX), or from a Shell: `cd` to the directory, then
`execute Start_EHB`. The script assigns `AB3D1:`, `AB3D2:` and `ab3:` to the
current directory and starts the game.

**Music:** the title/menu music comes from Team 17's `HackAB3D` (included in
the WHDLoad install). If it is in the game directory, `Start_EHB` starts it
first (once per boot); it stays resident and plays the music on the title
screens. It needs about 150 KB of extra Chip RAM.

## Extra keys

* **Amiga + Q** — quit to Workbench (in the game, in the menus and while a
  2-player game waits for the other Amiga)
* **Amiga + Return** — big view on/off, same as keypad Enter (for the A600 and
  other keyboards without a keypad)

Quitting removes the game's interrupts, restores the system display and gives
back all memory the game and the patch allocated (the patch keeps track of the
game's allocations), so the game can be started again.

## What the patch does

* 3D view: the game's 96×80 "copper chunky" buffer (12-bit colours) is moved to
  Fast RAM and converted to EHB every frame. Each chunky pixel is shown as a
  2×2 block of two EHB colours in a checkerboard pattern (a fixed palette of 32
  base colours + their half-brite versions, chosen for the game's colours).
* Big view (keypad Enter / Amiga + Return): 288×237 with 3×3 pixels, as on
  AGA; it is slower than the normal view.
* Frame (side columns) and bottom panel: the AGA sprites and the 256-colour
  panel are converted to EHB; only changed lines are redrawn.
* Title, menus, credits and the code prompt: the 128-colour picture gets an
  EHB palette computed at runtime; the menu text (AGA sprites) is drawn into
  the bitplanes and keeps its per-line colour gradient; fades are followed.
* Mission briefing text screen: the copper list is adjusted for ECS.

The patch adds only its own code and colour tables to the executable; no game
code or data is distributed.

## Notes

* **2-player modes:** selecting "1 PLAYER" in the menu switches to "2 PLAYER
  MASTER/SLAVE" — the original's serial-link mode, which needs a second Amiga
  connected with a null-modem cable. Without it the game waits on a black
  screen, as the AGA original does; Amiga + Q gets you out.
* The EHB conversion costs about 20–25 ms per frame on a 14 MHz 68020; on
  faster CPUs (e.g. a 33 MHz 68EC020) the game runs smoothly.
* Colours are approximations of the AGA original.
* In WinUAE, if the game crashes at the code prompt, try with JIT disabled
  (the game's protection code modifies itself).

## Building from source

`source/` contains the 68020 assembly (`ehb.s`, `title.s`, `extra.s`, vasm
Motorola syntax), the colour table generator (`tools/`, tables in `tab/`) and
`build.py`, which assembles the code (set `VASM` to your `vasmm68k_mot`) and
writes `abpatch.py`:

```
cd source
VASM=/path/to/vasmm68k_mot python3 build.py 1.0
```

---

## Polski

Patch uruchamia pełną wersję AGA gry **Alien Breed 3D** (Team 17, 1995) na
Amigach z OCS/ECS i procesorem 68020 lub szybszym, w trybie Extra-Half-Brite
(64 kolory). Testowany na prawdziwej Amidze 600 (ECS) z kartą Furia 68EC020,
w WinUAE oraz w emulatorze z Kickstartem 3.1.

### Wymagania

* Amiga z OCS lub ECS i procesorem **68020+** (oryginał też go wymaga)
* zalecana pamięć Fast (wystarcza 1 MB Chip + Fast)
* Kickstart 2.04 lub nowszy
* własny egzemplarz Alien Breed 3D (AGA), np. katalog `data` z instalacji
  WHDLoad
* Python 3 na PC do nałożenia patcha

### Instalacja

```
python3 abpatch.py [--skip-code] <katalog z danymi gry> <katalog wyjściowy>
```

W Windows zamiast `python3` użyj `py` (albo `python`), np.
`py abpatch.py --skip-code C:\Gry\AlienBreed3DAGA\data C:\Gry\AB3D_EHB`.

* Katalog z danymi zawiera `ABD.PK`, `includes/`, `levels/`, `sounds/` (w
  instalacji WHDLoad: katalog `data`). Pliki spakowane RNC ProPack są
  rozpakowywane automatycznie.
* Katalog wyjściowy musi być nowy albo pusty. Trafia do niego rozpakowana kopia
  gry, plik `AB3D_EHB`, skrypt `Start_EHB` i jego ikona.
* `--skip-code` pomija pytanie o kod z instrukcji, tak jak wersja WHDLoad — dla
  posiadaczy oryginału bez instrukcji pod ręką. Bez tej opcji zabezpieczenie
  działa jak w oryginale.

Skopiuj katalog wyjściowy na Amigę i kliknij dwukrotnie ikonę **Start_EHB**
(uruchamia skrypt przez IconX) albo w Shellu przejdź do katalogu i wpisz
`execute Start_EHB`.

**Muzyka:** muzykę na ekranach tytułowych dodaje `HackAB3D` od Team 17 (jest w
instalacji WHDLoad). Jeśli leży w katalogu gry, `Start_EHB` uruchamia go
najpierw (raz na sesję). Potrzebuje około 150 KB pamięci Chip.

### Dodatkowe klawisze

* **Amiga + Q** — powrót do Workbencha (w grze, w menu i podczas oczekiwania
  na drugą Amigę w trybie dla 2 graczy)
* **Amiga + Return** — duży widok 3×3, to samo co Enter z bloku numerycznego
  (dla A600 i innych klawiatur bez bloku numerycznego)

Przy wyjściu patch zdejmuje przerwania gry, przywraca ekran systemu i oddaje
całą pamięć zajętą przez grę i przez siebie, więc grę można uruchomić ponownie.

### Uwagi

* **Tryb dla 2 graczy:** pozycja „1 PLAYER” w menu przełącza na „2 PLAYER
  MASTER/SLAVE”, czyli oryginalną grę przez kabel null-modem z drugą Amigą. Bez
  niej gra czeka na czarnym ekranie, tak jak oryginał na AGA; wyjście:
  Amiga + Q.
* Konwersja do EHB kosztuje ok. 20–25 ms na klatkę przy 68020 14 MHz; na
  szybszych procesorach (np. 68EC020 33 MHz) gra działa płynnie.
* Kolory są przybliżeniem oryginału AGA.

## Credits

Patch by Leopold "Leon" Tupalski (TULAB), developed in a human-in-the-loop
collaboration with Claude (Anthropic): Claude did the reverse engineering,
68020 code and tooling; Leon directed the work, provided the hardware
knowledge and the original game, and tested on real machines.

Alien Breed 3D © 1995 Team 17. HackAB3D © Team 17. This project is not
affiliated with Team 17.

Licence: MIT (see LICENSE).
