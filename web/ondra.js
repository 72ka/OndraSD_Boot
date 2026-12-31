// Náhled nabídky OndraSD Boot: obrazovka Ondry 320x256 bodů (40x21 znaků
// 8x12) kreslená fontem ROM ViLi, ovládání a rozvržení jako _MENU.BIN
// (boot/menu.asm). Data karty jsou v KARTA (data.js), font v ONDRA_FONT.
'use strict';

// ---------------------------------------------------------------- znaky ROM
// Český znak -> kód KOI-8 ČS jako v ROM (tools/koi.py): základ XOR 0A0h,
// é má vlastní kód na 'w', ů na 'j'.
const KOI_MALA = {á:'a',č:'c',ď:'d',ě:'e',í:'i',ň:'n',ó:'o',ř:'r',š:'s',ť:'t',
                  ú:'u',ů:'j',é:'w',ý:'y',ž:'z',ľ:'l',ĺ:'k'};

function kodZnaku(ch) {
  if (typeof ch === 'number') return ch;
  if (KOI_MALA[ch]) return KOI_MALA[ch].charCodeAt(0) ^ 0xA0;
  const male = ch.toLowerCase();
  if (KOI_MALA[male]) return KOI_MALA[male].toUpperCase().charCodeAt(0) ^ 0xA0;
  const c = ch.charCodeAt(0);
  return (c >= 0x20 && c <= 0x7E) ? c : 0x3F;   // ostatní jako '?'
}

// Glyf znaku: 12 bajtů, [0] je spodní řádek, bit 7 vlevo (rutina WRITE ViLi)
const glyfy = new Map();
function glyf(kod) {
  if (glyfy.has(kod)) return glyfy.get(kod);
  const F = ONDRA_FONT, box = new Uint8Array(12);
  const ascii = (i) => {                    // rutina ASCII: znak z generátoru
    let d = (F.chargen[i * 7] & 1) ? 0 : 2;  // bit 0 = znak pod linkou (q, j, p)
    const zac = d;
    for (let k = 0; k < 7; k++) box[d++] = F.chargen[i * 7 + k];
    if (i === 'j'.charCodeAt(0) - 33) box[d + 1] = 0x18;   // tečka nad j
    box[zac] &= 0xFE;
  };
  if (kod < 0x80) {
    if (kod >= 33) ascii(kod - 33);
  } else if (kod < 0xC0) {
    const i = kod - 0x80;
    if (i * 12 < F.user.length) for (let k = 0; k < 12; k++) box[k] = F.user[i * 12 + k];
  } else {
    const baze = (kod < 0xE0 ? 'a' : 'A').charCodeAt(0) - 1 - 33;
    const v = F.ctab[kod & 31];
    if (v) {
      if (v & 31) ascii((v & 31) + baze);
      const t = ((v >> 4) | (v << 4)) & 0x0E;   // rrca x4, maska typu znaménka
      box[9] = F.diakr[t];
      box[10] = F.diakr[t + 1];
    }
  }
  glyfy.set(kod, box);
  return box;
}

// ---------------------------------------------------------------- obrazovka
const SL = 40, RA = 21;
class Obrazovka {
  constructor(canvas) {
    this.ctx = canvas.getContext('2d');
    this.img = this.ctx.createImageData(320, 256);
    this.kod = new Uint16Array(SL * RA).fill(32);
    this.inv = new Uint8Array(SL * RA);
    this.inkoust = [218, 222, 226];     // světle šedé písmo na černé jako obrazovka Ondry
    this.papir = [0, 0, 0];
  }
  zn(r, s, ch, inv) {
    if (r < 0 || r >= RA || s < 0 || s >= SL) return;
    this.kod[r * SL + s] = kodZnaku(ch);
    this.inv[r * SL + s] = inv ? 1 : 0;
  }
  // text od sloupce s, nejvýš max znaků; vrací sloupec za textem
  tx(r, s, text, inv, max) {
    const z = Array.from(text);
    const n = max === undefined ? z.length : Math.min(max, z.length);
    for (let i = 0; i < n; i++) this.zn(r, s + i, z[i], inv);
    return s + n;
  }
  opak(r, s, ch, n, inv) {
    for (let i = 0; i < n; i++) this.zn(r, s + i, ch, inv);
    return s + n;
  }
  stred(r, text) {
    this.tx(r, Math.floor((SL - Array.from(text).length) / 2), text, false);
  }
  smaz() { this.kod.fill(32); this.inv.fill(0); }
  kresli() {
    const d = this.img.data;
    for (let r = 0; r < RA; r++) {
      for (let s = 0; s < SL; s++) {
        const g = glyf(this.kod[r * SL + s]), m = this.inv[r * SL + s] ? 0xFF : 0;
        for (let l = 0; l < 12; l++) {
          const b = g[l] ^ m, y = r * 12 + 11 - l;
          for (let x = 0; x < 8; x++) {
            const c = (b & (0x80 >> x)) ? this.inkoust : this.papir;
            const o = (y * 320 + s * 8 + x) * 4;
            d[o] = c[0]; d[o + 1] = c[1]; d[o + 2] = c[2]; d[o + 3] = 255;
          }
        }
      }
    }
    for (let o = 252 * 320 * 4; o < d.length; o += 4) {   // 4 linky pod textem
      d[o] = this.papir[0]; d[o + 1] = this.papir[1]; d[o + 2] = this.papir[2]; d[o + 3] = 255;
    }
    this.ctx.putImageData(this.img, 0, 0);
  }
}

// ---------------------------------------------------------------- nabídka
// rozvržení z menu.asm
const R_ZALOZKY = 2, R_RAM = 3, R_SEZ = 4, VIS = 14, R_DOLE = R_SEZ + VIS;
const R_NAPOVEDA = 19, R_PATA = 20, S_SEZ = 1, W_SEZ = 16, S_INFO = 19, W_INFO = 20;
const DEN = ['neděle', 'pondělí', 'úterý', 'středa', 'čtvrtek', 'pátek', 'sobota'];

// zalomení po slovech na W_INFO znaků jako rutina zalom
function zalom(text) {
  const radky = [];
  for (const odst of text.split('\n')) {
    let z = Array.from(odst);
    if (!z.length) { radky.push(''); continue; }
    while (z.length) {
      if (z.length <= W_INFO) { radky.push(z.join('')); break; }
      let mez = -1;
      for (let i = 0; i < W_INFO; i++) if (z[i] === ' ') mez = i;
      if (mez < 0) { radky.push(z.slice(0, W_INFO).join('')); z = z.slice(W_INFO); }
      else { radky.push(z.slice(0, mez).join('')); z = z.slice(mez + 1); }
    }
  }
  return radky;
}

class Nabidka {
  constructor(obr, karta, priZmene) {
    this.o = obr;
    this.kat = karta.kategorie.map((k) => ({ ...k, vyber: 0, horni: 0 }));
    this.k = 0;
    this.zalPrvni = 0;
    this.verze = karta.verze || '1.0';
    this.priZmene = priZmene;
    this.zalozkyX = [];
  }
  get akt() { return this.kat[this.k]; }
  get aplikace() { return this.akt.aplikace[this.akt.vyber]; }

  kresliVse() {
    const o = this.o;
    o.smaz();
    o.tx(0, 11, ' Zdraví Vás ONDRA+ ', true);   // záhlaví ViLi (TXTINIT)
    this.ramecky();
    this.zalozky();
    this.seznam();
    this.pozice();
    this.napoveda();
    o.stred(R_PATA, 'OndraSD BOOT v' + this.verze + '  CPU 2MHz');
    this.hodiny();
    this.info();
    o.kresli();
    if (this.priZmene) this.priZmene(this.aplikace, this.akt);
  }
  napoveda() {          // šipky a Enter jsou vlastní znaky 87h-8Bh
    const o = this.o, t = [0x87, 0x88, ...' výběr  ', 0x8B, ...' spustit'];
    if (this.kat.length > 1) t.push(...'  ', 0x89, 0x8A, ...' kategorie');
    o.opak(R_NAPOVEDA, 0, ' ', SL, false);
    let s = Math.floor((SL - t.length) / 2);
    for (const z of t) o.zn(R_NAPOVEDA, s++, z, false);
  }
  hodiny() {            // datum vlevo a čas vpravo jako z RTC modulu
    const d = new Date(), p = (n) => String(n).padStart(2, '0');
    this.o.tx(0, 0, p(d.getDate()) + '.' + p(d.getMonth() + 1) + '.' + d.getFullYear(), false);
    this.o.tx(0, SL - 8, p(d.getHours()) + ':' + p(d.getMinutes()) + ':' + p(d.getSeconds()), false);
  }
  ramecky() {
    const o = this.o;
    const ram = (s, w) => {
      o.zn(R_RAM, s, 0x84); o.opak(R_RAM, s + 1, 0x81, w); o.zn(R_RAM, s + w + 1, 0x86);
      for (let r = R_SEZ; r < R_DOLE; r++) { o.zn(r, s, 0x82); o.zn(r, s + w + 1, 0x82); }
      o.zn(R_DOLE, s, 0x83); o.opak(R_DOLE, s + 1, 0x81, w); o.zn(R_DOLE, s + w + 1, 0x85);
    };
    ram(0, W_SEZ);
    ram(S_INFO - 1, W_INFO);
    o.tx(R_RAM, S_INFO + 1, ' INFO ', false);
  }
  zalozky() {           // když se nevejdou, začíná se tak, aby byla aktuální vidět
    const o = this.o, del = (k) => Array.from(this.kat[k].nazev).length;
    let prvni = 0;
    for (;;) {
      let w = 0;
      for (let c = prvni; c <= this.k; c++) w += del(c) + 3;
      if (w < 41) break;
      prvni++;
    }
    this.zalPrvni = prvni;
    this.zalozkyX = [];
    let s = 0;
    for (let k = prvni; k < this.kat.length; k++) {
      if (s + del(k) + 2 >= 41) break;
      const zac = s, inv = k === this.k;   // mezera, název, mezera (aktuální inverzně)
      o.zn(R_ZALOZKY, s, ' ', inv);
      s = o.tx(R_ZALOZKY, s + 1, this.kat[k].nazev, inv);
      o.zn(R_ZALOZKY, s++, ' ', inv);
      this.zalozkyX.push({ k, od: zac, do: s });
      if (s >= 40) break;
      s++;
    }
    if (s < SL) o.opak(R_ZALOZKY, s, ' ', SL - s, false);
  }
  seznam() {
    const o = this.o, k = this.akt;
    for (let i = 0; i < VIS; i++) {
      const p = k.horni + i, r = R_SEZ + i;
      o.opak(r, S_SEZ, ' ', W_SEZ, false);
      if (p < k.aplikace.length) o.tx(r, S_SEZ, k.aplikace[p].nazev, false, W_SEZ);
    }
    const r = k.vyber - k.horni;           // pruh výběru inverzně
    if (r >= 0 && r < VIS) for (let s = 0; s < W_SEZ; s++) this.o.inv[(R_SEZ + r) * SL + S_SEZ + s] ^= 1;
  }
  pozice() {
    const k = this.akt, t = [0x81, ...(' ' + (k.vyber + 1) + '/' + k.aplikace.length + ' ')];
    while (t.length < W_SEZ) t.push(0x81);
    t.forEach((z, i) => this.o.zn(R_DOLE, S_SEZ + i, z, false));
  }
  info() {
    const o = this.o, a = this.aplikace;
    let r = R_SEZ;
    for (const radek of zalom(a.nazev)) {  // název inverzně přes celou šířku
      o.opak(r, S_INFO, ' ', W_INFO, true);
      o.tx(r++, S_INFO, radek, true);
    }
    o.opak(r++, S_INFO, ' ', W_INFO, false);
    for (const radek of a.popis ? zalom(a.popis) : []) {
      if (r >= R_DOLE - 1) break;
      o.opak(r, S_INFO, ' ', W_INFO, false);
      o.tx(r++, S_INFO, radek, false);
    }
    while (r < R_DOLE - 1) o.opak(r++, S_INFO, ' ', W_INFO, false);
    o.opak(R_DOLE - 1, S_INFO, ' ', W_INFO, false);
    o.tx(R_DOLE - 1, S_INFO, 'Soubor: ' + a.soubor, false, W_INFO);
  }

  // ovládání jako v menu.asm (stránkování seznamu, kategorie dokola)
  nahoru() {
    const k = this.akt;
    if (k.vyber === 0) return;
    k.vyber--;
    if (k.vyber < k.horni) k.horni = Math.max(0, k.vyber - (VIS - 2));
    this.kresliVse();
  }
  dolu() {
    const k = this.akt;
    if (k.vyber + 1 >= k.aplikace.length) return;
    k.vyber++;
    if (k.vyber - k.horni >= VIS) k.horni = Math.min(k.horni + VIS - 1, k.aplikace.length - VIS);
    this.kresliVse();
  }
  kategorie(k) {
    this.k = (k + this.kat.length) % this.kat.length;
    this.kresliVse();
  }
  vlevo() { this.kategorie(this.k - 1); }
  vpravo() { this.kategorie(this.k + 1); }
  vyber(i) {
    const k = this.akt;
    if (i < 0 || i >= k.aplikace.length) return;
    k.vyber = i;
    this.kresliVse();
  }
  // klik na obrazovku: záložka, nebo řádek seznamu (vrací true = už vybraný)
  klik(sl, ra) {
    if (ra === R_ZALOZKY) {
      const z = this.zalozkyX.find((z) => sl >= z.od && sl < z.do);
      if (z) this.kategorie(z.k);
      return false;
    }
    if (ra >= R_SEZ && ra < R_DOLE && sl >= S_SEZ && sl < S_SEZ + W_SEZ) {
      const i = this.akt.horni + ra - R_SEZ, uz = i === this.akt.vyber;
      this.vyber(i);
      return uz;
    }
    return false;
  }
}
