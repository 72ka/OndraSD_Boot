# Jak přidat aplikaci

Aplikace se na kartu dostane pull requestem. Pošlete jednu složku s programem
a jeho popisem, o zbytek (převod popisu do kódování Ondry, umístění na kartě,
balení) se postará GitHub Actions.

## Postup

1. Udělejte fork repozitáře.
2. Ve složce kategorie, kam aplikace patří (`apps/HRY`, `apps/PROGRAMY`,
   `apps/DEMA`, `apps/DISKMAGY`…), vytvořte složku aplikace, např.
   `apps/HRY/mojehra/`. Jméno složky si zvolte libovolně, na kartu se nepřenáší.
3. Do složky dejte program a `popis.txt` (viz níže).
4. Volitelně si vše zkontrolujte: `python3 tools/karta.py kontrola`.
5. Otevřete pull request a vyplňte šablonu.

Kontrola v pull requestu ukáže chyby a v souhrnu běhu („Summary“) tabulku, jak
bude aplikace v nabídce vypadat, včetně zalomení popisu v panelu INFO.
V artefaktu **OndraSD_Boot-nahled** je celý obsah karty k vyzkoušení
(v emulátoru JOndra s OndraSD nebo na skutečném Ondrovi).

V artefaktu **web-nahled** je stránka s nabídkou, jak ji uvidí návštěvníci
webu (otevřete `index.html`).

Po sloučení vznikne automaticky nové vydání karty a aplikace se objeví na
webu.

## Složka aplikace

```
apps/HRY/mojehra/
├── MOJEHRA.BIN      program (právě jeden BIN nebo TAP)
├── popis.txt        název a popis
├── MOJEHRA/         volitelně: data, která program hledá v podadresáři
│   └── LEVEL1.DAT
└── NAVOD.ASC        volitelně: další soubory vedle programu (ne BIN/TAP/INI)
```

Na kartě z ní vznikne:

```
MENU/HRY/MOJEHRA.BIN
MENU/HRY/MOJEHRA.INI     z popis.txt
MENU/HRY/NAVOD.ASC
MENU/HRY/MOJEHRA/LEVEL1.DAT
```

### Program

- Právě jeden soubor `.BIN` nebo `.TAP` přímo ve složce aplikace.
- **Krátké jméno FAT 8.3 velkými písmeny** (např. `MOJEHRA.BIN`): firmware
  modulu vidí jen krátká jména, dlouhé jméno by se na kartě změnilo na
  `MOJEHR~1.BIN`.
- Pořadí v nabídce je podle jména souboru.
- Program dostane stejný stav jako při spuštění z OndraFM (DI, RAM v
  0000h–3FFFh, vypnuté video, modul na 9600 Bd, aktuální adresář modulu je
  adresář kategorie). Nesmí se nahrávat do oblasti zavaděče
  0CFA0h–0D2E4h ani nad 0D3A0h (zásobník a proměnné ViLi).

### popis.txt

Text v **UTF-8**, s diakritikou:

```
Moje hra
Plošinovka o sbírání diamantů v jeskyni.

Autor: Jan Novák 2026
```

- **1. řádek je název**: nejvýš 36 znaků, seznam v nabídce ukáže prvních 16.
- **Další řádky jsou popis** do panelu INFO: nejvýš 159 znaků (včetně konců
  řádků, každý počítá za 2). Zalamuje se po slovech na 20 znaků, prázdný
  řádek dělá mezeru.
- Jen znaky, které umí ROM Ondry: ASCII a česká a slovenská písmena.
  Kontrola nepodporované znaky označí.

### Data v podadresáři

Program, který si za běhu načítá další soubory (např. diskmag RESTORE 5
články `000INTRO.BIN`…), je musí mít v **podadresáři**. Kdyby ležely vedle
programu, objevily by se datové BIN soubory v nabídce. Podadresář se musí
jmenovat přesně tak, jak ho program hledá (nejvýš 8 znaků, velkými písmeny),
a program ho musí umět najít sám: když data nejsou v aktuálním adresáři,
přepne se do podadresáře příkazem `C` modulu (viz RESTORE 5).

### Další soubory vedle programu

Soubory, které program hledá v aktuálním adresáři (např. dokumenty pro SSM
Word), mohou ležet přímo ve složce aplikace. Nesmí to být BIN, TAP ani INI
a jména musí být 8.3 velkými písmeny. V jedné kategorii nesmí mít dvě
aplikace soubor stejného jména.

## Nová kategorie

Kategorie je složka v `apps/` se jménem adresáře na kartě (nejvýš 8 znaků,
velkými písmeny) a souborem `kategorie.txt`, jehož 1. řádek je název záložky
(nejvýš 14 znaků). Kategorie se řadí podle jména složky. Složka `apps/_HLAVNI`
je kategorie „Hlavní“ (soubory přímo v `MENU`).

Nabídka zvládne nejvýš 16 kategorií a 100 programů dohromady.

## Licence

Posílejte aplikace, které jsou veřejně ke stažení, nebo jejichž jste autor.
Pokud by autor nesouhlasil s tím, že je jeho aplikace na kartě, odstraníme ji.
