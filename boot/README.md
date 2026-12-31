# _BOOT.BIN a _MENU.BIN

| Soubor | Co dělá |
|---|---|
| `_BOOT.BIN` | 1. stupeň (B000h): modul na 57 600 Bd, nahraje `_MENU.BIN` rychlým zavaděčem OndraFM |
| `_MENU.BIN` | nabídka (4000h): programy z adresáře `MENU`, vybraný program nahraje a spustí |

ROM Ondra+ (v2.0 a novější) po startu zjistí, jestli je na lince modul
OndraSD, a nahraje z kořene karty `_BOOT.BIN`. Bez modulu nebo s mezerou
pokračuje svou nabídkou.

## Zdroje

| Soubor | Obsah |
|---|---|
| `boot.asm` | `_BOOT.BIN` |
| `menu.asm` | `_MENU.BIN`: kategorie, seznam, panel INFO, hodiny, spořič |
| `sdlib.asm` | komunikace s modulem OndraSD (společná) |
| `znaky.asm` | znaky 87h–8Fh nabídky (šipky, Enter, blok) |
| `texty.txt` | zprávy (UTF-8, převod do kódování ROM dělá `tools/texty.py`) |
| `verze.inc` | verze v patičce nabídky |
| `rom/` | definice z ROM Ondra+, viz [rom/README.md](rom/README.md) |

Překlad je součástí `../build.sh` (výstup do `build/`).

## Nabídka

- **Kategorie** jsou podadresáře `MENU`, seřazené podle jména; soubory BIN
  přímo v `MENU` tvoří první kategorii „Hlavní“. Prázdné adresáře se
  vynechají. Název záložky je první řádek `MENU/<KAT>.INI` (nejvýš 14 znaků),
  bez INI jméno adresáře.
- **Programy** jsou soubory `*.BIN` kategorie, seřazené podle jména.
- **INI programu** (`JMENO.INI` vedle `JMENO.BIN`, kódování ROM Ondry,
  KOI-8 ČS): první řádek je název (nejvýš 36 znaků, seznam ukáže 16), další
  řádky popis do panelu INFO (zalamuje se po slovech na 20 znaků, nejvýš
  159 znaků, čte se nejvýš 256 bajtů). Bez INI se ukáže jméno souboru.
  INI na kartě vyrábí `tools/karta.py` z `popis.txt` aplikace.
- **Hodiny**: má-li modul RTC (odpověď `+` na příkaz `P`), je nahoře datum
  a čas. Z RTC se čte při startu a každou celou minutu, sekundy mezi tím
  počítá nabídka podle přerušení (50 Hz).
- **Spořič**: po minutě bez klávesy (jen s RTC) velké hodiny, sekundy
  a datum se dnem v týdnu. Každou minutu se posunou, aby se obraz
  nevypaloval. Libovolná klávesa vrátí nabídku.
- Patička ukazuje verzi (`verze.inc`) a zjištěný takt (2 nebo 4 MHz).
- Načítání z karty probíhá s vypnutým videem. Odezvou jsou diody Ondry:
  každé čtení souboru nebo adresáře prohodí, která z nich svítí.

## Spuštěný program

Dostane stejný stav jako z OndraFM: DI, RAM v 0000h–3FFFh, vypnuté video,
modul na 9600 Bd, aktuální adresář modulu je adresář jeho kategorie. Program
se nesmí nahrávat do oblasti zavaděče 0CFA0h–0D2E4h (`_LOADER2.BIN`) ani do
zásobníku a proměnných ViLi (0D3A0h výš).

## Jak to funguje

- `sdlib.asm`: vysílání a příjem 57 600 Bd jsou převzaté z OndraFM
  (`_LOADER2.BIN`) s přesně spočítanými T-stavy. Při TURBU (4 MHz, pozná se
  podle konstanty `TSIN1`, kterou nastavuje ROM Ondra+) se vstupy přepíšou na
  varianty pro 4 MHz.
- Vysílá se s vypnutým videem: DMA videa zastavuje procesor a bity by se
  natáhly. Na port 0Ah se nesmí poslat bit 4 (relé magnetofonu), cvakání
  relé ruší linku.
- `_MENU.BIN` si knihovnu zkopíruje do oblasti zavaděče OndraFM (0CFA0h),
  odkud nahrává a spouští programy, které mohou přepsat všechno ostatní.
- Výpis adresáře modulu INI soubory neukazuje (firmware vypisuje jen BIN,
  TAP a adresáře) a na neexistující soubor modul neodpoví vůbec. Proto se za
  `F JMENO.INI` hned pošle `K` (verze firmware): modul během posílání souboru
  příkazy nečte, takže verze přijde až za souborem, nebo hned, když soubor
  neexistuje.
- Atribut položek ve výpisu `D` se nepoužívá (firmware ho ORuje s pracovní
  proměnnou), soubor se pozná podle přípony BIN/TAP.
- Po výpisu adresáře a po souboru firmware ještě pracuje s kartou a z příkazu
  poslaného hned potom by podržel jen první bajt. `sd_dir` proto končí
  synchronizací `K`.
- Nabídka kreslí přímo do videopaměti: glyfy znaků si při startu nechá
  vykreslit rutinou ViLi `WRITE`. Panel INFO se kreslí, až nečeká žádná
  klávesa, takže šipky reagují hned.

## Omezení

- Komunikace bez časových limitů: když modul uprostřed přenosu přestane
  odpovídat, Ondra čeká (jako OndraFM). Chyba přenosu při nahrávání programu
  končí studeným startem ROM.
- Nejvýš 100 programů ve všech kategoriích dohromady a 16 kategorií.
- Programy, které samy komunikují s modulem jen rychlostí pro 2 MHz, v TURBU
  nefungují, ať se spustí odkudkoli.
