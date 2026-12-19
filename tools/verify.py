"""Verifica completa del mondo (PyBoy): chiama le routine di generazione della
ROM per tutte le 100 regioni e le 10.000 schermate e controlla che:

- ogni regione abbia un castello a rombo di raggio 2 lontano dal bordo;
- dentro la regione, la parte fuori dai castelli sia connessa senza passare
  per i castelli, e ogni castello sia connesso al suo interno e abbia cancelli;
- tutto il mondo esterno ai castelli sia un'unica componente (niente zone
  isolate dai castelli chiusi);
- ogni schermata abbia un varco esattamente sui lati aperti della sua cella,
  un cancello solo sul confine dei castelli, e sia tutta percorribile;
- i varchi di due schermate vicine coincidano;
- il bioma di ogni tile coincida con un modello di riferimento in Python e i
  semi dei biomi siano gli stessi per tutte le stanze che li condividono;
- il livello di ogni stanza coincida con il modello di riferimento.
Salva anche le mappe del mondo intero (livelli e biomi) in build/.

uso: python3 tools/verify.py [seed]   (dopo `make`)
"""
import io
import os, sys
from pyboy import PyBoy

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
sym = {}
for line in open(os.path.join(ROOT, 'megamaze.sym')):
    if line.startswith(';') or not line.strip():
        continue
    a, n = line.split()
    sym[n] = int(a.split(':')[1], 16)

pb = PyBoy(os.path.join(ROOT, 'megamaze.gb'), window='null', sound_emulated=False, ram_file=io.BytesIO(bytes(8192)))
M = pb.memory
seed = int(sys.argv[1]) if len(sys.argv) > 1 else 1
pb.tick(200 + seed, False)
pb.button('start')
pb.tick(5, False)
while not M[0xFF40] & 0x80:   # NewGame finito: LCD di nuovo acceso
    pb.tick(1, False)
pb.tick(5, False)
R = pb.register_file
TRAP = sym['DebugTrap']
SCRATCH_SP = 0xDE00


def call(name):
    M[SCRATCH_SP] = TRAP & 0xFF
    M[SCRATCH_SP + 1] = TRAP >> 8
    R.SP = SCRATCH_SP
    R.PC = sym[name]
    for _ in range(400):
        pb.tick(1, False)
        if TRAP <= R.PC <= TRAP + 1:
            return
    raise RuntimeError('timeout in ' + name)


def rd(n, k=0):
    return M[sym[n] + k]


N, E, S, W = 1, 2, 4, 8
CLASS = [M[sym['TileClassTable'] + i] for i in range(256)]
PERM = [M[sym['PermTable'] + i] for i in range(256)]
TREE = {i for i in range(256) if CLASS[i] == 2}          # muri
GATES = {i for i in range(256) if CLASS[i] in (1, 3)}    # cancelli
T_BFLOOR, T_BFLOOR_OV, T_BWALL, T_BWALL_OV = 216, 226, 236, 246
BAND = [8, 7, 5, 4, 3, 1]


def octd(a, b):
    return min(255, max(a, b) + min(a, b) // 2)


def ref_biome(seeds, ox, oy, tx, ty):
    """Modello di riferimento di NearestBiome (stessa logica, in Python)."""
    d1 = b1 = d2 = b2 = 255
    X, Y = tx + 100, ty + 100
    for rx, ry, b in seeds:
        if b == 255:
            continue
        d = octd(abs(X - rx), abs(Y - ry))
        if d < d1:
            if b != b1:
                d2, b2 = d1, b1
            d1, b1 = d, b
        elif b != b1 and d < d2:
            d2, b2 = d, b
    diff = d2 - d1
    if diff < 6:
        h = PERM[(PERM[(ox + tx) & 255] + oy + ty) & 255] & 15
        if h < BAND[diff]:
            return b2
    return b1


CASTLES = None


def ref_level(gx, gy):
    e = [(max(1, abs(gx - cx) + abs(gy - cy) - 2) * (128 + i + i // 4), i + 1)
         for i, (cx, cy) in enumerate(CASTLES)]
    lim = min(min(t[0] for t in e) * 4, 0xFFFF)
    sw = swl = 0
    for ei, li in e:
        if ei < lim:
            w = ((lim - ei) << 8) // ei
            sw += w
            swl += w * li
    return (swl + sw // 2) // sw


levels = {}
biome_img = {}
seed_abs = {}
errors = []


def castle_idx(rx, ry):
    return M[sym['wCastleRank'] + ry * 16 + rx]


G = {}          # (gx, gy) -> bit della cella di livello 1
castle = {}     # (gx, gy) -> indice regione se stanza di castello
edges = {}
border = {}     # (gx, gy, lato) -> classi delle tile del bordo (senza angoli)
feat_abs = {}   # tile globale -> macchia
from collections import Counter
feat_count = Counter()

M[sym['wKeys']] = 0
ORDER = [M[sym['wCastleOrd'] + i] for i in range(100)]
if ORDER[0] != 0 or sorted(ORDER) != sorted(ry * 16 + rx for ry in range(10) for rx in range(10)):
    errors.append(('ordine castelli', ORDER))
for i in range(99):
    a, b = ORDER[i], ORDER[i + 1]
    if abs((a >> 4) - (b >> 4)) + abs((a & 15) - (b & 15)) != 1:
        errors.append(('castelli non adiacenti', i, a, b))
    if castle_idx(a & 15, a >> 4) != i:
        errors.append(('rank', i))
CASTLES = [(M[sym['wCastleG'] + 2 * i], M[sym['wCastleG'] + 2 * i + 1]) for i in range(100)]
for ry in range(10):
    for rx in range(10):
        M[sym['wRegX']] = rx
        M[sym['wRegY']] = ry
        call('GenRegion')
        l1 = [rd('wL1', i) for i in range(100)]
        mask = [rd('wCMask', i) for i in range(100)]
        cx, cy = rd('wCastleCX'), rd('wCastleCY')
        if not (3 <= cx <= 6 and 3 <= cy <= 6):
            errors.append(('centro', rx, ry, cx, cy))
        exp = [1 if abs(x - cx) + abs(y - cy) <= 2 else 0 for y in range(10) for x in range(10)]
        if mask != exp:
            errors.append(('maschera', rx, ry))
        # componenti dentro / fuori senza attraversare il confine
        for part in (0, 1):
            cells = {i for i in range(100) if mask[i] == part}
            st = next(iter(cells)); seen = {st}; q = [st]
            while q:
                i = q.pop(); x, y = i % 10, i // 10
                for b, dx, dy in ((E, 1, 0), (W, -1, 0), (S, 0, 1), (N, 0, -1)):
                    if l1[i] & b and 0 <= x + dx < 10 and 0 <= y + dy < 10:
                        j = i + dx + dy * 10
                        if j in cells and j not in seen:
                            seen.add(j); q.append(j)
            if seen != cells:
                errors.append(('regione non connessa', rx, ry, 'castello' if part else 'fuori'))
        ngates = sum(1 for i in range(100) for b, d in ((E, 1), (S, 10))
                     if l1[i] & b and i + d < 100 and (b != E or i % 10 < 9) and mask[i] != mask[i + d])
        if ngates == 0:
            errors.append(('nessun cancello', rx, ry))
        for i in range(100):
            G[(rx * 10 + i % 10, ry * 10 + i // 10)] = l1[i]
            if mask[i]:
                castle[(rx * 10 + i % 10, ry * 10 + i // 10)] = (rx, ry)
        # schermate
        for sy in range(10):
            for sx in range(10):
                M[sym['wScrX']] = sx
                M[sym['wScrY']] = sy
                call('GenScreen')
                call('RenderScreen')
                gx, gy = rx * 10 + sx, ry * 10 + sy
                buf = lambda x, y: M[sym['wBGBuf'] + y * 32 + x]
                ox0, oy0 = gx * 19, gy * 17
                bits = l1[sy * 10 + sx]
                lines = {'N': [(x, 0) for x in range(19)], 'S': [(x, 16) for x in range(19)],
                         'W': [(0, y) for y in range(17)], 'E': [(18, y) for y in range(17)]}
                nb = {'N': (sx, sy - 1), 'S': (sx, sy + 1), 'W': (sx - 1, sy), 'E': (sx + 1, sy)}
                cls = lambda x, y: CLASS[buf(x, y)]
                walk = lambda c: c in (0, 1, 3)
                for d, b in zip('NESW', (N, E, S, W)):
                    line = lines[d][1:-1]           # gli angoli sono sempre muro
                    if any(walk(cls(*p)) for p in (lines[d][0], lines[d][-1])):
                        errors.append(('angolo', gx, gy, d))
                    border[(gx, gy, d)] = tuple('w' if walk(cls(*p)) else 'a' if cls(*p) == 5 else
                                                'l' if cls(*p) == 6 else 'x' for p in line)
                    gaps = [p for p in line if walk(cls(*p))]
                    nx, ny = nb[d]
                    inside = 0 <= nx < 10 and 0 <= ny < 10
                    castle_side = inside and mask[ny * 10 + nx] != mask[sy * 10 + sx]
                    if bits & b and not gaps:
                        errors.append(('varco mancante', gx, gy, d))
                    if castle_side or mask[sy * 10 + sx]:
                        # verso o dentro un castello: esattamente i varchi di Eller
                        if len(gaps) != (1 if bits & b else 0):
                            errors.append(('varchi castello', gx, gy, d, gaps))
                        if any(cls(*p) >= 5 for p in line):
                            errors.append(('acqua sul bordo del castello', gx, gy, d))
                    if gaps and (any(buf(*p) in GATES for p in gaps)) != castle_side:
                        errors.append(('cancello', gx, gy, d))
                # elementi: le macchie (wFeat, con il bordo) coincidono fra stanze
                for fy in range(19):
                    for fx in range(21):
                        v = M[sym['wFeat'] + fy * 32 + fx]
                        if mask[sy * 10 + sx] or (gx, gy) == (0, 0):
                            continue
                        key = (ox0 + fx - 1, oy0 + fy - 1)
                        if feat_abs.setdefault(key, v) != v:
                            errors.append(('macchia diversa', gx, gy, fx, fy))
                for t in (buf(x, y) for y in range(17) for x in range(19)):
                    if 16 <= t < 48: feat_count['acqua'] += 1
                    elif t in (14, 15): feat_count['ponti'] += 1
                    elif 48 <= t < 56: feat_count['alberi giganti'] += 1
                # livello
                lv = M[sym['wLevel']]
                levels[(gx, gy)] = lv
                want = (castle_idx(rx, ry) + 1) if mask[sy * 10 + sx] else ref_level(gx, gy)
                if lv != want:
                    errors.append(('livello', gx, gy, lv, want))
                # biomi: semi condivisi e campo per tile
                ox, oy = gx * 19, gy * 17
                seeds = [tuple(M[sym['wBSeeds'] + 3 * k + j] for j in range(3)) for k in range(9)]
                for k, (srx, sry, b) in enumerate(seeds):
                    if b == 255:
                        continue
                    cell = (gx // 3 + k % 3 - 1, gy // 3 + k // 3 - 1)
                    absp = (ox + srx - 100, oy + sry - 100, b)
                    if seed_abs.setdefault(cell, absp) != absp:
                        errors.append(('seme diverso', cell, gx, gy))
                for ty in range(17):
                    for tx in range(19):
                        b = M[sym['wBiome'] + ty * 32 + tx]
                        if b != ref_biome(seeds, ox & 255, oy & 255, tx, ty):
                            errors.append(('bioma', gx, gy, tx, ty)); break
                        biome_img[(ox + tx, oy + ty)] = b
                        t = buf(tx, ty)
                        if t >= T_BWALL and not (T_BWALL + b == t or T_BWALL_OV + b == t):
                            errors.append(('tile muro', gx, gy, tx, ty, t, b))
                        if CLASS[t] == 0 and t not in (14, 15) and not (T_BFLOOR + b == t or T_BFLOOR_OV <= t < T_BWALL):
                            errors.append(('tile pavimento', gx, gy, tx, ty, t, b))
                fl = {(x, y) for x in range(19) for y in range(17) if walk(cls(x, y))}
                st = next(iter(fl)); seen = {st}; q = [st]
                while q:
                    x, y = q.pop()
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        p = (x + dx, y + dy)
                        if p in fl and p not in seen:
                            seen.add(p); q.append(p)
                if seen != fl:
                    errors.append(('schermata non connessa', gx, gy))
    print('riga di regioni', ry, 'errori finora', len(errors), flush=True)

# mappe del mondo
try:
    from PIL import Image
    os.makedirs(os.path.join(ROOT, 'build'), exist_ok=True)
    im = Image.new('RGB', (100, 100))
    for (x, y), lv in levels.items():
        t = (lv - 1) / 99
        im.putpixel((x, y), (int(40 + 215 * t), int(200 - 170 * t), int(255 - 215 * t)))
    for (x, y), r in castle.items():
        if (x - CASTLES[castle_idx(*r)][0]) == 0 and (y - CASTLES[castle_idx(*r)][1]) == 0:
            im.putpixel((x, y), (255, 255, 255))
    im = im.resize((600, 600), Image.NEAREST)
    from PIL import ImageDraw
    dr = ImageDraw.Draw(im)   # percorso dei castelli, dal primo all'ultimo
    pts = [(cx * 6 + 3, cy * 6 + 3) for cx, cy in CASTLES]
    dr.line(pts, fill=(255, 255, 255), width=1)
    dr.ellipse((pts[0][0] - 5, pts[0][1] - 5, pts[0][0] + 5, pts[0][1] + 5), outline=(255, 255, 255))
    im.save(os.path.join(ROOT, 'build', 'levels.png'))
    pal = [(46, 125, 50), (27, 94, 32), (230, 200, 120), (85, 110, 70), (235, 240, 250),
           (130, 120, 110), (200, 90, 140), (60, 30, 30), (120, 200, 230), (170, 160, 140)]
    im = Image.new('RGB', (1900, 1700))
    px = im.load()
    for (x, y), b in biome_img.items():
        px[x, y] = pal[b]
    im.resize((950, 850), Image.NEAREST).save(os.path.join(ROOT, 'build', 'biomes.png'))
except ImportError:
    pass

d = [abs(levels[(x, y)] - levels[(x + 1, y)]) for x in range(99) for y in range(100)] + \
    [abs(levels[(x, y)] - levels[(x, y + 1)]) for x in range(100) for y in range(99)]
print('salto di livello fra stanze vicine: medio %.2f, massimo %d' % (sum(d) / len(d), max(d)))
print('biomi per stanza: ', sum(1 for gx in range(100) for gy in range(100)
      if len({biome_img[(gx * 19 + x, gy * 17 + y)] for x in range(19) for y in range(17)}) > 1),
      'stanze con piu\' biomi su 10000')

# coerenza dei bit fra celle vicine (anche fra regioni)
for (x, y), b in G.items():
    if x < 99 and bool(b & E) != bool(G[(x + 1, y)] & W):
        errors.append(('bit E/W', x, y))
    if y < 99 and bool(b & S) != bool(G[(x, y + 1)] & N):
        errors.append(('bit S/N', x, y))
    if (x == 0 and b & W) or (x == 99 and b & E) or (y == 0 and b & N) or (y == 99 and b & S):
        errors.append(('bordo del mondo aperto', x, y))

# il mondo fuori dai castelli e' un'unica componente
outside = {p for p in G if p not in castle}
st = (0, 0); seen = {st}; q = [st]
while q:
    x, y = q.pop()
    for b, dx, dy in ((E, 1, 0), (W, -1, 0), (S, 0, 1), (N, 0, -1)):
        p = (x + dx, y + dy)
        if G[(x, y)] & b and p in outside and p not in seen:
            seen.add(p); q.append(p)
if seen != outside:
    errors.append(('mondo esterno non connesso', len(outside) - len(seen), 'stanze isolate'))

# i bordi delle stanze vicine coincidono tile per tile (pavimento/acqua/lava/muro)
bad = []
for (x, y, d), v in border.items():
    if d == 'E' and (x + 1, y, 'W') in border and border[(x + 1, y, 'W')] != v:
        bad.append((x, y, d))
    if d == 'S' and (x, y + 1, 'N') in border and border[(x, y + 1, 'N')] != v:
        bad.append((x, y, d))
print('bordi confrontati', sum(1 for k in border if k[2] in 'ES'), 'non coincidenti', len(bad), bad[:5])
print('elementi (tile):', dict(feat_count))
print('stanze di castello', len(castle), 'stanze esterne connesse', len(seen), '/', len(outside))
print('errori', len(errors), errors[:10])
sys.exit(1 if errors or bad else 0)
