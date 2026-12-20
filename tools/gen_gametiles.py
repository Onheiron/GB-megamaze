"""Genera src/gametiles.inc dai PNG in gfx/: il set di tile "gioco" (tile BG 10..127).

uso: python3 tools/gen_gametiles.py > src/gametiles.inc   (lo fa `make`)

Colori: 0 grigio chiaro (pavimento), 1 bianco, 2 grigio scuro, 3 nero.
File:
  gfx/tiles/*.png           8x8, uno per tile (FILES qui sotto); lampione,
                            fuoco e tempesta hanno 2 fotogrammi affiancati
  gfx/biomi/giganti/*.png   16x16: albero e fungo giganti, 8 fotogrammi
                            (stagioni x 2, vedi gen_biomes.py): qui serve l'estate A
Acqua e lava nel foglio sono la tile "in mezzo al lago"; le 16 varianti si
ricavano qui: il bit del lato (N=1, E=2, S=4, W=8) e' acceso quando su quel
lato c'e' la riva (bordo nero per l'acqua, grigio scuro per la lava).
I fotogrammi B (LAMP_1, FIRE_1, THAZEB) si copiano sopra il primo in VRAM.
"""
from tiles import strip, quads, dw

T_GAME = 10
NAMES = ['PEN', 'CHEST', 'CHEST_OPEN', 'BOULDER', 'BRIDGE_H', 'BRIDGE_V', 'WATER', 'LAVA',
         'ICON_PICK', 'ICON_POTION', 'ICON_NONE', 'SHRINE', 'SHRINE_USED', 'LAMP_0', 'LAMP_1',
         'FIRE_0', 'FIRE_1', 'TELE', 'TELE_ON', 'TICE', 'TCHASM', 'TSAND', 'THAZE', 'TBOLT',
         'TSHADOW', 'TTHORN', 'TSWAMP', 'THAZEB']
FILES = [('penombra', ['PEN']), ('forziere', ['CHEST']), ('forziere_aperto', ['CHEST_OPEN']),
         ('masso', ['BOULDER']), ('ponte_orizzontale', ['BRIDGE_H']),
         ('ponte_verticale', ['BRIDGE_V']), ('acqua', ['WATER']), ('lava', ['LAVA']),
         ('icona_piccone', ['ICON_PICK']), ('icona_pozione', ['ICON_POTION']),
         ('icona_vuota', ['ICON_NONE']), ('pietra_sacra', ['SHRINE']),
         ('pietra_sacra_usata', ['SHRINE_USED']), ('lampione', ['LAMP_0', 'LAMP_1']),
         ('fuoco', ['FIRE_0', 'FIRE_1']), ('teletrasporto', ['TELE']),
         ('teletrasporto_attivo', ['TELE_ON']),
         ('terreni/ghiaccio', ['TICE']), ('terreni/voragine', ['TCHASM']),
         ('terreni/sabbia', ['TSAND']), ('terreni/tempesta', ['THAZE', 'THAZEB']),
         ('terreni/fulmini', ['TBOLT']), ('terreni/ombra', ['TSHADOW']),
         ('terreni/rovi', ['TTHORN']), ('terreni/palude', ['TSWAMP'])]
sheet = {}
for f, keys in FILES:
    sheet.update(zip(keys, strip('tiles/' + f, 8, 8, len(keys))))
assert sorted(sheet) == sorted(NAMES)
tiles = []          # (nome, 8 righe da 8 caratteri)


def add(name, rows):
    tiles.append((name, rows))


def liquid(base, edge):
    out = []
    for m in range(16):
        g = [list(r) for r in base]
        n, e, s, w = m & 1, m & 2, m & 4, m & 8
        if n:
            for x in range(8):
                g[0][x] = edge
        if s:
            for x in range(8):
                g[7][x] = edge
        if w:
            for y in range(8):
                g[y][0] = edge
        if e:
            for y in range(8):
                g[y][7] = edge
        # angoli arrotondati: il pixel d'angolo torna pavimento
        for cond, (y, x), (iy, ix) in ((n and w, (0, 0), (1, 1)), (n and e, (0, 7), (1, 6)),
                                       (s and w, (7, 0), (6, 1)), (s and e, (7, 7), (6, 6))):
            if cond:
                g[y][x] = '0'
                g[iy][ix] = edge
        out.append([''.join(r) for r in g])
    return out



for n in NAMES[:6]:
    add(n, sheet[n])
for i, t in enumerate(liquid(sheet['WATER'], '3')):
    add('WATER_%d' % i, t)
for i, t in enumerate(liquid(sheet['LAVA'], '2')):
    add('LAVA_%d' % i, t)
big = strip('biomi/giganti/albero', 16, 16, 8)[2]
shroom = strip('biomi/giganti/fungo', 16, 16, 8)[2]
for i, q in enumerate(quads(big)):
    add('BIGTREE_%d' % i, q)
for i, q in enumerate(quads(shroom)):
    add('BIGSHROOM_%d' % i, q)
for n in NAMES[8:]:
    add(n, sheet[n])

print('; Generato da tools/gen_gametiles.py (da gfx/*.png): non modificare a mano')
for i, (name, _) in enumerate(tiles):
    if name.endswith('_0') or '_' not in name or name.startswith('BRIDGE') or name.startswith('CHEST') or name.startswith('ICON') or name.startswith('SHRINE') or name.startswith('TELE'):
        base = name[:-2] if name.endswith('_0') else name
        print('DEF T_%-12s EQU %d' % (base, T_GAME + i))
print()
# Nel banco 3, letti a LCD spento (e nel VBlank con CopyTilesB3). Le rive di
# acqua e lava (16 varianti) le calcola GenLiquid a partire dalla tile base;
# i giganti li scrive PlantsAll (dipendono dalla stagione): qui non servono.
names = [n for n, _ in tiles]
w0, g0 = names.index('WATER_0'), names.index('BIGTREE_0')
g1 = names.index('BIGSHROOM_3') + 1
print('DEF T_GAME_B         EQU %d' % (T_GAME + g1))
print('SECTION "Game tiles", ROMX, BANK[3]')
print('GameTilesGfx:')
for name, rows in tiles[:w0]:
    print('\n'.join(dw(rows, name)))
print('.end')
print('WaterBase:')
print('\n'.join(dw(sheet['WATER'], 'acqua')))
print('LavaBase:')
print('\n'.join(dw(sheet['LAVA'], 'lava')))
print('GameTilesB:')
for name, rows in tiles[g1:]:
    print('\n'.join(dw(rows, name)))
print('.end')
assert T_GAME + len(tiles) <= 128
