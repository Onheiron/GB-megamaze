"""Verifica completa del mondo (PyBoy): chiama le routine di generazione della
ROM per tutte le 100 regioni e le 10.000 schermate e controlla che:

- ogni regione abbia un castello a rombo di raggio 2 lontano dal bordo;
- dentro la regione, la parte fuori dai castelli sia connessa senza passare
  per i castelli, e ogni castello sia connesso al suo interno e abbia cancelli;
- tutto il mondo esterno ai castelli sia un'unica componente (niente zone
  isolate dai castelli chiusi);
- ogni schermata abbia un varco esattamente sui lati aperti della sua cella,
  un cancello solo sul confine dei castelli, e sia tutta percorribile;
- i varchi di due schermate vicine coincidano.

uso: python3 tools/verify.py [seed]   (dopo `make`)
"""
import os, sys
from pyboy import PyBoy

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
sym = {}
for line in open(os.path.join(ROOT, 'megamaze.sym')):
    if line.startswith(';') or not line.strip():
        continue
    a, n = line.split()
    sym[n] = int(a.split(':')[1], 16)

pb = PyBoy(os.path.join(ROOT, 'megamaze.gb'), window='null', sound_emulated=False)
M = pb.memory
seed = int(sys.argv[1]) if len(sys.argv) > 1 else 1
pb.tick(200 + seed, False)
pb.button('start')
pb.tick(30, False)
R = pb.register_file
TRAP = sym['DebugTrap']
SCRATCH_SP = 0xDE00


def call(name):
    M[SCRATCH_SP] = TRAP & 0xFF
    M[SCRATCH_SP + 1] = TRAP >> 8
    R.SP = SCRATCH_SP
    R.PC = sym[name]
    for _ in range(100):
        pb.tick(1, False)
        if TRAP <= R.PC <= TRAP + 1:
            return
    raise RuntimeError('timeout in ' + name)


def rd(n, k=0):
    return M[sym[n] + k]


N, E, S, W = 1, 2, 4, 8
TREE = (3, 4)
GATES = (2, 5)
errors = []
G = {}          # (gx, gy) -> bit della cella di livello 1
castle = {}     # (gx, gy) -> indice regione se stanza di castello
edges = {}

M[sym['wKeys']] = 0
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
                bits = l1[sy * 10 + sx]
                lines = {'N': [(x, 0) for x in range(19)], 'S': [(x, 16) for x in range(19)],
                         'W': [(0, y) for y in range(17)], 'E': [(18, y) for y in range(17)]}
                nb = {'N': (sx, sy - 1), 'S': (sx, sy + 1), 'W': (sx - 1, sy), 'E': (sx + 1, sy)}
                for d, b in zip('NESW', (N, E, S, W)):
                    gaps = [p for p in lines[d] if buf(*p) not in TREE]
                    if len(gaps) != (1 if bits & b else 0):
                        errors.append(('varchi', gx, gy, d, gaps, bits))
                        continue
                    if not gaps:
                        continue
                    nx, ny = nb[d]
                    inside = 0 <= nx < 10 and 0 <= ny < 10
                    want_gate = inside and mask[ny * 10 + nx] != mask[sy * 10 + sx]
                    if (buf(*gaps[0]) in GATES) != want_gate:
                        errors.append(('cancello', gx, gy, d))
                    pos = gaps[0][0] if d in 'NS' else gaps[0][1]
                    key = {'E': ('E', gx, gy), 'W': ('E', gx - 1, gy),
                           'S': ('S', gx, gy), 'N': ('S', gx, gy - 1)}[d]
                    edges.setdefault(key, set()).add(pos)
                fl = {(x, y) for x in range(19) for y in range(17) if buf(x, y) not in TREE}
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

bad = [k for k, v in edges.items() if len(v) > 1]
print('regioni 100, schermate', 10000, 'lati', len(edges), 'varchi non coincidenti', len(bad))
print('stanze di castello', len(castle), 'stanze esterne connesse', len(seen), '/', len(outside))
print('errori', len(errors), errors[:10])
sys.exit(1 if errors or bad else 0)
