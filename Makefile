# Richiede RGBDS (https://rgbds.gbdev.io) nel PATH, oppure RGBDS=/percorso/
RGBDS ?=
ASM  := $(RGBDS)rgbasm
LINK := $(RGBDS)rgblink
FIX  := $(RGBDS)rgbfix
# La grafica sta nei PNG di gfx/: gli script di tools/ la convertono in
# src/*.inc (serve Python 3 con Pillow: pip install pillow)
PYTHON ?= python3

ROM := megamaze.gb

all: $(ROM)

GEN := src/enemies.inc src/gametiles.inc src/biomes.inc src/sprites.inc

src/enemies.inc: gfx/enemies.png gfx/guardians.png gfx/items.png gfx/bosses.png gfx/boss_shots.png
src/gametiles.inc: gfx/tiles.png gfx/giants.png
src/biomes.inc: gfx/biome_walls.png gfx/biome_floors.png gfx/plants.png gfx/giants.png
src/sprites.inc: gfx/hud.png gfx/sprites.png gfx/font.png
$(GEN): src/%.inc: tools/gen_%.py tools/tiles.py
	$(PYTHON) $< > $@.tmp && mv $@.tmp $@

build/main.o: src/*.asm $(GEN) src/hardware.inc
	@mkdir -p build
	$(ASM) -Wall -I src -o $@ src/main.asm

$(ROM): build/main.o
	$(LINK) -n $(ROM:.gb=.sym) -m $(ROM:.gb=.map) -o $@ $<
	$(FIX) -v -p 0xFF -m MBC1+RAM+BATTERY -r 2 -t MEGAMAZE $@

clean:
	rm -rf build $(ROM) $(ROM:.gb=.sym) $(ROM:.gb=.map)

.PHONY: all clean
