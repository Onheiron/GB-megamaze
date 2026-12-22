"""Verifica completa del mondo (PyBoy): legge il labirinto 100x100 generato
dalla ROM (nella RAM della cartuccia), chiama le routine di generazione per
tutte le 10.000 schermate e controlla che:

- la partenza sia una stanza normale e i 9 castelli siano quadrati 5x5 dentro il mondo, lontani fra loro, con il
  centro nella fascia di distanza dalla partenza prevista;
- fuori dai castelli il labirinto sia un albero di tutte le stanze esterne
  (connesso anche con tutti i castelli chiusi), ogni castello sia connesso al
  suo interno e abbia due cancelli, e il bordo del mondo sia chiuso;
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
while M[0xFF44] != 0 or not M[0xFF40] & 0x80:   # scelta della razza
    pb.tick(1, False)
pb.tick(20, False)
pb.button('a')
for _ in range(2):            # schermata "BUILDING WORLD", poi la prima stanza
    pb.tick(5, False)
    while M[0xFF40] & 0x80:
        pb.tick(1, False)
    while not M[0xFF40] & 0x80:
        pb.tick(1, False)
pb.tick(5, False)
R = pb.register_file
TRAP = sym['DebugTrap']
SCRATCH_SP = 0xDFFE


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
ICE = 7                   # classe del ghiaccio; terreni: classi 5..13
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


CASTLES = [(M[sym['wCastleG'] + 2 * i], M[sym['wCastleG'] + 2 * i + 1]) for i in range(10)]


def castle_at(gx, gy):
    for i, (cx, cy) in enumerate(CASTLES):
        if i == 0:
            continue            # il primo e' solo la partenza
        if abs(gx - cx) <= 2 and abs(gy - cy) <= 2:
            return i
    return None


def ref_level(gx, gy):
    anch = [(abs(gx - cx) + abs(gy - cy) - 3, 1 + 11 * i) for i, (cx, cy) in enumerate(CASTLES)]
    e = [(max(1, d) * (128 + 12 * j), lv) for j, (d, lv) in enumerate(anch)]
    lim = min(min(t[0] for t in e) * 4, 0xFFFF)
    sw = swl = 0
    for ei, li in e:
        if ei < lim:
            w = ((lim - ei) << 8) // ei
            sw += w
            swl += w * li
    S = (swl + sw // 2) // sw
    return min(10, 1 + (S + 4) // 11 + spot_bonus(gx, gy))


SEED = M[sym['wWorldSeed']] | M[sym['wWorldSeed'] + 1] << 8


def xorshift(v):
    l, h = v & 255, v >> 8
    cy = h & 1
    a = (cy << 7) | (l >> 1)
    h = a ^ h
    cy = l & 1
    a = (cy << 7) | (h >> 1)
    l = a ^ l
    h = l ^ h
    return h << 8 | l


class Rng:
    def __init__(self, tag, x, y):
        l, h = SEED & 255, SEED >> 8
        h = (h + tag) & 255; v = xorshift(h << 8 | l)
        v = (v & 0xFF00) | ((v + x) & 255); v = xorshift(v)
        v = (((v >> 8) + y) & 255) << 8 | (v & 255); v = xorshift(xorshift(v))
        v = (v & 0xFF00) | ((v + tag) & 255); v = xorshift(xorshift(v))
        if v == 0:
            v = 1
        self.v = v

    def rand(self):
        self.v = xorshift(self.v)
        return (self.v & 255) ^ (self.v >> 8)

    def mod(self, n):
        return self.rand() % n


def spot_bonus(gx, gy):
    best = 0
    for cy in range(gy // 7 - 1, gy // 7 + 2):
        for cx in range(gx // 7 - 1, gx // 7 + 2):
            if not (0 <= cx <= 14 and 0 <= cy <= 14):
                continue
            r = Rng(0xB7, cx, cy)
            a = r.rand()
            if not a & 1:
                continue
            k = 2 + ((a >> 1) & 1)
            sx = 7 * cx + r.mod(7)
            sy = 7 * cy + r.mod(7)
            if abs(CASTLES[0][0] - sx) < 6 and abs(CASTLES[0][1] - sy) < 6:
                continue
            best = max(best, k - max(abs(gx - sx), abs(gy - sy)))
    return best


levels = {}
biome_img = {}
seed_abs = {}
errors = []


G = {}          # (gx, gy) -> lati aperti (dai piani di bit della SRAM)
castle = {}     # (gx, gy) -> indice del castello
border = {}     # (gx, gy, lato) -> classi delle tile del bordo (senza angoli)
feat_abs = {}   # tile globale -> macchia
from collections import Counter
feat_count = Counter()

ORD = [M[sym['wTerrOrd'] + i] for i in range(9)]
print('terreni dei castelli 1..9:', ORD)
if sorted(ORD) != list(range(9)):
    errors.append(('ordine dei terreni', ORD))
M[sym['hKeys']] = 9          # tutti gli oggetti: si vedono i terreni come sono
call('UpdateTerrTools')
ice_checked = 0


def ice_gate_ok(cls, gap, ICE=7):
    """Senza ramponi, in una stanza esterna davanti a un castello di ghiaccio:
    partendo da qualunque tile di pavimento non si passa mai sul varco, e da
    ogni punto in cui ci si ferma sul ghiaccio si torna sul pavimento."""
    def walk(p):
        x, y = p
        return 0 <= x < 19 and 0 <= y < 17 and cls(x, y) in (0, 1, ICE)
    floor = [(x, y) for y in range(17) for x in range(19) if cls(x, y) in (0, 1)]
    nxt, seen, q, bad = {}, set(floor), list(floor), []
    while q:
        p = q.pop()
        nxt[p] = []
        for d in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            cur = (p[0] + d[0], p[1] + d[1])
            if not walk(cur):
                continue
            while True:
                if cur == gap:
                    bad.append(p)
                if cls(*cur) != ICE:
                    break
                n = (cur[0] + d[0], cur[1] + d[1])
                if not (0 <= n[0] < 19 and 0 <= n[1] < 17):
                    cur = None                  # esce dalla stanza
                    break
                if not walk(n):
                    break
                cur = n
            if cur is None:
                continue
            nxt[p].append(cur)
            if cur not in seen:
                seen.add(cur); q.append(cur)
    stuck = []
    for p in seen:
        if cls(*p) != ICE:
            continue
        vis, st = {p}, [p]
        while st and all(cls(*v) == ICE for v in vis):
            for n in nxt[st.pop()]:
                if n not in vis:
                    vis.add(n); st.append(n)
        if all(cls(*v) == ICE for v in vis):
            stuck.append(p)
    return bad, stuck, nxt


M[0x0000] = 0x0A
RAM = [M[0xA000 + i] for i in range(0x2000)]
M[0x0000] = 0


def pbit(base, x, y):
    i = y * 100 + x
    return (RAM[base + i // 8] >> (i % 8)) & 1


for gy in range(100):
    for gx in range(100):
        b = 0
        if pbit(0xC00, gx, gy): b |= E
        if pbit(0x1100, gx, gy): b |= S
        if gx > 0 and pbit(0xC00, gx - 1, gy): b |= W
        if gy > 0 and pbit(0x1100, gx, gy - 1): b |= N
        G[(gx, gy)] = b
        c = castle_at(gx, gy)
        if c is not None:
            castle[(gx, gy)] = c

# posizioni dei castelli
for k, (cx, cy) in enumerate(CASTLES):
    if not (3 <= cx <= 96 and 3 <= cy <= 96):
        errors.append(('castello fuori', k, cx, cy))
    for j in range(k):
        if abs(cx - CASTLES[j][0]) + abs(cy - CASTLES[j][1]) < 16:
            errors.append(('castelli vicini', j, k))
print('castelli:', CASTLES)
print('distanza minima fra castelli:', min(abs(a[0] - b[0]) + abs(a[1] - b[1])
                                         for i, a in enumerate(CASTLES) for b in CASTLES[:i]))
if (M[sym['hGX']], M[sym['hGY']]) != CASTLES[0]:
    errors.append(('partenza fuori dal primo castello', M[sym['hGX']], M[sym['hGY']]))
print('distanze fra castelli consecutivi:',
      [abs(CASTLES[k][0] - CASTLES[k - 1][0]) + abs(CASTLES[k][1] - CASTLES[k - 1][1]) for k in range(1, 10)])
# stanze degli oggetti: l'oggetto k a k + 2 stanze (per lato) dal castello k-1 (o dalla partenza)
ITEMR = [(M[sym['wItemRm'] + 2 * i], M[sym['wItemRm'] + 2 * i + 1]) for i in range(9)]
print('stanze degli oggetti:', ITEMR)
for k, (x, y) in enumerate(ITEMR, 1):
    cx, cy = CASTLES[k - 1]
    dx, dy = abs(x - cx), abs(y - cy)
    if max(dx, dy) != k + 2 or castle_at(x, y) is not None:
        errors.append(('stanza dell\'oggetto', k, x, y))
print('distanze oggetto - castello precedente (per lato):',
      [max(abs(x - CASTLES[k][0]), abs(y - CASTLES[k][1])) for k, (x, y) in enumerate(ITEMR)])
# interni e cancelli
for k, (cx, cy) in enumerate(CASTLES):
    if k == 0:
        continue
    cells = {p for p, c in castle.items() if c == k}
    if len(cells) != 25:
        errors.append(('castello non 5x5', k, len(cells)))
    st = (cx, cy); seen = {st}; q = [st]
    while q:
        x, y = q.pop()
        for b, dx, dy in ((E, 1, 0), (W, -1, 0), (S, 0, 1), (N, 0, -1)):
            p = (x + dx, y + dy)
            if G[(x, y)] & b and p in cells and p not in seen:
                seen.add(p); q.append(p)
    if seen != cells:
        errors.append(('castello non connesso', k))
    gates = [(p, d) for p in cells for b, d in ((E, (1, 0)), (W, (-1, 0)), (S, (0, 1)), (N, (0, -1)))
             if G[p] & b and (p[0] + d[0], p[1] + d[1]) not in cells]
    if len(gates) != 2 or len({d for _, d in gates}) != 2:
        errors.append(('cancelli', k, gates))

for gy in range(100):
    for gx in range(100):
        if True:
            if True:
                M[sym['hGX']] = gx
                M[sym['hGY']] = gy
                call('GenScreen')
                call('RenderScreen')
                buf = lambda x, y: M[sym['wBGBuf'] + y * 32 + x]
                ox0, oy0 = gx * 19, gy * 17
                bits = G[(gx, gy)]
                if M[sym['hPBits']] != bits:
                    errors.append(('hPBits', gx, gy))
                incastle = castle_at(gx, gy)
                if M[sym['hCurCastle']] != (255 if incastle is None else incastle):
                    errors.append(('hCurCastle', gx, gy))
                lines = {'N': [(x, 0) for x in range(19)], 'S': [(x, 16) for x in range(19)],
                         'W': [(0, y) for y in range(17)], 'E': [(18, y) for y in range(17)]}
                nb = {'N': (gx, gy - 1), 'S': (gx, gy + 1), 'W': (gx - 1, gy), 'E': (gx + 1, gy)}
                cls = lambda x, y: CLASS[buf(x, y)]
                walk = lambda c: c in (0, 1) or 7 <= c <= 13
                floor = lambda c: c in (0, 1)
                slide_nxt = None
                for d, b in zip('NESW', (N, E, S, W)):
                    line = lines[d][1:-1]           # gli angoli sono sempre muro
                    if any(walk(cls(*p)) for p in (lines[d][0], lines[d][-1])):
                        errors.append(('angolo', gx, gy, d))
                    border[(gx, gy, d)] = tuple('w' if walk(cls(*p)) else 'a' if cls(*p) == 5 else
                                                'l' if cls(*p) == 6 else 'x' for p in line)
                    nx, ny = nb[d]
                    castle_side = castle_at(nx, ny) != incastle
                    gaps = [p for p in line if (walk(cls(*p)) or (castle_side and cls(*p) in (5, 6)))]
                    if bits & b and not gaps:
                        errors.append(('varco mancante', gx, gy, d))
                    if castle_side or incastle is not None:
                        # verso o dentro un castello: esattamente i varchi di Eller
                        if len(gaps) != (1 if bits & b else 0):
                            errors.append(('varchi castello', gx, gy, d, gaps))
                        if any(cls(*p) >= 5 for p in line if p not in gaps):
                            errors.append(('acqua sul bordo del castello', gx, gy, d))
                    if gaps and castle_side:
                        k = incastle if incastle is not None else castle_at(nx, ny)
                        want = 5 + ORD[k - 1] if k else 0
                        if cls(*gaps[0]) != want and not (want == 0 and cls(*gaps[0]) == 1):
                            errors.append(('terreno sul varco', gx, gy, d, cls(*gaps[0]), want))
                        if k and incastle is None and ORD[k - 1] == 2:
                            bad, stuck, slide_nxt = ice_gate_ok(cls, gaps[0])
                            ice_checked += 1
                            if bad:
                                errors.append(('si entra sul ghiaccio', gx, gy, d, bad[:4]))
                            if stuck:
                                errors.append(('trappola di ghiaccio', gx, gy, d, stuck[:4]))
                # elementi: le macchie (wFeat, con il bordo) coincidono fra stanze
                for fy in range(19):
                    for fx in range(21):
                        v = M[sym['wFeat'] + fy * 32 + fx]
                        if incastle is not None:
                            continue
                        key = (ox0 + fx - 1, oy0 + fy - 1)
                        if feat_abs.setdefault(key, v) != v:
                            errors.append(('macchia diversa', gx, gy, fx, fy))
                for t in (buf(x, y) for y in range(17) for x in range(19)):
                    if 16 <= t < 48: feat_count['acqua'] += 1
                    elif t in (14, 15): feat_count['ponti'] += 1
                    elif 48 <= t < 56: feat_count['alberi giganti'] += 1
                # livello
                lv = M[sym['hLevel']]
                levels[(gx, gy)] = lv
                want = 1 + incastle if incastle is not None else ref_level(gx, gy)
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
                        if t >= T_BWALL:
                            # muro sopra un muro: la colonna prende il bioma del
                            # muro piu' in basso (la cima davanti e' la sua)
                            by = ty
                            while by + 1 < 17 and buf(tx, by + 1) >= T_BWALL:
                                by += 1
                            if by == ty:
                                ok = T_BWALL + b == t or T_BWALL_OV + b == t
                            else:
                                ok = t == T_BWALL_OV + M[sym['wBiome'] + by * 32 + tx]
                            if not ok:
                                errors.append(('tile muro', gx, gy, tx, ty, t, b))
                        if CLASS[t] == 0 and t not in (14, 15) and not (T_BFLOOR + b == t or T_BFLOOR_OV <= t < T_BWALL):
                            errors.append(('tile pavimento', gx, gy, tx, ty, t, b))
                fl = {(x, y) for x in range(19) for y in range(17) if walk(cls(x, y))}
                fw = fl | {(x, y) for x in range(19) for y in range(17) if cls(x, y) in (5, 6)}
                st = next(iter(fl)); seen = {st}; q = [st]
                while q:
                    x, y = q.pop()
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        p = (x + dx, y + dy)
                        if p in fw and p not in seen:
                            seen.add(p); q.append(p)
                if not fl <= seen:
                    errors.append(('schermata non connessa', gx, gy))
                if incastle is None:
                    # fuori, senza oggetti: il pavimento resta tutto connesso
                    fl = {(x, y) for x in range(19) for y in range(17) if floor(cls(x, y))}
                    st = next(iter(fl)); seen = {st}; q = [st]
                    while q:
                        x, y = q.pop()
                        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                            p = (x + dx, y + dy)
                            if p in fl and p not in seen:
                                seen.add(p); q.append(p)
                    if slide_nxt is not None:
                        # col ghiaccio: le mosse vere, scivolate comprese
                        seen = {st}; q = [st]
                        while q:
                            for p in slide_nxt.get(q.pop(), ()):
                                if p not in seen:
                                    seen.add(p); q.append(p)
                        seen &= fl
                    if seen != fl:
                        errors.append(('il terreno chiude una strada fuori', gx, gy))
    if gy % 10 == 9:
        print('righe', gy + 1, 'errori finora', len(errors), flush=True)

# mappe del mondo
try:
    from PIL import Image
    os.makedirs(os.path.join(ROOT, 'build'), exist_ok=True)
    im = Image.new('RGB', (100, 100))
    for (x, y), lv in levels.items():
        t = (lv - 1) / 9
        im.putpixel((x, y), (int(40 + 215 * t), int(200 - 170 * t), int(255 - 215 * t)))
    for cx, cy in CASTLES:
        im.putpixel((cx, cy), (255, 255, 255))
    im = im.resize((600, 600), Image.NEAREST)
    from PIL import ImageDraw
    dr = ImageDraw.Draw(im)   # castelli numerati
    for k, (cx, cy) in enumerate(CASTLES):
        if k:
            dr.rectangle(((cx - 2) * 6, (cy - 2) * 6, (cx + 3) * 6 - 1, (cy + 3) * 6 - 1), outline=(255, 255, 255))
        dr.text(((cx + 3) * 6 + 2, (cy - 2) * 6), str(k) if k else 'S', fill=(255, 255, 255))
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

# il mondo fuori dai castelli e' un albero connesso
outside = {p for p in G if p not in castle}
nedges = sum(bool(b & E and (x + 1, y) in outside) + bool(b & S and (x, y + 1) in outside)
             for (x, y), b in G.items() if (x, y) in outside)
if nedges != len(outside) - 1:
    errors.append(('esterno non e\' un albero', nedges, len(outside)))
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
print('varchi di ghiaccio simulati', ice_checked)
print('errori', len(errors), errors[:10])
sys.exit(1 if errors or bad else 0)
