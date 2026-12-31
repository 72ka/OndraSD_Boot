#!/usr/bin/env python3
"""texty.txt (UTF-8, radky JMENO=text) -> include pro sjasmplus v kodovani ROM.

Kazdy text konci nulou. V textu lze psat ridici kody ROM jako {CC_JMENO}
nebo {cislo}, napr. {CC_INVON}.
Pouziti: texty.py texty.txt vystup.inc [JMENO ...]  (jen vybrane texty)
"""
import re
import sys
from koi import conv


def line(name, text):
    out = []
    for part in re.split(r'(\{[^}]*\})', text):
        if part.startswith('{'):
            out.append(part[1:-1])
        else:
            out += ['%03Xh' % conv(c) for c in part]
    out.append('0')
    return '%s:\n\tdb\t%s\n' % (name, ','.join(out))


def main(src, dst, only=None):
    res = ['; vygenerovano z %s (tools/texty.py)\n' % src]
    for ln in open(src, encoding='utf-8'):
        ln = ln.rstrip('\n')
        if not ln or ln.startswith('#'):
            continue
        name, text = ln.split('=', 1)
        if only and name.strip() not in only:
            continue
        res.append(line(name.strip(), text))
    open(dst, 'w').write(''.join(res))


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2], sys.argv[3:])
