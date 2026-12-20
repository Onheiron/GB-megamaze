; =============================================================================
; gfx.asm - grafica: tile 2bpp di gioco e font 1bpp (indice tile = codice ASCII)
; =============================================================================

DEF T_FLOOR     EQU 0   ; vuoto (sfondo delle schermate di testo, pavimento grezzo)
DEF RAW_WALL    EQU 1   ; muro "grezzo" durante il disegno della stanza
DEF T_GATE_OPEN EQU 2   ; cancello aperto (calpestabile)
DEF RAW_WATER   EQU 3   ; acqua "grezza" durante il disegno della stanza
DEF RAW_TWATER  EQU 4   ; acqua "grezza" di un terreno (terrain.asm)
DEF RAW_TLAVA   EQU 5   ; lava "grezza" di un terreno
DEF T_BLACK     EQU 6   ; sfondo fuori dalla stanza
DEF T_HEART     EQU 7   ; cuore pieno (HUD)
DEF T_HEART_E   EQU 8   ; cuore vuoto (HUD)
DEF T_HEART_H   EQU 9   ; mezzo cuore (HUD)
DEF T_GAME      EQU 10  ; prima tile del set di gioco (10..127, src/gametiles)
DEF T_MAP       EQU 16  ; 16 tile "a muri sottili" per le mappe (16 + muri)
DEF T_FONT      EQU 32  ; font da ASCII 32 (' ') a 90 ('Z')
DEF T_FOG       EQU 91  ; nebbia: stanza mai visitata (set testo)
DEF T_STAR      EQU 96  ; --- sprite ---
DEF T_MARK      EQU 97
DEF T_KEY       EQU 98
DEF T_SWORD_H   EQU 99  ; spada verso destra (specchiata: sinistra)
DEF T_SWORD_V   EQU 100 ; spada verso l'alto (capovolta: basso)
DEF T_DEVIL     EQU 101 ; diavoletto: 101, 102 = due fotogrammi
DEF T_POOF      EQU 103 ; nuvoletta quando muore
DEF T_MAN       EQU 104 ; omino: 104..109 = giu', su, lato (ognuno: fermo, passo)
DEF T_CASTLE_S  EQU 110 ; castello sulla mappa del mondo (111: conquistato)
DEF T_CURSOR    EQU 112 ; cursore della mappa del mondo (sprite)
DEF T_MAPC      EQU 112 ; tile mappa delle stanze di castello (112 + muri)
DEF FONT_INV    EQU 128 ; offset del font invertito (HUD): tile 160..214 (' '..'V')
DEF FONT_INV_END EQU "V"
DEF T_BFLOOR    EQU 216 ; --- biomi (src/biomes.inc): 4 gruppi da 10 ---
DEF T_BFLOOR_OV EQU 226 ; pavimento + cima del muro (del bioma) sotto
DEF T_BWALL     EQU 236
DEF T_BWALL_OV  EQU 246 ; muro + cima del muro (stesso bioma) sotto

; Classi di tile per collisioni e test (TileClassTable)
DEF TC_FLOOR     EQU 0
DEF TC_GATE_OPEN EQU 1
DEF TC_WALL      EQU 2
DEF TC_GATE      EQU 3
DEF TC_SOLID     EQU 4
DEF TC_WATER     EQU 5   ; terreni (terrain.asm): classe = TC_WATER + terreno
DEF TC_LAVA      EQU 6
DEF TC_ICE       EQU 7
DEF TC_CHASM     EQU 8
DEF TC_SAND      EQU 9
DEF TC_BOLT      EQU 10
DEF TC_SHADOW    EQU 11
DEF TC_THORN     EQU 12
DEF TC_SWAMP     EQU 13

; I muri dei biomi sono pensati alti 10 px: la cima sfora di 2 px nella tile
; sopra. Le varianti _OV sono composte cosi': il muro piu' in basso sta davanti.
; RenderScreen sceglie la variante guardando la tile sottostante.

SECTION "Graphics vars", WRAM0
wMapFill: ds 1

SECTION "Graphics", ROM0

INCLUDE "sprites.inc"   ; tile base, sprite e font: da gfx/*.png (tools/gen_sprites.py)

; Genera a runtime le tile delle mappe: indice = base + maschera dei MURI
; (bit0 N, bit1 E, bit2 S, bit3 W), disegnati come linee sui bordi.
; de = destinazione, a = piano basso dell'interno ($00 = vuoto, $FF = bianco)
GenMapTiles:
    ld [wMapFill], a
    ld c, 0
.tile
    ld b, 0
.row
    ld h, 0
    ld a, b
    and a
    jr nz, .notTop
    bit 0, c
    jr z, .notTop
    ld h, $FF
.notTop
    ld a, b
    cp 7
    jr nz, .notBot
    bit 2, c
    jr z, .notBot
    ld h, $FF
.notBot
    bit 3, c
    jr z, .noW
    ld a, h
    or $80
    ld h, a
.noW
    bit 1, c
    jr z, .noE
    ld a, h
    or $01
    ld h, a
.noE
    ld a, [wMapFill]
    or h
    ld [de], a
    inc de
    ld a, h
    ld [de], a
    inc de
    inc b
    ld a, b
    cp 8
    jr nz, .row
    inc c
    ld a, c
    cp 16
    jr nz, .tile
    ret

LoadGraphics:
    ; tile BG di base (0..9), comuni ai due set
    ld hl, BGTilesGfx
    ld de, _BGLO
    ld bc, BGTilesGfx.end - BGTilesGfx
    call Memcpy
    ; sprite: regione $8000-$87FF, separata dalle tile BG basse
    ld hl, SpriteGfx
    ld de, _VRAM + T_STAR * 16
    ld bc, SpriteGfx.end - SpriteGfx
    call Memcpy
    ; nemici e boss: sprite 0..
    ld hl, EnemyGfx
    ld de, _VRAM
    ld bc, EnemyGfx.end - EnemyGfx
    call Memcpy
    ; tile alte (128..255), condivise: font invertito dell'HUD e biomi
    ld hl, BiomeTiles
    ld de, _VRAM + T_BFLOOR * 16
    ld bc, BiomeTiles.end - BiomeTiles
    call Memcpy
    ld hl, Font
    ld de, _VRAM + (T_FONT + FONT_INV) * 16
    ld bc, (FONT_INV_END - " " + 1) * 8
    call Copy1bppInv
    jp LoadTextTiles

; Set "testo" nelle tile BG 10..127: tile delle mappe e font. Per titolo,
; mappe, vittoria. Da chiamare a LCD spento.
LoadTextTiles:
    ld de, _BGLO + T_MAP * 16
    xor a
    call GenMapTiles
    ld de, _BGLO + T_MAPC * 16
    ld a, $FF               ; stanze di castello: interno bianco
    call GenMapTiles
    ld hl, FogTile
    ld de, _BGLO + T_FOG * 16
    ld bc, 16
    call Memcpy
    ld hl, Font
    ld de, _BGLO + T_FONT * 16
    ld bc, Font.end - Font
    jp Copy1bpp

FogTile:
    REPT 4
    dw `23232323
    dw `32323232
    ENDR

; Set "gioco" nelle tile BG 10..127 (acqua, ponti, forzieri...). LCD spento.
LoadGameTiles:
    ld hl, GameTilesGfx
    ld de, _BGLO + T_GAME * 16
    ld bc, GameTilesGfx.end - GameTilesGfx
    call Memcpy
    jp PlantsAll                ; piante e giganti della stagione

Copy1bppInv:                ; come Copy1bpp ma con i colori invertiti
    ld a, [hl+]
    cpl
    ld [de], a
    inc de
    ld [de], a
    inc de
    dec bc
    ld a, b
    or c
    jr nz, Copy1bppInv
    ret

INCLUDE "biomes.inc"

INCLUDE "gametiles.inc"
    ASSERT GameTilesGfx.end > GameTilesGfx   ; Memcpy con bc = 0 copierebbe 64 KB

; Classe di ogni tile (indice = tile)
SECTION "Tile classes", ROM0, ALIGN[8]
TileClassTable:
FOR I, 256
    IF I == T_GATE_OPEN
        db TC_GATE_OPEN
    ELIF I == T_FLOOR || I == T_BRIDGE_H || I == T_BRIDGE_V || (I >= T_BFLOOR && I < T_BWALL)
        db TC_FLOOR
    ELIF I >= T_BWALL || I == T_BOULDER || I == T_CHEST || I == T_CHEST_OPEN || (I >= T_BIGTREE && I < T_BIGSHROOM + 4) || (I >= T_SHRINE && I <= T_TELE_ON)
        db TC_WALL
    ELIF I == RAW_WATER || I == RAW_TWATER || (I >= T_WATER && I < T_WATER + 16)
        db TC_WATER
    ELIF I == RAW_TLAVA || (I >= T_LAVA && I < T_LAVA + 16)
        db TC_LAVA
    ELIF I == T_TICE
        db TC_ICE
    ELIF I == T_TCHASM
        db TC_CHASM
    ELIF I == T_TSAND || I == T_THAZE
        db TC_SAND
    ELIF I == T_TBOLT
        db TC_BOLT
    ELIF I == T_TSHADOW
        db TC_SHADOW
    ELIF I == T_TTHORN
        db TC_THORN
    ELIF I == T_TSWAMP
        db TC_SWAMP
    ELSE
        db TC_SOLID
    ENDC
ENDR

SECTION "Tile class code", ROM0
; a = tile -> a = classe (TC_*)
TileClass:
    push hl
    ld h, HIGH(TileClassTable)
    ld l, a
    ld a, [hl]
    pop hl
    ret
