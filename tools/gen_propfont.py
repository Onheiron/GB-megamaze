"""Font proporzionale (prova, `make prop`): da gfx/font.png, gli stessi
caratteri da spazio a Z, ognuno spostato tutto a sinistra e con la sua
larghezza in pixel (PropW). Lo spazio e' largo 2 (piu' 1 di distacco).
I posti di " * @ ( e della cornice non servono qui."""
from tiles import load

FIRST, LAST = ' ', 'Z'
n = ord(LAST) - ord(FIRST) + 1
widths, glyphs = [], []
for i, rows in enumerate(load('font', 8, 8, n)):
    ink = [[c == '3' for c in r] for r in rows]
    cols = [x for x in range(8) if any(r[x] for r in ink)]
    if not cols or chr(ord(FIRST) + i) in '#$%&\';<=':
        widths.append(2)
        glyphs.append([0] * 8)
        continue
    x0, x1 = min(cols), max(cols)
    widths.append(x1 - x0 + 1)
    glyphs.append([int(''.join('1' if r[x] else '0' for x in range(8)), 2) << x0 & 0xFF for r in ink])
out = ['; Generato da tools/gen_propfont.py (da gfx/font.png): non modificare a mano',
       'DEF PROP_N EQU %d' % n, 'PropW:']
for i in range(0, n, 16):
    out.append('    db ' + ', '.join(str(w) for w in widths[i:i + 16]))
out.append('PropGfx:')
for i, g in enumerate(glyphs):
    out.append("    db " + ', '.join('$%02X' % b for b in g) + "   ; '%s'" % chr(ord(FIRST) + i))
print('\n'.join(out))
