"""Genera src/enemies.inc: sprite dei nemici e dei boss (tile sprite 0..).

uso: python3 tools/gen_enemies.py > src/enemies.inc

Colori degli sprite (OBP0): 0 trasparente, 1 bianco, 2 grigio scuro, 3 nero.
I boss sono 16x16: quattro tile in ordine alto-sinistra, alto-destra,
basso-sinistra, basso-destra.
"""

tiles = []


def add(name, rows):
    assert len(rows) == 8 and all(len(r) == 8 for r in rows), name
    tiles.append((name, rows))


def add16(name, rows):
    assert len(rows) == 16 and all(len(r) == 16 for r in rows), name
    add(name + '_0', [r[:8] for r in rows[:8]])
    add(name + '_1', [r[8:] for r in rows[:8]])
    add(name + '_2', [r[:8] for r in rows[8:]])
    add(name + '_3', [r[8:] for r in rows[8:]])


# pipistrello: ali su, ali giu'
add('BAT', ['30000003', '33000033', '33333333', '03133130',
            '00333300', '00033000', '00000000', '00000000'])
add('BAT_B', ['00000000', '00000000', '00333300', '03133130',
              '33333333', '33000033', '30000003', '00000000'])
# melma grande e piccola (due fotogrammi: si schiaccia)
add('SLIME', ['00000000', '00033000', '00333300', '03333330',
              '33133133', '33333333', '33333333', '03333330'])
add('SLIME_B', ['00000000', '00000000', '00333300', '03333330',
                '33133133', '33333333', '33333333', '33333333'])
add('SLIMES', ['00000000', '00000000', '00000000', '00033000',
               '00333300', '03133130', '03333330', '00000000'])
add('SLIMES_B', ['00000000', '00000000', '00000000', '00000000',
                 '00333300', '03133130', '33333333', '00000000'])
# scheletro
add('SKEL', ['00333300', '03111130', '03131310', '03111130',
             '00333300', '03313130', '00313000', '03303300'])
add('SKEL_B', ['00333300', '03111130', '03131310', '03111130',
               '00333300', '03313300', '00313000', '00333000'])
# osso lanciato (lo si fa girare specchiandolo)
add('BONE', ['00000000', '03300000', '31130000', '03113000',
             '00311300', '00031130', '00003113', '00000330'])
# scudo del cavaliere
add('SHIELD', ['00333300', '03111130', '31122113', '31211213',
               '31222213', '03122130', '00311300', '00033000'])

king = ['0300001001000030', '0330011111100330', '0333311111133330',
        '0033333333333300', '0333333333333330', '3331113333111333',
        '3331313333131333', '3333333333333333', '3333333333333333',
        '0333111111113330', '0333313131313330', '0033333333333300',
        '0003333333333000', '0033300000033300', '0333000000003330',
        '3330000000000333']
add16('KING', king)
add16('KING_B', king[:13] + ['0003330000333000', '0003330000333000',
                             '0033330000333300'])
add16('KNIGHT', ['0000033333300000', '0000311111130000', '0003111111113000',
                 '0003133113313000', '0003111111113000', '0000312121130000',
                 '0033333333333300', '0322222222222230', '3222232222322223',
                 '3222232222322223', '0332222222222330', '0003222222223000',
                 '0003223333223000', '0003220000223000', '0033330000333300',
                 '0333330000333330'])
shadow = ['0000033333300000', '0003333333333000', '0033333333333300',
          '0333333333333330', '0333113333113330', '3333111331113333',
          '3333113333113333', '3333333333333333', '3333333333333333',
          '3333333113333333', '3333331111333333', '0333333333333330',
          '0333333333333330', '0330333003330330', '0300330000330030',
          '0000300000030000']
add16('SHADOW', shadow)
add16('SHADOW_B', shadow[:13] + ['0333033333303330', '0033003003003300',
                                 '0003000000003000'])


# mini boss: i nemici normali ingranditi 2x (guardiani delle radure)
def big(rows):
    out = []
    for r in rows:
        w = ''.join(ch * 2 for ch in r)
        out += [w, w]
    return out


small = dict(tiles)
devil = ['03000030', '03300330', '03333330', '33133133',
         '33333333', '03311330', '00333300', '03300330']
devil_b = ['00000000', '03000030', '03300330', '33333333',
           '33133133', '33311333', '03333330', '33000033']
for name, a, b in (('BDEVIL', devil, devil_b),
                   ('BBAT', small['BAT'], small['BAT_B']),
                   ('BSLIME', small['SLIME'], small['SLIME_B']),
                   ('BSKEL', small['SKEL'], small['SKEL_B'])):
    add16(name, big(a))
    add16(name + '_B', big(b))

print('; Generato da tools/gen_enemies.py: non modificare a mano')
for i, (name, _) in enumerate(tiles):
    if not name.endswith(('_1', '_2', '_3')) and not name.endswith('_B') \
            and '_B_' not in name:
        base = name[:-2] if name.endswith('_0') else name
        print('DEF T_%-10s EQU %d' % (base, i))
print('DEF ENEMY_TILES EQU %d' % len(tiles))
print()
print('SECTION "Enemy tiles", ROMX')
print('EnemyGfx:')
for name, rows in tiles:
    print('    ; %s' % name)
    for r in rows:
        print('    dw `' + r)
print('.end')
assert len(tiles) <= 96
