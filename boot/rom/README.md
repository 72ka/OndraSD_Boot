# Definice z ROM Ondra+

Boot a nabídka volají rutiny ROM (ViLi) a používají její proměnné. Tyto
soubory jsou zkopírované z projektu ROM Ondra+ (v2.0), aby šlo kartu
sestavit bez překladu ROM:

| Soubor | Původ |
|---|---|
| `equ.asm` | `src/equ.asm`: společné definice ROM Ondra+ |
| `usrchr.asm` | `src/usrchr.asm`: uživatelské znaky 80h–86h |
| `vili_sym.inc` | `build/vili_sym.inc`: adresy ROM ViLi, vygenerované z překladu ROM |

Je potřeba je obnovit, jen když se v ROM změní adresy ViLi nebo tyto
definice. Pak znovu přeložit a ověřit boot na skutečném Ondrovi.
