"""Genera src/sprites.inc dai PNG in gfx/: tile base dello sfondo (HUD),
sprite dell'omino e degli oggetti della mappa, e il font.

uso: python3 tools/gen_sprites.py > src/sprites.inc   (lo fa `make`)

File:
  gfx/hud/*.png      8x8, tile BG 0..9 (grigio chiaro, bianco, grigio scuro, nero)
  gfx/sprites/*.png  8x8, tile sprite 96..112 e 115..118 (trasparente, bianco,
                     scuro, nero); le animazioni hanno i fotogrammi affiancati.
                     L'omino puo' essere 8x10: le 2 righe in alto (la testa)
                     vanno in una tile a parte (81..88), che il gioco
                     disegna sopra il corpo (src/heads.asm)
  gfx/razze/<razza>/omino_*.png  l'omino di ogni razza (umano, elfo, nano,
                     orco), 8x8 o 8x10 come in gfx/sprites/: se manca la
                     cartella si usa quello di gfx/sprites/. RaceGfx: per ogni
                     razza 6 corpi (tile 104..109) e 6 teste (81..86), che il
                     gioco copia quando si entra in partita (src/heads.asm)
  gfx/armi/*.png     8x8, per ogni arma <arma>_orizzontale (verso destra) e
                     <arma>_verticale (verso l'alto): quella impugnata va nelle
                     tile sprite 99-100 (la spada c'e' gia' dall'inizio)
  gfx/magia/*.png    8x8, sprite degli incantesimi e del tomo: tile 68..80
  gfx/magia/icone/*.png  8x8, icona di ogni incantesimo (nello zaino e in mano)
  gfx/hud/cornice.png 8 tile 8x8 affiancate: la cornice delle finestre
                     (src/gfx.asm, DrawBox)
  gfx/font.png       8x8, 16 per riga, caratteri ASCII da ' ' a 'Z': il font e'
                     a 1 bit, ogni pixel nero e' acceso, gli altri sono spenti.
                     I posti di '"', '*' e '@' hanno X, Y e Z (il font
                     dell'HUD arriva a 'W'); quelli di # $ % & ' ; < = sono
                     della cornice
"""
import os
from tiles import load, strip, dw, tall, GFX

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
            ('anima', ['117: anima', '118: anima (fiamma mossa)']),
            ('cuore_boss', ['119: cuore della barra del boss, pieno', '120: vuoto'])]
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
# nell'ordine di RaceTab (src/stats.asm)
RACES = ['umano', 'elfo', 'nano', 'orco']
MAN = ['omino_fronte', 'omino_spalle', 'omino_lato']
BLANK = ['00000000'] * 8


def man(folder):
    """-> 6 (corpo, testa) dell'omino in gfx/<folder>/"""
    return sum((tall('%s/%s' % (folder, f), 2) for f in MAN), [])


FIRST, LAST = ' ', 'Z'

out = ['; Generato da tools/gen_sprites.py (da gfx/*.png): non modificare a mano', '',
       '; nel banco 3: si leggono solo a LCD spento (LoadGraphics, LoadTextTiles)',
       'SECTION "Sprite tiles", ROMX, BANK[3]', 'BGTilesGfx:']
for f, names in HUD:
    for name, rows in zip(names, strip('hud/' + f, 8, 8, len(names))):
        out += dw(rows, name)
out += ['.end', '', '; cornice delle finestre: alto-sinistra, alto, alto-destra, sinistra, destra,',
        '; basso-sinistra, basso, basso-destra (nei posti dei caratteri # $ % & \' ; < =)',
        'BoxGfx:']
for name, rows in zip(['TL', 'T', 'TR', 'L', 'R', 'BL', 'B', 'BR'], strip('hud/cornice', 8, 8, 8)):
    out += dw(rows, 'cornice ' + name)
out += ['.end', '', 'SpriteGfx:']
i = 0
# le prime 6 teste sono dell'omino (le sostituisce quella della razza)
heads = [(104 + k, head or BLANK) for k, (_, head) in enumerate(man('sprites'))]
for f, names in SPRITES:
    for name, (rows, head) in zip(names, tall('sprites/' + f, len(names))):
        out += dw(rows, '%d: %s' % (96 + i, name))
        if head and not f.startswith('omino'):
            heads.append((96 + i, head))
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
HEAD0, HEADS = 81, 8        # tile sprite 81..88 (src/heads.asm)
assert len(heads) <= HEADS, 'troppe teste'
out += ['', 'SECTION "Sprite heads", ROMX, BANK[3]', 'HeadGfx:']
for k, (body, rows) in enumerate(heads):
    out += dw(rows, '%d: testa della tile %d' % (HEAD0 + k, body))
for k in range(len(heads), HEADS):            # sempre tutte: copia di misura fissa
    out += dw(['00000000'] * 8, '%d: libera' % (HEAD0 + k))
out += ['.end', 'SECTION FRAGMENT "Heads", ROM0']
out += ['    db %d, %d' % (body, HEAD0 + k) for k, (body, _) in enumerate(heads)] or ['']
out += ['', '; per razza: 6 corpi dell\'omino (tile 104..109), poi le 6 teste (81..86)',
        'DEF RACE_BYTES EQU %d' % (12 * 16),
        'SECTION "Race sprites", ROMX, BANK[3]', 'RaceGfx:']
for r in RACES:
    folder = 'razze/' + r if os.path.isdir(os.path.join(GFX, 'razze', r)) else 'sprites'
    frames = man(folder)
    out.append('    ; %s (gfx/%s)' % (r, folder))
    for body, _ in frames:
        out += dw(body)
    for _, head in frames:
        out += dw(head or BLANK)
out.append('.end')
print('\n'.join(out))
