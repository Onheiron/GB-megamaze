"""Genera src/music.inc: brani, effetti sonori e tabelle del motore audio.

uso: python3 tools/gen_music.py > src/music.inc

I brani sono scritti a mano: per ogni battuta un accordo e la melodia, nota
per nota. Da qui lo script ricava il basso (onda) e l'accompagnamento
(arpeggi, accordi tenuti, colpi in levare) secondo lo stile del brano, e le
percussioni da un ritmo di una battuta con un passaggio a fine frase.

Controlli: ogni battuta deve durare giusta; una nota della melodia che cade
su un tempo forte (1 e 3 in 4/4, l'1 in 3/4) e non e' dell'accordo viene
segnalata su stderr (le appoggiature volute si scrivono con '!').

Formato dei flussi: vedi src/sound.asm. Una riga e' un sedicesimo; il tempo
di un brano e' il numero di tick del timer (64 Hz) per riga.
"""

import sys

# strumenti: (duty, envelope) per gli impulsi; per l'onda il 2o byte e' NR32
INSTS = [
    ('lead50', 0x80, 0xA3),    # melodia, 50%
    ('lead25', 0x40, 0xB4),    # melodia, 25% (piu' nasale)
    ('bell',   0x00, 0xC2),    # campanella, 12.5%, si spegne presto
    ('harp',   0x80, 0x62),    # arpeggio pizzicato
    ('harp12', 0x00, 0x72),    # arpeggio sottile
    ('pad',    0x80, 0x57),    # accordi tenuti che sfumano piano
    ('hold',   0x80, 0x90),    # melodia tenuta (volume costante)
    ('lead75', 0xC0, 0xA4),    # melodia, 75%
    ('wave',   0x00, 0x20),    # onda piena
    ('waveh',  0x00, 0x40),    # onda a meta'
    ('flute',  0x80, 0x96),    # melodia morbida che sfuma lenta
    ('bell2',  0x00, 0xA5),    # campanella lunga
    ('stab',   0x40, 0x81),    # colpo breve in levare
    ('brass',  0xC0, 0xC5),    # melodia piena e lunga (epica)
]
INST = {n: i for i, (n, _, _) in enumerate(INSTS)}

# percussioni (NR42, NR43): 1 charleston, 2 cassa, 3 rullante
DRUMS = [(0x51, 0x11), (0xC1, 0x74), (0xA2, 0x45)]
H, K, S = 1, 2, 3

DRUM_PATTERNS = {              # (battuta, passaggio a fine frase)
    'none':   None,
    'soft':   ([K, 0, 0, 0, H, 0, 0, 0, K, 0, 0, 0, H, 0, 0, 0],
               [K, 0, 0, 0, H, 0, 0, 0, K, 0, H, 0, H, 0, H, 0]),
    'light':  ([K, 0, H, 0, H, 0, H, 0, K, 0, H, 0, H, 0, H, 0],
               [K, 0, H, 0, H, 0, H, 0, K, 0, H, H, S, 0, S, 0]),
    'sparse': ([K, 0, 0, 0, 0, 0, 0, 0, K, 0, 0, 0, 0, 0, H, 0],
               [K, 0, 0, 0, 0, 0, 0, 0, K, 0, 0, 0, S, 0, 0, 0]),
    'march':  ([K, 0, H, 0, S, 0, H, H, K, 0, H, 0, S, 0, H, 0],
               [K, 0, H, 0, S, 0, H, H, K, 0, S, S, S, 0, S, S]),
    'rock':   ([K, 0, H, 0, S, 0, H, K, K, 0, H, 0, S, 0, H, 0],
               [K, 0, H, 0, S, 0, H, K, K, 0, S, 0, S, S, S, S]),
    'gallop': ([K, 0, K, K, S, 0, K, K, K, 0, K, K, S, 0, K, K],
               [K, 0, K, K, S, 0, K, K, S, S, S, S, S, 0, S, S]),
    'tribal': ([K, 0, 0, K, H, 0, K, 0, K, 0, 0, K, S, 0, H, H],
               [K, 0, 0, K, H, 0, K, 0, K, 0, S, S, S, 0, S, S]),
    'waltz':  ([K, 0, 0, 0, H, 0, 0, 0, H, 0, 0, 0],
               [K, 0, 0, 0, H, 0, 0, 0, S, 0, S, 0]),
}

NOTE_NAMES = {'c': 0, 'd': 2, 'e': 4, 'f': 5, 'g': 7, 'a': 9, 'b': 11}


def midi(name):
    """'c#5' / 'bb4' / 'e5' -> numero MIDI (C4 = 60)"""
    n = NOTE_NAMES[name[0]]
    rest = name[1:]
    while rest and rest[0] in '#b':
        n += 1 if rest[0] == '#' else -1
        rest = rest[1:]
    return n + 12 * (int(rest) + 1)


def chord_tones(ch):
    """'Am', 'F#m', 'Bb', 'Bdim', 'E7' -> classi di altezza (radice, terza, quinta)"""
    r = NOTE_NAMES[ch[0].lower()]
    q = ch[1:]
    while q and q[0] in '#b':
        r += 1 if q[0] == '#' else -1
        q = q[1:]
    if q.startswith('dim'):
        iv = (0, 3, 6)
    elif q.startswith('m'):
        iv = (0, 3, 7)
    else:
        iv = (0, 4, 7)
    return [(r + x) % 12 for x in iv]


class Song:
    def __init__(self, name, tempo, bar, chords, mel, lead, acc, acc_inst,
                 bass, drums):
        self.name, self.tempo, self.bar = name, tempo, bar
        self.chords = chords.split()
        self.mel_src = mel
        self.lead, self.acc, self.acc_inst = lead, acc, acc_inst
        self.bass_style, self.drums = bass, drums


def parse_melody(song):
    """-> [(midi o None, righe, battuta, posizione, voluta)]"""
    bars = [b.split() for b in song.mel_src.split('|') if b.strip()]
    assert len(bars) == len(song.chords), (song.name, len(bars), len(song.chords))
    out = []
    for bi, toks in enumerate(bars):
        pos = 0
        for t in toks:
            nm, ln = t.split(':')
            ln = int(ln)
            ok = nm.endswith('!')
            nm = nm.rstrip('!')
            out.append((None if nm == 'r' else midi(nm), ln, bi, pos, ok))
            pos += ln
        assert pos == song.bar, (song.name, 'battuta', bi + 1, pos)
    return out


def check(song, mel):
    strong = 8 if song.bar == 16 else 12
    for p, ln, bi, pos, ok in mel:
        if p is None or ok or pos % strong:
            continue
        if p % 12 not in chord_tones(song.chords[bi]):
            print('%s battuta %d: nota %d fuori accordo (%s)'
                  % (song.name, bi + 1, p, song.chords[bi]), file=sys.stderr)


def voice(ch, lo):
    """accordo -> (a, b, c) con la radice in [lo, lo + 12)"""
    r, t, f = chord_tones(ch)
    a = lo + (r - lo) % 12
    b = a + (t - r) % 12
    c = a + (f - r) % 12
    return a, b, c


def bass(song):
    out = []
    st, n = song.bass_style, song.bar
    for i, ch in enumerate(song.chords):
        r, t, f = voice(ch, 36)
        if st == 'drone':
            out += [(r, n)]
        elif st == 'waltz':
            out += [(r, 8), (f, 4)]
        elif st == 'root_half':
            out += [(r, 8), (f, 8)]
        elif st == 'walk':
            nxt = voice(song.chords[(i + 1) % len(song.chords)], 36)[0]
            appr = nxt - 1 if nxt > r else nxt + 1
            if appr in (r, t, f):
                appr = f
            out += [(r, 4), (t, 4), (f, 4), (appr, 4)]
        elif st == 'march':
            out += [(r, 4), (f, 4), (r, 4), (f, 4)]
        elif st == 'pulse8':
            out += [(r, 2)] * 6 + [(f, 2), (r + 12, 2)]
        elif st == 'bouncy':
            out += [(r, 2), (r + 12, 2)] * 2 + [(f, 2), (f + 12, 2)] * 2
        else:
            raise ValueError(st)
    return out


def accomp(song):
    st, n = song.acc, song.bar
    out = []
    for ch in song.chords:
        a, b, c = voice(ch, 52)
        if st == 'harp3':                   # 3/4: sei crome
            seq = [a, c, a + 12, b + 12, a + 12, c]
            out += [(p, 2) for p in seq]
        elif st == 'arp8':
            seq = [a, c, b, c, a + 12, c, b, c]
            out += [(p, 2) for p in seq]
        elif st == 'arp16':
            seq = [a, b, c, a + 12, c, b, a, b] * 2
            out += [(p, 1) for p in seq]
        elif st == 'arpup':                 # arpeggio che sale, campanelle
            seq = [a, b, c, a + 12, b + 12, c + 12, a + 24, c + 12]
            out += [(p, 2) for p in seq]
        elif st == 'pad':
            out += [(b, n // 2), (c, n // 2)]
        elif st == 'counter':
            out += [(None, 2), (b, 2), (None, 2), (c, 2),
                    (None, 2), (b, 2), (None, 2), (c, 2)]
        else:
            raise ValueError(st)
    return out


# --- brani -------------------------------------------------------------------
# note: nome + ottava (c4 = do centrale), ':' righe (4 = semiminima in 4/4)

SONGS = [
    # titolo: valzer fantasy in re maggiore, arpa e flauto
    Song('title', 9, 12,
         'D A Bm G D G A A  D A Bm G Em A D D  G A F#m Bm G A Bm A  D A Bm G Em A D D',
         'a4:4 d5:4 f#5:4 | e5:6 d5:2 c#5:4 | d5:4 b4:4 f#5:4 | g5:8 f#5:2 e5:2 |'
         'f#5:4 a5:4 f#5:4 | g5:4 b5:4 g5:2 e5:2 | e5:4 c#5:4 a4:2 b4:2 | c#5:8 e5:4 |'
         'a4:4 d5:4 f#5:4 | e5:6 d5:2 c#5:4 | d5:4 f#5:4 b5:4 | b5:6 a5:2 g5:4 |'
         'g5:4 e5:4 b4:4 | c#5:4 e5:4 a5:4 | f#5:8 e5:4 | d5:12 |'
         'b4:4 d5:4 g5:4 | a5:6 g5:2 e5:4 | f#5:4 c#5:4 a4:4 | b4:6 c#5:2 d5:4 |'
         'g5:4 f#5:4 e5:4 | e5:4 c#5:4 a4:4 | d5:4 f#5:4 b5:4 | a5:8 e5:4 |'
         'a4:4 d5:4 f#5:4 | e5:6 d5:2 c#5:4 | d5:4 f#5:4 b5:4 | b5:6 a5:2 g5:4 |'
         'g5:4 e5:4 b4:4 | c#5:4 e5:4 a5:4 | f#5:8 e5:4 | d5:12',
         'flute', 'harp3', 'harp', 'waltz', 'none'),
    # foresta: pastorale in sol maggiore
    Song('forest', 9, 16,
         'G Em C D G Em Am D  C D Bm Em C D G G',
         'd5:4 g5:4 b5:6 a5:2 | g5:4 e5:4 b4:8 | c5:4 e5:4 g5:4 e5:4 | f#5:8 a5:4 f#5:4 |'
         'g5:6 f#5:2 g5:4 b5:4 | b5:4 a5:2 g5:2 e5:8 | c5:4 e5:4 a5:4 g5:4 | f#5:8 d5:8 |'
         'e5:4 g5:4 c6:8 | a5:4 f#5:4 d5:8 | f#5:4 d5:4 b4:4 d5:4 | e5:8 g5:4 b5:4 |'
         'c6:6 b5:2 g5:4 e5:4 | f#5:4 a5:4 f#5:4 d5:4 | g5:4 d5:4 b4:4 d5:4 | g5:12 r:4',
         'flute', 'arp8', 'harp12', 'root_half', 'soft'),
    # pini: celtico, re dorico
    Song('pines', 10, 16,
         'Dm C Dm G Dm C Am Dm  F C G Dm F C G Am',
         'd5:6 e5:2 f5:4 a5:4 | g5:6 f5:2 e5:4 c5:4 | d5:4 a4:4 d5:4 f5:4 | g5:8 b4:4 d5:4 |'
         'a5:6 g5:2 f5:4 d5:4 | e5:4 g5:4 c6:4 g5:4 | a5:4 e5:4 c5:4 e5:4 | d5:12 r:4 |'
         'c6:6 a5:2 f5:4 a5:4 | g5:6 e5:2 c5:4 e5:4 | d5:4 g5:4 b5:4 a5:4 | a5:8 f5:4 d5:4 |'
         'f5:4 a5:4 c6:4 a5:4 | g5:4 e5:4 g5:4 c6:4 | b5:6 a5:2 g5:4 d5:4 | e5:8 c5:4 a4:4',
         'lead50', 'pad', 'pad', 'root_half', 'soft'),
    # deserto: mi frigio dominante, incantatore di serpenti
    Song('desert', 8, 16,
         'E F E Dm E F Dm E  Am Dm E E Am F E E',
         'e5:2 f5:2 g#5:4 b5:4 g#5:4 | a5:4 g#5:2 f5:2 c5:4 a4:4 | b4:2 c5:2 b4:2 g#4:2 e4:8 |'
         'f4:4 a4:4 d5:4 c5:2 b4:2 | e5:2 f5:2 g#5:4 b5:4 c6:2 b5:2 | a5:4 c6:4 a5:2 g#5:2 f5:4 |'
         'd5:4 f5:4 a5:4 f5:2 d5:2 | e5:12 r:4 |'
         'a4:2 b4:2 c5:4 e5:4 c5:4 | d5:2 e5:2 f5:4 a5:4 f5:4 | g#5:6 f5:2 e5:4 d5:2 c5:2 |'
         'b4:4 g#4:4 e4:8 | c5:2 b4:2 a4:4 e5:4 a5:4 | c6:4 a5:4 f5:4 a5:4 | g#5:4 b5:4 g#5:2 f5:2 e5:4 |'
         'e5:8 b4:4 g#4:4',
         'lead75', 'counter', 'stab', 'pulse8', 'tribal'),
    # palude: la minore, lento e sospeso
    Song('swamp', 11, 16,
         'Am F Dm E Am F Dm E  F G Am Am Dm Em F E',
         'e5:8 c5:4 a4:4 | f5:8 a5:4 c5:4 | d5:6 e5:2 f5:8 | e5:8 g#4:8 |'
         'a4:4 c5:4 e5:8 | a5:8 f5:4 c5:4 | d5:4 f5:4 a5:8 | g#5:8 e5:4 b4:4 |'
         'c5:8 f5:8 | g5:8 d5:4 b4:4 | c5:4 e5:4 a5:8 | e5:12 r:4 |'
         'f5:8 d5:4 a4:4 | g5:8 e5:4 b4:4 | a5:8 c5:8 | b4:8 g#4:4 e4:4',
         'hold', 'pad', 'pad', 'drone', 'sparse'),
    # neve: fa lidio, carillon
    Song('snow', 10, 16,
         'F G F G Am G F C  Dm Em F G Dm Em F G',
         'a5:4 c6:4 f5:8 | b5:4 d6:4 g5:8 | c6:4 a5:4 f5:4 a5:4 | b5:12 r:4 |'
         'c6:4 a5:4 e5:8 | d6:4 b5:4 g5:8 | a5:4 f5:4 c6:4 a5:4 | g5:12 r:4 |'
         'a5:8 f5:4 d6:4 | b5:8 g5:4 e5:4 | c6:6 a5:2 f5:8 | d6:6 b5:2 g5:8 |'
         'f5:4 a5:4 d6:8 | e5:4 g5:4 b5:8 | a5:4 c6:4 f5:4 a5:4 | b5:8 d6:4 b5:4',
         'bell2', 'arpup', 'harp12', 'drone', 'none'),
    # rocce: sol misolidio, cammino eroico
    Song('rocks', 8, 16,
         'G F C G G F C Dm  C Dm Em F C Dm F F',
         'g4:2 b4:2 d5:4 g5:4 d5:4 | f5:4 c5:4 a4:4 c5:4 | e5:4 g5:4 c5:2 d5:2 e5:4 | d5:8 b4:4 g4:4 |'
         'g4:2 b4:2 d5:4 g5:4 b5:4 | a5:4 f5:4 c6:4 a5:4 | g5:4 e5:4 c5:4 e5:4 | f5:8 d5:4 a4:4 |'
         'c5:4 e5:4 g5:6 e5:2 | f5:4 a5:4 d5:6 f5:2 | e5:4 g5:4 b5:4 g5:4 | a5:8 f5:4 c5:4 |'
         'e5:4 g5:4 c6:4 g5:4 | a5:4 f5:4 d5:4 f5:4 | c6:6 a5:2 f5:4 a5:4 | a5:8 f5:4 c5:4',
         'lead50', 'arp8', 'harp', 'walk', 'rock'),
    # funghi: do maggiore, saltellante
    Song('shrooms', 7, 16,
         'C Am F G C Am D G  F G Em Am F G C C',
         'c5:2 e5:2 g5:2 e5:2 c6:4 g5:4 | a5:2 c6:2 a5:2 e5:2 c5:4 e5:4 | f5:2 a5:2 c6:2 a5:2 f5:4 c5:4 |'
         'd5:2 g5:2 b5:2 g5:2 d5:8 | e5:2 g5:2 c6:2 g5:2 e5:2 g5:2 c5:4 | a4:2 c5:2 e5:2 a5:2 e5:4 c5:4 |'
         'f#5:2 a5:2 d6:2 a5:2 f#5:4 d5:4 | g5:4 b5:4 g5:2 f5:2 d5:4 |'
         'a5:4 c6:2 a5:2 f5:4 a5:4 | b5:4 d6:2 b5:2 g5:4 b5:4 | g5:2 b5:2 e5:2 g5:2 b4:4 e5:4 |'
         'c6:4 a5:4 e5:4 c5:4 | f5:2 a5:2 c6:2 a5:2 f5:2 a5:2 c6:4 | d6:4 b5:4 g5:4 f5:4 |'
         'e5:4 g5:4 c6:8 | c5:4 r:4 c5:2 r:2 g4:4',
         'lead25', 'arp16', 'harp12', 'bouncy', 'light'),
    # vulcano: mi frigio, incalzante
    Song('volcano', 7, 16,
         'Em F Em Dm Em F G F  Am G F Em Am G F F',
         'e5:2 e5:2 b4:2 e5:2 g5:4 f5:2 e5:2 | f5:2 f5:2 c5:2 f5:2 a5:4 g5:2 f5:2 | e5:4 b4:4 g4:4 b4:4 |'
         'd5:4 f5:4 a5:4 f5:2 d5:2 | e5:2 g5:2 b5:2 g5:2 e5:2 g5:2 b5:4 | c6:4 a5:4 f5:4 a5:4 |'
         'b5:4 g5:4 d5:4 g5:4 | a5:8 f5:4 c5:4 |'
         'a4:4 c5:4 e5:4 a5:4 | g5:4 d5:4 b4:4 d5:4 | c5:4 f5:4 a5:4 c6:4 | b5:8 g5:4 e5:4 |'
         'e5:2 a5:2 c6:2 a5:2 e5:4 c5:4 | d5:2 g5:2 b5:2 g5:2 d5:4 b4:4 | c5:2 f5:2 a5:2 c6:2 a5:4 f5:4 |'
         'a5:8 f5:4 c5:4',
         'lead75', 'counter', 'stab', 'pulse8', 'rock'),
    # cristalli: mi maggiore, scintillante
    Song('crystals', 9, 16,
         'E C#m A B E G#m A B  A B G#m C#m A B E E',
         'b5:4 g#5:4 e5:4 g#5:4 | e5:4 c#6:4 g#5:8 | a5:4 c#6:4 e5:8 | f#5:4 b5:4 d#6:8 |'
         'e5:4 g#5:4 b5:8 | g#5:4 b5:4 d#6:4 b5:4 | c#6:6 b5:2 a5:4 e5:4 | f#5:8 d#5:4 b4:4 |'
         'e5:4 a5:4 c#6:8 | d#6:4 b5:4 f#5:8 | g#5:4 b5:4 d#6:4 b5:4 | c#6:8 g#5:4 e5:4 |'
         'a5:4 c#6:4 e6:8 | d#6:4 b5:4 f#5:4 b5:4 | g#5:4 b5:4 e6:8 | b5:8 g#5:8',
         'bell', 'arp16', 'harp12', 'root_half', 'soft'),
    # rovine: la minore armonica, malinconico
    Song('ruins', 11, 16,
         'Am Dm E Am F Dm E E  Dm Am F E Dm Am E Am',
         'a4:6 b4:2 c5:4 e5:4 | f5:8 d5:4 a4:4 | g#4:6 a4:2 b4:4 e5:4 | c5:8 a4:8 |'
         'a5:6 g5:2 f5:4 c5:4 | d5:4 f5:4 a5:4 f5:4 | g#5:8 b5:4 g#5:4 | e5:12 r:4 |'
         'f5:6 e5:2 d5:4 a5:4 | e5:8 c5:4 a4:4 | c5:4 f5:4 a5:4 c6:4 | b5:8 g#5:4 e5:4 |'
         'd5:6 e5:2 f5:4 d5:4 | c5:6 b4:2 a4:4 e5:4 | g#4:4 b4:4 e5:4 d5:4 | a4:12 r:4',
         'lead25', 'pad', 'pad', 'drone', 'sparse'),
    # --- da qui: castelli e combattimenti ---
    # castello: re minore, marcia epica
    Song('castle', 9, 16,
         'Dm Dm Bb A Dm Gm A A  Gm Dm Bb F Gm Dm A A',
         'd5:6 d5:2 f5:4 a5:4 | a5:6 g5:2 f5:4 d5:4 | d5:4 f5:4 bb5:8 | a5:6 g5:2 e5:4 c#5:4 |'
         'd5:6 d5:2 f5:4 a5:4 | bb5:6 a5:2 g5:4 d5:4 | c#5:4 e5:4 a5:4 g5:4 | a5:8 e5:4 c#5:4 |'
         'g5:4 bb5:4 d6:8 | a5:6 f5:2 d5:8 | f5:4 bb5:4 d6:4 bb5:4 | c6:8 a5:4 f5:4 |'
         'd5:4 g5:4 bb5:4 g5:4 | f5:4 a5:4 d6:4 a5:4 | e5:4 a5:4 c#6:4 a5:4 | e5:8 c#5:4 a4:4',
         'brass', 'arp8', 'harp', 'march', 'march'),
    # re (boss finale): re minore, galoppo
    Song('king', 7, 16,
         'Dm C Bb A Dm C Bb A  Gm A Dm Bb Gm A Bb A',
         'a5:4 d6:4 a5:2 f5:2 d5:4 | g5:4 c6:4 g5:2 e5:2 c5:4 | f5:4 bb5:4 f5:2 d5:2 bb4:4 |'
         'a4:2 c#5:2 e5:2 a5:2 c#6:4 a5:4 | d6:6 c6:2 a5:4 f5:4 | e5:4 g5:4 c6:4 g5:4 |'
         'd6:6 c6:2 bb5:4 f5:4 | e5:2 f5:2 e5:2 d5:2 c#5:8 |'
         'd5:4 g5:4 bb5:4 d6:4 | c#6:6 a5:2 e5:8 | f5:4 a5:4 d6:8 | bb5:6 a5:2 f5:4 d5:4 |'
         'g5:2 bb5:2 d6:2 bb5:2 g5:4 d5:4 | a5:2 c#6:2 e6:2 c#6:2 a5:4 e5:4 | f5:4 bb5:4 d6:4 bb5:4 |'
         'a5:8 e5:4 c#5:4',
         'lead75', 'arp16', 'harp12', 'pulse8', 'gallop'),
    # cavaliere: mi frigio, pesante
    Song('knight', 8, 16,
         'Em F Em Dm Am G F F  C Dm Em Em F G Am F',
         'e5:4 e5:2 f5:2 e5:4 b4:4 | f5:4 f5:2 g5:2 a5:4 c5:4 | g5:4 e5:2 g5:2 b5:4 g5:4 | a5:4 f5:4 d5:8 |'
         'e5:4 a5:4 c6:4 a5:4 | b5:4 g5:4 d5:4 g5:4 | a5:4 c6:4 f5:4 a5:4 | a5:4 g5:4 f5:8 |'
         'c5:4 e5:4 g5:4 c6:4 | d6:6 c6:2 a5:4 f5:4 | e5:2 g5:2 b5:2 e6:2 b5:4 g5:4 | e6:8 b5:8 |'
         'c6:6 a5:2 f5:4 c5:4 | d5:4 g5:4 b5:4 d6:4 | c6:4 a5:4 e5:4 a5:4 | f5:4 a5:4 c6:4 a5:4',
         'brass', 'counter', 'stab', 'march', 'march'),
    # ombra: do minore, misterioso
    Song('shadow', 9, 16,
         'Cm Ab Fm G Cm Ab G G  Fm Cm Ab G Fm Cm Db G',
         'c5:4 eb5:4 g5:8 | ab5:6 g5:2 eb5:4 c5:4 | f5:4 ab5:4 c6:8 | b5:8 g5:4 d5:4 |'
         'g5:4 c6:4 g5:4 eb5:4 | c6:6 bb5:2 ab5:4 eb5:4 | d5:4 g5:4 b5:4 d6:4 | b5:8 d5:4 f5:4 |'
         'f5:6 eb5:2 c5:4 ab4:4 | g4:4 c5:4 eb5:8 | ab4:4 c5:4 eb5:4 ab5:4 | g5:8 b4:4 d5:4 |'
         'c6:6 ab5:2 f5:4 ab5:4 | g5:6 eb5:2 c5:4 g5:4 | f5:4 ab5:4 db6:8 | b5:8 g5:4 d5:4',
         'bell2', 'arp8', 'pad', 'pulse8', 'sparse'),
    # guardiano: la minore, concitato
    Song('guardian', 7, 16,
         'Am Am F G Am Am F E  Dm E Am F Dm E F E',
         'a4:2 c5:2 e5:2 a5:2 e5:2 c5:2 a4:4 | e5:4 a5:4 c6:4 b5:2 a5:2 | f5:2 a5:2 c6:2 a5:2 f5:2 c5:2 f5:4 |'
         'g5:4 b5:4 d6:4 b5:4 | a5:2 e5:2 a5:2 c6:2 e6:4 c6:4 | a5:4 e5:4 c5:4 e5:4 |'
         'c6:4 a5:4 f5:4 a5:4 | g#5:4 b5:4 e5:8 |'
         'd5:4 f5:4 a5:4 d6:4 | b5:4 g#5:4 e5:4 g#5:4 | a5:4 c6:4 e6:8 | c6:4 a5:4 f5:4 a5:4 |'
         'f5:2 a5:2 d6:2 a5:2 f5:4 d5:4 | e5:2 g#5:2 b5:2 g#5:2 e5:4 b4:4 | a5:4 c6:4 a5:4 f5:4 |'
         'g#5:8 e5:4 b4:4',
         'lead50', 'arp16', 'harp12', 'pulse8', 'rock'),
]


def note_index(p):
    i = p - 35                 # NoteTab[1] = C2 (MIDI 36)
    assert 1 <= i <= 72, p
    return i


def encode(events, inst, wave=False):
    """events: [(midi o None, righe)] -> byte"""
    out = [0xA0 | inst]
    cur_len = None
    for p, ln in events:
        while ln > 0:
            n = min(ln, 32)
            ln -= n
            if n != cur_len:
                out.append(0x80 | (n - 1))
                cur_len = n
            out.append(0 if p is None else note_index(p + 12 if wave else p))
            if ln and p is not None:
                p = None       # oltre 32 righe: pausa
    return out


def total(ev):
    return sum(ln for _, ln in ev)


def emit_bytes(lines, bs):
    for i in range(0, len(bs), 16):
        lines.append('    db ' + ', '.join('$%02X' % b for b in bs[i:i + 16]))


def main():
    lines = ['; Generato da tools/gen_music.py: non modificare a mano', '']
    for i, s in enumerate(SONGS):
        lines.append('DEF SONG_%s EQU %d' % (s.name.upper(), i))
    lines.append('DEF SONG_BIOME0 EQU SONG_FOREST')
    lines += SFX_CONSTS
    lines += ['', 'SECTION "Music data", ROMX, BANK[2]', '']
    lines.append('NoteTab:                       ; C2..B7')
    for i in range(1, 73):
        f = 65.406 * 2 ** ((i - 1) / 12)
        x = round(2048 - 131072 / f)
        lines.append('    dw %d' % max(0, min(2047, x)))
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
        mel = parse_melody(s)
        check(s, mel)
        mel = [(p, ln) for p, ln, _, _, _ in mel]
        acc = accomp(s)
        bas = bass(s)
        rows = s.bar * len(s.chords)
        for nm, ev in (('melodia', mel), ('accompagnamento', acc), ('basso', bas)):
            assert total(ev) == rows, (s.name, nm, total(ev), rows)
        nm = s.name.capitalize()
        chans = [encode(acc, INST[s.acc_inst]),
                 encode(mel, INST[s.lead]),
                 encode(bas, INST['wave'], wave=True)]
        lines.append('')
        lines.append('; %s: %d battute da %d righe, %d tick per riga'
                     % (s.name, len(s.chords), s.bar, s.tempo))
        for k, bs in enumerate(chans):
            lines.append('%s_%d:' % (nm, k + 1))
            emit_bytes(lines, bs)
            lines.append('    db $F2')
            lines.append('    dw %s_%d' % (nm, k + 1))
            size += len(bs) + 3
        # percussioni: una battuta (o il passaggio a fine frase) per volta
        lines.append('%s_4:' % nm)
        pat = DRUM_PATTERNS[s.drums]
        if pat is None:
            lines.append('    db $A0, $80 | %d, $00' % (min(rows, 32) - 1))
            lines.append('    db $F2')
            lines.append('    dw %s_4' % nm)
            size += 6
            continue
        for b in range(len(s.chords)):
            lab = '%s_4f' % nm if b % 8 == 7 else '%s_4b' % nm
            lines.append('    db $F0')
            lines.append('    dw %s' % lab)
            size += 3
        lines.append('    db $F2')
        lines.append('    dw %s_4' % nm)
        for lab, bs in (('b', pat[0]), ('f', pat[1])):
            assert len(bs) == s.bar
            lines.append('%s_4%s:' % (nm, lab))
            emit_bytes(lines, [0x80] + bs + [0xF1])
            size += len(bs) + 2
        size += 3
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
