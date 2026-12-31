# OndraSD Boot

Kompletní obsah SD karty pro modul **OndraSD** k počítači **Tesla Ondra**:
spouštění z karty hned po zapnutí, nabídka programů rozdělená do kategorií
a sbírka her, programů, dem a diskmagů s popisy.

**Web: [72ka.github.io/OndraSD_Boot](https://72ka.github.io/OndraSD_Boot/)**:
aktuální seznam aplikací, nabídka k procházení stejně jako na Ondrovi, návod
a stažení karty i jednotlivých aplikací.

## Stažení

Nejnovější karta: **[OndraSD_Boot.zip](../../releases/latest/download/OndraSD_Boot.zip)**
(všechna vydání najdete v [Releases](../../releases)).

1. Kartu naformátujte na **FAT32** (jiný souborový systém firmware modulu
   nepřečte).
2. Obsah zipu rozbalte do **kořene** karty (ne do podsložky).
3. Kartu vložte do modulu OndraSD a zapněte Ondru s ROM **Ondra+ v2.0** nebo
   novější.

Nové vydání vzniká automaticky po každé změně aplikací.

## Co je na kartě

```
_BOOT.BIN        boot: ROM Ondra+ ho po startu nahraje z kořene karty
_MENU.BIN        nabídka programů z adresáře MENU
__LOADER.BIN     zavaděč pro „Zavést ze sítě“ (OndraFM)
_LOADER2.BIN
_ONDRAFM.BIN     správce souborů OndraFM
CTIMNE.TXT       stručný návod a seznam programů
MENU/            programy: soubory přímo v MENU = kategorie „Hlavní“
MENU/HRY.INI     název kategorie
MENU/HRY/        programy kategorie (PROGRAM.BIN + PROGRAM.INI s popisem)
MENU/DISKMAGY/RESTORE5/   data programu, který je hledá v podadresáři
```

## Ovládání

```
22.10.2026  Zdraví Vás ONDRA+          15:37:59
 Hlavní   Hry   Programy                         záložky kategorií
╔════════════════╗╔═ INFO ═════════════════╗
║Město robotů    ║║ Město robotů            ║
║Štěchovický pokl║║                         ║
║...             ║║ Vědeckofantastická      ║
║                ║║ počítačová hra.  ...    ║
╚═ 1/32 ═════════╝╚═════════════════════════╝
 ↑↓ výběr  ↵ spustit  ←→ kategorie
       OndraSD BOOT v1.0  CPU 2MHz
```

- **Šipky nahoru a dolů** vybírají program, **vlevo a vpravo** přepínají
  kategorie, **Enter** nebo **mezera** (FIRE) program spustí.
- **Mezera** při startu Ondry boot přeskočí a ukáže nabídku ROM;
  „Zavést ze sítě“ a OndraFM fungují jako dřív.
- Má-li modul hodiny (RTC), je nahoře datum a čas a po minutě bez klávesy se
  zapne spořič s velkými hodinami.
- Při načítání z karty je obraz tmavý (vypnuté video). Odezvou jsou diody
  Ondry, které se při každém čtení prohodí.

## Přidání aplikace

Aplikace se přidávají pull requestem: složka s programem a popisem
v `apps/`. Postup a pravidla jsou v [CONTRIBUTING.md](CONTRIBUTING.md).
Každý pull request automaticky zkontroluje pravidla a sestaví náhled karty
ke stažení.

## Struktura repozitáře

| Cesta | Obsah |
|---|---|
| `apps/` | aplikace po kategoriích, jedna složka = jedna aplikace |
| `boot/` | zdrojové texty `_BOOT.BIN` a `_MENU.BIN` (Z80, sjasmplus), viz [boot/README.md](boot/README.md) |
| `card/` | soubory, které jdou na kartu beze změny (zavaděče, OndraFM) |
| `tools/` | `karta.py` (kontrola a sestavení karty, web), převod textů do kódování ROM |
| `web/` | stránka pro GitHub Pages: náhled nabídky fontem ROM Ondry, seznam, návod |
| `.github/` | GitHub Actions: kontrola pull requestů, vydání karty, web |

## Sestavení u sebe

Potřebuje [sjasmplus](https://github.com/z00m128/sjasmplus) (v1.24.0)
a Python 3.

```sh
SJASM=/cesta/k/sjasmplus ./build.sh
```

Výsledek: `build/karta/` (kořen karty) a `build/OndraSD_Boot.zip`.
Samotná kontrola aplikací bez překladu: `python3 tools/karta.py kontrola`.

Web: `python3 tools/karta.py web --vystup build/web` a otevřít
`build/web/index.html` v prohlížeči (funguje i bez serveru).

## Autoři

Boot a nabídka: Jan Heřman (72ka). OndraFM a zavaděče: Martin1, Milan Ptáček.
Autoři aplikací jsou uvedeni v popisu každé aplikace.

Na kartě jsou hry a programy, které jsou veřejně ke stažení. Pokud jste
autorem a nelíbí se vám, že tu vaše aplikace je, napište nám (třeba přes
[Issues](../../issues)) a aplikaci z karty odstraníme.

## Licence

Boot, nabídka a nástroje (`boot/`, `tools/`, `build.sh`, `.github/`) jsou pod
licencí [MIT](LICENSE). Aplikace v `apps/` a soubory v `card/` patří svým
autorům, licence MIT se na ně nevztahuje.
