#!/usr/bin/env python3
"""Kontrola aplikací a sestavení obsahu karty OndraSD.

Použití:
  karta.py kontrola [--souhrn SOUBOR.md]
      zkontroluje apps/ (pravidla viz CONTRIBUTING.md), chyby vypíše a skončí
      kódem 1; --souhrn zapíše přehled karty v Markdownu (pro GitHub)
  karta.py sestav --boot boot/build --vystup build [--souhrn SOUBOR.md]
      po kontrole sestaví build/karta/ (kořen SD karty) a build/OndraSD_Boot.zip
  karta.py zmeny --od REVIZE
      seznam přidaných, změněných a odebraných aplikací od REVIZE (git),
      v Markdownu pro poznámky k vydání
  karta.py web --vystup build/web
      stránka pro GitHub Pages: web/ + data.js s obsahem karty a zip
      každé aplikace (k doplnění na kartu)

Struktura apps/:
  apps/_HLAVNI/<aplikace>/   kategorie „Hlavní“ = soubory přímo v MENU
  apps/<KAT>/kategorie.txt   název záložky (1. řádek, nejvýš 14 znaků)
  apps/<KAT>/<aplikace>/     jedna aplikace:
      PROGRAM.BIN (nebo .TAP)  právě jeden spustitelný soubor
      popis.txt                UTF-8: 1. řádek název, další řádky popis
      PODADR/                  volitelně data v podadresáři (program je tam hledá)
      DALSI.ASC ...            volitelně další soubory vedle programu (ne BIN/TAP)

Jen standardní knihovna Pythonu (běží v GitHub Actions bez instalace).
"""
import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import zipfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from koi import conv, encode  # noqa: E402

KOREN = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
APPS = os.path.join(KOREN, 'apps')
CARD = os.path.join(KOREN, 'card')
HLAVNI = '_HLAVNI'

# limity nabídky _MENU.BIN (menu.asm)
TITMAX = 36        # název programu
SEZNAM = 16        # znaků názvu, které ukáže seznam
POPMAX = 159       # popis (zbytek INI)
INIMAX = 256       # nabídka čte nejvýš 256 bajtů INI
KATMAX = 14        # název záložky kategorie
MAXPOL = 100       # programů celkem
MAXKAT = 16        # kategorií včetně „Hlavní“
RADEK = 20         # šířka panelu INFO
# program se nesmí nahrávat do zavaděče OndraFM (0CFA0h), větší nemůže být
MAXVEL = 0xCFA0

SPUSTITELNE = ('.BIN', '.TAP')
# krátké jméno FAT: velká písmena, číslice a povolené znaky, 8+3
ZNAKY = r"[A-Z0-9_\-!#$%&'()@^{}~]"
JMENO83 = re.compile(r'^%s{1,8}(\.%s{1,3})?$' % (ZNAKY, ZNAKY))
ADRESAR83 = re.compile(r'^%s{1,8}$' % ZNAKY)
# jména, která na kartě patří systému (kořen karty a MENU)
REZERVOVANA = {'_BOOT.BIN', '_MENU.BIN', '__LOADER.BIN', '_LOADER2.BIN',
               '_ONDRAFM.BIN', 'MENU'}


class Chyby:
    def __init__(self):
        self.seznam = []
        self.varovani = []

    def __call__(self, kde, text):
        self.seznam.append('%s: %s' % (os.path.relpath(kde, KOREN), text))

    def pozor(self, kde, text):
        self.varovani.append('%s: %s' % (os.path.relpath(kde, KOREN), text))


def koi(text, kde, chyby, co):
    """Text do kódování ROM, nepřevoditelné znaky jsou chyba."""
    out = bytearray()
    for ch in text:
        try:
            out.append(conv(ch))
        except ValueError:
            chyby(kde, '%s: znak %r nemá v ROM Ondry obdobu' % (co, ch))
    return bytes(out)


def cti_text(cesta, chyby):
    try:
        data = open(cesta, 'rb').read()
        text = data.decode('utf-8')
    except UnicodeDecodeError:
        chyby(cesta, 'soubor není v kódování UTF-8')
        return None
    if text.startswith('﻿'):
        text = text[1:]
    return text.replace('\r\n', '\n').replace('\r', '\n')


def zalom(text, sirka=RADEK):
    """Zalamování popisu po slovech jako panel INFO nabídky."""
    vysledek = []
    for odst in text.split('\n'):
        radek = ''
        for slovo in odst.split(' '):
            while len(slovo) > sirka:
                if radek:
                    vysledek.append(radek)
                    radek = ''
                vysledek.append(slovo[:sirka])
                slovo = slovo[sirka:]
            if not radek:
                radek = slovo
            elif len(radek) + 1 + len(slovo) <= sirka:
                radek += ' ' + slovo
            else:
                vysledek.append(radek)
                radek = slovo
        vysledek.append(radek)
    return vysledek


class Aplikace:
    def __init__(self, kat, cesta):
        self.kat = kat
        self.cesta = cesta
        self.slozka = os.path.basename(cesta)
        self.program = None     # jméno souboru na kartě
        self.nazev = ''
        self.popis = ''
        self.ini = b''
        self.data = []          # podadresáře (jména)
        self.dalsi = []         # další soubory vedle programu

    def nacti(self, chyby):
        polozky = sorted(os.listdir(self.cesta))
        programy = [p for p in polozky if os.path.isfile(os.path.join(self.cesta, p))
                    and os.path.splitext(p)[1].upper() in SPUSTITELNE]
        if len(programy) != 1:
            chyby(self.cesta, 'složka aplikace musí obsahovat právě jeden program BIN nebo TAP'
                  ' (nalezeno: %s)' % (', '.join(programy) or 'nic'))
        else:
            self.program = programy[0]
            self.kontrola_jmena(self.program, chyby)
            vel = os.path.getsize(os.path.join(self.cesta, self.program))
            if vel == 0:
                chyby(self.cesta, '%s je prázdný' % self.program)
            elif vel > MAXVEL:
                chyby(self.cesta, '%s má %d B, víc než se vejde pod zavaděč (%d B)'
                      % (self.program, vel, MAXVEL))
        if 'popis.txt' not in polozky:
            chyby(self.cesta, 'chybí popis.txt (1. řádek název, další řádky popis)')
        else:
            self.nacti_popis(os.path.join(self.cesta, 'popis.txt'), chyby)
        for p in polozky:
            plna = os.path.join(self.cesta, p)
            if p == 'popis.txt' or p == self.program:
                continue
            if p.startswith('.'):
                chyby(plna, 'skryté soubory do aplikace nepatří')
            elif os.path.isdir(plna):
                if not ADRESAR83.match(p):
                    chyby(plna, 'jméno podadresáře musí mít nejvýš 8 znaků, velkými písmeny'
                          ' (jméno, které program na kartě hledá)')
                self.data.append(p)
                self.kontrola_dat(plna, chyby)
            else:
                ext = os.path.splitext(p)[1].upper()
                if ext in SPUSTITELNE + ('.INI',):
                    chyby(plna, 'další soubory vedle programu nesmí být BIN, TAP ani INI'
                          ' (BIN a TAP by se objevily v nabídce); data dejte do podadresáře')
                else:
                    self.kontrola_jmena(p, chyby)
                    self.dalsi.append(p)

    def kontrola_jmena(self, jmeno, chyby):
        if not JMENO83.match(jmeno):
            chyby(os.path.join(self.cesta, jmeno),
                  'jméno musí být krátké jméno FAT 8.3 velkými písmeny (např. HRA.BIN):'
                  ' firmware modulu vidí jen krátká jména')
        if jmeno.upper() in REZERVOVANA:
            chyby(os.path.join(self.cesta, jmeno), 'jméno je vyhrazené pro systém karty')

    def kontrola_dat(self, adresar, chyby):
        for koren, adresare, soubory in os.walk(adresar):
            adresare.sort()
            for a in adresare:
                if not ADRESAR83.match(a):
                    chyby(os.path.join(koren, a), 'jméno adresáře musí mít nejvýš 8 znaků,'
                          ' velkými písmeny')
            for s in soubory:
                if not JMENO83.match(s):
                    chyby(os.path.join(koren, s), 'jméno souboru musí být krátké jméno FAT 8.3'
                          ' velkými písmeny')
                elif os.path.getsize(os.path.join(koren, s)) == 0:
                    chyby.pozor(os.path.join(koren, s), 'prázdný soubor')

    def nacti_popis(self, cesta, chyby):
        text = cti_text(cesta, chyby)
        if text is None:
            return
        radky = [r.rstrip() for r in text.split('\n')]
        while radky and not radky[-1]:
            radky.pop()
        if not radky or not radky[0]:
            chyby(cesta, 'první řádek musí být název aplikace')
            return
        self.nazev = radky[0]
        self.popis = '\n'.join(radky[1:])
        titul = koi(self.nazev, cesta, chyby, 'název')
        if len(titul) > TITMAX:
            chyby(cesta, 'název má %d znaků, nejvýš %d' % (len(titul), TITMAX))
        elif len(titul) > SEZNAM:
            chyby.pozor(cesta, 'seznam ukáže jen prvních %d znaků názvu: „%s“'
                        % (SEZNAM, self.nazev[:SEZNAM]))
        zbytek = b''.join(koi(r, cesta, chyby, 'popis') + b'\r\n' for r in radky[1:])
        if len(zbytek) > POPMAX:
            chyby(cesta, 'popis má %d znaků (s konci řádků), nejvýš %d' % (len(zbytek), POPMAX))
        self.ini = titul + b'\r\n' + zbytek
        if len(self.ini) > INIMAX:
            chyby(cesta, 'INI by mělo %d B, nabídka čte nejvýš %d' % (len(self.ini), INIMAX))

    def mena_na_karte(self):
        """Jména, která aplikace zabere v adresáři kategorie."""
        jm = []
        if self.program:
            jm.append(self.program)
            jm.append(os.path.splitext(self.program)[0] + '.INI')
        return jm + self.dalsi + self.data


class Kategorie:
    def __init__(self, slozka):
        self.slozka = slozka
        self.cesta = os.path.join(APPS, slozka)
        self.hlavni = slozka == HLAVNI
        self.nazev = 'Hlavní' if self.hlavni else slozka
        self.aplikace = []

    def nacti(self, chyby):
        if not self.hlavni:
            if not ADRESAR83.match(self.slozka):
                chyby(self.cesta, 'jméno složky kategorie je adresář na kartě:'
                      ' nejvýš 8 znaků, velkými písmeny')
            kt = os.path.join(self.cesta, 'kategorie.txt')
            if os.path.isfile(kt):
                text = cti_text(kt, chyby)
                if text is not None:
                    self.nazev = text.split('\n')[0].strip() or self.slozka
            if len(koi(self.nazev, kt, chyby, 'název kategorie')) > KATMAX:
                chyby(kt, 'název kategorie má víc než %d znaků' % KATMAX)
        for p in sorted(os.listdir(self.cesta)):
            plna = os.path.join(self.cesta, p)
            if os.path.isdir(plna):
                a = Aplikace(self, plna)
                a.nacti(chyby)
                self.aplikace.append(a)
            elif p != 'kategorie.txt' or self.hlavni:
                chyby(plna, 'v kategorii smí být jen složky aplikací a kategorie.txt')
        # vše, co skončí v jednom adresáři karty, musí mít různá jména
        videna = {}
        for a in self.aplikace:
            for j in a.mena_na_karte():
                k = j.upper()
                if k in videna and videna[k] is not a:
                    chyby(a.cesta, '%s koliduje s aplikací %s (stejný adresář na kartě)'
                          % (j, videna[k].slozka))
                videna.setdefault(k, a)
        if self.hlavni:
            # v MENU leží i adresáře kategorií a jejich INI
            kat = set()
            for s in os.listdir(APPS):
                if s != HLAVNI and os.path.isdir(os.path.join(APPS, s)):
                    kat |= {s.upper(), s.upper() + '.INI'}
            for k in videna:
                if k in kat:
                    chyby(self.cesta, '%s v „Hlavní“ koliduje s kategorií v MENU' % k)

    def adresar(self):
        return 'MENU' if self.hlavni else 'MENU/' + self.slozka


def nacti_vse():
    chyby = Chyby()
    kategorie = []
    # „Hlavní“ (soubory přímo v MENU) je v nabídce první, ostatní podle jména
    for p in sorted(os.listdir(APPS), key=lambda p: (p != HLAVNI, p)):
        plna = os.path.join(APPS, p)
        if os.path.isdir(plna):
            k = Kategorie(p)
            k.nacti(chyby)
            kategorie.append(k)
        elif p not in ('README.md',):
            chyby(plna, 've složce apps/ smí být jen složky kategorií')
    neprazdne = [k for k in kategorie if k.aplikace]
    if len(neprazdne) > MAXKAT:
        chyby(APPS, '%d kategorií, nabídka zvládne nejvýš %d' % (len(neprazdne), MAXKAT))
    pocet = sum(len(k.aplikace) for k in kategorie)
    if pocet > MAXPOL:
        chyby(APPS, '%d aplikací, nabídka zvládne nejvýš %d' % (pocet, MAXPOL))
    return kategorie, chyby


def souhrn(kategorie, chyby):
    """Přehled karty v Markdownu (souhrn běhu GitHub Actions)."""
    r = ['## Obsah karty OndraSD', '']
    if chyby.seznam:
        r += ['### Chyby', ''] + ['- ' + c for c in chyby.seznam] + ['']
    if chyby.varovani:
        r += ['### Upozornění', ''] + ['- ' + c for c in chyby.varovani] + ['']
    for k in kategorie:
        if not k.aplikace:
            continue
        r += ['### %s (`%s`, %d)' % (k.nazev, k.adresar(), len(k.aplikace)), '',
              '| Soubor | Název | Data | Panel INFO |', '|---|---|---|---|']
        for a in k.aplikace:
            data = ', '.join(d + '/' for d in a.data)
            if a.dalsi:
                data += (', ' if data else '') + '%d souborů vedle' % len(a.dalsi)
            info = '<br>'.join(r.replace('|', '\\|') or '&nbsp;' for r in zalom(a.popis))
            r.append('| `%s` | %s | %s | <code>%s</code> |'
                     % (a.program or '?', a.nazev.replace('|', '\\|'), data, info))
        r.append('')
    return '\n'.join(r) + '\n'


def vypis(chyby):
    for v in chyby.varovani:
        print('upozornění: ' + v)
    for c in chyby.seznam:
        print('CHYBA: ' + c)


def zapis(cesta, data):
    os.makedirs(os.path.dirname(cesta), exist_ok=True)
    with open(cesta, 'wb') as f:
        f.write(data)


def soubory_aplikace(a):
    """Soubory aplikace na kartě: (cesta na kartě, data)."""
    cil = a.kat.adresar() + '/'
    out = [(cil + a.program, open(os.path.join(a.cesta, a.program), 'rb').read()),
           (cil + os.path.splitext(a.program)[0] + '.INI', a.ini)]
    for s in a.dalsi:
        out.append((cil + s, open(os.path.join(a.cesta, s), 'rb').read()))
    for d in a.data:
        for koren, adresare, soubory in os.walk(os.path.join(a.cesta, d)):
            adresare.sort()
            for s in sorted(soubory):
                plna = os.path.join(koren, s)
                rel = os.path.relpath(plna, a.cesta).replace(os.sep, '/')
                out.append((cil + rel, open(plna, 'rb').read()))
    return out


def zip_zapis(cesta, polozky):
    """Zip s pevným časem souborů, ať stejný obsah dá stejný archiv."""
    with zipfile.ZipFile(cesta, 'w', zipfile.ZIP_DEFLATED) as z:
        for jmeno, data in polozky:
            info = zipfile.ZipInfo(jmeno, (2026, 1, 1, 0, 0, 0))
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = 0o644 << 16
            z.writestr(info, data)


def sestav(kategorie, boot, vystup):
    karta = os.path.join(vystup, 'karta')
    shutil.rmtree(karta, ignore_errors=True)
    os.makedirs(karta)
    for s in sorted(os.listdir(CARD)):
        shutil.copyfile(os.path.join(CARD, s), os.path.join(karta, s))
    for s in ('_BOOT.BIN', '_MENU.BIN'):
        shutil.copyfile(os.path.join(boot, s), os.path.join(karta, s))
    obsah = []
    for k in kategorie:
        if not k.aplikace:
            continue
        os.makedirs(os.path.join(karta, k.adresar()), exist_ok=True)
        if not k.hlavni:
            zapis(os.path.join(karta, 'MENU', k.slozka + '.INI'),
                  encode(k.nazev) + b'\r\n')
        obsah.append('')
        obsah.append('%s (%s)' % (k.nazev, k.adresar()))
        for a in k.aplikace:
            for jmeno, data in soubory_aplikace(a):
                zapis(os.path.join(karta, jmeno), data)
            obsah.append('  %-12s %s' % (a.program, a.nazev))
    ctimne = [
        'Karta OndraSD Boot',
        '==================',
        '',
        'Obsah této složky nakopírujte do kořene SD karty se souborovým',
        'systémem FAT32 (jiný firmware modulu OndraSD nepřečte).',
        '',
        'Ondra s ROM Ondra+ (v2.0 a novější) po startu nahraje _BOOT.BIN',
        'a zobrazí nabídku programů z adresáře MENU. Mezerou při startu',
        'se boot přeskočí; "Zavést ze sítě" s __LOADER.BIN a OndraFM',
        'funguje dál.',
        '',
        'Ovládání nabídky: šipky nahoru/dolů výběr, vlevo/vpravo kategorie,',
        'Enter nebo mezera spustí program.',
        '',
        'Obsah karty:',
    ] + obsah + [
        '',
        'Zdroje a přidávání aplikací: https://github.com/72ka/OndraSD_Boot',
    ]
    zapis(os.path.join(karta, 'CTIMNE.TXT'), '\r\n'.join(ctimne).encode('utf-8') + b'\r\n')
    polozky = []
    for koren, adresare, soubory in os.walk(karta):
        adresare.sort()
        for s in sorted(soubory):
            plna = os.path.join(koren, s)
            polozky.append((os.path.relpath(plna, karta).replace(os.sep, '/'),
                            open(plna, 'rb').read()))
    zipcesta = os.path.join(vystup, 'OndraSD_Boot.zip')
    zip_zapis(zipcesta, polozky)
    pocet = sum(len(k.aplikace) for k in kategorie)
    print('karta: %s, %d aplikací, %s (%d B)'
          % (karta, pocet, zipcesta, os.path.getsize(zipcesta)))


def web(kategorie, vystup):
    """Stránka GitHub Pages: web/ + data.js (obsah karty) + zip každé aplikace."""
    shutil.rmtree(vystup, ignore_errors=True)
    shutil.copytree(os.path.join(KOREN, 'web'), vystup)
    os.makedirs(os.path.join(vystup, 'aplikace'))
    repo = os.environ.get('GITHUB_REPOSITORY', '72ka/OndraSD_Boot')
    try:
        commit = subprocess.run(['git', 'rev-parse', '--short', 'HEAD'], cwd=KOREN,
                                capture_output=True, text=True, check=True).stdout.strip()
        datum = subprocess.run(['git', 'log', '-1', '--format=%cs'], cwd=KOREN,
                               capture_output=True, text=True, check=True).stdout.strip()
    except (OSError, subprocess.CalledProcessError):
        commit, datum = '', ''
    verze = re.search(r'VERZE\s+"([^"]*)"',
                      open(os.path.join(KOREN, 'boot', 'verze.inc'), encoding='utf-8').read())
    data = {'repo': repo, 'commit': commit, 'datum': datum,
            'verze': verze.group(1) if verze else '', 'kategorie': []}
    for k in kategorie:
        if not k.aplikace:
            continue
        kat = {'nazev': k.nazev, 'adresar': k.adresar(), 'aplikace': []}
        # pořadí jako v nabídce: podle jména souboru FAT (8 znaků + přípona)
        for a in sorted(k.aplikace, key=lambda a: '%-8s%s' % os.path.splitext(a.program)):
            soubory = soubory_aplikace(a)
            zipjm = '%s-%s.zip' % (k.slozka.strip('_'), os.path.splitext(a.program)[0])
            # s názvem kategorie, kdyby na kartě ještě nebyla
            kat_ini = [] if k.hlavni else [('MENU/%s.INI' % k.slozka, encode(k.nazev) + b'\r\n')]
            zip_zapis(os.path.join(vystup, 'aplikace', zipjm), kat_ini + soubory)
            dat = []
            for d in a.data:
                dsoub = [s for s in soubory if s[0].startswith('%s/%s/' % (k.adresar(), d))]
                dat.append({'adresar': d, 'souboru': len(dsoub),
                            'velikost': sum(len(s[1]) for s in dsoub)})
            kat['aplikace'].append({
                'soubor': a.program, 'nazev': a.nazev, 'popis': a.popis,
                'velikost': os.path.getsize(os.path.join(a.cesta, a.program)),
                'data': dat, 'dalsi': len(a.dalsi), 'zip': 'aplikace/' + zipjm,
                'zipvelikost': os.path.getsize(os.path.join(vystup, 'aplikace', zipjm)),
                'slozka': os.path.relpath(a.cesta, KOREN).replace(os.sep, '/')})
        data['kategorie'].append(kat)
    with open(os.path.join(vystup, 'data.js'), 'w', encoding='utf-8') as f:
        f.write('// Obsah karty (vygenerováno tools/karta.py web)\nconst KARTA = ')
        f.write(json.dumps(data, ensure_ascii=False, indent=1))
        f.write(';\n')
    print('web: %s, %d aplikací' % (vystup, sum(len(k['aplikace']) for k in data['kategorie'])))


def zmeny(od):
    """Přidané, změněné a odebrané aplikace od revize (podle gitu)."""
    out = subprocess.run(['git', 'diff', '--name-status', '--no-renames', od, 'HEAD', '--', 'apps'],
                         cwd=KOREN, capture_output=True, text=True, check=True).stdout
    slozky = {}
    for ln in out.splitlines():
        stav, cesta = ln.split('\t', 1)
        casti = cesta.split('/')
        if len(casti) < 4:
            continue
        klic = '/'.join(casti[1:3])
        slozky.setdefault(klic, set()).add(stav)

    def nazev(klic):
        p = os.path.join(APPS, klic, 'popis.txt')
        if os.path.isfile(p):
            return open(p, encoding='utf-8').read().lstrip('﻿').split('\n')[0].strip()
        return klic

    def kategorie(slozka):
        if slozka == HLAVNI:
            return 'Hlavní'
        p = os.path.join(APPS, slozka, 'kategorie.txt')
        if os.path.isfile(p):
            return open(p, encoding='utf-8').read().lstrip('﻿').split('\n')[0].strip()
        return slozka

    nove, zmenene, odebrane = [], [], []
    for klic in sorted(slozky):
        kat = kategorie(klic.split('/')[0])
        if not os.path.isdir(os.path.join(APPS, klic)):
            odebrane.append('- %s (%s)' % (klic.split('/')[1], kat))
        elif slozky[klic] == {'A'}:
            nove.append('- %s (%s)' % (nazev(klic), kat))
        else:
            zmenene.append('- %s (%s)' % (nazev(klic), kat))
    r = []
    for nadpis, sez in (('Nové aplikace', nove), ('Změněné aplikace', zmenene),
                        ('Odebrané aplikace', odebrane)):
        if sez:
            r += ['### ' + nadpis, ''] + sez + ['']
    print('\n'.join(r) if r else 'Beze změn v aplikacích.')


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    sub = ap.add_subparsers(dest='prikaz', required=True)
    k = sub.add_parser('kontrola')
    k.add_argument('--souhrn')
    s = sub.add_parser('sestav')
    s.add_argument('--boot', required=True)
    s.add_argument('--vystup', required=True)
    s.add_argument('--souhrn')
    z = sub.add_parser('zmeny')
    z.add_argument('--od', required=True)
    w = sub.add_parser('web')
    w.add_argument('--vystup', required=True)
    arg = ap.parse_args()
    if arg.prikaz == 'zmeny':
        zmeny(arg.od)
        return
    kategorie, chyby = nacti_vse()
    vypis(chyby)
    if getattr(arg, "souhrn", None):
        with open(arg.souhrn, 'a', encoding='utf-8') as f:
            f.write(souhrn(kategorie, chyby))
    if chyby.seznam:
        print('%d chyb, karta se nesestaví' % len(chyby.seznam))
        sys.exit(1)
    pocet = sum(len(k.aplikace) for k in kategorie)
    print('kontrola v pořádku: %d kategorií, %d aplikací'
          % (len([k for k in kategorie if k.aplikace]), pocet))
    if arg.prikaz == 'sestav':
        sestav(kategorie, arg.boot, arg.vystup)
    elif arg.prikaz == 'web':
        web(kategorie, arg.vystup)


if __name__ == '__main__':
    main()
