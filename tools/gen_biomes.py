"""Genera src/biomes.inc: le 40 tile dei biomi e la tabella di hash.

Ogni bioma ha un "muro" alto 10 px (righe -2..7: le prime due sforano nella
tile sopra) e un pavimento 8x8. Colori: 0 prato (grigio chiaro, lascia vedere
gli sprite), 1 bianco, 2 grigio scuro, 3 nero.

Per ogni bioma b si generano:
  T_BFLOOR    + b  pavimento
  T_BFLOOR_OV + b  pavimento (senza decorazioni) + cima del muro di b sotto
  T_BWALL     + b  muro
  T_BWALL_OV  + b  muro con davanti la cima del muro di b sotto

uso: python3 tools/gen_biomes.py > src/biomes.inc
"""
import random

BIOMES = [
    ("foresta", [
        "00333300", "03112230",
        "31122223", "31222223", "32222223", "03222330",
        "00333300", "00032000", "00032000", "00333300"],
     ["00000000"] * 8),
    ("pineta", [
        "00033000", "00322300",
        "03222230", "00322300", "03222230", "32222223",
        "33333333", "00032000", "00032000", "00333300"],
     ["00000000", "00000000", "00000000", "00000020", "00000000",
      "00200000", "00000000", "00000000"]),
    ("deserto", [
        "00033000", "00322300",
        "30322303", "32322323", "32322323", "03222230",
        "00322300", "00322300", "00322300", "03333330"],
     ["00000000", "00000200", "00000000", "02000000", "00000000",
      "00000020", "00000000", "00200000"]),
    ("palude", [
        "03000030", "30300303",
        "03033030", "00333300", "00033000", "00033000",
        "00332300", "00332300", "03322330", "33222233"],
     ["00000000", "00000000", "00000110", "00000000", "01100000",
      "00000000", "00001100", "00000000"]),
    ("neve", [
        "00033000", "00311300",
        "03111130", "03122130", "31111113", "31222213",
        "33333333", "00032000", "00032000", "00333300"],
     ["00000000", "00100000", "00000000", "00000010", "00000000",
      "00010000", "00000000", "01000000"]),
    ("rocce", [
        "00003300", "00031230",
        "00312223", "03122223", "31222223", "31222233",
        "32222223", "32223223", "32232223", "33333333"],
     ["00000000", "00000000", "00000000", "00000000", "00002000",
      "00000000", "02000000", "00000000"]),
    ("funghi", [
        "00333300", "03112130",
        "31121113", "31111123", "33333333", "00311300",
        "00311300", "00311300", "00311300", "03333330"],
     ["00000000", "00000000", "00000000", "00010000", "00131000",
      "00000000", "00000000", "00000000"]),
    ("vulcano", [
        "00030000", "00333000",
        "03331300", "33313330", "33133333", "31333133",
        "33331333", "33313333", "33333133", "33333333"],
     ["00000000", "00000300", "00000000", "00000000", "03000000",
      "00000000", "00000030", "00000000"]),
    ("cristalli", [
        "00030000", "00313030",
        "03113313", "03113131", "31113131", "31131113",
        "31131113", "31131113", "33333333", "03222230"],
     ["00000000", "00000000", "00010000", "00000000", "00000000",
      "00000001", "00000000", "00000000"]),
    ("rovine", [
        "33333333", "31111113",
        "03333330", "03121230", "03121230", "03121230",
        "03121230", "03121230", "33333333", "31111113"],
     ["00000000", "00000000", "00000002", "00000020", "00000200",
      "00000000", "00000000", "00000000"]),
]


def comp(top, under):
    return ''.join(t if t != '0' else u for t, u in zip(top, under))


def tile(rows, comment):
    out = ["    ; " + comment]
    out += ["    dw `" + r for r in rows]
    return out


def main():
    for name, wall, floor in BIOMES:
        assert len(wall) == 10 and len(floor) == 8, name
        assert all(len(r) == 8 for r in wall + floor), name
    lines = ["; Generato da tools/gen_biomes.py: non modificare a mano.", "",
             "BiomeTiles:"]
    for i, (name, wall, floor) in enumerate(BIOMES):
        lines += tile(floor, "pavimento %d: %s" % (i, name))
    for i, (name, wall, floor) in enumerate(BIOMES):
        lines += tile(["00000000"] * 6 + wall[0:2], "pavimento + cima del muro sotto %d: %s" % (i, name))
    for i, (name, wall, floor) in enumerate(BIOMES):
        lines += tile(wall[2:10], "muro %d: %s" % (i, name))
    for i, (name, wall, floor) in enumerate(BIOMES):
        rows = wall[2:8] + [comp(wall[k], wall[8 + k]) for k in range(2)]
        lines += tile(rows, "muro + cima del muro sotto %d: %s" % (i, name))
    lines += [".end", "",
              "; Permutazione casuale (hash di Pearson) per mescolare i bordi dei biomi",
              'SECTION "Perm table", ROM0, ALIGN[8]', "PermTable:"]
    perm = list(range(256))
    random.Random(1234).shuffle(perm)
    for k in range(0, 256, 16):
        lines.append("    db " + ", ".join("$%02X" % v for v in perm[k:k + 16]))
    print("\n".join(lines))


if __name__ == "__main__":
    main()
