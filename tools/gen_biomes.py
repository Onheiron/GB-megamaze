"""Genera src/biomes.inc dai PNG in gfx/: le 40 tile dei biomi, le piante
nelle quattro stagioni (due fotogrammi ciascuna) e la tabella di hash.

Ogni bioma ha un "muro" alto 10 px (righe -2..7: le prime due sforano nella
tile sopra) e un pavimento 8x8. Colori: 0 prato (grigio chiaro, lascia vedere
gli sprite), 1 bianco, 2 grigio scuro, 3 nero.

Per ogni bioma b si generano:
  T_BFLOOR    + b  pavimento
  T_BFLOOR_OV + b  pavimento (senza decorazioni) + cima del muro di b sotto
  T_BWALL     + b  muro
  T_BWALL_OV  + b  muro con davanti la cima del muro di b sotto

Fogli:
  gfx/biome_floors.png  8x8, i pavimenti dei 10 biomi (ordine di NAMES)
  gfx/biome_walls.png   8x10, i muri dei biomi che non sono piante (STONES)
  gfx/plants.png        8x10, una riga per pianta (PLANTS), 8 colonne:
                        primavera A, B, estate A, B, autunno A, B, inverno A, B
  gfx/giants.png        16x16, albero gigante e fungo gigante, stesse colonne
Nella ROM restano tutte le stagioni (PlantGfx, banco 1); in VRAM c'e' quella
corrente, e i due fotogrammi si alternano (plants.asm).

uso: python3 tools/gen_biomes.py > src/biomes.inc   (lo fa `make`)
"""
import random
from tiles import load, quads, dw

NAMES = ["foresta", "pineta", "deserto", "palude", "neve", "rocce", "funghi", "vulcano",
         "cristalli", "rovine"]
PLANTS = ["foresta", "pineta", "deserto", "palude", "neve", "funghi"]
STONES = [n for n in NAMES if n not in PLANTS]
SETS = 8                    # 4 stagioni x 2 fotogrammi
BASE = 2                    # estate A: quella caricata all'inizio

plants = load('plants', 8, 10, len(PLANTS) * SETS)
walls = {n: plants[i * SETS:(i + 1) * SETS] for i, n in enumerate(PLANTS)}
for n, w in zip(STONES, load('biome_walls', 8, 10, len(STONES))):
    walls[n] = [w] * SETS
floors = dict(zip(NAMES, load('biome_floors', 8, 8, len(NAMES))))
giants = load('giants', 16, 16, 2 * SETS)


def comp(top, under):
    return ''.join(t if t != '0' else u for t, u in zip(top, under))


def three(wall):
    """muro 8x10 -> pavimento + cima, muro, muro + cima"""
    return (["00000000"] * 6 + wall[0:2], wall[2:10],
            wall[2:8] + [comp(wall[k], wall[8 + k]) for k in range(2)])


def main():
    lines = ["; Generato da tools/gen_biomes.py (da gfx/*.png): non modificare a mano.", "",
             "DEF PLANT_SET EQU %d     ; byte di una stagione/fotogramma" % ((len(PLANTS) * 3 + 8) * 16),
             "DEF NUM_PLANTS EQU %d" % len(PLANTS), "",
             "; nel banco 3: si copiano a LCD spento, o nel VBlank con CopyTilesB3",
             'SECTION "Biome tiles", ROMX, BANK[3]', "BiomeTiles:"]
    for i, n in enumerate(NAMES):
        lines += dw(floors[n], "pavimento %d: %s" % (i, n))
    for k in range(3):
        what = ("pavimento + cima del muro sotto", "muro", "muro + cima del muro sotto")[k]
        for i, n in enumerate(NAMES):
            lines += dw(three(walls[n][BASE])[k], "%s %d: %s" % (what, i, n))
    lines += [".end", "",
              "; Le piante: per ogni stagione e fotogramma, le tre tile di ogni pianta",
              "; (pavimento + cima, muro, muro + cima) e poi i due giganti (4 tile)",
              "PlantGfx:"]
    for s in range(SETS):
        lines.append("    ; %s %s" % (("primavera", "estate", "autunno", "inverno")[s // 2], "AB"[s % 2]))
        for n in PLANTS:
            for k, t in enumerate(three(walls[n][s])):
                lines += dw(t, "%s %d" % (n, k) if k == 0 else None)
        for g in range(2):
            for q in quads(giants[g * SETS + s]):
                lines += dw(q)
    lines += [".end", "",
              "; i biomi che sono piante (indici in NAMES)",
              'SECTION "Plant biomes", ROM0',
              "PlantBiomes: db " + ", ".join(str(NAMES.index(n)) for n in PLANTS), "",
              "; Permutazione casuale (hash di Pearson) per mescolare i bordi dei biomi",
              'SECTION "Perm table", ROM0, ALIGN[8]', "PermTable:"]
    perm = list(range(256))
    random.Random(1234).shuffle(perm)
    for k in range(0, 256, 16):
        lines.append("    db " + ", ".join("$%02X" % v for v in perm[k:k + 16]))
    print("\n".join(lines))


if __name__ == "__main__":
    main()
