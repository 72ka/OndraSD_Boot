"""Prevod textu (UTF-8) do kodovani ROM Ondry (KOI-8 CS, jak ho kresli font ViLi).

Ceska a slovenska pismena maji kod = zakladni pismeno XOR 0A0h (male
0C1h-0DAh, velka 0E1h-0FAh). Pismena se stejnym zakladem sdili jeden kod
(font ma u 'e' jen 'e' s hackem), proto 'e' s carkou ma vlastni kod na 'w'
(0D7h). Stejna mapa jako v SSM Word (build.py) a v nabidce ROM Ondra+.
"""

LOWER = {'á': 'a', 'č': 'c', 'ď': 'd', 'ě': 'e', 'í': 'i', 'ň': 'n', 'ó': 'o',
         'ř': 'r', 'š': 's', 'ť': 't', 'ú': 'u', 'ů': 'j', 'é': 'w', 'ý': 'y',
         'ž': 'z', 'ľ': 'l', 'ĺ': 'k'}


def conv(ch):
    if ch in LOWER:
        return ord(LOWER[ch]) ^ 0xA0
    lo = ch.lower()
    if lo in LOWER:
        return ord(LOWER[lo].upper()) ^ 0xA0
    o = ord(ch)
    if o < 0x20 or o > 0x7E:
        raise ValueError('znak %r nema v ROM Ondry obdobu' % ch)
    return o


def encode(text):
    return bytes(conv(c) for c in text)
