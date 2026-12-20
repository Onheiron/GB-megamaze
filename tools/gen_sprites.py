"""Genera src/sprites.inc dai PNG in gfx/: tile base dello sfondo (HUD),
sprite dell'omino e degli oggetti della mappa, e il font.

uso: python3 tools/gen_sprites.py > src/sprites.inc   (lo fa `make`)

Fogli:
  gfx/hud.png      8x8, tile BG 0..9 (grigio chiaro, bianco, grigio scuro, nero)
  gfx/sprites.png  8x8, tile sprite 96..112 (trasparente, bianco, scuro, nero)
  gfx/font.png     8x8, 16 per riga, caratteri ASCII da ' ' a 'Z': il font e'
                   a 1 bit, ogni pixel nero e' acceso, gli altri sono spenti
"""
from tiles import load, dw

HUD = ['0: pavimento', '1: (muro grezzo, mai mostrato)', '2: cancello aperto (grata alzata)',
       '3: acqua grezza, mai mostrata', '4: lava grezza, mai mostrata', '5: libera',
       '6: nero', '7: cuore pieno (su nero)', '8: cuore vuoto', '9: mezzo cuore']
SPRITES = ['traguardo (stella)', 'marcatore mappa', 'chiave', 'spada orizzontale',
           'spada verticale', 'diavoletto A', 'diavoletto B (schiacciato)', 'nuvoletta',
           'omino di fronte, fermo', "omino di fronte, passo (specchiato = l'altro piede)",
           'omino di spalle, fermo', 'omino di spalle, passo',
           'omino di lato (verso destra), fermo', 'omino di lato, passo',
           'castello (mappa del mondo)', "castello gia' conquistato", 'cursore']
FIRST, LAST = ' ', 'Z'

out = ['; Generato da tools/gen_sprites.py (da gfx/*.png): non modificare a mano', '',
       '; nel banco 3: si leggono solo a LCD spento (LoadGraphics, LoadTextTiles)',
       'SECTION "Sprite tiles", ROMX, BANK[3]', 'BGTilesGfx:']
for name, rows in zip(HUD, load('hud', 8, 8, len(HUD))):
    out += dw(rows, name)
out += ['.end', '', 'SpriteGfx:']
for i, (name, rows) in enumerate(zip(SPRITES, load('sprites', 8, 8, len(SPRITES), sprite=True))):
    out += dw(rows, '%d: %s' % (96 + i, name))
out += ['.end', '', 'Font:']
n = ord(LAST) - ord(FIRST) + 1
for i, rows in enumerate(load('font', 8, 8, n)):
    out.append("    ; %d '%s'" % (ord(FIRST) + i, chr(ord(FIRST) + i)))
    out.append('    db ' + ', '.join('%' + r.replace('0', 'x').replace('1', 'x').replace('2', 'x')
                                     .replace('3', '1').replace('x', '0') for r in rows))
out.append('.end')
print('\n'.join(out))
