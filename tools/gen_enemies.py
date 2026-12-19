"""Genera src/enemies.inc dai PNG in gfx/: sprite dei nemici, posto del boss,
guardiani, icone degli oggetti (tile sprite 0..) e i nove boss (BossGfx).

uso: python3 tools/gen_enemies.py > src/enemies.inc   (lo fa `make`)

Fogli (sprite: trasparente, bianco, grigio scuro, nero):
  gfx/enemies.png     8x8:   pipistrello A/B, melma A/B, melmina A/B,
                             scheletro A/B, osso, scudo del cavaliere
  gfx/guardians.png   16x16: una riga per guardiano (diavolo, pipistrello,
                             melma, scheletro), fotogrammi A e B
  gfx/items.png       8x8:   oggetti dei terreni, in ordine di terreno
  gfx/bosses.png      16x16: una riga per boss, in ordine di terreno,
                             fotogrammi A e B
  gfx/boss_shots.png  8x8:   proiettile di ogni boss, in ordine di terreno
I 16x16 diventano quattro tile: alto-sinistra, alto-destra, basso-sinistra,
basso-destra.
"""
from tiles import load, quads, dw

TERRAINS = ['kraken', 'demone', 'golem', 'arpia', 'verme', 'cavaliere', 'ombra',
            'albero', 'rospo']   # in ordine di terreno
tiles = []          # (nome, righe)


def add(name, rows):
    tiles.append((name, rows))


def add16(name, rows):
    for i, q in enumerate(quads(rows)):
        add('%s_%d' % (name, i), q)


SMALL = ['BAT', 'BAT_B', 'SLIME', 'SLIME_B', 'SLIMES', 'SLIMES_B', 'SKEL', 'SKEL_B',
         'BONE', 'SHIELD']
for name, rows in zip(SMALL, load('enemies', 8, 8, len(SMALL), sprite=True)):
    add(name, rows)
# posto per il boss della stanza (9 tile: corpo in due fotogrammi e
# proiettile), caricato da BossGfx quando serve
for i in range(9):
    add('BOSS_%d' % i, ['00000000'] * 8)
g = load('guardians', 16, 16, 8, sprite=True)
for k, name in enumerate(('BDEVIL', 'BBAT', 'BSLIME', 'BSKEL')):
    add16(name, g[2 * k])
    add16(name + '_B', g[2 * k + 1])
for i, rows in enumerate(load('items', 8, 8, 9, sprite=True)):
    add('ITEM_%d' % i, rows)
bosses = load('bosses', 16, 16, 18, sprite=True)
shots = load('boss_shots', 8, 8, 9, sprite=True)

out = ['; Generato da tools/gen_enemies.py (da gfx/*.png): non modificare a mano']
for i, (name, _) in enumerate(tiles):
    if not name.endswith(('_1', '_2', '_3')) and not name.endswith('_B') \
            and '_B_' not in name:
        base = name[:-2] if name.endswith('_0') else name
        out.append('DEF T_%-10s EQU %d' % (base, i))
out += ['DEF ENEMY_TILES EQU %d' % len(tiles), '',
        'SECTION "Enemy tiles", ROMX, BANK[1]', 'EnemyGfx:']
for name, rows in tiles:
    out += dw(rows, name)
out += ['.end', '', 'SECTION "Boss tiles", ROMX, BANK[1]',
        'BossGfx:                ; 9 tile per boss (144 byte)']
for k, name in enumerate(TERRAINS):
    out.append('    ; ' + name)
    for q in quads(bosses[2 * k]) + quads(bosses[2 * k + 1]) + [shots[k]]:
        out += dw(q)
out.append('.end')
assert len(tiles) <= 96
print('\n'.join(out))
