;==============================================================================
; Společné definice ROM Ondra+
;
; Vkládá se do ondraplus.asm, compat.asm a dzx0_standard.asm. Jsou tu adresy
; ViLi (SSM ROM), řídicí kódy výstupu, ovládání rekordéru SP210, časové
; konstanty magnetofonu a sériové linky a adresy, které používá BASIC.
;==============================================================================

; verze ROM Ondra+ - text na úvodní obrazovce (např. 1.5) a v hlavičce ROM
version		EQU	"2"
subversion	EQU	"0"

;------------------------------------------------------------------------------
; Systémové proměnné a rutiny ViLi (SSM ROM)
;------------------------------------------------------------------------------
HIMEM		EQU	0d4bah		;horní hranice RAM
SCRHOME		EQU	023fch		;návrat do levého horního rohu
PGMWARM		EQU	0d604h		;adresa programu, který ViLi spouští při teplém startu
PGMCOLD		EQU	0d602h		;adresa programu pro studený start
VRAMSTART	EQU	0d800h		;začátek videopaměti SSM ROM
PORT3		EQU	0d627h		;stav portu 3
PORT10		EQU	0d628h		;stav portu 10
PRFLAGS		EQU	0d62eh		;stav procedury PRINT
USRCHARGEN	EQU	0d600h		;ukazatel na uživatelské znaky
TBSG		EQU	0d624h		;stav Shiftu: L = Shift, H = Caps Lock
OPLOADER	EQU	0196ah		;OPLOADER, v HL čeká adresu bufferu se jménem souboru
LOADER		EQU	01972h		;standardní LOADER
POSX		EQU	0d636h		;pozice kurzoru X
POSY		EQU	0d637h		;pozice kurzoru Y
FCBEOF		EQU	0d6aah		;(db) zakončení souboru
FCBFLAGS	EQU	0d6aeh		;příznaky FCB
SYSBUF		EQU	0d4beh		;(dw) ukazatel na buffer dat magnetofonu
SYSFCB		EQU	0d6afh		;začátek hlavičky souboru
FCBTYP		EQU	0d6adh		;(db) typ souboru
FCBPOC		EQU	0d6abh		;pořadí čteného bajtu
FCB		EQU	0d697h		;čtený soubor (jméno)
NAMELEN		EQU	00010h		;délka jména souboru
SAVING		EQU	0		;SAVING = 1, LOADING = 0
KBFCITAC	EQU	0d609h		;počet kláves v bufferu (používá se při CSTS)
TBCTRL		EQU	0d61eh		;stav Ctrl
TAPEBU		EQU	0cfa0h		;buffer magnetofonu (odkazuje na něj SYSBUF)
HIMEMOLD	EQU	0cc56h		;po startu poslední volný bajt
INVON		EQU	01e39h		;inverze zapnout
INVOFF		EQU	01e3ah		;inverze vypnout
FRAMES		EQU	0d62fh		;čítač půlsnímků
AUTOLF		EQU	0d631h		;AUTOLF
RAMCALL		EQU	0d4e5h		;skok z ROM do programu v RAM
ROMCALL		EQU	0d4f6h		;volání procedury v ROM z RAM, za voláním následuje dw adresa
MAPRAM		EQU	0d4e9h		;namapuje RAM
MAPROM		EQU	0d50ah		;namapuje ROM
READRAM		EQU	0d512h		;přečte bajt z RAM
WRITERAM	EQU	0d518h		;zapíše bajt do RAM
WINDOW		EQU	0d629h		;číslo okna
X0		EQU	0d62ah		;začátek okna X
Y0		EQU	0d62bh		;začátek okna Y
RX		EQU	0d62ch		;šířka okna
RY		EQU	0d62dh		;výška okna
SERIN		EQU	021deh		;vstup ze sériové linky, načtený bajt v A
SEROUT		EQU	02210h		;výstup bajtu z A na sériovou linku
RDB		EQU	0219eh		;RDB - čtení bajtu
V_NMI		EQU	0D5CDh		;RAM-vektor NMI

;------------------------------------------------------------------------------
; Služby ViLi: RST 8 a za ním číslo služby (SYSTEM-CALL)
;------------------------------------------------------------------------------
SYS		MACRO	n
		rst	8
		db	n
		ENDM

SYS_PUT		EQU	0		;výstup znaku z A
SYS_LPRINT	EQU	1		;výstup na tiskárnu
SYS_INKEY	EQU	2		;klávesa bez čekání (0 = žádná)
SYS_WINK	EQU	3		;klávesa s čekáním
SYS_GETKBF	EQU	4		;scan kód klávesy
SYS_EDILINE	EQU	5		;editace řádku
SYS_EDISCR	EQU	6		;editace po celé obrazovce
SYS_BEEP	EQU	7		;pípnutí
SYS_OPEN	EQU	8		;otevření souboru
SYS_WRB		EQU	9		;zápis bajtu
SYS_RDB		EQU	10		;čtení bajtu
SYS_CLOSE	EQU	11		;zavření souboru
SYS_TPON	EQU	12		;zapnout magnetofon
SYS_TPOFF	EQU	13		;vypnout magnetofon
SYS_RDROM	EQU	14		;čtení bajtu (HL) z ROM
SYS_IOINI	EQU	15		;inicializace displeje
SYS_EXIT	EQU	16		;ukončení programu (návrat do ROM)
SYS_RDXY	EQU	17		;čtení znaku z displeje

; RST 20h a za ním dw adresa: volání procedury v ROM (ROM-CALL)

;------------------------------------------------------------------------------
; Vstupní body BASICu v RAM (basic.asm, přeložený od 1000h)
;------------------------------------------------------------------------------
BASIC_START	EQU	01000h		;jp firstINIT
BASIC_WARM	EQU	01003h		;teplý start (program zůstane)
BASIC_COLD	EQU	01007h		;studený start (init)

;------------------------------------------------------------------------------
; Řídicí kódy výstupu (RST 10h, služba SYS_PUT)
;------------------------------------------------------------------------------
CC_ROW		EQU	1
CC_COLUMN	EQU	2
CC_INVON	EQU	3
CC_INVOFF	EQU	4
CC_PLEFT	EQU	5
CC_PRIGHT	EQU	6
CC_BELL		EQU	7
CC_BACKSPACE	EQU	8
CC_TAB		EQU	9
CC_LF		EQU	0AH
CC_CRLF		EQU	0DH
CC_CRSON	EQU	0EH
CC_CRSOFF	EQU	0FH
CC_SELLPR	EQU	10H
CC_SELWINDOW	EQU	11H
CC_SETWINDOW	EQU	12H
CC_DELCHAR	EQU	13H
CC_INSCHAR	EQU	14H
CC_DELLINE	EQU	15H
CC_INSLINE	EQU	16H
CC_UP		EQU	17H
CC_LEFT		EQU	18H
CC_RIGHT	EQU	19H
CC_DOWN		EQU	1AH
CC_ESCAPE	EQU	1BH
CC_HOME		EQU	1CH
CC_CR		EQU	1DH
CC_CLRLN	EQU	1EH
CC_CLRALL	EQU	1FH

; funkce ESCAPE (za kódem CC_ESCAPE)
CC_FAST		EQU	'F'
CC_SLOW		EQU	'S'
CC_INIT		EQU	'I'
CC_LINES	EQU	'L'

;------------------------------------------------------------------------------
; Ovládání rekordéru SP210 (přes paralelní port, výstupy aktivní v L)
;------------------------------------------------------------------------------
SP_REC		EQU	10011111b	;SP210 pin 1, Ondra D5 (pin 10)
SP_PLAY		EQU	10111111b	;SP210 pin 3, Ondra D6 (pin 12)
SP_STOP		EQU	01111111b	;SP210 pin 4, Ondra D7 (pin 14)
SP_PAUSE	EQU	11111110b	;SP210 pin 5, Ondra D0 (pin 15)
SP_FBACK	EQU	11111101b	;SP210 pin 6, Ondra D1 (pin 16)
SP_FFORWARD	EQU	11110111b	;SP210 pin 7, Ondra D3 (pin 17)

;------------------------------------------------------------------------------
; Proměnné Ondra+
;------------------------------------------------------------------------------
POCETPROMENNYCH	EQU	4		;počet bajtů mých proměnných
CMDBUF		EQU	HIMEMOLD-132	;buffer příkazového řádku, 132 znaků pod SYSBUF
PROMENNE	EQU	CMDBUF-1-POCETPROMENNYCH ;moje proměnné (místo nejvýš na 10 bajtů)

;------------------------------------------------------------------------------
; Sériový přenos
;------------------------------------------------------------------------------
; 2 MHz (výchozí; nepoužívá se - ViLi sama nastavuje 18, 11 a 10)
TMIN1		EQU	19
TMIN2		EQU	12
TMOUT		EQU	11
; 4 MHz (turbo) - nastaví se jako 4800 Bd, ve skutečnosti je to 9600 Bd
TMIN1turbo	EQU	43
TMIN2turbo	EQU	27
TMOUTturbo	EQU	28

; adresy parametrů sériové linky
TSIN1		EQU	0D4C6h
TSIN2		EQU	0D4C7h
TOUT1		EQU	0D4C8h

;------------------------------------------------------------------------------
; Kazetopáskové procedury - časové konstanty (viz úpravy v vili.asm)
;------------------------------------------------------------------------------
; normální rychlost 2 MHz
LTIME1		EQU	14+1		;IXH; +1 kvůli dorovnávací rutině, která používá R
LTIME3		EQU	37		;IXL
LTIME2		EQU	26		;IYH
STIME1		EQU	25+1		;IXH; +1 kvůli dorovnávací rutině, která používá R
STIME2		EQU	31		;IXL

LTIME13		EQU	(LTIME1 << 8) | LTIME3
STIME12		EQU	(STIME1 << 8) | STIME2

; turbo 4 MHz
TLTIME1		EQU	LTIME1*2
TLTIME3		EQU	LTIME3*2
TLTIME2		EQU	LTIME2*2
TSTIME1		EQU	STIME1*2
TSTIME2		EQU	STIME2*2

TLTIME13	EQU	(TLTIME1 << 8) | TLTIME3
TSTIME12	EQU	(TSTIME1 << 8) | TSTIME2

; Povolení ovládání SP210. Leží v zakázané oblasti ZERO-PAGE, aby ji nebylo
; vidět. ViLi tuto oblast jinak přepisuje i u svých dalších programů (např.
; Copy-File), které by pak nefungovaly.
SP210_ENABLE	EQU	0d701h		;0D700h kolidovalo s hrou Galaxians, která oblast používá jako zdroj nul

;------------------------------------------------------------------------------
; BASIC
;------------------------------------------------------------------------------
REZIMVSTUPU	EQU	04099h		;040h v režimu AUTO, 056h v normálním režimu
AUTOREZ		EQU	040h
NORMALREZ	EQU	056h
BASICBUFFER	EQU	04009h		;sem se ukládá příkaz
CISLOVANI	EQU	040d1h
AUTONUM		EQU	040e4h		;00h = AUTO vypnuto, 0Ah = AUTO zapnuto
DRAWINPUTSTATUS	EQU	040f6h		;normálně 02h, při kreslení 01h; za ním souřadnice jako dw X a dw Y
PARAMETR_10	EQU	040d2h
DETOKEN		EQU	07fh		;token před znakem: BASIC vypíše i český znak v KOI a netokenizuje ho
ZNAKYFAST	EQU	40		;po kolika vypsaných znacích se při výpisu zapne FAST (zrychluje práci s BASICem), výchozí 40
PARAMETR_11	EQU	040c6h
PARAMETR_12	EQU	040c7h

;------------------------------------------------------------------------------
; Porty (adresy pro OUT, dekódované zápornou logikou)
;------------------------------------------------------------------------------
LS174		EQU	11110111b	;mapování paměti, zvukový výstup, časovače (PORT3)
LS374		EQU	11111101b	;paralelní port (PORT9)
LS175		EQU	11111110b	;bzučák a relé (PORT10)
LS173		EQU	11111110b	;LED, strobe a sériový výstup (PORT10)
LS373		EQU	0FFE0h		;klávesnice, zvukový a sériový vstup (IN-PORT)
koi		EQU	07fh

;------------------------------------------------------------------------------
; Úvodní nabídka (proměnné v RAM, později se přepíšou)
;------------------------------------------------------------------------------
menurow		EQU	04000h		;adresa textu aktuálního řádku nabídky
menupos		EQU	04002h		;pozice v nabídce (1 bajt, 0-4)
sdnasob		EQU	04003h		;boot z OndraSD: násobek čekání (1 = 2 MHz, 2 = 4 MHz)
sdrezerva	EQU	04004h		;boot z OndraSD: pokusy navíc, když se modul ozve
menuitemlength	EQU	18		;počet znaků na řádek nabídky

dzx0		EQU	0a000h		;dekompresor zkopírovaný do horní RAM, volatelný z ROM i z RAM

;------------------------------------------------------------------------------
; Umístění programu
;------------------------------------------------------------------------------
pstart		EQU	070h		;začátek ROM Ondra+ i převodních rutin v RAM
fstart		EQU	pstart
