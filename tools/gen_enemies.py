"""Genera src/enemies.inc dai PNG in gfx/: sprite dei nemici, posto del boss,
guardiani, icone degli oggetti (tile sprite 0..) e i nove boss (BossGfx).

uso: python3 tools/gen_enemies.py > src/enemies.inc   (lo fa `make`)

File (sprite: trasparente, bianco, grigio scuro, nero; i fotogrammi di
un'animazione sono affiancati da sinistra a destra):
  gfx/nemici/*.png             8x8:   pipistrello, melma, melmina, scheletro
                                      (2 fotogrammi), osso, scudo del cavaliere;
                                      anche 8x10: le 2 righe in alto (la testa)
                                      vanno nelle tile 89..95 (src/heads.asm)
  gfx/guardiani/*.png          16x16: diavolo, pipistrello, melma, scheletro
                                      (2 fotogrammi)
  gfx/oggetti/*.png            8x8:   oggetti dei terreni
  gfx/nemici/ (NEW)            8x8:   chiocciola, palla chiodata, scorpione,
                                      ragno, mago, strega, vampiro (2 fotogrammi),
                                      chiocciola chiusa, vampiro in forma umana,
                                      acido, maledizione, pozione: tile 128..
  gfx/boss/<boss>.png          16x16: 4 fotogrammi (si alternano ogni 16 frame)
  gfx/boss/<boss>_proiettile.png  8x8
I 16x16 diventano quattro tile: alto-sinistra, alto-destra, basso-sinistra,
basso-destra.
"""
from tiles import strip, one, quads, dw, tall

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
heads = []          # (tile del corpo, righe della testa)
for f, names in SMALL:
    for name, (rows, head) in zip(names, tall('nemici/' + f, len(names))):
        if head:
            heads.append((len(tiles), head))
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
HEAD0, HEADS = 89, 7        # tile sprite 89..95 (src/heads.asm)
assert len(heads) <= HEADS, 'troppe teste'
out += ['', 'SECTION "Enemy heads", ROMX, BANK[3]', 'EnemyHeadGfx:']
for k, (body, rows) in enumerate(heads):
    out += dw(rows, '%d: testa della tile %d' % (HEAD0 + k, body))
for k in range(len(heads), HEADS):            # sempre tutte: copia di misura fissa
    out += dw(['00000000'] * 8, '%d: libera' % (HEAD0 + k))
out += ['.end', 'SECTION FRAGMENT "Heads", ROM0']
out += ['    db %d, %d' % (body, HEAD0 + k) for k, (body, _) in enumerate(heads)] or ['']
assert len(tiles) <= 81
# nemici nuovi: tile sprite 128.. (in gioco sono libere: le stesse tile di
# sfondo servono solo ai segnalini delle mappe, che LoadTextTiles rifa'),
# copiati da LoadGameTiles
NEW = [('chiocciola', ['SNAIL', 'SNAIL_B']), ('chiocciola_chiusa', ['SNAIL_SHUT']),
       ('palla_chiodata', ['SPIKE', 'SPIKE_B']), ('scorpione', ['SCORP', 'SCORP_B']),
       ('ragno', ['SPIDER', 'SPIDER_B']), ('mago', ['MAGE', 'MAGE_B']),
       ('strega', ['WITCH', 'WITCH_B']), ('vampiro', ['VAMP', 'VAMP_B']),
       ('vampiro_uomo', ['VAMPM', 'VAMPM_B']), ('acido', ['ACID']),
       ('maledizione', ['CURSE']), ('pozione_nemica', ['BREW'])]
NEW0 = 128
out += ['', 'SECTION "Enemy tiles 3", ROMX, BANK[3]', 'EnemyGfx3:']
n = 0
for f, names in NEW:
    for name, rows in zip(names, strip('nemici/' + f, 8, 8, len(names), sprite=True)):
        if not name.endswith('_B'):
            out.insert(1, 'DEF T_%-10s EQU %d' % (name, NEW0 + n))
        out += dw(rows, name)
        n += 1
out.append('.end')
assert n <= 32, 'troppe tile per i nemici nuovi (128..159)'
print('\n'.join(out))
