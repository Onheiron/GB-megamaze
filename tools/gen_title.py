"""Genera src/title.inc da gfx/titolo.png: il logo della schermata del titolo.

uso: python3 tools/gen_title.py > src/title.inc   (lo fa `make`)

Il PNG e' largo 160 pixel (20 tile) e alto un multiplo di 8; colori dello
sfondo (0 grigio chiaro, 1 bianco, 2 grigio scuro, 3 nero). Le tile uguali
si mettono una volta sola e quelle tutte grigio chiaro sono la tile 0.
Nel titolo le tile alte 128..255 sono libere (Title rimette biomi e font
invertito uscendo, LoadHighTiles); se non bastano si usano anche le
94..111, libere nel set testo.
"""
from PIL import Image
import tiles
from tiles import dw

W = 20
im = Image.open(tiles.path('titolo')).convert('RGBA')
assert im.width == 160 and im.height % 8 == 0, 'titolo.png: 160 x multiplo di 8'
H = im.height // 8
cell = tiles.load('titolo', 8, 8, W * H)          # tile da sinistra a destra, dall'alto
SLOTS = [t for t in range(128, 256) if t != 215] + list(range(94, 112))   # 215: vuota, resta tale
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
nA = min(len(uniq), 127)
print('; Generato da tools/gen_title.py (da gfx/titolo.png): non modificare a mano')
print('DEF TITLE_H EQU %d   ; righe di tile del logo (20 tile ciascuna)' % H)
print('DEF TITLE_NA EQU %d  ; tile dalla 128 (salta la 215)' % nA)
print('DEF TITLE_NB EQU %d  ; tile dalla 94' % (len(uniq) - nA))
print('SECTION "Title tiles", ROMX, BANK[3]')
print('TitleGfx:')
for k, c in enumerate(uniq):
    print('\n'.join(dw(c, '%d' % SLOTS[k])))
print('.end')
print('TitleMap:')
for r in range(H):
    print('    db ' + ', '.join('%d' % v for v in idx[r * W:(r + 1) * W]))
