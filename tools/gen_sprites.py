"""Genera src/sprites.inc dai PNG in gfx/: tile base dello sfondo (HUD),
sprite dell'omino e degli oggetti della mappa, e il font.

uso: python3 tools/gen_sprites.py > src/sprites.inc   (lo fa `make`)

File:
  gfx/hud/*.png      8x8, tile BG 0..9 (grigio chiaro, bianco, grigio scuro, nero)
  gfx/sprites/*.png  8x8, tile sprite 96..112 e 115..118 (trasparente, bianco,
                     scuro, nero); le animazioni hanno i fotogrammi affiancati
  gfx/armi/*.png     8x8, per ogni arma <arma>_orizzontale (verso destra) e
                     <arma>_verticale (verso l'alto): quella impugnata va nelle
                     tile sprite 99-100 (la spada c'e' gia' dall'inizio)
  gfx/magia/*.png    8x8, sprite degli incantesimi e del tomo: tile 68..80
  gfx/magia/icone/*.png  8x8, icona di ogni incantesimo (nello zaino e in mano)
  gfx/font.png       8x8, 16 per riga, caratteri ASCII da ' ' a 'Z': il font e'
                     a 1 bit, ogni pixel nero e' acceso, gli altri sono spenti
"""
from tiles import load, strip, dw

# (file, commenti dei fotogrammi), nell'ordine delle tile
HUD = [('pavimento', ['0: pavimento']), ('muro_grezzo', ['1: (muro grezzo, mai mostrato)']),
       ('cancello_aperto', ['2: cancello aperto (grata alzata)']),
       ('acqua_grezza', ['3: acqua grezza, mai mostrata']),
       ('lava_grezza', ['4: lava grezza, mai mostrata']), ('libera', ['5: libera']),
       ('nero', ['6: nero']), ('cuore_pieno', ['7: cuore pieno (su nero)']),
       ('cuore_vuoto', ['8: cuore vuoto']), ('mezzo_cuore', ['9: mezzo cuore'])]
SPRITES = [('stella', ['traguardo (stella)']), ('marcatore', ['marcatore mappa']),
           ('chiave', ['chiave']), ('../armi/spada_orizzontale', ['spada orizzontale']),
           ('../armi/spada_verticale', ['spada verticale']),
           ('diavoletto', ['diavoletto A', 'diavoletto B (schiacciato)']),
           ('nuvoletta', ['nuvoletta']),
           ('omino_fronte', ['omino di fronte, fermo',
                             "omino di fronte, passo (specchiato = l'altro piede)"]),
           ('omino_spalle', ['omino di spalle, fermo', 'omino di spalle, passo']),
           ('omino_lato', ['omino di lato (verso destra), fermo', 'omino di lato, passo']),
           ('castello', ['castello (mappa del mondo)']),
           ('castello_conquistato', ["castello gia' conquistato"]), ('cursore', ['cursore'])]
# dopo le frecce della navigazione (113, 114)
SPRITES2 = [('freccia_orizzontale', ['115: freccia (verso destra)']),
            ('freccia_verticale', ["116: freccia (verso l'alto)"]),
            ('moneta', ['117: moneta', '118: moneta di taglio'])]
# nell'ordine di WP_* (src/weapons.asm)
WEAPONS = ['spada', 'pugnale', 'spada_lunga', 'mazza', 'ascia', 'martello',
           'arco', 'arco_lungo', 'balestra']
# nell'ordine di SP_* (src/magic.asm): icone, dopo le armi
SPELLS = ['palla_di_fuoco', 'scheggia_di_ghiaccio', 'passo_d_ombra', 'fulmine',
          'sfera_di_luce', 'lupo', 'rovi_sanguisuga']
# tile sprite 68.. (dopo i nemici)
MAGIC = [('palla_di_fuoco', ['68: palla di fuoco piccola', '69: media', '70: grande']),
         ('scheggia_orizzontale', ['71: scheggia di ghiaccio (verso destra)']),
         ('scheggia_verticale', ["72: scheggia di ghiaccio (verso l'alto)"]),
         ('sfera_di_luce', ['73: sfera di luce', '74: sfera di luce, bagliore']),
         ('scintilla', ['75: scintilla del fulmine', '76: scintilla, altro fotogramma']),
         ('rovi', ['77: rovi sanguisuga']),
         ('lupo', ['78: lupo (verso destra)', '79: lupo, passo']),
         ('tomo', ['80: tomo'])]
FIRST, LAST = ' ', 'Z'

out = ['; Generato da tools/gen_sprites.py (da gfx/*.png): non modificare a mano', '',
       '; nel banco 3: si leggono solo a LCD spento (LoadGraphics, LoadTextTiles)',
       'SECTION "Sprite tiles", ROMX, BANK[3]', 'BGTilesGfx:']
for f, names in HUD:
    for name, rows in zip(names, strip('hud/' + f, 8, 8, len(names))):
        out += dw(rows, name)
out += ['.end', '', 'SpriteGfx:']
i = 0
for f, names in SPRITES:
    for name, rows in zip(names, strip('sprites/' + f, 8, 8, len(names), sprite=True)):
        out += dw(rows, '%d: %s' % (96 + i, name))
        i += 1
out += ['.end', '', 'Sprite2Gfx:']
for f, names in SPRITES2:
    for name, rows in zip(names, strip('sprites/' + f, 8, 8, len(names), sprite=True)):
        out += dw(rows, name)
out += ['.end', '', '; armi: orizzontale e verticale, 32 byte ciascuna', 'WeaponGfx:']
for w in WEAPONS:
    for d in ('orizzontale', 'verticale'):
        out += dw(strip('armi/%s_%s' % (w, d), 8, 8, 1, sprite=True)[0], '%s %s' % (w, d))
for w in SPELLS:
    rows = strip('magia/icone/%s' % w, 8, 8, 1, sprite=True)[0]
    out += dw(rows, '%s (icona)' % w) + dw(rows)
out += ['.end', '', 'MagicGfx:']
for f, names in MAGIC:
    for name, rows in zip(names, strip('magia/' + f, 8, 8, len(names), sprite=True)):
        out += dw(rows, name)
out += ['.end', '', 'Font:']
n = ord(LAST) - ord(FIRST) + 1
for i, rows in enumerate(load('font', 8, 8, n)):
    out.append("    ; %d '%s'" % (ord(FIRST) + i, chr(ord(FIRST) + i)))
    out.append('    db ' + ', '.join('%' + r.replace('0', 'x').replace('1', 'x').replace('2', 'x')
                                     .replace('3', '1').replace('x', '0') for r in rows))
out.append('.end')
print('\n'.join(out))
