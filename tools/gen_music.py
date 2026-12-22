"""Genera src/music.inc: brani, effetti sonori e tabelle del motore audio.

uso: python3 tools/gen_music.py > src/music.inc

Ogni brano e' composto qui, una volta per tutte, da poche regole: un modo
(scala) e un giro di accordi per sezione, motivi ritmici e melodici che si
ripetono trasportati sugli accordi (A A' B cadenza...), un basso, un
accompagnamento e un ritmo di percussioni scelti dal carattere del brano.
Il seme e' fisso: lo stesso script da' sempre la stessa musica.

Un brano dura 2 sezioni x 8 battute x 16 righe (sedicesimi) e si ripete.
Formato dei flussi: vedi src/sound.asm.
"""

import random

ROWS_BAR = 16
BARS = 8                       # per sezione

SCALES = {
    'ionian':     [0, 2, 4, 5, 7, 9, 11],
    'dorian':     [0, 2, 3, 5, 7, 9, 10],
    'phrygian':   [0, 1, 3, 5, 7, 8, 10],
    'lydian':     [0, 2, 4, 6, 7, 9, 11],
    'mixolydian': [0, 2, 4, 5, 7, 9, 10],
    'aeolian':    [0, 2, 3, 5, 7, 8, 10],
    'harmonic':   [0, 2, 3, 5, 7, 8, 11],
    'phrygdom':   [0, 1, 4, 5, 7, 8, 10],
    'lyddom':     [0, 2, 4, 6, 7, 9, 10],
    'locrian':    [0, 1, 3, 5, 6, 8, 10],
}

# strumenti: (duty, envelope) per gli impulsi; per l'onda il 2o byte e' NR32
INSTS = [
    ('lead50', 0x80, 0xA3),    # 0 melodia, 50%
    ('lead25', 0x40, 0xB4),    # 1 melodia, 25% (piu' nasale)
    ('bell',   0x00, 0xC2),    # 2 campanella, 12.5%, si spegne presto
    ('arp',    0x80, 0x52),    # 3 accompagnamento morbido
    ('arp12',  0x00, 0x61),    # 4 accompagnamento sottile
    ('pad',    0x80, 0x57),    # 5 note lunghe che sfumano piano
    ('hold',   0x80, 0x90),    # 6 melodia tenuta
    ('lead75', 0xC0, 0xA4),    # 7 melodia, 75%
    ('wave',   0x00, 0x20),    # 8 onda piena
    ('waveh',  0x00, 0x40),    # 9 onda a meta'
    ('echo',   0x80, 0x31),    # 10 eco della melodia
]
INST = {n: i for i, (n, _, _) in enumerate(INSTS)}

# percussioni (NR42, NR43): 1 charleston, 2 cassa, 3 rullante
DRUMS = [(0x51, 0x11), (0xC1, 0x74), (0xA2, 0x45)]
H, K, S = 1, 2, 3

DRUM_PATTERNS = {
    'none':   [0] * 16,
    'light':  [K, 0, H, 0, H, 0, H, 0, K, 0, H, 0, H, 0, H, 0],
    'sparse': [K, 0, 0, 0, 0, 0, H, 0, 0, 0, 0, 0, H, 0, 0, 0],
    'march':  [K, 0, H, 0, S, 0, H, H, K, 0, H, 0, S, 0, S, H],
    'rock':   [K, 0, H, 0, S, 0, H, K, K, 0, H, 0, S, 0, H, 0],
    'gallop': [K, 0, K, K, S, 0, K, K, K, 0, K, K, S, 0, S, S],
    'tribal': [K, 0, 0, K, H, 0, K, 0, K, 0, 0, K, S, 0, H, H],
}

RHYTHMS = {                    # motivi ritmici di una battuta (in righe)
    'calm':   [[4, 4, 8], [6, 2, 8], [4, 2, 2, 8], [8, 4, 4], [4, 4, 4, 4]],
    'flow':   [[4, 2, 2, 4, 4], [2, 2, 4, 4, 4], [6, 2, 4, 4], [4, 4, 2, 2, 4],
               [3, 3, 2, 4, 4]],
    'drive':  [[2, 2, 2, 2, 4, 4], [2, 2, 4, 2, 2, 4], [4, 2, 2, 2, 2, 4],
               [3, 3, 2, 2, 2, 4], [2, 2, 2, 2, 2, 2, 4]],
}


def chord_degs(root):
    return [root, root + 2, root + 4]


class Song:
    def __init__(self, name, scale, key, tempo, progs, rhythm, lead, acc,
                 bass, drums, seed, acc_inst='arp', range_=(64, 81)):
        self.__dict__.update(locals())
        del self.__dict__['self']


def pitch(song, deg):
    sc = SCALES[song.scale]
    o, d = divmod(deg, 7)
    return song.key + 12 * o + sc[d]


def chord_tone_near(song, chord, deg):
    best = None
    for t in chord_degs(chord):
        for o in (-14, -7, 0, 7, 14):
            c = t + o
            if best is None or abs(c - deg) < abs(best - deg):
                best = c
    return best


def make_motif(rng, rhythm_pool):
    r = rng.choice(rhythm_pool)
    steps = [0] + [rng.choice([-2, -1, -1, 1, 1, 2, 0, 3, -3, 1, -1])
                   for _ in r[1:]]
    start = rng.choice([0, 2, 4, 2, 0])
    return (r, steps, start)


def realize(song, motif, chord, prev_deg, rng, vary=False):
    r, steps, start = motif
    deg = chord + start
    # ottava piu' vicina alla nota precedente
    if prev_deg is not None:
        while deg - prev_deg > 4:
            deg -= 7
        while prev_deg - deg > 4:
            deg += 7
    out = []
    pos = 0
    for i, (ln, st) in enumerate(zip(r, steps)):
        if i:
            deg += st
        if vary and i == len(r) - 1:
            deg += rng.choice([-1, 1, 2])
        d = deg
        if pos % 8 == 0:
            d = chord_tone_near(song, chord, d)
        out.append((d, ln))
        deg = d
        pos += ln
    return out


def cadence(song, chord, prev_deg, final):
    d = chord_tone_near(song, chord, prev_deg if prev_deg is not None else chord)
    if final:
        d = chord_tone_near(song, chord, d)
        return [(d, 12), (None, 4)]
    return [(d, 8), (d + 1 if (d - chord) % 7 else d - 1, 4), (d, 4)]


def fit_range(song, notes):
    lo, hi = song.range_
    out = []
    for d, ln in notes:
        if d is None:
            out.append((None, ln))
            continue
        p = pitch(song, d)
        while p < lo:
            d += 7
            p = pitch(song, d)
        while p > hi:
            d -= 7
            p = pitch(song, d)
        out.append((p, ln))
    return out


def melody(song, rng):
    pool = RHYTHMS[song.rhythm]
    out = []
    prev = None
    for sec, prog in enumerate(song.progs):
        m1, m2, m3 = (make_motif(rng, pool) for _ in range(3))
        form = ['m1', 'm2', 'm1v', 'cad', 'm3', 'm2', 'm1', 'end'] if sec == 0 \
            else ['m3', 'm3v', 'm2', 'cad', 'm1', 'm3', 'm2v', 'end']
        bars = []
        for f, ch in zip(form, prog):
            if f == 'cad':
                b = cadence(song, ch, prev, False)
            elif f == 'end':
                b = cadence(song, ch, prev, True)
            else:
                m = {'m1': m1, 'm2': m2, 'm3': m3}[f[:2]]
                b = realize(song, m, ch, prev, rng, vary=f.endswith('v'))
            for d, _ in b:
                if d is not None:
                    prev = d
            bars += b
        out += fit_range(song, bars)
    return out


def bass(song):
    out = []
    style = song.bass
    for prog in song.progs:
        for bar, ch in enumerate(prog):
            r = pitch(song, ch)
            while r >= 48:
                r -= 12
            while r < 36:
                r += 12
            f = pitch(song, ch + 4)
            while f > r + 12:
                f -= 12
            while f < r:
                f += 12
            t = pitch(song, ch + 2)
            while t > r + 12:
                t -= 12
            while t < r:
                t += 12
            if style == 'drone':
                out += [(r, 16)]
            elif style == 'root_half':
                out += [(r, 8), (f, 8)]
            elif style == 'walk':
                nxt = prog[(bar + 1) % len(prog)]
                n = pitch(song, nxt)
                while n >= 48:
                    n -= 12
                while n < 36:
                    n += 12
                appr = n + (1 if n < r else -1)
                out += [(r, 4), (t, 4), (f, 4), (appr, 4)]
            elif style == 'march':
                out += [(r, 4), (f, 4), (r, 4), (f, 4)]
            elif style == 'pulse8':
                out += [(r, 2)] * 6 + [(f, 2), (r + 12, 2)]
            elif style == 'bouncy':
                out += [(r, 2), (r + 12, 2)] * 2 + [(f, 2), (f + 12, 2)] * 2
            else:
                raise ValueError(style)
    return out


def accomp(song, mel):
    style = song.acc
    out = []
    if style == 'echo':
        delay = 3
        total = sum(ln for _, ln in mel)
        out = [(None, delay)]
        t = delay
        for p, ln in mel:
            if t + ln > total:
                ln = total - t
            if ln <= 0:
                break
            out.append((p, ln))
            t += ln
        return out
    for prog in song.progs:
        for ch in prog:
            tones = [pitch(song, d) for d in chord_degs(ch)]
            while tones[0] >= 60:
                tones = [x - 12 for x in tones]
            while tones[0] < 52:
                tones = [x + 12 for x in tones]
            a, b, c = tones
            if style == 'arp16':
                seq = [a, b, c, a + 12, c, b, a, b] * 2
                out += [(p, 1) for p in seq]
            elif style == 'arp8':
                seq = [a, c, b, c, a + 12, c, b, c]
                out += [(p, 2) for p in seq]
            elif style == 'pad':
                out += [(b, 8), (c, 8)]
            elif style == 'counter':
                out += [(None, 2), (b, 2), (None, 2), (c, 2),
                        (None, 2), (b, 2), (a + 12, 2), (c, 2)]
            else:
                raise ValueError(style)
    return out


# --- brani -------------------------------------------------------------------
A_MAJ = [0, 4, 5, 3, 0, 4, 3, 4]
B_MAJ = [5, 3, 0, 4, 5, 1, 3, 4]
A_MIN = [0, 5, 3, 4, 0, 5, 6, 4]
B_MIN = [3, 0, 5, 4, 3, 6, 4, 4]

SONGS = [
    Song('title', 'ionian', 60, 30, [[0, 3, 4, 0, 5, 3, 1, 4], [3, 4, 0, 5, 3, 4, 0, 4]],
         'flow', 'lead50', 'arp8', 'root_half', 'march', 11),
    Song('forest', 'ionian', 60, 30, [A_MAJ, B_MAJ], 'flow', 'lead25',
         'arp16', 'walk', 'light', 21, acc_inst='arp12'),
    Song('pines', 'dorian', 62, 26, [[0, 3, 0, 6, 0, 3, 6, 4], [3, 6, 0, 4, 3, 6, 0, 0]],
         'calm', 'lead50', 'pad', 'root_half', 'light', 32, acc_inst='pad'),
    Song('desert', 'phrygdom', 64, 32, [[0, 1, 0, 6, 0, 1, 5, 0], [3, 2, 1, 0, 3, 2, 1, 0]],
         'drive', 'lead75', 'counter', 'pulse8', 'tribal', 43),
    Song('swamp', 'aeolian', 57, 22, [[0, 5, 0, 4, 0, 5, 3, 4], [5, 3, 0, 6, 5, 3, 4, 4]],
         'calm', 'hold', 'echo', 'drone', 'sparse', 54, range_=(60, 76)),
    Song('snow', 'lydian', 65, 24, [[0, 1, 0, 1, 4, 1, 0, 4], [3, 1, 0, 5, 3, 1, 4, 4]],
         'calm', 'bell', 'echo', 'drone', 'none', 65, range_=(67, 86)),
    Song('rocks', 'mixolydian', 55, 30, [[0, 6, 3, 0, 0, 6, 3, 4], [3, 0, 6, 3, 4, 6, 3, 0]],
         'flow', 'lead50', 'arp8', 'walk', 'rock', 76),
    Song('shrooms', 'lyddom', 58, 34, [[0, 1, 0, 1, 4, 3, 1, 0], [3, 1, 4, 0, 3, 1, 6, 4]],
         'drive', 'lead25', 'arp16', 'bouncy', 'light', 87, acc_inst='arp12'),
    Song('volcano', 'phrygian', 52, 36, [[0, 1, 0, 6, 0, 1, 5, 6], [5, 6, 0, 1, 5, 6, 1, 0]],
         'drive', 'lead75', 'counter', 'pulse8', 'rock', 98, range_=(60, 79)),
    Song('crystals', 'lydian', 63, 28, [A_MAJ, [1, 4, 0, 5, 1, 4, 1, 4]], 'flow', 'bell',
         'arp16', 'root_half', 'light', 109, acc_inst='arp12', range_=(67, 86)),
    Song('ruins', 'harmonic', 59, 24, [A_MIN, B_MIN], 'calm', 'lead25', 'pad',
         'drone', 'sparse', 120, acc_inst='pad'),
    # da qui in poi: castelli e combattimenti (percussioni sempre piene)
    Song('castle', 'harmonic', 57, 30, [[0, 3, 4, 0, 5, 3, 4, 4], [3, 0, 3, 4, 5, 1, 4, 4]],
         'flow', 'lead50', 'arp8', 'march', 'march', 131),
    Song('king', 'harmonic', 62, 40, [[0, 0, 5, 4, 0, 0, 3, 4], [5, 3, 0, 4, 5, 6, 4, 4]],
         'drive', 'lead75', 'arp16', 'pulse8', 'gallop', 142),
    Song('knight', 'phrygian', 60, 34, [[0, 1, 0, 6, 0, 1, 3, 4], [3, 1, 0, 6, 5, 1, 6, 0]],
         'drive', 'lead50', 'counter', 'march', 'march', 153),
    Song('shadow', 'locrian', 59, 26, [[0, 1, 0, 4, 0, 1, 3, 4], [4, 1, 0, 6, 4, 1, 4, 0]],
         'calm', 'bell', 'echo', 'pulse8', 'sparse', 164, range_=(62, 81)),
    Song('guardian', 'dorian', 57, 38, [[0, 0, 6, 3, 0, 0, 6, 4], [3, 4, 0, 6, 3, 4, 6, 4]],
         'drive', 'lead75', 'arp16', 'pulse8', 'rock', 175),
]


def note_index(p):
    i = p - 35                 # NoteTab[1] = C2 (MIDI 36)
    assert 1 <= i <= 72, p
    return i


def encode(label, events, inst, wave=False):
    """events: [(midi o None, righe)] -> righe di asm"""
    out = []
    cur_len = None
    out.append(0xA0 | inst)
    for p, ln in events:
        while ln > 0:
            n = min(ln, 32)
            ln -= n
            if n != cur_len:
                out.append(0x80 | (n - 1))
                cur_len = n
            if p is None:
                out.append(0)
            else:
                out.append(note_index(p + 12 if wave else p))
            if ln and p is not None:
                p = None       # oltre 32 righe: pausa (il suono e' gia' spento)
    return out


def total(ev):
    return sum(ln for _, ln in ev)


def emit_bytes(lines, bs):
    for i in range(0, len(bs), 16):
        lines.append('    db ' + ', '.join('$%02X' % b for b in bs[i:i + 16]))


def main():
    lines = ['; Generato da tools/gen_music.py: non modificare a mano', '']
    consts = []
    for i, s in enumerate(SONGS):
        consts.append('DEF SONG_%s EQU %d' % (s.name.upper(), i))
    consts.append('DEF SONG_BIOME0 EQU SONG_FOREST')
    lines += consts
    lines += SFX_CONSTS
    lines += ['', 'SECTION "Music data", ROMX, BANK[2]', '']
    # tabelle
    lines.append('NoteTab:                       ; C2..B7')
    for i in range(1, 73):
        f = 65.406 * 2 ** ((i - 1) / 12)
        x = round(2048 - 131072 / f)
        x = max(0, min(2047, x))
        lines.append('    dw %d' % x)
    lines.append('InstTab:')
    for n, d, e in INSTS:
        lines.append('    db $%02X, $%02X       ; %s' % (d, e, n))
    lines.append('DrumTab:')
    for e, p in DRUMS:
        lines.append('    db $%02X, $%02X' % (e, p))
    lines.append('SongTab:')
    for s in SONGS:
        lines.append('    db %d' % s.tempo)
        lines.append('    dw %s_1, %s_2, %s_3, %s_4' % ((s.name.capitalize(),) * 4))
    lines.append('SilentSong:')
    lines.append('    db 16')
    lines.append('    dw SilentCh, SilentCh, SilentCh, SilentCh')
    lines.append('SilentCh:')
    lines.append('    db $9F, $00, $F2')
    lines.append('    dw SilentCh')
    size = 0
    for s in SONGS:
        rng = random.Random(s.seed)
        mel = melody(s, rng)
        acc = accomp(s, mel)
        bas = bass(s)
        drum = DRUM_PATTERNS[s.drums]
        rows = 2 * BARS * ROWS_BAR
        assert total(mel) == rows, (s.name, total(mel))
        assert total(acc) == rows, (s.name, total(acc))
        assert total(bas) == rows, (s.name, total(bas))
        nm = s.name.capitalize()
        acc_inst = INST['echo'] if s.acc == 'echo' else INST[s.acc_inst]
        chans = [
            encode(nm + '_1', acc, acc_inst),
            encode(nm + '_2', mel, INST[s.lead]),
            encode(nm + '_3', bas, INST['wave'], wave=True),
        ]
        dbytes = [0xA0, 0x80]
        dbytes += drum
        lines.append('')
        lines.append('; %s: %s, tempo %d' % (s.name, s.scale, s.tempo))
        for k, bs in enumerate(chans):
            lines.append('%s_%d:' % (nm, k + 1))
            emit_bytes(lines, bs)
            lines.append('    db $F2')
            lines.append('    dw %s_%d' % (nm, k + 1))
            size += len(bs) + 3
        lines.append('%s_4:' % nm)
        emit_bytes(lines, dbytes)
        lines.append('    db $F2')
        lines.append('    dw %s_4' % nm)
        size += len(dbytes) + 3
    lines += sfx_asm()
    lines.append('; musica: %d byte' % size)
    print('\n'.join(lines))


# --- effetti -----------------------------------------------------------------
def freq(hz):
    return max(0, min(2047, round(2048 - 131072 / hz)))


def nhz(name):
    names = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B']
    n, o = name[:-1], int(name[-1])
    midi = 12 * (o + 1) + names.index(n)
    return 440 * 2 ** ((midi - 69) / 12)


def t1(dur, note=None, hz=None, sweep=0, duty=2, env=0xF2, trig=True):
    x = freq(hz if hz else nhz(note))
    return [dur, sweep, duty << 6, env, x & 255, (x >> 8) | (0x80 if trig else 0)]


def t4(dur, env, poly):
    return [dur, env, poly, 0x80]


# (nome, canale 1 o 4, priorita' 0..15, passi)
SFX = [
    ('sword', 4, 1, [t4(2, 0x81, 0x22), t4(2, 0x61, 0x32), t4(3, 0x41, 0x42)]),
    ('hit', 1, 2, [t1(3, hz=880, sweep=0x1B, duty=2, env=0xC1),
                   t1(3, hz=440, sweep=0, duty=1, env=0x81)]),
    ('poof', 4, 2, [t4(3, 0xC3, 0x55), t4(6, 0x93, 0x66)]),
    ('hurt', 1, 3, [t1(4, hz=300, sweep=0x2E, duty=0, env=0xF2),
                    t1(6, hz=220, sweep=0x2F, duty=0, env=0xC3)]),
    ('key', 1, 3, [t1(4, 'C6', env=0xC1), t1(4, 'E6', env=0xC1),
                   t1(4, 'G6', env=0xC1), t1(12, 'C7', env=0xC4)]),
    ('item', 1, 3, [t1(3, 'G5', env=0xB1), t1(3, 'C6', env=0xB1),
                    t1(3, 'E6', env=0xB1), t1(10, 'G6', env=0xB3)]),
    ('drink', 1, 3, [t1(3, 'E5', env=0x91, duty=1), t1(3, 'A5', env=0x91, duty=1),
                     t1(3, 'F5', env=0x91, duty=1), t1(3, 'B5', env=0x91, duty=1),
                     t1(8, 'E6', env=0xA2, duty=1)]),
    ('pray', 1, 3, [t1(10, 'C5', env=0xA4, duty=0), t1(10, 'G5', env=0xA4, duty=0),
                    t1(24, 'C6', env=0xB6, duty=0)]),
    ('teleport', 1, 3, [t1(30, hz=300, sweep=0x14, duty=2, env=0xF3),
                        t1(20, hz=600, sweep=0x13, duty=2, env=0xA3)]),
    ('bossdown', 4, 4, [t4(8, 0xF4, 0x70), t4(30, 0xF7, 0x71)]),
    ('gate', 4, 3, [t4(4, 0xB2, 0x7C), t4(10, 0x93, 0x6D)]),
    ('crush', 4, 3, [t4(3, 0xF2, 0x53), t4(3, 0xC2, 0x64), t4(8, 0xA3, 0x75)]),
    ('cry_devil', 1, 0, [t1(3, hz=700, sweep=0x15, duty=1, env=0x71),
                         t1(4, hz=900, sweep=0x15, duty=1, env=0x71)]),
    ('cry_bat', 1, 0, [t1(2, hz=2400, duty=0, env=0x51), t1(2, hz=2800, duty=0, env=0x51),
                       t1(2, hz=2400, duty=0, env=0x41)]),
    ('cry_slime', 1, 0, [t1(5, hz=330, sweep=0x2B, duty=2, env=0x82),
                         t1(5, hz=250, sweep=0x2B, duty=2, env=0x62)]),
    ('cry_skel', 4, 0, [t4(2, 0x71, 0x31), t4(2, 0x00, 0x31), t4(2, 0x71, 0x21),
                        t4(2, 0x00, 0x21), t4(3, 0x71, 0x31)]),
    ('cry_snail', 1, 0, [t1(8, hz=200, sweep=0x2B, duty=2, env=0x62)]),
    ('cry_spike', 4, 0, [t4(2, 0xA1, 0x13), t4(4, 0x71, 0x23), t4(2, 0x51, 0x13)]),
    ('cry_scorp', 4, 0, [t4(1, 0x61, 0x10), t4(2, 0x00, 0x10), t4(1, 0x61, 0x10),
                         t4(2, 0x00, 0x10), t4(1, 0x61, 0x10)]),
    ('cry_spider', 1, 0, [t1(2, hz=3000, duty=0, env=0x41), t1(2, hz=3300, duty=0, env=0x41),
                          t1(2, hz=3000, duty=0, env=0x31)]),
    ('cry_mage', 1, 0, [t1(4, hz=600, sweep=0x14, duty=2, env=0x72),
                        t1(5, hz=900, sweep=0x14, duty=2, env=0x62)]),
    ('cry_witch', 1, 0, [t1(3, 'A5', env=0x71, duty=1), t1(3, 'F5', env=0x71, duty=1),
                         t1(3, 'A5', env=0x71, duty=1), t1(4, 'F5', env=0x61, duty=1)]),
    ('cry_vamp', 1, 0, [t1(3, hz=1600, duty=0, env=0x51),
                        t1(6, hz=500, sweep=0x1E, duty=1, env=0x72)]),
    ('roar', 4, 4, [t4(10, 0xF1, 0x6E), t4(40, 0xF7, 0x7F)]),
    ('roar_small', 4, 3, [t4(25, 0xC5, 0x6E)]),
    ('death', 1, 4, [t1(10, 'E5', env=0xF2, duty=2), t1(10, 'C5', env=0xF2, duty=2),
                     t1(10, 'A4', env=0xF2, duty=2), t1(30, hz=330, sweep=0x7F, env=0xF4)]),
    ('blip', 1, 1, [t1(3, 'A5', env=0x81, duty=2)]),
    ('select', 1, 2, [t1(3, 'E6', env=0xA1), t1(8, 'A6', env=0xA2)]),
    ('stone', 1, 3, [t1(6, 'A5', env=0xA3, duty=0), t1(6, 'E6', env=0xA3, duty=0),
                     t1(16, 'A6', env=0xB5, duty=0)]),
    ('shoot', 4, 1, [t4(2, 0x61, 0x14), t4(4, 0x41, 0x24)]),
    ('coin', 1, 2, [t1(3, 'B6', env=0x91, duty=1), t1(8, 'E7', env=0x92, duty=1)]),
    ('magic', 1, 2, [t1(4, hz=500, sweep=0x16, duty=2, env=0xA2),
                     t1(8, hz=1000, sweep=0x15, duty=2, env=0x93)]),
    ('zap', 4, 2, [t4(2, 0xF1, 0x10), t4(2, 0xA1, 0x11), t4(6, 0xC2, 0x12)]),
    ('wolf', 1, 3, [t1(8, 'A4', env=0xA2, duty=2), t1(10, 'E5', env=0xB3, duty=2),
                    t1(16, 'D5', env=0xA5, duty=2)]),
    ('curse', 1, 3, [t1(8, hz=700, sweep=0x2D, duty=2, env=0xA2),
                     t1(10, hz=500, sweep=0x2D, duty=2, env=0x83)]),
]
SFX_CONSTS = ['DEF SFX_%s EQU %d' % (n.upper(), i) for i, (n, _, _, _) in enumerate(SFX)]


def sfx_asm():
    lines = ['', 'SfxTab:']
    for n, _, _, _ in SFX:
        lines.append('    dw Sfx_%s' % n)
    for n, ch, pri, steps in SFX:
        lines.append('Sfx_%s:' % n)
        lines.append('    db $%02X' % ((pri << 4) | (1 if ch == 4 else 0)))
        for st in steps:
            lines.append('    db ' + ', '.join('$%02X' % b for b in st))
        lines.append('    db 0')
    return lines


if __name__ == '__main__':
    main()
