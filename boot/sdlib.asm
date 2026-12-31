;==============================================================================
; sdlib.asm - komunikace s modulem OndraSD pro _BOOT.BIN a _MENU.BIN
;
; Prekládá se s DISP na STUB (0CFA0h, oblast zavadece OndraFM _LOADER2.BIN):
; programy pro OndraFM tam nic nenahravaji, proto odsud muze LDR58 nahrat
; a spustit libovolny program. _BOOT.BIN tu lezi cely, _MENU.BIN si knihovnu
; pri startu zkopiruje.
;
; Vysilani T9600/T57k6 a prijem LDR58/R57K6 jsou prevzate z OndraFM
; (Martin1, joker07cz: github.com/joker07cz/OndraFM, LOADER/txd.asm
; a LOADER/loader.asm) pres port RESTORE 5 (Restore/ondra/ondrasd.asm).
; Casove kriticke smycky jsou BEZE ZMENY - kazda instrukce ma spocitane
; T-stavy pro 2 MHz. Zmeneno jen: typ bloku 2 nespousti program, ale vraci
; se volajicimu (DE = start), chyba prijmu vraci CY=1.
; TURBO (4 MHz): sd_init prepise vstupy T57k6, R57K6 a LDR58 skokem na
; varianty ...T podle _LOADER2.BIN z OndraFM (2MHz cesta tak zustane beze
; zmeny i bez zdrzeni) a T9600 vezme delsi casove konstanty.
;
; Vsechno bez preruseni (DI) a s VYPNUTYM VIDEEM: se zapnutym videem Ondra
; zastavuje procesor po dobu vykreslovani a bity by se natahly (OndraFM
; proto pred komunikaci dava out (0F7h),2). Vysilani si video vypne samo
; (mapovani podle PORT3), prijem nastavi port 3 = SD_RX_IO / SD_RX_RAM (RAM do
; 0000h-3FFFh). Volajici si pak mapovani a video vrati sam.
;
; Prikazy modulu (firmware 2.2, viz Restore/ondra/doc/ondrasd_fw_8051.asm):
;   A,n  rychlost (bit 0: 1 = 57 600 Bd)    D  vypis adresare (13 B/polozka, FFh)
;   C,jmeno11  zmena adresare                F,jmeno11  posli soubor (chybi = ticho)
;   K    verze firmware (1 B, 12h)           X  restart modulu
;==============================================================================

ONDRA_PORT_CTRL	equ	03h
ONDRA_PORT_OUT	equ	0Ah
SD_INPORT	equ	0FFE0h		; I/O okno, bit 6 = vstup ze site
SD_RX_IO	equ	00000110b	; RAM + I/O okno, video vypnuto
SD_RX_RAM	equ	00000010b	; RAM, video vypnuto

; port 0AH: D7-D5 ton, D4 rele, D3 STB, D2 TXD, D1 zluta LED, D0 zelena LED
; Hodnoty jako v _ONDRAFM.BIN a _LOADER2.BIN: RELE (D4) VYPNUTE. Port RESTORE
; 5 mel rele zapnute - pri kazdem prenosu sepnulo relé magnetofonu (preruseni
; ViLi ho kazdych 20 ms vraci podle PORT10 = 0Fh) a jeho prepnuti rusilo linku.
TXSTOP		equ	00001111b	; klid (= PORT10 po startu ROM)
TXSTART		equ	00001011b	; 9600: start-bit
TXMASK		equ	00000100b
TXFILL		equ	00001010b	; 9600: data
TXFILL57	equ	00001000b	; 57 600: start-bit a data

; --------------------------------------------
; odvysilani bajtu z A rychlosti 9600 Bd, sirka bitu 208T
; --------------------------------------------
T9600:	push	hl
	push	bc
	ld	l, a
	ld	a, (PORT3)	; video vypnout (DMA by zastavovalo procesor
	and	11111110b	; a natahovalo bity), mapovani podle PORT3
	out	(ONDRA_PORT_CTRL), a
	ld	a, (sd_t96h)	; casova konstanta (12, turbo 28)
	ld	h, a
	ld	c, 8		; 8 bitu
	ld	a, TXSTART
	out	(ONDRA_PORT_OUT), a	; 11T start-bit (log.0)
	rlc	l		;  8T
	rlc	l		;  8T 0.bit na 2.bit
	ld	b, h		;  4T
	nop			;  4T
	nop			;  4T
.bit:	djnz	$		; 13T/8T
	ld	a, l		;  4T
	and	TXMASK		;  7T
	or	TXFILL		;  7T
	out	(ONDRA_PORT_OUT), a	; 11T
	rrc	l		;  8T
	ld	b, h		;  4T
	dec	c		;  4T
	jr	nz, .bit	; 12T/7T
	djnz	$		; 13T/8T stop-bit
	rrc	l		;  8T dummy
	rrc	l		;  8T dummy
	ld	a, TXSTOP	;  7T
	out	(ONDRA_PORT_OUT), a	; 11T
	ld	a, (sd_t96s)	; delka stop-bitu (21, turbo 44)
	ld	b, a
	djnz	$
	pop	bc
	pop	hl
	ret

; --------------------------------------------
; odvysilani bajtu z A rychlosti 57600 Bd, sirka bitu 35T (odchylka 1 %)
; --------------------------------------------
; telo vysilani 57 600 Bd (A = bajt; meni A, C, H, L), pro T57k6 a sd_k
TX57_TELO	MACRO
	rlca			; prvni posun (vysila se pres 2. bit)
	ld	l, a
	ld	h, TXMASK	; maska v H zkrati AND ze 7T na 4T
	ld	a, (sd_ledy)	; diody Ondry (D1, D0) drzi stav po cely bajt
	or	TXFILL57
	ld	c, a
	out	(ONDRA_PORT_OUT), a	; start-bit (log. 0)
	rlc	l		;  8T
	ld	a, l		;  4T
	and	h		;  4T
	or	c		;  4T
	nop			;  4T
	out	(ONDRA_PORT_OUT), a	; 11T bit 0, spolu 35T
	rrc	l		;  8T
	ld	a, l		;  4T bit 1
	and	h
	or	c
	nop
	out	(ONDRA_PORT_OUT), a
	rrc	l
	ld	a, l		;     bit 2
	and	h
	or	c
	nop
	out	(ONDRA_PORT_OUT), a
	rrc	l
	ld	a, l		;     bit 3
	and	h
	or	c
	nop
	out	(ONDRA_PORT_OUT), a
	rrc	l
	ld	a, l		;     bit 4
	and	h
	or	c
	nop
	out	(ONDRA_PORT_OUT), a
	rrc	l
	ld	a, l		;     bit 5
	and	h
	or	c
	nop
	out	(ONDRA_PORT_OUT), a
	rrc	l
	ld	a, l		;     bit 6
	and	h
	or	c
	nop
	out	(ONDRA_PORT_OUT), a
	rrc	l
	ld	a, l		;     bit 7
	and	h
	or	c
	nop
	out	(ONDRA_PORT_OUT), a
	ld	a, c		;  4T
	or	h		;  4T TXD = 1, diody podle sd_ledy
	nop			;  4T
	nop			;  4T
	nop			;  4T
	nop			;  4T (24T jako puvodni rrca/or)
	out	(ONDRA_PORT_OUT), a	; 11T stop-bit
	ENDM

; telo vysilani 57 600 Bd ve 4 MHz (T57k6T, sd_kT)
TX57T_TELO	MACRO
	rlca			; vysila se pres 2. bit
	ld	l, a
	ld	h, TXMASK
	ld	a, (sd_ledy)	; diody Ondry drzi stav po cely bajt
	or	TXFILL57
	ld	c, a
	ld	b, 8
	rlc	l
	ld	a, c
	out	(ONDRA_PORT_OUT), a	; start-bit
	push	bc		; 11T
	pop	bc		; 10T
.tb:	ld	a, r		;  9T
	ld	a, r		;  9T
	ld	a, 0		;  7T
	ld	a, l		;  4T
	and	h		;  4T
	or	c		;  4T
	out	(ONDRA_PORT_OUT), a	; 11T
	rrc	l		;  8T
	djnz	.tb		; 13T
	ld	a, (sd_t96h)	; 13T
	ld	a, (sd_t96h)	; 13T
	ld	a, r		;  9T
	ld	a, c		;  4T
	or	h		;  4T TXD = 1, diody podle sd_ledy (69T jako puvodne)
	out	(ONDRA_PORT_OUT), a	; 11T stop-bit
	ENDM

T57k6:	push	hl		; (sd_init: v TURBU sem JP T57k6T)
	push	bc
	push	af
	ld	a, (PORT3)	; video vypnout (jako v T9600)
	and	11111110b
	out	(ONDRA_PORT_CTRL), a
	pop	af
	TX57_TELO
	pop	bc
	pop	hl
	ret			; delka stop-bitu vznikne z dalsich instrukci

; -------------------------------
; L O A D E R   5 8  (prijem souboru BIN rychlosti 57 600 Bd)
; registry: BC delka bloku, DE adresa zapisu, H adresa vstupu, L bajt, IX navrat
; vystup: CY=0 soubor nacten (DE = startovaci adresa z bloku typu 2)
;         CY=1 chyba (chybi stop-bit)
; -------------------------------
LDINIT:	di
	ld	h, high SD_INPORT
	ret

LDR58:	di
	ld	(ldr_sp), sp	; pro navrat z LAUNCH/ERROR odkudkoli
	ld	h, high SD_INPORT
	ld	ix, RDHDR1	; navratova adresa po nacteni typu bloku
	push	ix
	ld	a, SD_RX_IO
	out	(ONDRA_PORT_CTRL), a

; nacitaji se 3 nebo 5 bajtu hlavicky
RDHDR:	jp	R57K6		; 10T typ bloku
RDHDR1:	ld	c, l		;  4T
	push	ix		; 15T
	call	R57K6		; 17T adresa do DE
	ld	e, l		;  4T
	call	R57K6		; 17T
	ld	d, l		;  4T
	dec	c		;  4T je typ bloku 2?
	jp	nz, LAUNCH	; 10T
	call	R57K6		; 17T delka do BC
	ld	c, l		;  4T
	dec	de		;  6T v RDBITS se zvysi zpet
	call	R57K6		; 17T
	ld	b, l		;  4T

RDDATA:	jr	RDBYTE		; 12T prvni bajt
JPERR:	jp	ERROR		; 10T

; --- nacteni jednoho bajtu dat ---
RDBYTE:	ld	a, SD_RX_IO	;  7T
	out	(ONDRA_PORT_CTRL), a	; 11T
STOP2:	ld	a, (hl)		;  7T
	and	01000000b	;  7T
	jr	z, JPERR	; 12T/7T jeste musi trvat stop-bit
START2:	ld	a, (hl)		;  7T
	and	01000000b	;  7T start-bit?
	jp	nz, START2	; 10T

RDBITS:	and	0h		;  7T cekej 14T
	and	0h		;  7T
	ld	a, (hl)		;  7T bit 0
	rlca			;  4T
	rlca			;  4T
	rr	l		;  8T
	inc	de		;  6T
	inc	de		;  6T (35T)
	ld	a, (hl)		;  7T bit 1
	rlca
	rlca
	rr	l
	dec	bc		;  6T
	dec	de		;  6T (35T)
	ld	a, (hl)		;     bit 2
	rlca
	rlca
	rr	l
	nop			;  4T dummy 11T
	ld	a, (hl)		;  7T
	ld	a, (hl)		;     bit 3
	rlca
	rlca
	rr	l
	bit	6, (hl)		; 12T dummy
	ld	a, (hl)		;     bit 4
	rlca
	rlca
	rr	l
	bit	6, (hl)		; 12T dummy
	ld	a, (hl)		;     bit 5
	rlca
	rlca
	rr	l
	nop			;  4T dummy 11T
	ld	a, (hl)
	ld	a, (hl)		;     bit 6
	rlca
	rlca
	rr	l
	bit	6, (hl)		; 12T dummy
	ld	a, (hl)		;     bit 7
	rlca			;  4T
	rlca			;  4T

; ulozeni nacteneho bajtu do RAM
RDATA1:	ld	a, SD_RX_RAM	;  7T video off, cela RAM
	out	(ONDRA_PORT_CTRL), a	; 11T
	ld	a, l		;  4T
	rra			;  4T dotahni 7. bit
	ld	(de), a		;  7T
	ld	a, b		;  4T konec?
	or	c		;  4T
	jp	nz, RDBYTE	; 10T
; po datech nasleduje hlavicka: propad do R57K6, navrat pres IX na RDHDR1

; --- nacteni jednoho bajtu hlavicky ---
R57K6:	ld	a, SD_RX_IO	;  7T
	out	(ONDRA_PORT_CTRL), a	; 11T
STOP1:	ld	a, (hl)
	and	01000000b
	jr	z, ERROR	; jeste musi trvat stop-bit
START1:	ld	a, (hl)
	and	01000000b	; start-bit?
	jp	nz, START1

	and	0h		;  7T dummy
	and	0h		;  7T

	ld	a, (hl)		;  7T bit 0
	rlca
	rlca
	rr	l
	bit	6, (hl)		; 12T dummy
	ld	a, (hl)		;     bit 1
	rlca
	rlca
	rr	l
	bit	6, (hl)
	ld	a, (hl)		;     bit 2
	rlca
	rlca
	rr	l
	nop
	ld	a, (hl)		;     dummy
	ld	a, (hl)		;     bit 3
	rlca
	rlca
	rr	l
	bit	6, (hl)
	ld	a, (hl)		;     bit 4
	rlca
	rlca
	rr	l
	bit	6, (hl)
	ld	a, (hl)		;     bit 5
	rlca
	rlca
	rr	l
	bit	6, (hl)
	ld	a, (hl)		;     bit 6
	rlca
	rlca
	rr	l
	nop
	ld	a, (hl)		;     dummy
	ld	a, (hl)		;     bit 7
	rlca
	rlca
	rr	l		; Z = (L == 0), vyuziva sd_dir
	ret

; blok typu 2: soubor je cely nacteny, vrat se volajicimu
LAUNCH:	ld	sp, (ldr_sp)
	or	a		; CY=0
	ret

; chyba prijmu
ERROR:	ld	sp, (ldr_sp)
	scf
	ret

ldr_sp:	dw	0

; --------------------------------------------
; cekaci smycka: HL x 31T (pri vypnutem videu 65536 = 1 s)
; --------------------------------------------
sd_wait:
	dec	hl
	ld	a, h
	or	l
	jr	nz, sd_wait
	ret

; --------------------------------------------
; modul 9600 -> 57 600 Bd (jako OndraFM)
; --------------------------------------------
; Pred prikazem ~150 ms: modul po odeslani souboru jeste chvili pracuje
; (zavira soubor) a prikazy necte - podrzi jen prvni bajt, parametr by se
; ztratil a modul by zustal na 9600 Bd. Po prepnuti ~125 ms (OndraFM ceka
; pred prvnim prikazem ~130 ms a po prepnuti ~66 ms).
sd_fast:
	ld	hl, 5000	; ~155 ms
	call	sd_wait
	ld	a, 'A'
	call	T9600
	ld	a, 3
	call	T9600
	ld	hl, 4000	; ~125 ms, az se modul prepne
	call	sd_wait
	ld	a, 'I'		; dioda modulu: pracuje se (jako OndraFM)
	call	T57k6
	ld	a, 1
	jp	T57k6

; --------------------------------------------
; zpet na 9600 Bd (v tomto stavu nechava modul OndraFM i spoustene programy)
; --------------------------------------------
sd_slow:
	ld	hl, 2000	; modul po prenosu jeste dokoncuje praci s kartou
	call	sd_wait
	ld	a, 'I'		; dioda modulu zhasnout
	call	T57k6
	xor	a
	call	T57k6
	ld	a, 'A'
	call	T57k6
	xor	a
	call	T57k6
	ld	hl, 2000	; ~60 ms, az se modul prepne
	jp	sd_wait

; --------------------------------------------
; nahraj a spust soubor BIN (57 600 Bd): HL -> jmeno 11 znaku
; Po nahrani modul zpet na 9600 Bd, skok na start s RAM v 0000h, vypnutym
; videem a DI (jako OndraFM). Pri chybe prenosu modul zpet na 9600 Bd
; a studeny start ROM (nahrany program uz mohl prepsat volajiciho).
; --------------------------------------------
sd_run:	di
	call	sd_blik		; cteni souboru: prohodit diody
	push	hl		; HL = jmeno souboru
	ld	hl, 8000h	; ~0,5 s klidu pred prikazem (pojistka: modul muze
	call	sd_wait		; jeste dokoncovat predchozi praci s kartou)
	ld	a, (sd_mhz)	; TURBO: smycka bezi 2x rychleji, cekat znovu
	cp	'2'
	ld	hl, 8000h
	call	nz, sd_wait
	pop	hl
	ld	a, 'F'
	call	sd_cmd_name
	call	LDR58
	jr	c, .chyba
	push	de
	call	sd_slow
	ld	a, SD_RX_RAM	; RAM v 0000h-3FFFh, video vypnute (sd_slow
	out	(ONDRA_PORT_CTRL), a	; vysilanim nastavil mapovani podle PORT3)
	pop	hl
	jp	(hl)
.chyba:	ld	hl, 0		; ~1 s: modul dovysila zbytek souboru
	call	sd_wait
	call	sd_slow
	xor	a		; ROM, video vypnuto
	out	(ONDRA_PORT_CTRL), a
	jp	0

sd_t96h:	db	12
sd_mhz:		db	'2'		; takt CPU jako znak (pro vypis)
sd_t96s:	db	21
sd_ledy:	db	00000001b	; diody Ondry pri vysilani 57 600: D1 zluta, D0
					; zelena (0 = sviti), sviti vzdy jedna

; --------------------------------------------
; diody Ondry prohodit (kazde cteni souboru nebo adresare: odezva, kdyz je
; obraz pri prenosu tmavy) a hned je ukazat. Zachova vse krome AF.
; --------------------------------------------
sd_blik:
	ld	a, (sd_ledy)
	xor	00000011b
	ld	(sd_ledy), a
	or	TXSTOP & 11111100b	; klid linky (TXD = 1) s diodami
	out	(ONDRA_PORT_OUT), a
	ret

; --------------------------------------------
; 4 MHz: vysilani 57 600 Bd, sirka bitu 69T (_LOADER2.BIN OndraFM, D225h)
; --------------------------------------------

T57k6T:	push	hl
	push	bc
	push	af
	ld	a, (PORT3)	; video vypnout
	and	11111110b
	out	(ONDRA_PORT_CTRL), a
	pop	af
	TX57T_TELO
	pop	bc
	pop	hl
	ret

; --------------------------------------------
; 4 MHz: bajt hlavicky do L (_LOADER2.BIN OndraFM, D16Dh), bit 69T
; --------------------------------------------
R57K6T:	ld	a, SD_RX_IO
	out	(ONDRA_PORT_CTRL), a
	ld	l, 80h		; znacka: po 8 bitech vypadne do CY
	ld	a, (hl)
	and	01000000b
	jp	z, ERROR	; jeste musi trvat stop-bit
R57K6T_ST:			; (sd_k: L = 80h, port nastaveny)
.st:	ld	a, (hl)
	and	01000000b	; start-bit?
	jp	nz, .st
	push	bc		; 11T
	pop	bc		; 10T
	ld	a, (sd_t96h)	; 13T
.bit:	push	bc		; 11T
	pop	bc		; 10T
	ld	a, (sd_t96h)	; 13T
	ld	a, (hl)		;  7T
	rlca			;  4T
	rlca			;  4T
	rr	l		;  8T
	jr	nc, .bit	; 12T
	ret

; --------------------------------------------
; 4 MHz: LOADER 58 (_LOADER2.BIN OndraFM, D11Eh), vstup a vystup jako LDR58
; --------------------------------------------
LDR58T:	di
	ld	(ldr_sp), sp
	ld	h, high SD_INPORT
.hlav:	call	R57K6T		; typ bloku
	ld	c, l
	call	R57K6T		; adresa
	ld	e, l
	call	R57K6T
	ld	d, l
	dec	c		; typ 2 = start
	jp	nz, LAUNCH
	call	R57K6T		; delka
	ld	c, l
	call	R57K6T
	ld	b, l
.data:	ld	a, SD_RX_IO
	out	(ONDRA_PORT_CTRL), a
	ld	l, 80h
	ld	a, (hl)
	and	01000000b
	jp	z, ERROR	; jeste musi trvat stop-bit
.st:	ld	a, (hl)
	and	01000000b
	jp	nz, .st
	push	bc
	pop	bc
	ld	a, (sd_t96h)
.bit:	push	bc
	pop	bc
	ld	a, (sd_t96h)
	ld	a, (hl)
	rlca
	rlca
	rr	l
	jr	nc, .bit
	ld	a, SD_RX_RAM
	out	(ONDRA_PORT_CTRL), a
	ld	a, l
	ld	(de), a
	inc	de
	dec	bc
	ld	a, b
	or	c
	jp	nz, .data
	jp	.hlav


; Konec casti, ktera musi lezet v oblasti zavadece OndraFM (do D2E4h): bezi
; i behem nahravani programu (sd_run) a programy pro OndraFM sem nic
; nenahravaji. Zbytek knihovny (vypis, INI, K) se pak uz nevola.
sd_bezpecne_konec:

; --------------------------------------------
; prikaz s 11znakovym jmenem: A = prikaz, HL -> jmeno (57 600 Bd)
; --------------------------------------------
sd_cmd_name:
	call	T57k6
	ld	b, 11
.c:	ld	a, (hl)
	call	T57k6
	inc	hl
	djnz	.c
	ret

; --------------------------------------------
; verze firmware (57 600 Bd): A = odpoved na K, CY=1 chyba
; --------------------------------------------
sd_ver:	ld	(ldr_sp), sp	; ERROR se vraci odsud
	jp	sd_k

; --------------------------------------------
; K a odpoved (verze firmware, 57 600 Bd), vystup A, CY=0.
; Firmware pred kazdym vysilanim ceka L040D (35 us) - odpoved muze prijit
; uz ~45 us po zacatku naseho stop-bitu. Vysilani a ret by trvaly skoro tak
; dlouho (spatne precteny bajt = spatna koncova znacka v sd_text = zamrznuti).
; Proto se K vysila primo tady a hned po stop-bitu se ceka na start-bit
; (START1, v TURBU R57K6T_ST), asi 20 us. Volajici nastavi ldr_sp.
; Slouzi i jako synchronizace: modul odpovi, az dokonci predchozi praci.
; --------------------------------------------
sd_k:	di			; (sd_init: v TURBU sem JP sd_kT)
	ld	a, (PORT3)	; video vypnout
	and	11111110b
	out	(ONDRA_PORT_CTRL), a
	ld	a, 'K'
	TX57_TELO		; K, po stop-bitu hned prijem (~20 us)
	ld	hl, 0FF80h	; H = I/O okno (SD_INPORT), L = znacka pro R57K6T
	ld	a, SD_RX_IO
	out	(ONDRA_PORT_CTRL), a
	call	START1
	ld	a, l
	or	a		; CY=0
	ret
sd_kT:	di
	ld	a, (PORT3)	; video vypnout
	and	11111110b
	out	(ONDRA_PORT_CTRL), a
	ld	a, 'K'
	TX57T_TELO
	ld	hl, 0FF80h
	ld	a, SD_RX_IO
	out	(ONDRA_PORT_CTRL), a
	call	R57K6T_ST
	ld	a, l
	or	a
	ret

; --------------------------------------------
; vypis adresare do bufferu DE, konci FFh (57 600 Bd), CY=1 chyba
; smycka ma stejnou stavbu jako GETREC v OndraFM, aby stihla mezeru mezi bajty
; --------------------------------------------
sd_dir:	ld	(ldr_sp), sp
	call	sd_blik		; cteni adresare: prohodit diody
	push	de
	ld	a, 'D'
	call	T57k6
	call	LDINIT
	pop	de
.rec:	call	R57K6		; 17T
	ld	a, l		;  4T
	ld	(de), a		;  7T
	inc	de		;  6T
	inc	a		;  4T FFh = konec
	jr	nz, .rec	; 12T
	; Po FFh firmware jeste dokoncuje praci s kartou (L0A45) a z dalsich
	; bajtu by si podrzel jen prvni: dalsi prikaz (F, C + jmeno) by se
	; ztratil. K se podrzi a odpoved prijde, az je modul volny.
	jp	sd_k

; --------------------------------------------
; maly textovy soubor (INI): HL -> jmeno 11 znaku, DE -> buffer 256 B
; zarovnany na stranku, C = verze firmware (odpoved na K). 57 600 Bd.
; Za F se hned posle K: modul behem posilani souboru prikazy necte, takze
; odpovi az po souboru. Chybejici soubor = prijde hned jen verze.
; Vystup: E = pocet bajtu (dlouhy soubor se v bufferu zacykli), CY=1 chyba
; --------------------------------------------
sd_text:
	ld	(ldr_sp), sp
	call	sd_blik		; cteni souboru: prohodit diody
	push	de
	ld	a, 'F'
	call	sd_cmd_name
	ld	a, 'K'
	call	T57k6
	call	LDINIT
	pop	de
.rec:	call	R57K6		; 17T
	ld	a, l		;  4T
	cp	c		;  4T verze = konec
	ret	z		;  5T (CY=0)
	ld	(de), a		;  7T
	inc	e		;  4T
	jr	.rec		; 12T

; --------------------------------------------
; nastaveni podle rychlosti CPU. TURBO se pozna podle casove konstanty
; serioveho vstupu ViLi, kterou ROM Ondra+ pri startu nastavi pro 4 MHz
; (get_cpu_speed: TSIN1 = 43 misto 19).
; --------------------------------------------
sd_init:
	ld	a, (TSIN1)
	cp	30
	ret	c		; 2 MHz: vse jak je prelozeno
	ld	a, '4'
	ld	(sd_mhz), a
	ld	a, 28		; T9600 pro 4 MHz (jako OndraFM)
	ld	(sd_t96h), a
	ld	a, 44
	ld	(sd_t96s), a
	ld	hl, T57k6
	ld	de, T57k6T
	call	.jp
	ld	hl, R57K6
	ld	de, R57K6T
	call	.jp
	ld	hl, sd_k
	ld	de, sd_kT
	call	.jp
	ld	hl, LDR58
	ld	de, LDR58T
.jp:	ld	(hl), 0C3h	; JP DE
	inc	hl
	ld	(hl), e
	inc	hl
	ld	(hl), d
	ret
