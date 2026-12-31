#!/bin/sh
# Sestavení karty OndraSD: _BOOT.BIN a _MENU.BIN, kontrola aplikací, obsah
# karty v build/karta/ a archiv build/OndraSD_Boot.zip.
#
# Použití: ./build.sh
# Proměnné: SJASM (sjasmplus, výchozí "sjasmplus"), PYTHON (výchozí python3),
# SOUHRN (soubor, kam se připíše přehled karty v Markdownu, např.
# $GITHUB_STEP_SUMMARY).
set -e
cd "$(dirname "$0")"
SJASM=${SJASM:-sjasmplus}
PYTHON=${PYTHON:-python3}

# 1. boot a nabídka (texty v kódování ROM Ondry)
mkdir -p boot/build
$PYTHON tools/texty.py boot/texty.txt boot/build/texty.inc
$PYTHON tools/texty.py boot/texty.txt boot/build/texty_boot.inc t_chybi_menu t_chyba_sd t_reset
(cd boot &&
	"$SJASM" --nologo --msg=war boot.asm --raw=build/_BOOT.BIN --sym=build/boot.sym --lst=build/boot.lst &&
	"$SJASM" --nologo --msg=war menu.asm --raw=build/_MENU.BIN --sym=build/menu.sym --lst=build/menu.lst)

# 2. kontrola aplikací a sestavení karty
$PYTHON tools/karta.py sestav --boot boot/build --vystup build ${SOUHRN:+--souhrn "$SOUHRN"}
