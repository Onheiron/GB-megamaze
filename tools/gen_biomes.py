"""Genera src/biomes.inc dai PNG in gfx/: le 40 tile dei biomi e la tabella di hash.

Ogni bioma ha un "muro" alto 10 px (righe -2..7: le prime due sforano nella
tile sopra) e un pavimento 8x8. Colori: 0 prato (grigio chiaro, lascia vedere
gli sprite), 1 bianco, 2 grigio scuro, 3 nero.

Per ogni bioma b si generano:
  T_BFLOOR    + b  pavimento
  T_BFLOOR_OV + b  pavimento (senza decorazioni) + cima del muro di b sotto
  T_BWALL     + b  muro
  T_BWALL_OV  + b  muro con davanti la cima del muro di b sotto

Fogli: gfx/biome_walls.png (celle 8x10, un muro per bioma) e
gfx/biome_floors.png (celle 8x8), nell'ordine di NAMES.

uso: python3 tools/gen_biomes.py > src/biomes.inc   (lo fa `make`)
"""
import random
from tiles import load

NAMES = ["foresta", "pineta", "deserto", "palude", "neve", "rocce", "funghi", "vulcano",
         "cristalli", "rovine"]
BIOMES = list(zip(NAMES, load('biome_walls', 8, 10, len(NAMES)),
                  load('biome_floors', 8, 8, len(NAMES))))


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
