;==============================================================================
; _BOOT.BIN - první stupeň bootu z karty OndraSD
;
; Nahrává ho ROM Ondra+ po startu z kořene karty (9600 Bd, zavaděč ViLi).
; Přepne modul na 57 600 Bd, v kořeni karty najde _MENU.BIN a nahraje ho
; rychlým zavaděčem OndraFM (LDR58). Chybí-li _MENU.BIN, vypíše hlášení.
;
; Leží na BOOT_ORG (B000h), mimo _MENU.BIN (4000h-4FFFh) i výpis kořene
; (8000h). Knihovnu sdlib.asm má vlastní; _MENU.BIN si svou kopii dává do
; oblasti zavaděče OndraFM (0CFA0h).
;
; Stav po ROM: DI, RAM v 0000h-3FFFh (RAMCALL), zásobník ViLi, modul
; 9600 Bd, vysílání zavaděče zastavené, aktuální adresář kořen.
;==============================================================================

	include	"rom/equ.asm"
	include	"rom/vili_sym.inc"
	include	"verze.inc"			;VERZE (zatím jen pro přehled)

BOOT_ORG	equ	0B000h
ROOT_DIR	equ	8000h		;výpis kořene karty (do BOOT_ORG, asi 2 500 položek)

	org	0			;soubor BIN: 01, adresa, délka, data ... 02, start
	db	01h
	dw	BOOT_ORG
	dw	delka
	disp	BOOT_ORG

boot:	di
	call	sd_init			;TURBO: rutiny pro 4 MHz
	ld	a,TXSTOP		;linka do klidu
	out	(ONDRA_PORT_OUT),a
	call	sd_fast			;modul na 57 600 Bd
	ld	de,ROOT_DIR
	call	sd_dir
	ld	hl,t_chyba_sd
	jr	c,chyba
	ld	hl,ROOT_DIR		;hledat _MENU.BIN mezi soubory
.polozka:
	ld	a,(hl)
	inc	a			;FFh = konec výpisu
	jr	z,.chybi
	push	hl
	ld	de,jm_menu
	ld	b,11
.znak:	ld	a,(de)
	cp	(hl)
	jr	nz,.jiny
	inc	de
	inc	hl
	djnz	.znak
	xor	a			;jméno sedí (atribut z výpisu je nespolehlivý,
					;viz je_soubor v menu.asm)
.jiny:	pop	hl
	jr	z,.nalezen
	ld	de,13			;další položka výpisu
	add	hl,de
	jr	.polozka
.nalezen:
	ld	hl,jm_menu
	jp	sd_run			;nahraje a spustí, při chybě studený start
.chybi:	ld	hl,t_chybi_menu

; Hlášení na obrazovku (HL), modul zpět na 9600 Bd (jinak by ho ROM po
; resetu nepoznala) a čekat na reset.
chyba:	push	hl
	call	sd_slow
	ld	a,00000001b		;ROM do 0000h, video zapnuté
	ld	(PORT3),a
	out	(ONDRA_PORT_CTRL),a
	ei
	ld	a,CC_ESCAPE		;ESC I: výchozí okna
	rst	010h
	ld	a,"I"
	rst	010h
	ld	hl,vili.TXTINIT		;smazat a záhlaví „Zdraví Vás ONDRA+“
	ld	b,vili.INILEN
	call	vili.PRMSG
	ld	a,CC_ROW
	rst	010h
	ld	a,8
	rst	010h
	pop	hl
	call	tisk
	ld	a,CC_ROW
	rst	010h
	ld	a,10
	rst	010h
	ld	hl,t_reset
	call	tisk
.stuj:	halt
	jr	.stuj

; text zakončený nulou (HL) na obrazovku
tisk:	ld	a,(hl)
	or	a
	ret	z
	rst	010h
	inc	hl
	jr	tisk

jm_menu:
	db	"_MENU   BIN"

	include	"build/texty_boot.inc"
	include	"sdlib.asm"

	ASSERT	$ <= 0CC58h		;pod ASCIIFILE ViLi

konec:	db	02h			;start
	dw	boot
	ent
delka	equ	konec-BOOT_ORG
