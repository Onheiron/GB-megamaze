"""Genera src/gametiles.inc: il set di tile "gioco" (tile BG 10..127).

uso: python3 tools/gen_gametiles.py > src/gametiles.inc

Colori: 0 grigio chiaro (pavimento), 1 bianco, 2 grigio scuro, 3 nero.
Acqua e lava hanno 16 varianti: il bit del lato (N=1, E=2, S=4, W=8) e' acceso
quando su quel lato c'e' la riva.
"""

T_GAME = 10
tiles = []          # (nome, 8 righe da 8 caratteri)


def add(name, rows):
    assert len(rows) == 8 and all(len(r) == 8 for r in rows), name
    tiles.append((name, rows))


def grid(fill):
    return [[fill] * 8 for _ in range(8)]


def rows_of(g):
    return [''.join(r) for r in g]


# 10 penombra (bordo della luce di notte)
add('PEN', ['33333333', '30333033', '33333333', '33303330',
            '33333333', '30333033', '33333333', '33303330'])
# 11 forziere chiuso, 12 aperto
add('CHEST', ['00000000', '03333330', '32222223', '33333333',
              '32211223', '32213223', '32222223', '33333330'])
add('CHEST_OPEN', ['03333330', '31111113', '33333333', '32000023',
                   '32000023', '32222223', '32222223', '33333330'])
# 13 masso
add('BOULDER', ['00333300', '03211230', '32112223', '32122223',
                '32222223', '32222233', '03222330', '00333300'])
# 14 ponte orizzontale (assi verticali), 15 verticale
add('BRIDGE_H', ['33333333', '02020202', '02020202', '02020202',
                 '02020202', '02020202', '02020202', '33333333'])
add('BRIDGE_V', ['30000003', '32222223', '30000003', '30000003',
                 '32222223', '30000003', '30000003', '32222223'])


def liquid(body, waves, edge, wave_px):
    out = []
    for m in range(16):
        g = grid(body)
        for (y, x) in wave_px:
            g[y][x] = waves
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
        out.append(rows_of(g))
    return out


for i, t in enumerate(liquid('2', '1', '3', [(2, 1), (2, 2), (2, 3), (5, 4), (5, 5), (5, 6)])):
    add('WATER_%d' % i, t)
for i, t in enumerate(liquid('3', '1', '2', [(2, 2), (5, 5), (4, 1), (3, 5), (3, 6)])):
    add('LAVA_%d' % i, t)

# 48..51 albero gigante 16x16 (TL, TR, BL, BR)
big = [
    '0000033333300000',
    '0003322222233000',
    '0032212222122300',
    '0322111222112230',
    '0322212222212230',
    '3222222112222223',
    '3221222111222123',
    '3211122222221113',
    '3222222222222223',
    '0322222112222230',
    '0332222222222330',
    '0003332333233000',
    '0000003333000000',
    '0000003223000000',
    '0000033223300000',
    '0003333333333000',
]
shroom = [
    '0000033333300000',
    '0003311111133000',
    '0031111331111300',
    '0311331111331130',
    '0311331111331130',
    '3111111111111113',
    '3111111331111113',
    '3333333333333333',
    '0000031111300000',
    '0000031111300000',
    '0000031112300000',
    '0000031112300000',
    '0000031112300000',
    '0000031112300000',
    '0000331112330000',
    '0003333333333000',
]


def quads(img):
    return [[r[0:8] for r in img[0:8]], [r[8:16] for r in img[0:8]],
            [r[0:8] for r in img[8:16]], [r[8:16] for r in img[8:16]]]


for i, q in enumerate(quads(big)):
    add('BIGTREE_%d' % i, q)
for i, q in enumerate(quads(shroom)):
    add('BIGSHROOM_%d' % i, q)

# 56 piccone, 57 pozione: icone dell'HUD su fondo nero
add('ICON_PICK', ['33333333', '31111133', '33331133', '33313133',
                  '33133133', '31333133', '13333333', '33333333'])
add('ICON_POTION', ['33311333', '33322333', '33311333', '33111133',
                    '31122113', '31222213', '33111133', '33333333'])
add('ICON_NONE', ['33333333'] * 8)

# pietra sacra (simbolo bianco), e dopo la preghiera (spento)
shrine = ['00333300', '03222230', '32211223', '32122123',
          '32211223', '32222223', '33222233', '03333330']
add('SHRINE', shrine)
add('SHRINE_USED', [r.replace('1', '3') for r in shrine])
# lampione e fuoco da campo: due fotogrammi ciascuno (il secondo si copia
# sopra il primo in VRAM per farli tremolare)
add('LAMP_0', ['00333300', '03111130', '03121130', '03111130',
               '00333300', '00032000', '00032000', '00333300'])
add('LAMP_1', ['00333300', '03111130', '03112130', '03111130',
               '00333300', '00032000', '00032000', '00333300'])
add('FIRE_0', ['00010000', '00121000', '01212100', '01222110',
               '12212210', '33121233', '03333330', '30300303'])
add('FIRE_1', ['00001000', '00012100', '00121210', '01122210',
               '01221221', '33212133', '03333330', '30300303'])

# pietra del teletrasporto: spenta, e attivata (luminosa)
add('TELE', ['00033000', '00322300', '03211230', '03212130',
             '03231230', '03211230', '32222223', '33333333'])
add('TELE_ON', ['00033000', '00311300', '03111130', '03121130',
                '03111130', '03111130', '32222223', '33333333'])

# terreni dei castelli (terrain.asm): ghiaccio, voragine, sabbia (vista con
# gli occhiali), tempesta di sabbia, fulmini, ombra, rovi, palude
add('TICE', ['11111111', '11101111', '11011101', '10111011',
             '11110111', '11101111', '11011110', '11111101'])
add('TCHASM', ['33333333', '33323333', '32333332', '33333333',
               '33333233', '23333333', '33323333', '33333323'])
add('TSAND', ['00000000', '02000020', '00000000', '00020000',
              '00000000', '20000200', '00000000', '00002000'])
add('THAZE', ['12121012', '21012121', '12121210', '01212121',
              '12101212', '21212101', '10121212', '21210121'])
add('TBOLT', ['22221222', '22212222', '22122222', '21111122',
              '22222122', '22221222', '22212222', '22122222'])
add('TSHADOW', ['33333333', '32333233', '32333233', '22332233',
                '23323323', '33333333', '33233323', '33233323'])
add('TTHORN', ['30030030', '03303303', '00300300', '33033033',
               '03003000', '30330330', '00300003', '03033030'])
add('TSWAMP', ['22222222', '22122222', '21312222', '22122212',
               '22222131', '22222212', '22122222', '22222222'])
# secondo fotogramma della tempesta (si copia sopra il primo: la sabbia vola)
haze = tiles[[n for n, _ in tiles].index('THAZE')][1]
add('THAZEB', [haze[(y + 1) % 8][-3:] + haze[(y + 1) % 8][:-3] for y in range(8)])

print('; Generato da tools/gen_gametiles.py: non modificare a mano')
for i, (name, _) in enumerate(tiles):
    if name.endswith('_0') or '_' not in name or name.startswith('BRIDGE') or name.startswith('CHEST') or name.startswith('ICON') or name.startswith('SHRINE') or name.startswith('TELE'):
        base = name[:-2] if name.endswith('_0') else name
        print('DEF T_%-12s EQU %d' % (base, T_GAME + i))
print()
print('SECTION "Game tiles", ROM0')
print('GameTilesGfx:')
for name, rows in tiles:
    print('    ; %s' % name)
    for r in rows:
        print('    dw `' + r)
print('.end')
assert T_GAME + len(tiles) <= 128
