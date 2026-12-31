;==============================================================================
; _MENU.BIN - nabídka programů z adresáře MENU na kartě OndraSD
;
; Nahrává ho _BOOT.BIN (57 600 Bd). Obrazovka (40 x 21 znaků):
;
;   0  datum             Zdraví Vás ONDRA+              čas
;   2  záložky kategorií (šipky vlevo/vpravo)
;   3  ╔ seznam (16 zn.) ╗╔ INFO: název, popis, soubor (20 zn.) ╗
;  18  ╚═ 3/9 ═══════════╝╚═══════════════════════════════════════╝
;  19  nápověda
;  20  OndraSD BOOT v1.2  CPU 2MHz
;
; Kategorie jsou podadresáře MENU (jejich BIN soubory), soubory BIN přímo
; v MENU jsou kategorie „Hlavní“. Název kategorie je první řádek INI se
; jménem adresáře (MENU/HRY.INI pro MENU/HRY), jinak jméno adresáře.
; Program: první řádek JMENO.INI je název (nejvýš TITMAX znaků), další řádky
; popis do panelu INFO (zalamuje se po slovech). Bez INI jméno souboru.
; INI se čte do 256 bajtů. Výpis adresáře modulu INI neukazuje (jen BIN,
; TAP a adresáře), proto se na každý ptá zvlášť (sd_text v sdlib.asm).
; Kategorie i položky jsou seřazené podle jména adresáře / souboru.
;
; Po SPORIC_S sekundách bez klávesy (jen s hodinami v modulu) spořič: velké
; hodiny a datum se dnem v týdnu, každou minutu jinde. Klávesa ho ukončí.
;
; Kreslí se přímo do videopaměti (zn): ViLi PRINT se zapnutým videem stojí asi
; 8 ms na znak, vlastní zápis asi 2 ms. Glyfy si nabídka při startu nechá
; vykreslit rutinou ViLi WRITE a uloží si je do CACHE.
;
; Spuštěný program dostane stav jako z OndraFM: DI, RAM v 0000h-3FFFh,
; vypnuté video, modul 9600 Bd, aktuální adresář je adresář jeho kategorie.
; Nesmí se nahrávat do oblasti zavaděče 0CFA0h-0D3FFh (platí i pro OndraFM).
;
; Paměť:
;   4000h-5BFFh  program (z něj se knihovna sdlib.asm kopíruje na STUB)
;   5C00h-5CFFh  buffer INI (zarovnaný na stránku)
;   5D00h-653Fh  glyfy znaků 20h-7Fh, 80h-8Fh, C0h-FFh (po 12 B)
;   6600h-67FFh  kategorie (MAXKAT x KAT_Z)
;   6800h-68C7h  ukazatele na položky (po kategoriích, seřazené)
;   6900h-BA3Fh  položky (MAXPOL x ZAZNAM)
;   BB00h-CF9Fh  výpis adresáře
;   CFA0h-D39Fh  sdlib.asm; část pro nahrání a spuštění programu do D2E4h
;                (oblast _LOADER2.BIN OndraFM), zbytek se pak už nevolá
;==============================================================================

	include	"rom/equ.asm"
	include	"rom/vili_sym.inc"
	include	"verze.inc"

STUB		equ	0CFA0h
MORG		equ	4000h
INI_BUF		equ	5C00h
CACHE		equ	5D00h
KATEG		equ	6600h
UKAZ		equ	6800h
POLOZKY		equ	6900h
DIR_BUF		equ	0BB00h

TITMAX		equ	36		;název programu
POPMAX		equ	159		;popis (zbytek INI)
Z_TITUL		equ	11		;záznam položky: 11 B jméno FAT, název, popis
Z_POPIS		equ	11+TITMAX+1
ZAZNAM		equ	Z_POPIS+POPMAX+1
MAXPOL		equ	100
MAXKAT		equ	16
KAT_Z		equ	32		;záznam kategorie:
K_JMENO		equ	0		;  11 B jméno adresáře (mezery = MENU samo)
K_NAZEV		equ	11		;  název záložky (KATMAX znaků + 0)
KATMAX		equ	14
K_PRVNI		equ	26		;  první položka v UKAZ
K_POCET		equ	27		;  počet položek
K_VYBER		equ	28		;  vybraná položka (pamatuje se při přepínání)
K_HORNI		equ	29		;  první viditelná položka
K_NACTENO	equ	30		;  popisy (INI) položek už načtené

	ASSERT	CACHE+176*12 <= KATEG
	ASSERT	KATEG+MAXKAT*KAT_Z <= UKAZ
	ASSERT	UKAZ+2*MAXPOL <= POLOZKY
	ASSERT	POLOZKY+MAXPOL*ZAZNAM <= DIR_BUF

; rozložení obrazovky
R_ZALOZKY	equ	2
R_RAM		equ	3		;horní okraj rámečků
R_SEZ		equ	4		;první řádek seznamu a panelu
VIS		equ	14		;řádků seznamu a panelu
R_DOLE		equ	R_SEZ+VIS	;spodní okraj rámečků
R_NAPOVEDA	equ	19
R_PATA		equ	20
S_SEZ		equ	1		;seznam: sloupce 1-16
W_SEZ		equ	16
S_INFO		equ	19		;panel INFO: sloupce 19-38
W_INFO		equ	20

SPORIC_S	equ	60		;spořič po minutě bez klávesy
BLOK		equ	8Ch		;plný blok (znaky.asm)

KL_NAHORU	equ	080h		;kódy kláves ViLi
KL_VLEVO	equ	081h
KL_VPRAVO	equ	082h
KL_DOLU		equ	083h

	org	MORG-5		;soubor BIN: 01, adresa, délka, data ... 02, start
	db	01h
	dw	MORG
	dw	delka

start:	di
	ld	hl,stub_src		;komunikace do oblasti zavaděče
	ld	de,STUB
	ld	bc,stub_len
	ldir
	call	sd_init			;TURBO: rutiny pro 4 MHz
	xor	a			;ROM do 0000h, video VYPNUTÉ: obraz se zapne, až
	ld	(PORT3),a		;bude hotová načítací obrazovka (RAMCALL mapoval RAM)
	out	(ONDRA_PORT_CTRL),a
	ld	hl,znaky		;znaky 80h-8Fh (rámeček ROM a vlastní)
	ld	(USRCHARGEN),hl
	ld	a,(sd_mhz)		;takt do patičky
	ld	(t_mhz),a

	ld	a,TXSTOP		;linka do klidu
	out	(ONDRA_PORT_OUT),a
	call	glyfy			;CACHE z ViLi WRITE (video vypnuté)
	ld	de,0			;roh, kam WRITE kreslil, smazat
	ld	c,0
	ld	a,' '
	call	zn
	call	zahlavi			;načítací obrazovka (video pořád vypnuté)
	ld	de,9*256
	ld	hl,t_nacitam
	call	stred
	call	video_zap
	call	obnov			;(DI: port 3 nezapíše přerušení)
	call	sd_fast			;modul na 57 600 Bd (sd_run ho nechal na 9600)
	call	sd_ver			;verze firmware: konec souboru v sd_text
	jp	c,chyba_sd
	ld	(verze),a
	call	skenuj			;kategorie a položky (při chybě do chyba)
	call	sd_slow			;mimo přenosy modul na 9600 Bd (reset, ROM)
	call	obnov			;ROM do 0000h (rtc_test volá SERIN z ROM)
	call	rtc_test		;hodiny v modulu?
	ld	a,(rtc)
	or	a
	call	nz,cti_cas
	ei
	call	nabidka
	; vybraná položka: modul do jejího adresáře, nahrát a spustit
	di
	ld	a,TXSTOP
	out	(ONDRA_PORT_OUT),a
	call	sd_fast
	ld	hl,jm_koren
	call	sd_cd
	jp	c,chyba_sd
	ld	hl,jm_menu
	call	sd_cd
	jp	c,chyba_sd
	call	kat_ix
	ld	a,(ix+K_JMENO)
	cp	' '			;kategorie Hlavní = MENU samo
	jr	z,.spust
	push	ix
	pop	hl
	call	sd_cd
	jp	c,chyba_sd
.spust:	call	aktualni
	jp	sd_run			;HL -> jméno; při chybě studený start ROM

chyba_sd:
	ld	hl,t_chyba_sd
; Hlášení (HL) a čekat na reset. Modul zpět na 9600 Bd, aby ho ROM poznala.
chyba:	push	hl
	call	sd_slow
	call	obnov
	ei
	call	zahlavi
	ld	a,8
	call	radek
	pop	hl
	call	tisk
	ld	a,10
	call	radek
	ld	hl,t_reset
	call	tisk
	call	video_zap
.stuj:	halt
	jr	.stuj

; mapování podle PORT3 (ROM, video) po přenosu
obnov:	ld	a,(PORT3)
	out	(ONDRA_PORT_CTRL),a
	ret

; C jméno (HL, 11 znaků) a počkat, až to modul udělá: za C hned K, modul
; odpoví verzí až po změně adresáře (příkazy čte po jednom). CY = chyba.
sd_cd:	ld	(ldr_sp),sp		;ERROR v sdlib se vrací odsud
	ld	a,'C'
	call	sd_cmd_name
	jp	sd_k

;==============================================================================
; Načtení karty: kategorie a položky (57 600 Bd, DI)
;==============================================================================
skenuj:	ld	hl,jm_koren		;kořen: je tam adresář MENU?
	call	sd_cd
	jp	c,chyba_sd
	ld	de,DIR_BUF
	call	sd_dir
	jp	c,chyba_sd
	ld	de,jm_menu
	call	najdi_adr
	ld	hl,t_bez_adresare
	jp	nz,chyba
	ld	hl,jm_menu
	call	sd_cd
	jp	c,chyba_sd
	ld	de,DIR_BUF
	call	sd_dir
	jp	c,chyba_sd
	xor	a
	ld	(pocet),a
	ld	(kat_pocet),a
	ld	hl,POLOZKY
	ld	(dalsi_zaz),hl
	; kategorie 0: soubory přímo v MENU, pak podadresáře (seřazené)
	ld	hl,jm_mezery
	call	nova_kat
	ld	de,K_NAZEV
	add	ix,de
	push	ix
	pop	de
	ld	hl,t_hlavni
	ld	bc,KATMAX
	call	kopie0
	call	adresare
	xor	a
	call	biny			;BIN z výpisu MENU do kategorie 0
	call	nazvy_kat		;HRY.INI apod. (jsme v MENU)
	jp	c,chyba_sd
	xor	a
	call	popisky			;INI položek kategorie 0 (ostatní až při otevření)
	jp	c,chyba_sd
	ld	ix,KATEG
	ld	(ix+K_NACTENO),1
	ld	a,1			;podadresáře
.kat:	ld	hl,kat_pocet
	cp	(hl)
	jr	nc,.hotovo
	push	af
	ld	hl,jm_koren		;C / a C MENU: zpět z minulého podadresáře
	call	sd_cd
	jp	c,chyba_sd
	ld	hl,jm_menu
	call	sd_cd
	jp	c,chyba_sd
	pop	af
	push	af
	call	kat_a
	push	ix
	pop	hl
	call	sd_cd
	jp	c,chyba_sd
	ld	de,DIR_BUF
	call	sd_dir
	jp	c,chyba_sd
	pop	af
	push	af
	call	biny
	pop	af
	inc	a
	jr	.kat
.hotovo:
	call	bez_prazdnych
	ld	a,(kat_pocet)
	or	a
	ld	hl,t_prazdny
	jp	z,chyba
	jp	serad

; IX -> kategorie A (kat_a) nebo aktuální kategorie (kat_ix)
kat_ix:	ld	a,(kat)
kat_a:	push	de
	ld	l,a
	ld	h,0
	add	hl,hl
	add	hl,hl
	add	hl,hl
	add	hl,hl
	add	hl,hl			;x 32
	ld	de,KATEG
	add	hl,de
	push	hl
	pop	ix
	pop	de
	ret

; Nová kategorie se jménem adresáře HL (11 znaků), název = jméno bez mezer.
; IX -> kategorie. Při plné tabulce se nic nepřidá (NZ).
nova_kat:
	ld	a,(kat_pocet)
	cp	MAXKAT
	ret	nc
	push	hl
	call	kat_a
	inc	a
	ld	(kat_pocet),a
	push	ix
	pop	de
	pop	hl
	push	hl
	ld	bc,11
	ldir				;jméno adresáře
	pop	hl
	ld	b,8			;název: jméno do první mezery
.n:	ld	a,(hl)
	cp	' '
	jr	z,.k
	ld	(de),a
	inc	hl
	inc	de
	djnz	.n
.k:	xor	a
	ld	(de),a
	ld	(ix+K_POCET),a
	ld	(ix+K_VYBER),a
	ld	(ix+K_HORNI),a
	ld	(ix+K_NACTENO),a
	ret

; Podadresáře z výpisu DIR_BUF (bez . a ..) do kategorií, seřazené podle jména.
adresare:
	ld	hl,DIR_BUF
.polozka:
	ld	a,(hl)
	inc	a			;FFh = konec výpisu
	jr	z,.razeni
	cp	'.'+1			;. a ..
	jr	z,.dalsi
	call	je_soubor		;BIN nebo TAP: soubor, jinak adresář
	jr	z,.dalsi
	push	hl
	call	nova_kat
	pop	hl
.dalsi:	ld	de,13
	add	hl,de
	jr	.polozka
.razeni:				;bublinkové řazení kategorií 1..n podle jména
	ld	a,(kat_pocet)
	sub	2
	ret	c			;nejvýš jeden podadresář
	ret	z
	ld	b,a
	ld	ix,KATEG+KAT_Z
	xor	a
	ld	(prohozeno),a
.par:	push	bc
	push	ix
	pop	hl
	ld	de,KAT_Z
	add	hl,de
	ex	de,hl			;DE -> další kategorie
	push	ix
	pop	hl
	push	hl
	push	de
	ld	b,11
.cmp:	ld	a,(de)
	cp	(hl)
	jr	nz,.ruzne
	inc	hl
	inc	de
	djnz	.cmp
	or	a
.ruzne:	pop	de
	pop	hl
	jr	nc,.dal			;další >= tato
	ld	b,KAT_Z			;prohodit záznamy
.swap:	ld	a,(de)
	ld	c,(hl)
	ld	(hl),a
	ld	a,c
	ld	(de),a
	inc	hl
	inc	de
	djnz	.swap
	ld	a,1
	ld	(prohozeno),a
.dal:	ld	de,KAT_Z
	add	ix,de
	pop	bc
	djnz	.par
	ld	a,(prohozeno)
	or	a
	jr	nz,.razeni
	ret

; Z = položka výpisu (HL) je soubor BIN nebo TAP. Firmware jiné soubory než
; BIN a TAP nevypisuje, ostatní položky jsou adresáře. Atribut z výpisu se
; nepoužívá: firmware ho posílá ORovaný s pracovní proměnnou karty (RAM 40h,
; např. 51h po čtení sektoru), takže bit 4 (adresář) bývá i u souborů.
; OndraFM proto testuje bit 5 (archivní), ten ale soubor mít nemusí.
je_soubor:
	push	hl
	push	de
	ld	de,8
	add	hl,de
	ld	a,(hl)
	inc	hl
	ld	d,'I'			;BIN
	ld	e,'N'
	cp	'B'
	jr	z,.dalsi
	ld	d,'A'			;TAP
	ld	e,'P'
	cp	'T'
	jr	nz,.ne
.dalsi:	ld	a,(hl)
	inc	hl
	cp	d
	jr	nz,.ne
	ld	a,(hl)
	cp	e
	jr	.konec
.ne:	or	1			;NZ (A <> 0)
.konec:	pop	de
	pop	hl
	ret

; Najde adresář se jménem DE (11 znaků) ve výpisu DIR_BUF. Z = nalezen.
najdi_adr:
	ld	hl,DIR_BUF
.polozka:
	ld	a,(hl)
	inc	a			;FFh = konec výpisu
	jr	z,.neni
	push	hl
	push	de
	ld	b,11
.znak:	ld	a,(de)
	cp	(hl)
	jr	nz,.jiny
	inc	de
	inc	hl
	djnz	.znak
	xor	a			;jméno sedí (bez přípony = adresář)
.jiny:	pop	de
	pop	hl
	ret	z
	ld	bc,13
	add	hl,bc
	jr	.polozka
.neni:	inc	a			;NZ
	ret

; Soubory BIN z výpisu DIR_BUF do položek kategorie A (prázdný název a popis).
biny:	call	kat_a
	ld	a,(pocet)
	ld	(ix+K_PRVNI),a
	ld	hl,DIR_BUF
.polozka:
	ld	a,(hl)
	inc	a
	ret	z
	push	hl
	ld	bc,11			;přípona BIN? (atribut se nepoužívá, viz je_soubor)
	add	hl,bc
	dec	hl
	ld	a,(hl)
	cp	'N'
	jr	nz,.dalsi
	dec	hl
	ld	a,(hl)
	cp	'I'
	jr	nz,.dalsi
	dec	hl
	ld	a,(hl)
	cp	'B'
	jr	nz,.dalsi
	ld	a,(pocet)
	cp	MAXPOL
	jr	nc,.dalsi		;víc se nevejde
	inc	a
	ld	(pocet),a
	inc	(ix+K_POCET)
	dec	a			;UKAZ[pocet-1] = záznam
	ld	l,a
	ld	h,0
	add	hl,hl
	ld	de,UKAZ
	add	hl,de
	ld	de,(dalsi_zaz)
	ld	(hl),e
	inc	hl
	ld	(hl),d
	pop	hl			;jméno
	push	hl
	ld	bc,11
	ldir
	pop	hl			;název zatím = jméno bez přípony (INI až
	push	hl			;při otevření kategorie)
	ld	b,8
.t:	ld	a,(hl)
	cp	' '
	jr	z,.tk
	ld	(de),a
	inc	hl
	inc	de
	djnz	.t
.tk:	xor	a
	ld	(de),a
	ld	hl,(dalsi_zaz)		;popis prázdný
	ld	bc,Z_POPIS
	add	hl,bc
	ld	(hl),a
	ld	hl,(dalsi_zaz)
	ld	bc,ZAZNAM
	add	hl,bc
	ld	(dalsi_zaz),hl
.dalsi:	pop	hl
	ld	bc,13
	add	hl,bc
	jr	.polozka

; Kategorie bez položek pryč (zbytek tabulky se posune).
bez_prazdnych:
	xor	a
.k:	ld	hl,kat_pocet
	cp	(hl)
	ret	nc
	push	af
	call	kat_a
	ld	a,(ix+K_POCET)
	or	a
	jr	nz,.dalsi
	pop	af			;posunout další kategorie o jednu dolů
	push	af
	ld	hl,kat_pocet
	dec	(hl)
	ld	c,a
	ld	a,(hl)
	sub	c			;kolik kategorií je za touto
	jr	z,.posledni
	ld	b,a
	push	ix
	pop	de
	ld	hl,KAT_Z
	add	hl,de
.pos:	push	bc
	ld	bc,KAT_Z
	ldir
	pop	bc
	djnz	.pos
.posledni:
	pop	af			;stejný index znovu
	jr	.k
.dalsi:	pop	af
	inc	a
	jr	.k

; Jméno JMENO.INI (z 8 znaků v HL) do jm_ini a INI přečíst do INI_BUF.
; Výstup: E = počet bajtů, CY = chyba spojení.
cti_ini:
	ld	de,jm_ini
	ld	bc,8
	ldir
	ld	hl,jm_ini
	ld	a,(verze)
	ld	c,a
	ld	de,INI_BUF
	jp	sd_text

; Názvy kategorií 1..n z HRY.INI apod. (první řádek). CY = chyba.
nazvy_kat:
	ld	a,1
.k:	ld	hl,kat_pocet
	cp	(hl)
	ret	nc			;hotovo (CY = 0)
	push	af
	call	kat_a
	push	ix
	pop	hl
	call	cti_ini
	jr	c,.chyba
	ld	a,e
	or	a
	jr	z,.dalsi		;INI není
	push	ix
	pop	hl
	ld	de,K_NAZEV
	add	hl,de
	ex	de,hl
	ld	hl,INI_BUF
	ld	c,KATMAX
	ld	b,a
	call	radek_ini
	ld	a,c			;první řádek prázdný: zůstane jméno
	cp	KATMAX
	jr	z,.dalsi
	xor	a
	ld	(de),a
.dalsi:	pop	af
	inc	a
	jr	.k
.chyba:	pop	af
	scf
	ret

; Řádek z INI (HL, zbývá B bajtů) do (DE), nejvýš C znaků. Končí na konci
; řádku (řídicí znak) nebo dat; HL a B pak ukazují za konec řádku (CR, LF
; i CR LF), C = zbývající místo. Nula se nezapisuje.
radek_ini:
.z:	ld	a,b
	or	a
	ret	z
	ld	a,(hl)
	cp	20h
	jr	c,.konec
	inc	hl
	dec	b
	inc	c
	dec	c
	jr	z,.z			;dál než se vejde: přeskočit
	ld	(de),a
	inc	de
	dec	c
	jr	.z
.konec:	inc	hl			;CR, LF nebo CR LF
	dec	b
	cp	0Dh
	ret	nz
	ld	a,b
	or	a
	ret	z
	ld	a,(hl)
	cp	0Ah
	ret	nz
	inc	hl
	dec	b
	ret

; INI položek kategorie A: první řádek název, zbytek popis. CY = chyba.
popisky:
	call	kat_a
	ld	a,(ix+K_POCET)
	or	a
	ret	z			;prázdný adresář (CY = 0)
	ld	b,(ix+K_POCET)
	ld	a,(ix+K_PRVNI)
.polozka:
	push	bc
	push	af
	call	ukazatel		;HL -> záznam
	push	hl
	pop	iy
	call	cti_ini			;E = počet bajtů
	jr	c,.chyba
	push	iy
	pop	hl
	ld	bc,Z_TITUL
	add	hl,bc
	ex	de,hl			;DE -> název, E -> L
	ld	b,l			;B = bajtů v INI
	ld	hl,INI_BUF
	ld	c,TITMAX
	call	radek_ini
	xor	a
	ld	(de),a
	ld	a,c			;bez názvu: jméno souboru bez přípony
	cp	TITMAX
	call	z,.jmeno
	push	iy			;zbytek INI = popis (nejvýš POPMAX)
	pop	de
	push	hl
	ld	hl,Z_POPIS
	add	hl,de
	ex	de,hl
	pop	hl
	ld	c,POPMAX
.pop:	ld	a,b
	or	a
	jr	z,.pk
	ld	a,c
	or	a
	jr	z,.pk
	ld	a,(hl)
	or	a
	jr	z,.pk
	ld	(de),a
	inc	hl
	inc	de
	dec	b
	dec	c
	jr	.pop
.pk:	xor	a
	ld	(de),a
	pop	af
	inc	a
	pop	bc
	djnz	.polozka
	or	a
	ret
.chyba:	pop	af
	pop	bc
	ret
.jmeno:	push	hl			;jméno souboru do názvu (HL, B zůstanou)
	push	iy
	pop	hl
	push	iy
	pop	de
	push	hl
	ld	hl,Z_TITUL
	add	hl,de
	ex	de,hl
	pop	hl
	push	bc
	ld	b,8
.jz:	ld	a,(hl)
	cp	' '
	jr	z,.jk
	ld	(de),a
	inc	hl
	inc	de
	djnz	.jz
.jk:	xor	a
	ld	(de),a
	pop	bc
	pop	hl
	ret


; Popisy (INI) aktuální kategorie při jejím prvním otevření: modul na
; 57 600 Bd, do jejího adresáře, INI položek, zpět na 9600 Bd.
nacti_kat:
	call	kat_ix
	ld	a,(ix+K_NACTENO)
	or	a
	ret	nz
	di
	ld	a,TXSTOP
	out	(ONDRA_PORT_OUT),a
	call	sd_fast
	ld	hl,jm_koren
	call	sd_cd
	jp	c,chyba_sd
	ld	hl,jm_menu
	call	sd_cd
	jp	c,chyba_sd
	call	kat_ix
	ld	a,(ix+K_JMENO)
	cp	' '			;kategorie Hlavní = MENU samo
	jr	z,.cti
	push	ix
	pop	hl
	call	sd_cd
	jp	c,chyba_sd
.cti:	ld	a,(kat)
	call	popisky
	jp	c,chyba_sd
	call	sd_slow
	call	obnov
	call	kat_ix
	ld	(ix+K_NACTENO),1
	ld	a,(rtc)			;přerušení stála: čas znovu z RTC
	or	a
	call	nz,cti_cas
	ei
	ret

; Řádek nápovědy (bez kategorií, je-li jen jedna).
napoveda:
	ld	de,R_NAPOVEDA*256
	ld	bc,40*256+0
	ld	a,' '
	call	opak
	ld	de,R_NAPOVEDA*256
	ld	hl,t_napoveda
	ld	a,(kat_pocet)
	dec	a
	jr	nz,.nap
	ld	hl,t_napoveda1
.nap:	jp	stred

; Položky každé kategorie seřadit podle jména souboru (bublinkově).
serad:	xor	a
.k:	ld	hl,kat_pocet
	cp	(hl)
	ret	nc
	push	af
	call	kat_a
	ld	a,(ix+K_POCET)
	dec	a
	jr	z,.dalsi		;jedna položka
	ld	(raz_n),a
	ld	l,(ix+K_PRVNI)
	ld	h,0
	add	hl,hl
	ld	de,UKAZ
	add	hl,de
	ld	(raz_u),hl
.pruchod:
	xor	a
	ld	(prohozeno),a
	ld	a,(raz_n)
	ld	b,a
	ld	ix,(raz_u)
.par:	ld	l,(ix+0)
	ld	h,(ix+1)
	ld	e,(ix+2)
	ld	d,(ix+3)
	push	bc
	push	hl
	push	de
	ld	b,11
.cmp:	ld	a,(de)
	cp	(hl)
	jr	nz,.ruzne
	inc	hl
	inc	de
	djnz	.cmp
	or	a			;stejné: neprohazovat
.ruzne:	pop	de
	pop	hl
	pop	bc
	jr	nc,.dal
	ld	(ix+0),e
	ld	(ix+1),d
	ld	(ix+2),l
	ld	(ix+3),h
	ld	a,1
	ld	(prohozeno),a
.dal:	inc	ix
	inc	ix
	djnz	.par
	ld	a,(prohozeno)
	or	a
	jr	nz,.pruchod
.dalsi:	pop	af
	inc	a
	jr	.k

; HL -> záznam položky A (index v UKAZ)
ukazatel:
	push	de
	ld	l,a
	ld	h,0
	add	hl,hl
	ld	de,UKAZ
	add	hl,de
	ld	a,(hl)
	inc	hl
	ld	h,(hl)
	ld	l,a
	pop	de
	ret

; HL -> záznam vybrané položky aktuální kategorie
aktualni:
	call	kat_ix
	ld	a,(ix+K_PRVNI)
	add	a,(ix+K_VYBER)
	jr	ukazatel

; kopie textu (HL) zakončeného nulou do (DE), nejvýš BC znaků, s nulou
kopie0:	ld	a,(hl)
	or	a
	jr	z,.k
	ldi
	jp	pe,kopie0
.k:	xor	a
	ld	(de),a
	ret

;==============================================================================
; Nabídka
;==============================================================================
nabidka:
	xor	a
	ld	(kat),a
	ld	(necinnost),a
	ld	(spor_bezi),a
	call	nacti_kat		;(kategorie 0 je načtená, pokud jsou BIN v MENU)
	call	kresli_vse
.smycka:
	ld	a,(info_dirty)		;INFO až když nečeká klávesa
	or	a
	jr	z,.cekej
	ld	a,(vili.KBFCITAC)
	or	a
	jr	nz,.klavesa
	call	info
.cekej:	halt				;přerušení: klávesnice, FRAMES
	call	hodiny
	ld	a,(necinnost)
	cp	SPORIC_S
	jr	c,.klavesa
	ld	a,(rtc)
	or	a
	jr	z,.klavesa
	call	sporic			;vrátí se po klávese
	call	kresli_vse
.klavesa:
	call	vili.S_INKEY		;klávesa bez čekání
	jr	z,.smycka
	ld	c,a
	xor	a
	ld	(necinnost),a
	ld	a,c
	cp	KL_NAHORU
	jr	z,.nahoru
	cp	KL_DOLU
	jr	z,.dolu
	cp	KL_VLEVO
	jp	z,.vlevo
	cp	KL_VPRAVO
	jp	z,.vpravo
	cp	00dh			;Enter
	ret	z
	cp	020h			;mezera nebo FIRE (jako v ROM)
	ret	z
	jr	.smycka

.nahoru:
	call	kat_ix
	ld	a,(ix+K_VYBER)
	or	a
	jr	z,.smycka
	ld	b,a			;B = starý výběr
	dec	a
	ld	(ix+K_VYBER),a
	cp	(ix+K_HORNI)
	jr	nc,.posun		;zůstává vidět
	sub	VIS-2			;o stránku nahoru (horní položka bude dole)
	jr	nc,.nah1
	xor	a
.nah1:	ld	(ix+K_HORNI),a
	jr	.stranka

.dolu:	call	kat_ix
	ld	a,(ix+K_VYBER)
	inc	a
	cp	(ix+K_POCET)
	jr	nc,.smycka		;poslední položka
	ld	b,a
	dec	b			;B = starý výběr
	ld	(ix+K_VYBER),a
	sub	(ix+K_HORNI)
	cp	VIS
	jr	c,.posun
	ld	a,(ix+K_HORNI)		;o stránku dolů (dolní položka bude nahoře),
	add	a,VIS-1			;nejvýš tak, aby byla dole poslední položka
	ld	c,a
	ld	a,(ix+K_POCET)
	sub	VIS
	cp	c
	jr	c,.dol1
	ld	a,c
.dol1:	ld	(ix+K_HORNI),a
.stranka:
	call	video_vyp
	call	seznam
	call	video_zap
	jr	.zmena

.posun:	ld	a,b			;pruh ze starého řádku na nový
	call	pruh
	ld	a,(ix+K_VYBER)
	call	pruh
.zmena:	call	pozice
	ld	a,1
	ld	(info_dirty),a
	jp	.smycka

.vlevo:	ld	a,(kat)			;předchozí kategorie (dokola)
	or	a
	jr	nz,.vl1
	ld	a,(kat_pocet)
.vl1:	dec	a
	jr	.prepni
.vpravo:
	ld	a,(kat)			;další kategorie (dokola)
	inc	a
	ld	hl,kat_pocet
	cp	(hl)
	jr	c,.prepni
	xor	a
.prepni:
	ld	hl,kat
	cp	(hl)
	jp	z,.smycka		;jen jedna kategorie
	ld	(hl),a
	call	nacti_kat		;popisy při prvním otevření
	call	video_vyp
	call	zalozky
	call	seznam
	call	pozice
	call	info_smaz
	call	video_zap
	jr	.zmena

; Celá obrazovka (s vypnutým videem).
kresli_vse:
	call	zahlavi			;smazat, záhlaví ViLi, video vypnuté
	call	ramecky
	call	zalozky
	call	seznam
	call	pozice
	call	napoveda
	ld	de,R_PATA*256
	ld	hl,t_paticka
	call	stred
	ld	a,(rtc)			;datum a čas v horním řádku
	or	a
	call	nz,ukaz_vse
	ld	a,1
	ld	(info_dirty),a
	jp	video_zap

; Rámečky seznamu a panelu INFO (znaky 81h-86h jako v ROM).
ramecky:
	ld	de,R_RAM*256+0
	ld	b,W_SEZ
	call	.ram
	ld	de,R_RAM*256+S_INFO-1
	ld	b,W_INFO
	call	.ram
	ld	de,R_RAM*256+S_INFO+1	;titulek panelu
	ld	hl,t_info
	jp	tx
.ram:	ld	c,0			;D,E = levý horní roh, B = vnitřní šířka
	push	de
	push	bc
	ld	a,084h
	call	zn
	ld	a,081h
	call	opak
	ld	a,086h
	call	zn
	pop	bc
	pop	de
	push	bc
	ld	l,VIS			;boky
.bok:	inc	d
	push	de
	ld	a,082h
	call	zn
	ld	a,e
	add	a,b
	ld	e,a
	ld	a,082h
	call	zn
	pop	de
	dec	l
	jr	nz,.bok
	inc	d			;spodní okraj
	ld	a,083h
	call	zn
	pop	bc
	ld	a,081h
	call	opak
	ld	a,085h
	jp	zn

; Záložky kategorií na řádku R_ZALOZKY, aktuální inverzně. Když se všechny
; nevejdou, začíná se tak, aby byla aktuální vidět.
zalozky:
	xor	a			;první zobrazená: nejmenší, s níž se vejde
.zkus:	ld	(zal_prvni),a
	ld	c,a
	ld	b,0			;šířka záložek prvni..kat
.sir:	ld	a,c
	call	kat_a
	push	ix
	pop	hl
	ld	de,K_NAZEV
	add	hl,de
	call	delka_tx
	add	a,3			;mezera, název, mezera, mezera
	add	a,b
	ld	b,a
	ld	a,(kat)
	cp	c
	jr	z,.sirka
	inc	c
	jr	.sir
.sirka:	ld	a,b
	cp	41
	jr	c,.kresli
	ld	a,(zal_prvni)
	inc	a
	jr	.zkus
.kresli:
	ld	de,R_ZALOZKY*256
	ld	a,(zal_prvni)
.z:	ld	hl,kat_pocet
	cp	(hl)
	jr	nc,.konec
	push	af
	call	kat_a
	push	ix
	pop	hl
	ld	bc,K_NAZEV
	add	hl,bc
	call	delka_tx
	add	a,2
	add	a,e
	cp	41
	jr	nc,.plno
	pop	af
	push	af
	ld	c,0
	ld	hl,kat
	cp	(hl)
	jr	nz,.norm
	dec	c			;aktuální inverzně
.norm:	ld	a,' '
	call	zn
	push	ix
	pop	hl
	push	de
	ld	de,K_NAZEV
	add	hl,de
	pop	de
	call	tx
	ld	a,' '
	call	zn
	ld	c,0
	ld	a,e			;mezera mezi záložkami (ne za 40. sloupec)
	cp	40
	jr	nc,.plno
	ld	a,' '
	call	zn
	pop	af
	inc	a
	jr	.z
.plno:	pop	af
.konec:	ld	c,0			;zbytek řádku smazat
	ld	a,40
	sub	e
	ret	z
	ret	c
	ld	b,a
	ld	a,' '
	jp	opak

; Viditelné řádky seznamu a pruh výběru.
seznam:	call	kat_ix
	ld	de,R_SEZ*256+S_SEZ
	ld	b,VIS
	ld	a,(ix+K_HORNI)
.r:	push	bc
	push	af
	push	de
	ld	c,0
	cp	(ix+K_POCET)
	jr	nc,.prazdny
	add	a,(ix+K_PRVNI)
	call	ukazatel
	ld	bc,Z_TITUL
	add	hl,bc
	ld	b,W_SEZ
	ld	c,0
	call	txw
	jr	.dalsi
.prazdny:
	ld	b,W_SEZ
	ld	a,' '
	call	opak
.dalsi:	pop	de
	inc	d
	pop	af
	inc	a
	pop	bc
	djnz	.r
	ld	a,(ix+K_VYBER)
; Inverzní pruh přes řádek položky A (index v kategorii), je-li vidět.
; Invertuje přímo ve videopaměti (jako kurzor ViLi, CRSFYZ).
pruh:	push	af
	call	kat_ix
	pop	af
	sub	(ix+K_HORNI)
	ret	c
	cp	VIS
	ret	nc
	add	a,R_SEZ
	ld	d,a			;D = řádek
	ld	e,S_SEZ			;E = sloupec
	ld	b,W_SEZ
.bunka:	push	bc
	ld	h,d
	ld	l,e
	rst	030h			;SCRADR: adresa spodní linky znaku
	ld	b,12			;linek na znak
.linka:	ld	a,(hl)
	cpl
	ld	(hl),a
	rlc	l			;další linka (jako ViLi)
	inc	l
	rrc	l
	djnz	.linka
	pop	bc
	inc	e
	djnz	.bunka
	ret

; Pozice "n/počet" ve spodním okraji seznamu. Celý okraj (čára i text) se
; složí do text_buf a vykreslí jedním průchodem, každá buňka jen jednou: když
; se napřed kreslila čára a pak text, pozice při pohybu problikávala.
pozice:	call	kat_ix
	ld	hl,text_buf
	ld	(hl),081h		;═ n/počet ═══…
	inc	hl
	ld	(hl),' '
	inc	hl
	ld	a,(ix+K_VYBER)
	inc	a
	call	dec_tisk
	ld	(hl),'/'
	inc	hl
	ld	a,(ix+K_POCET)
	call	dec_tisk
	ld	(hl),' '
	inc	hl
	ld	de,text_buf+W_SEZ	;zbytek do šířky seznamu čarou
.cara:	ld	a,l
	cp	e
	jr	z,.konec
	ld	(hl),081h
	inc	hl
	jr	.cara
.konec:	ld	(hl),0
	ld	de,R_DOLE*256+S_SEZ
	ld	hl,text_buf
	ld	c,0
	jp	tx

; číslo A (0-255) desítkově bez úvodních nul do (HL), HL za číslici
dec_tisk:
	ld	d,0			;D = už byla číslice
	ld	c,100
	call	.rad
	ld	c,10
	call	.rad
	add	a,'0'
	ld	(hl),a
	inc	hl
	ret
.rad:	ld	b,0
.s:	cp	c
	jr	c,.k
	sub	c
	inc	b
	jr	.s
.k:	ld	e,a			;zbytek
	ld	a,b
	or	d
	jr	z,.nic			;úvodní nula
	ld	a,b
	add	a,'0'
	ld	(hl),a
	inc	hl
	ld	d,1
.nic:	ld	a,e
	ret

;------------------------------------------------------------------------------
; Panel INFO: název (inverzně, zalomený), popis (zalomený po slovech),
; dole jméno souboru. Kreslí se po řádcích; když čeká klávesa, skončí a
; info_dirty zůstane nastavené (dokreslí se, až nebude co dělat).
;------------------------------------------------------------------------------
info:	xor	a
	ld	(info_dirty),a
	call	aktualni
	push	hl
	pop	iy			;IY -> záznam
	ld	de,R_SEZ*256+S_INFO
	ld	(info_pos),de
	ld	bc,Z_TITUL
	add	hl,bc
	ld	c,0FFh			;název inverzně
.titul:	call	zalom
	jr	c,.popis
	ld	(info_dalsi),de
	call	.radek
	ret	nz			;přerušeno klávesou
	ld	hl,(info_dalsi)
	jr	.titul
.popis:	ld	c,0
	call	.prazdny		;mezera pod názvem
	ret	nz
	push	iy
	pop	hl
	ld	de,Z_POPIS
	add	hl,de
.p:	ld	a,(info_pos+1)		;poslední řádek je pro jméno souboru
	cp	R_DOLE-1
	jr	nc,.zbytek
	call	zalom
	jr	c,.zbytek
	ld	(info_dalsi),de
	call	.radek
	ret	nz
	ld	hl,(info_dalsi)
	jr	.p
.zbytek:
	ld	a,(info_pos+1)
	cp	R_DOLE-1
	jr	nc,.soubor
	call	.prazdny
	ret	nz
	jr	.zbytek
.soubor:
	ld	de,(R_DOLE-1)*256+S_INFO
	ld	hl,t_soubor
	call	tx
	push	iy			;JMENO.BIN
	pop	hl
	ld	b,8
.jm:	ld	a,(hl)
	cp	' '
	jr	z,.tecka
	call	zn
	inc	hl
	djnz	.jm
.tecka:	ld	a,'.'
	call	zn
	push	iy
	pop	hl
	ld	bc,8
	add	hl,bc
	ld	bc,3*256+0		;3 znaky, maska 0
	call	txw
	ld	a,S_INFO+W_INFO		;doplnit řádek
	sub	e
	ret	z
	ret	c
	ld	b,a
	ld	a,' '
	jp	opak

; řádek panelu: A znaků z HL, doplnit mezerami; NZ = čeká klávesa (konec)
.radek:	ld	de,(info_pos)
	ld	b,a
	push	af
	call	txn
	pop	af
	ld	b,a
	ld	a,W_INFO
	sub	b
	ld	b,a
	ld	a,' '
	call	nz,opak
	jr	.dalsi_radek
.prazdny:
	ld	de,(info_pos)
	ld	b,W_INFO
	ld	a,' '
	call	opak
.dalsi_radek:
	ld	de,(info_pos)
	inc	d
	ld	e,S_INFO
	ld	(info_pos),de
	ld	a,(vili.KBFCITAC)	;čeká klávesa?
	or	a
	ret	z
	ld	a,1
	ld	(info_dirty),a
	or	a			;NZ
	ret

; začátek kreslení panelu (volá info přes zalom/.radek)
info_pos:	dw	0
info_dalsi:	dw	0

; Panel INFO prázdný (při přepnutí kategorie, než se dokreslí).
info_smaz:
	ld	de,R_SEZ*256+S_INFO
	ld	l,VIS
	ld	c,0
.r:	push	de
	ld	b,W_INFO
	ld	a,' '
	call	opak
	pop	de
	inc	d
	dec	l
	jr	nz,.r
	ret

; Zalomení řádku na W_INFO znaků (po slovech). HL -> text (konec 0, nový
; řádek CR, LF nebo CR LF). Výstup: A = počet znaků řádku od HL, DE -> další
; řádek, CY = text už skončil. Zachová BC (C je maska pro zn).
zalom:	ld	a,(hl)
	or	a
	scf
	ret	z
	push	bc
	push	hl
	ld	bc,0			;B = délka, C = poslední mezera + 1
.dalsi:	ld	a,(hl)
	or	a
	jr	z,.hotovo
	cp	0Dh
	jr	z,.novy
	cp	0Ah
	jr	z,.novy
	ld	a,b
	cp	W_INFO
	jr	z,.plny
	ld	a,(hl)
	cp	' '
	jr	nz,.ne
	ld	c,b
	inc	c
.ne:	inc	hl
	inc	b
	jr	.dalsi
.novy:	ld	a,(hl)			;přeskočit CR, LF i CR LF
	inc	hl
	cp	0Dh
	jr	nz,.hotovo
	ld	a,(hl)
	cp	0Ah
	jr	nz,.hotovo
	inc	hl
.hotovo:
	ex	de,hl			;DE -> další řádek
	pop	hl
	ld	a,b
	pop	bc
	or	a			;CY = 0
	ret
.plny:	ld	a,c			;zalomit za poslední mezerou
	or	a
	jr	z,.hotovo		;slovo delší než řádek: natvrdo
	pop	hl
	push	hl
	ld	e,a			;další řádek za mezerou
	ld	d,0
	add	hl,de
	dec	a
	ld	b,a			;délka bez mezery
	jr	.hotovo

;==============================================================================
; Kreslení znaků přímo do videopaměti
;==============================================================================
; Glyfy znaků 20h-7Fh, 80h-8Fh a C0h-FFh do CACHE: každý nechá vykreslit
; ViLi WRITE (do levého horního rohu, video je vypnuté) a vezme si BOX.
glyfy:	call	video_vyp		;ESC F mění jen PORT3, port 3 zapíše až
	call	obnov			;přerušení: tady neběží (DI), zapsat hned
	xor	a
	ld	(vili.INVFLG),a
	ld	hl,CACHE
	ld	bc,96*256+20h
	call	.rada
	ld	bc,16*256+80h
	call	.rada
	ld	bc,64*256+0C0h
.rada:	push	bc
	push	hl
	ld	a,c
	ld	hl,0
	call	vili.WRITE
	pop	de
	ld	hl,vili.BOX
	ld	bc,12
	ldir
	ex	de,hl
	pop	bc
	inc	c
	djnz	.rada
	ret

; HL -> glyf znaku A (ostatní kódy jako mezera). Zachová BC, DE.
glyf:	cp	80h
	jr	c,.ascii
	cp	90h
	jr	c,.user
	cp	0C0h
	jr	nc,.koi
	ld	a,' '
.ascii:	sub	20h
	jr	nc,.idx
	xor	a
	jr	.idx
.user:	sub	80h-96
	jr	.idx
.koi:	sub	0C0h-112
.idx:	push	de
	ld	l,a
	ld	h,0
	add	hl,hl
	add	hl,hl			;x 4
	ld	d,h
	ld	e,l
	add	hl,hl			;x 8
	add	hl,de			;x 12
	ld	de,CACHE
	add	hl,de
	pop	de
	ret

; Znak A na řádek D, sloupec E (E se posune), C = maska (0, FFh = inverze).
; Zachová AF, BC, HL.
zn:	push	af
	push	hl
	push	de
	push	bc
	call	glyf
	ex	de,hl			;DE -> glyf, H = řádek, L = sloupec
	rst	030h			;SCRADR: adresa spodní linky znaku
	ld	b,12
.l:	ld	a,(de)
	inc	de
	xor	c
	ld	(hl),a
	rlc	l			;další linka (jako ViLi)
	inc	l
	rrc	l
	djnz	.l
	pop	bc
	pop	de
	pop	hl
	pop	af
	inc	e
	ret

; B krát znak A
opak:	call	zn
	djnz	opak
	ret

; text zakončený nulou (HL), HL za nulu
tx:	ld	a,(hl)
	inc	hl
	or	a
	ret	z
	call	zn
	jr	tx

; B znaků z HL
txn:	ld	a,b
	or	a
	ret	z
.z:	ld	a,(hl)
	inc	hl
	call	zn
	djnz	.z
	ret

; text z HL (do nuly), nejvýš B znaků, doplnit mezerami do B
txw:	ld	a,(hl)
	or	a
	jr	z,.mez
	inc	hl
	call	zn
	djnz	txw
	ret
.mez:	ld	a,' '
	jp	opak

; délka textu HL (do nuly) -> A
delka_tx:	push	hl
	push	bc
	ld	b,0
.d:	ld	a,(hl)
	or	a
	jr	z,.k
	inc	hl
	inc	b
	jr	.d
.k:	ld	a,b
	pop	bc
	pop	hl
	ret

; text HL na střed řádku D (C = 0)
stred:	call	delka_tx
	ld	c,a
	ld	a,40
	sub	c
	srl	a
	ld	e,a
	ld	c,0
	jp	tx

;==============================================================================
; Hodiny RTC v modulu (DS1307): datum vlevo a čas vpravo v horním řádku.
; Čte se rychlostí 9600 Bd (v té nechává nabídka modul): vysílá T9600 ze
; sdlib.asm, přijímá SERIN z ViLi (obojí počítá s TURBEM). Příjem vypíná
; video, proto se z RTC čte jen při startu a každou celou minutu. Sekundy
; mezi tím počítá nabídka sama podle FRAMES (přerušení 50 Hz).
;==============================================================================
; P: modul odpoví '+', když má hodiny, jinak '*'. Výstup (rtc) = 1/0.
rtc_test:
	di
	ld	hl,PORT3		;video vypnuté po celý přenos (SERIN vrací PORT3)
	res	0,(hl)
	ld	a,'P'
	call	T9600
	call	rx9600
	cp	'+'			;'+' = hodiny jsou, '*' (nebo cokoli jiného) = nejsou
	ld	a,1
	jr	z,.je
	xor	a
.je:	ld	(rtc),a			;bez hodin se datum, čas ani spořič neukazují
	ld	hl,PORT3		;video zpět (obnov mění A)
	set	0,(hl)
	call	obnov
	ei
	ret

; T: 7 bajtů registrů DS1307 -> cas_s, cas_m, cas_h (24 h), dat_d, dat_m, dat_r
; (vše BCD). Počítadlo sekund začne znovu.
cti_cas:
	di
	ld	hl,PORT3		;video vypnuté po celý přenos: SERIN mezi bajty
	res	0,(hl)			;vrací PORT3, se zapnutým videem by se bajty ztratily
	ld	a,'T'
	call	T9600
	ld	hl,rtc_buf
	ld	b,7
.bajt:	call	rx9600
	ld	(hl),a
	inc	hl
	djnz	.bajt
	ld	hl,PORT3
	set	0,(hl)
	call	obnov
	ei
	ld	hl,rtc_buf
	ld	a,(hl)			;sekundy (bit 7 = CH)
	and	7Fh
	ld	(cas_s),a
	inc	hl
	ld	a,(hl)			;minuty
	and	7Fh
	ld	(cas_m),a
	inc	hl
	ld	a,(hl)			;hodiny
	bit	6,a
	jr	z,.h24
	ld	c,a			;12hodinový režim: bit 5 = PM
	and	1Fh
	cp	12h			;12 AM = 0, 12 PM = 12
	jr	nz,.h12
	xor	a
.h12:	bit	5,c
	jr	z,.h24
	add	a,12h
	daa
.h24:	and	3Fh
	ld	(cas_h),a
	inc	hl
	inc	hl			;den v týdnu: počítá se z data (den_tydne)
	ld	a,(hl)
	and	3Fh
	ld	(dat_d),a
	inc	hl
	ld	a,(hl)
	and	1Fh
	ld	(dat_m),a
	inc	hl
	ld	a,(hl)
	ld	(dat_r),a
	ld	a,(FRAMES)
	ld	(snimky),a
	xor	a
	ld	(snimky_s),a
	ret

; bajt z linky 9600 Bd (SERIN z ViLi končí POP HL jako při volání z RDB)
rx9600:	push	hl
	jp	SERIN

; Volá se v čekací smyčce: po 50 přerušeních další sekunda (a sekunda
; nečinnosti pro spořič), po 59 sekundách znovu čtení z RTC.
hodiny:	ld	a,(rtc)
	or	a
	ret	z
	ld	hl,snimky		;přerušení od minula
	ld	a,(FRAMES)
	ld	c,a
	sub	(hl)
	ld	(hl),c
	ld	hl,snimky_s
	add	a,(hl)
	ld	(hl),a
	cp	50
	ret	c
	sub	50
	ld	(hl),a
	ld	hl,necinnost
	inc	(hl)
	jr	nz,.sek
	dec	(hl)			;nejvýš 255
.sek:	ld	a,(cas_s)
	add	a,1
	daa
	cp	60h
	jr	nc,.minuta
	ld	(cas_s),a
	ld	a,(spor_bezi)
	or	a
	jp	nz,spor_sek
	jr	ukaz_cas
.minuta:
	call	cti_cas
	ld	a,(spor_bezi)
	or	a
	jp	nz,kresli_sporic
ukaz_vse:
	call	ukaz_datum
ukaz_cas:				;HH:MM:SS vpravo nahoře
	ld	de,40-8
	ld	c,0
	ld	a,(cas_h)
	call	bcd_zn
	ld	a,':'
	call	zn
	ld	a,(cas_m)
	call	bcd_zn
	ld	a,':'
	call	zn
	ld	a,(cas_s)
	jr	bcd_zn

ukaz_datum:				;DD.MM.RRRR vlevo nahoře
	ld	de,0
	ld	c,0
	ld	a,(dat_d)
	call	bcd_zn
	ld	a,'.'
	call	zn
	ld	a,(dat_m)
	call	bcd_zn
	ld	a,'.'
	call	zn
	ld	a,20h			;rok 20xx (DS1307 má jen 00-99)
	call	bcd_zn
	ld	a,(dat_r)
; dvě číslice BCD z A
bcd_zn:	push	af
	rrca
	rrca
	rrca
	rrca
	call	.cislice
	pop	af
.cislice:
	and	0Fh
	add	a,'0'
	jp	zn

; BCD -> binárně
bcd_bin:
	push	bc
	ld	b,a
	and	0F0h
	rrca				;x 8
	ld	c,a
	rrca
	rrca				;x 2
	add	a,c			;x 10
	ld	c,a
	ld	a,b
	and	0Fh
	add	a,c
	pop	bc
	ret

;==============================================================================
; Spořič: velké hodiny HH:MM z bloků 4x5 znaků, malé sekundy, datum se dnem
; v týdnu. Každou minutu o kus níž (tři polohy), aby se obraz nevypaloval.
;==============================================================================
sporic:	ld	a,1
	ld	(spor_bezi),a
	call	kresli_sporic
.cekej:	halt
	call	hodiny
	call	vili.S_INKEY
	jr	z,.cekej
	xor	a			;klávesa jen ukončí spořič
	ld	(spor_bezi),a
	ld	(necinnost),a
	ret

kresli_sporic:
	call	zahlavi			;smazat (video vypnuté)
	ld	a,(cas_m)		;poloha podle minuty: řádek 4, 6 nebo 8
	call	bcd_bin
.m3:	sub	3
	jr	nc,.m3
	add	a,3
	add	a,a
	add	a,4
	ld	(spor_r),a
	ld	e,9			;HH:MM na sloupcích 9-29
	ld	a,(cas_h)
	call	.dvojice
	ld	a,(spor_r)		;dvojtečka
	inc	a
	ld	d,a
	ld	c,0
	ld	a,BLOK
	call	zn
	dec	e
	inc	d
	inc	d
	call	zn
	inc	e
	ld	a,(cas_m)
	call	.dvojice
	call	spor_sek
	; datum: "čtvrtek 22. října 2026"
	call	den_tydne		;(mění BC, DE, HL)
	ld	de,text_buf
	add	a,a
	ld	l,a
	ld	h,0
	ld	bc,dny
	add	hl,bc
	ld	a,(hl)
	inc	hl
	ld	h,(hl)
	ld	l,a
	call	.kopie
	ld	a,' '
	ld	(de),a
	inc	de
	ld	a,(dat_d)		;den bez úvodní nuly
	cp	10h
	jr	c,.d1
	rrca
	rrca
	rrca
	rrca
	and	0Fh
	add	a,'0'
	ld	(de),a
	inc	de
.d1:	ld	a,(dat_d)
	and	0Fh
	add	a,'0'
	ld	(de),a
	inc	de
	ld	a,'.'
	ld	(de),a
	inc	de
	ld	a,' '
	ld	(de),a
	inc	de
	ld	a,(dat_m)
	call	bcd_bin
	dec	a
	add	a,a
	ld	l,a
	ld	h,0
	ld	bc,mesice
	add	hl,bc
	ld	a,(hl)
	inc	hl
	ld	h,(hl)
	ld	l,a
	call	.kopie
	ex	de,hl
	ld	(hl),' '
	inc	hl
	ld	(hl),'2'
	inc	hl
	ld	(hl),'0'
	inc	hl
	ld	a,(dat_r)
	rrca
	rrca
	rrca
	rrca
	and	0Fh
	add	a,'0'
	ld	(hl),a
	inc	hl
	ld	a,(dat_r)
	and	0Fh
	add	a,'0'
	ld	(hl),a
	inc	hl
	ld	(hl),0
	ld	a,(spor_r)
	add	a,7
	ld	d,a
	ld	e,0
	ld	hl,text_buf
	call	stred
	ld	de,R_PATA*256
	ld	hl,t_sporic
	call	stred
	jp	video_zap
.kopie:	ld	a,(hl)			;text do (DE) bez nuly
	or	a
	ret	z
	ld	(de),a
	inc	hl
	inc	de
	jr	.kopie
; dvě velké číslice BCD z A od sloupce E (E pak za druhou číslicí + mezera)
.dvojice:
	push	af
	rrca
	rrca
	rrca
	rrca
	call	.cislice
	pop	af
.cislice:
	and	0Fh
	ld	l,a			;vzor: 5 bajtů na číslici, bity 3-0 zleva
	add	a,a
	add	a,a
	add	a,l
	ld	l,a
	ld	h,0
	ld	bc,velke
	add	hl,bc
	ld	a,(spor_r)
	ld	d,a
	ld	b,5
.r:	push	bc
	push	de
	ld	a,(hl)
	inc	hl
	ld	b,4
.b:	ld	c,0
	rlca				;bit 3 je po 4 posunech v bitu 7
	push	af
	bit	4,a
	ld	a,' '
	jr	z,.mez
	ld	a,BLOK
.mez:	call	zn
	pop	af
	djnz	.b
	pop	de
	inc	d
	pop	bc
	djnz	.r
	ld	a,e
	add	a,5
	ld	e,a
	ret

; malé sekundy vpravo dole u velkých hodin
spor_sek:
	ld	a,(spor_r)
	add	a,4
	ld	d,a
	ld	e,31
	ld	c,0
	ld	a,':'
	call	zn
	ld	a,(cas_s)
	jp	bcd_zn

; Den v týdnu z data (0 = neděle): (r + r/4 + t[m] + d) mod 7 pro roky
; 2000-2099, kde r = rok - 1 v lednu a únoru (Sakamoto).
den_tydne:
	ld	a,(dat_r)
	call	bcd_bin
	ld	c,a			;C = rok 00-99
	ld	a,(dat_m)
	call	bcd_bin
	ld	b,a			;B = měsíc
	cp	3
	jr	nc,.r
	ld	a,c			;leden, únor: rok - 1
	or	a
	jr	nz,.r1
	ld	c,5			;1999: (1999 + 499 - 19 + 4) mod 7
	jr	.t
.r1:	dec	c
.r:	ld	a,c			;C = r + r/4
	srl	a
	srl	a
	add	a,c
	ld	c,a
.t:	ld	a,b
	dec	a
	ld	l,a
	ld	h,0
	ld	de,sak_t
	add	hl,de
	ld	a,(dat_d)
	call	bcd_bin
	add	a,(hl)
	add	a,c
.m7:	sub	7
	jr	nc,.m7
	add	a,7
	ret

sak_t:	db	0,3,2,5,0,3,5,1,4,6,2,4

; velké číslice 4 x 5 (bity 3-0 = sloupce zleva)
velke:	db	1111b,1001b,1001b,1001b,1111b	;0
	db	0010b,0110b,0010b,0010b,0111b	;1
	db	1111b,0001b,1111b,1000b,1111b	;2
	db	1111b,0001b,0111b,0001b,1111b	;3
	db	1001b,1001b,1111b,0001b,0001b	;4
	db	1111b,1000b,1111b,0001b,1111b	;5
	db	1111b,1000b,1111b,1001b,1111b	;6
	db	1111b,0001b,0010b,0100b,0100b	;7
	db	1111b,1001b,1111b,1001b,1111b	;8
	db	1111b,1001b,1111b,0001b,1111b	;9

dny:	dw	t_den0,t_den1,t_den2,t_den3,t_den4,t_den5,t_den6
mesice:	dw	t_mes1,t_mes2,t_mes3,t_mes4,t_mes5,t_mes6
	dw	t_mes7,t_mes8,t_mes9,t_mes10,t_mes11,t_mes12

;==============================================================================
; Výstup přes ViLi (záhlaví, hlášení chyb, ESC F / ESC S)
;==============================================================================
video_zap:
	ld	a,"S"			;ESC S: video zapnout
	jr	video
video_vyp:
	ld	a,"F"			;ESC F: video vypnout (ViLi pak kreslí rychleji)
video:	push	af
	ld	a,CC_ESCAPE
	call	znak
	pop	af
	jp	znak

; Smazat obrazovku, výchozí okna a záhlaví „Zdraví Vás ONDRA+“ z ViLi.
; Video zůstane vypnuté, zapne ho až video_zap.
zahlavi:
	ld	a,CC_ESCAPE		;ESC I: inicializace oken
	call	znak
	ld	a,"I"
	call	znak
	call	video_vyp
	ld	hl,vili.TXTINIT
	ld	b,vili.INILEN
	jp	vili.PRMSG

radek:	push	af			;kurzor ViLi na řádek A
	ld	a,CC_ROW
	call	znak
	pop	af
; znak A přes ViLi (zachová BC, DE, HL)
znak:	push	bc
	push	de
	push	hl
	rst	010h
	pop	hl
	pop	de
	pop	bc
	ret

; text zakončený nulou (HL) přes ViLi
tisk:	ld	a,(hl)
	or	a
	ret	z
	call	znak
	inc	hl
	jr	tisk

;==============================================================================
; Data
;==============================================================================
jm_koren:
	db	"/          "
jm_menu:
	db	"MENU       "
jm_mezery:
	db	"           "
jm_ini:	db	"        INI"

znaky:	include	"rom/usrchr.asm"	;znaky 80h-86h z ROM Ondra+
	include	"znaky.asm"		;87h-8Fh: šipky, Enter, blok

	include	"build/texty.inc"

; patička: "OndraSD BOOT v1.2  CPU 2MHz" (číslici taktu doplní start)
t_paticka:	db	"OndraSD BOOT v",VERZE,"  CPU "
t_mhz:		db	"2MHz",0

verze:		db	0
rtc:		db	0		;1 = modul má hodiny (odpověď na P)
rtc_buf:	ds	7		;registry DS1307 z příkazu T
cas_h:		db	0		;čas a datum v BCD
cas_m:		db	0
cas_s:		db	0
dat_d:		db	0
dat_m:		db	0
dat_r:		db	0
snimky:		db	0		;FRAMES při posledním počítání
snimky_s:	db	0		;přerušení do další sekundy
necinnost:	db	0		;sekund bez klávesy
spor_bezi:	db	0		;1 = běží spořič
spor_r:		db	0		;řádek velkých hodin
pocet:		db	0		;položek celkem
kat_pocet:	db	0
kat:		db	0		;aktuální kategorie
zal_prvni:	db	0		;první zobrazená záložka
info_dirty:	db	0		;panel INFO překreslit
dalsi_zaz:	dw	0		;další volný záznam položky
raz_u:		dw	0		;řazení: první ukazatel
raz_n:		db	0		;řazení: počet párů
prohozeno:	db	0
cislo_buf:	ds	10
text_buf:	ds	40

; knihovna komunikace, za běhu na STUB
stub_src:
	disp	STUB
	include	"sdlib.asm"
	ent
stub_len	equ	$-stub_src

	ASSERT	$ <= INI_BUF		;program se vejde pod buffer INI
	ASSERT	sd_bezpecne_konec <= 0D2E5h	;spouštění programu jen v oblasti _LOADER2.BIN
	ASSERT	STUB+stub_len <= 0D3A0h	;zbytek knihovny pod zásobník ViLi (STACK1 = D3A0h)

konec:	db	02h			;start
	dw	start
delka	equ	konec-MORG
