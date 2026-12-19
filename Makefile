# Richiede RGBDS (https://rgbds.gbdev.io) nel PATH, oppure RGBDS=/percorso/
RGBDS ?=
ASM  := $(RGBDS)rgbasm
LINK := $(RGBDS)rgblink
FIX  := $(RGBDS)rgbfix

ROM := megamaze.gb

all: $(ROM)

build/main.o: src/*.asm src/*.inc
	@mkdir -p build
	$(ASM) -Wall -I src -o $@ src/main.asm

$(ROM): build/main.o
	$(LINK) -n $(ROM:.gb=.sym) -m $(ROM:.gb=.map) -o $@ $<
	$(FIX) -v -p 0xFF -m MBC1+RAM+BATTERY -r 2 -t MEGAMAZE $@

clean:
	rm -rf build $(ROM) $(ROM:.gb=.sym) $(ROM:.gb=.map)

.PHONY: all clean
