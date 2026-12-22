"""Genera src/title.inc da gfx/titolo.png: il logo della schermata del titolo.

uso: python3 tools/gen_title.py > src/title.inc   (lo fa `make`)

Il PNG e' largo 160 pixel (20 tile) e alto un multiplo di 8; colori dello
sfondo (0 grigio chiaro, 1 bianco, 2 grigio scuro, 3 nero). Le tile uguali
si mettono una volta sola e quelle tutte grigio chiaro sono la tile 0.
Nel titolo si usano le tile alte 128..255 (tranne la 215) e quelle del set
testo che il titolo non mostra: uscendo, LoadHighTiles e LoadTextTiles le
rimettono.
"""
from PIL import Image
import tiles
from tiles import dw

W = 20
im = Image.open(tiles.path('titolo')).convert('RGBA')
assert im.width == 160 and im.height % 8 == 0, 'titolo.png: 160 x multiplo di 8'
H = im.height // 8
cell = tiles.load('titolo', 8, 8, W * H)          # tile da sinistra a destra, dall'alto
# posti liberi nel titolo: le alte (tranne la 215, vuota), poi quelle del set
# testo che il titolo non usa (mappe, nebbia, 94..111, 10..15)
SLOTS = ([t for t in range(128, 256) if t != 215] + list(range(94, 112))
         + list(range(16, 32)) + list(range(112, 128)) + list(range(10, 16)) + [91, 92, 93])
blank = ['0' * 8] * 8
uniq, idx = [], []
for c in cell:
    if c == blank:
        idx.append(0)
        continue
    if c not in uniq:
        uniq.append(c)
    k = uniq.index(c)
    assert k < len(SLOTS), 'titolo.png: troppe tile diverse (%d, al massimo %d)' % (len(uniq), len(SLOTS))
    idx.append(SLOTS[k])
used = SLOTS[:len(uniq)]
runs = []                                       # (prima tile, quante) consecutive
for t in used:
    if runs and runs[-1][0] + runs[-1][1] == t:
        runs[-1][1] += 1
    else:
        runs.append([t, 1])
print('; Generato da tools/gen_title.py (da gfx/titolo.png): non modificare a mano')
print('DEF TITLE_H EQU %d   ; righe di tile del logo (20 tile ciascuna)' % H)
print('; %d tile diverse su %d posti' % (len(uniq), len(SLOTS)))
print('SECTION "Title tiles", ROMX, BANK[3]')
print('TitleRuns:   ; prima tile, quante (0 = fine); le tile seguono in ordine')
for t, n in runs:
    print('    db %d, %d' % (t, n))
print('    db 0, 0')
print('TitleGfx:')
for k, c in enumerate(uniq):
    print('\n'.join(dw(c, '%d' % SLOTS[k])))
print('.end')
print('TitleMap:')
for r in range(H):
    print('    db ' + ', '.join('%d' % v for v in idx[r * W:(r + 1) * W]))
