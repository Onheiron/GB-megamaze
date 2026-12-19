"""Fogli di grafica in PNG (cartella gfx/): lettura e scrittura.

Un foglio e' una griglia di celle tutte uguali (8x8, 16x16 o 8x10 pixel),
da sinistra a destra e dall'alto in basso, senza bordi fra le celle. Una
cella e' una lista di righe di cifre '0'..'3' (gli indici di colore del
Game Boy), come nei generatori.

I colori del PNG sono quelli che si vedono sullo schermo di giorno:
  sfondo (tile BG)   0 grigio chiaro, 1 bianco, 2 grigio scuro, 3 nero
  sprite             0 trasparente,   1 bianco, 2 grigio scuro, 3 nero
Il trasparente e' alfa 0 (va bene anche il magenta FF00FF). In lettura ogni
pixel prende il colore piu' vicino, quindi un editor che sfuma un po' i
colori non fa danni; un grigio chiaro in uno sprite e' un errore.
"""
import os
from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
GFX = os.path.join(ROOT, 'gfx')

SHADES = {'1': (255, 255, 255), '0': (170, 170, 170), '2': (85, 85, 85), '3': (0, 0, 0)}
CLEAR = (0, 0, 0, 0)


def path(name):
    return os.path.join(GFX, name + '.png')


def _index(px, sprite, where):
    r, g, b, a = px
    if a < 128 or (r, g, b) == (255, 0, 255):
        if sprite:
            return '0'
        raise ValueError('%s: pixel trasparente in una tile di sfondo' % where)
    best = min(SHADES, key=lambda k: sum((c - d) ** 2 for c, d in zip(SHADES[k], (r, g, b))))
    if sprite and best == '0':
        raise ValueError('%s: grigio chiaro in uno sprite (usa il trasparente)' % where)
    return best


def load(name, cw, ch, count, sprite=False):
    """-> lista di `count` celle cw x ch del foglio gfx/<name>.png"""
    im = Image.open(path(name)).convert('RGBA')
    cols = im.width // cw
    if cols == 0 or im.width % cw or im.height % ch or cols * (im.height // ch) < count:
        raise ValueError('%s.png: %dx%d non e\' una griglia di almeno %d celle %dx%d'
                         % (name, im.width, im.height, count, cw, ch))
    px = im.load()
    cells = []
    for n in range(count):
        ox, oy = (n % cols) * cw, (n // cols) * ch
        cells.append([''.join(_index(px[ox + x, oy + y], sprite, '%s.png (%d,%d)' % (name, ox + x, oy + y))
                              for x in range(cw)) for y in range(ch)])
    return cells


def save(name, cells, cw, ch, cols, sprite=False):
    """Scrive le celle in gfx/<name>.png (serve solo per esportare)"""
    rows = (len(cells) + cols - 1) // cols
    im = Image.new('RGBA', (cols * cw, rows * ch), CLEAR if sprite else SHADES['0'] + (255,))
    px = im.load()
    for n, cell in enumerate(cells):
        ox, oy = (n % cols) * cw, (n // cols) * ch
        assert len(cell) == ch and all(len(r) == cw for r in cell), (name, n)
        for y, r in enumerate(cell):
            for x, c in enumerate(r):
                px[ox + x, oy + y] = CLEAR if sprite and c == '0' else SHADES[c] + (255,)
    os.makedirs(GFX, exist_ok=True)
    im.save(path(name))


def quads(rows):
    """16x16 -> le quattro tile 8x8: alto-sinistra, alto-destra, basso-sinistra, basso-destra"""
    assert len(rows) == 16 and all(len(r) == 16 for r in rows)
    return [[r[0:8] for r in rows[0:8]], [r[8:16] for r in rows[0:8]],
            [r[0:8] for r in rows[8:16]], [r[8:16] for r in rows[8:16]]]


def dw(rows, comment=None):
    """righe di una tile 8x8 -> righe di assembly"""
    out = ['    ; ' + comment] if comment else []
    return out + ['    dw `' + r for r in rows]
