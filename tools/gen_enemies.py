"""Genera src/enemies.inc dai PNG in gfx/: sprite dei nemici, posto del boss,
guardiani, icone degli oggetti (tile sprite 0..) e i nove boss (BossGfx).

uso: python3 tools/gen_enemies.py > src/enemies.inc   (lo fa `make`)

File (sprite: trasparente, bianco, grigio scuro, nero; i fotogrammi di
un'animazione sono affiancati da sinistra a destra):
  gfx/nemici/*.png             8x8:   pipistrello, melma, melmina, scheletro
                                      (2 fotogrammi), osso, scudo del cavaliere
  gfx/guardiani/*.png          16x16: diavolo, pipistrello, melma, scheletro
                                      (2 fotogrammi)
  gfx/oggetti/*.png            8x8:   oggetti dei terreni
  gfx/boss/<boss>.png          16x16: 4 fotogrammi (si alternano ogni 16 frame)
  gfx/boss/<boss>_proiettile.png  8x8
I 16x16 diventano quattro tile: alto-sinistra, alto-destra, basso-sinistra,
basso-destra.
"""
from tiles import strip, one, quads, dw

TERRAINS = ['kraken', 'demone', 'golem', 'arpia', 'verme', 'cavaliere', 'ombra',
            'albero', 'rospo']   # in ordine di terreno
ITEMS = ['pinne', 'trampoli', 'ramponi', 'palloncino', 'occhiali', 'stivali', 'effige',
         'machete', 'maschera']  # in ordine di terreno
BOSS_TILES = 17
tiles = []          # (nome, righe)


def add(name, rows):
    tiles.append((name, rows))


def add16(name, rows):
    for i, q in enumerate(quads(rows)):
        add('%s_%d' % (name, i), q)


SMALL = [('pipistrello', ['BAT', 'BAT_B']), ('melma', ['SLIME', 'SLIME_B']),
         ('melmina', ['SLIMES', 'SLIMES_B']), ('scheletro', ['SKEL', 'SKEL_B']),
         ('osso', ['BONE']), ('scudo', ['SHIELD'])]
for f, names in SMALL:
    for name, rows in zip(names, strip('nemici/' + f, 8, 8, len(names), sprite=True)):
        add(name, rows)
# posto per il boss della stanza (17 tile: corpo in quattro fotogrammi e
# proiettile), caricato da BossGfx quando serve
for i in range(BOSS_TILES):
    add('BOSS_%d' % i, ['00000000'] * 8)
for f, name in (('diavolo', 'BDEVIL'), ('pipistrello', 'BBAT'), ('melma', 'BSLIME'),
                ('scheletro', 'BSKEL')):
    a, b = strip('guardiani/' + f, 16, 16, 2, sprite=True)
    add16(name, a)
    add16(name + '_B', b)
for i, f in enumerate(ITEMS):
    add('ITEM_%d' % i, one('oggetti/' + f, sprite=True))

out = ['; Generato da tools/gen_enemies.py (da gfx/*.png): non modificare a mano']
for i, (name, _) in enumerate(tiles):
    if not name.endswith(('_1', '_2', '_3')) and not name.endswith('_B') \
            and '_B_' not in name and not (name.startswith('BOSS_') and name != 'BOSS_0'):
        base = name[:-2] if name.endswith('_0') else name
        out.append('DEF T_%-10s EQU %d' % (base, i))
out += ['DEF ENEMY_TILES EQU %d' % len(tiles), '',
        '; letti a LCD spento (LoadGraphics); il posto del boss resta fuori: lo',
        '; riempie PrepareBoss',
        'SECTION "Enemy tiles", ROMX, BANK[3]', 'EnemyGfx:']
for name, rows in tiles:
    if name.startswith('BOSS_'):
        if name == 'BOSS_0':
            out += ['.end', 'EnemyGfx2:']
        continue
    out += dw(rows, name)
out += ['.end', '',
        'DEF BOSS_TILES EQU %d' % BOSS_TILES,
        'SECTION "Boss tiles", ROMX, BANK[3]   ; letto a LCD spento (MemcpyBank3)',
        'BossGfx:                ; 17 tile per boss (272 byte)']
for name in TERRAINS:
    out.append('    ; ' + name)
    frames = strip('boss/' + name, 16, 16, 4, sprite=True)
    for q in sum((quads(fr) for fr in frames), []) + [one('boss/%s_proiettile' % name, sprite=True)]:
        out += dw(q)
out.append('.end')
assert len(tiles) <= 96
print('\n'.join(out))
