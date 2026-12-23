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

GEN := src/enemies.inc src/gametiles.inc src/biomes.inc src/sprites.inc src/title.inc

src/enemies.inc: $(wildcard gfx/nemici/*.png gfx/guardiani/*.png gfx/oggetti/*.png gfx/boss/*.png)
src/gametiles.inc: $(wildcard gfx/tiles/*.png gfx/tiles/terreni/*.png gfx/biomi/giganti/*/*.png)
src/biomes.inc: $(wildcard gfx/biomi/*/*.png gfx/biomi/*/*/*.png)
src/title.inc: gfx/titolo.png
src/sprites.inc: $(wildcard gfx/hud/*.png gfx/sprites/*.png gfx/armi/*.png gfx/magia/*.png gfx/magia/icone/*.png gfx/razze/*/*.png) gfx/font.png
$(GEN): src/%.inc: tools/gen_%.py tools/tiles.py
	$(PYTHON) $< > $@.tmp && mv $@.tmp $@

# musica ed effetti sonori (tools/gen_music.py)
src/music.inc: tools/gen_music.py
	$(PYTHON) $< > $@.tmp && mv $@.tmp $@

build/main.o: src/*.asm $(GEN) src/music.inc src/hardware.inc
	@mkdir -p build
	$(ASM) -Wall -I src -o $@ src/main.asm

$(ROM): build/main.o
	$(LINK) -n $(ROM:.gb=.sym) -m $(ROM:.gb=.map) -o $@ $<
	$(FIX) -v -p 0xFF -m MBC1+RAM+BATTERY -r 2 -t MEGAMAZE $@

# prova del font proporzionale: un'altra ROM, megamaze_prop.gb
PROPROM := megamaze_prop.gb
prop: $(PROPROM)

src/propfont.inc: tools/gen_propfont.py tools/tiles.py gfx/font.png
	$(PYTHON) $< > $@.tmp && mv $@.tmp $@

build/main_prop.o: src/*.asm $(GEN) src/music.inc src/hardware.inc src/propfont.inc
	@mkdir -p build
	$(ASM) -Wall -DPROP -I src -o $@ src/main.asm

$(PROPROM): build/main_prop.o
	$(LINK) -n $(PROPROM:.gb=.sym) -m $(PROPROM:.gb=.map) -o $@ $<
	$(FIX) -v -p 0xFF -m MBC1+RAM+BATTERY -r 2 -t MEGAMAZE $@

clean:
	rm -rf build $(ROM) $(ROM:.gb=.sym) $(ROM:.gb=.map) $(PROPROM) $(PROPROM:.gb=.sym) $(PROPROM:.gb=.map)

.PHONY: all clean prop
