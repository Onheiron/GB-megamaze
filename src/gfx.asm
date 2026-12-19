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

BGTilesGfx:
    ; 0: pavimento
    ds 16, 0
    ; 1: (muro grezzo, mai mostrato)
    ds 16, 0
    ; 2: cancello aperto (grata alzata)
    dw `33333333
    dw `32323232
    dw `03030303
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    ; 3, 4, 5: acqua e lava grezze, mai mostrate
    ds 48, 0
    ; 6: nero
    ds 16, $FF
    ; 7: cuore pieno (su nero)
    dw `33333333
    dw `33113113
    dw `31111111
    dw `31111111
    dw `33111113
    dw `33311133
    dw `33331333
    dw `33333333
    ; 8: cuore vuoto
    dw `33333333
    dw `33223223
    dw `32222222
    dw `32222222
    dw `33222223
    dw `33322233
    dw `33332333
    dw `33333333
    ; 9: mezzo cuore
    dw `33333333
    dw `33113223
    dw `31111222
    dw `31111222
    dw `33111223
    dw `33311233
    dw `33331333
    dw `33333333
.end

SpriteGfx:
    ; 96: traguardo (stella)
    dw `00033000
    dw `00311300
    dw `33311333
    dw `31111113
    dw `03111130
    dw `03133130
    dw `33300333
    dw `00000000
    ; 97: marcatore mappa
    dw `00000000
    dw `00000000
    dw `00333300
    dw `00311300
    dw `00311300
    dw `00333300
    dw `00000000
    dw `00000000
    ; 98: chiave
    dw `00000000
    dw `03330000
    dw `31113333
    dw `31313111
    dw `31113333
    dw `03330313
    dw `00000303
    dw `00000000
    ; 99: spada orizzontale
    dw `00000000
    dw `00000000
    dw `30333330
    dw `33111113
    dw `30333330
    dw `00000000
    dw `00000000
    dw `00000000
    ; 100: spada verticale
    dw `00030000
    dw `00313000
    dw `00313000
    dw `00313000
    dw `00313000
    dw `03333300
    dw `00030000
    dw `00000000
    ; 101: diavoletto A
    dw `03000030
    dw `03300330
    dw `03333330
    dw `33133133
    dw `33333333
    dw `03311330
    dw `00333300
    dw `03300330
    ; 102: diavoletto B (schiacciato)
    dw `00000000
    dw `03000030
    dw `03300330
    dw `33333333
    dw `33133133
    dw `33311333
    dw `03333330
    dw `33000033
    ; 103: nuvoletta
    dw `10000001
    dw `01011010
    dw `00122100
    dw `01200210
    dw `01200210
    dw `00122100
    dw `01011010
    dw `10000001
    ; 104: omino di fronte, fermo
    dw `00333300
    dw `03333330
    dw `01311310
    dw `00111100
    dw `03333330
    dw `13333331
    dw `00200200
    dw `03300330
    ; 105: omino di fronte, passo (specchiato = l'altro piede)
    dw `00333300
    dw `03333330
    dw `01311310
    dw `00111100
    dw `03333330
    dw `03333331
    dw `00200200
    dw `00000330
    ; 106: omino di spalle, fermo
    dw `00333300
    dw `03333330
    dw `03333330
    dw `00333300
    dw `03333330
    dw `13333331
    dw `00200200
    dw `03300330
    ; 107: omino di spalle, passo
    dw `00333300
    dw `03333330
    dw `03333330
    dw `00333300
    dw `03333330
    dw `03333331
    dw `00200200
    dw `00000330
    ; 108: omino di lato (verso destra), fermo
    dw `00333300
    dw `03333330
    dw `00331310
    dw `00011100
    dw `00333300
    dw `00331300
    dw `00022000
    dw `00033300
    ; 109: omino di lato, passo
    dw `00333300
    dw `03333330
    dw `00331310
    dw `00011100
    dw `00333300
    dw `03333310
    dw `00200200
    dw `03000033
    ; 110: castello (mappa del mondo)
    dw `00000000
    dw `03030300
    dw `03333300
    dw `03111300
    dw `03131300
    dw `03333300
    dw `00000000
    dw `00000000
    ; 111: castello gia' conquistato (poi 112: cursore)
    dw `00000000
    dw `03030300
    dw `03333300
    dw `03333300
    dw `03333300
    dw `03333300
    dw `00000000
    dw `00000000
    ; 112: cursore
    dw `33000033
    dw `30000003
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `30000003
    dw `33000033
.end

Font:
    ; 32 ' '
    ds 8, 0
    ; 33 '!'
    db %00011000, %00011000, %00011000, %00011000, %00011000, %00000000, %00011000, %00000000
    ; 34..42 non usati
    ds 8 * 9, 0
    ; 43 '+'
    db %00000000, %00011000, %00011000, %01111110, %00011000, %00011000, %00000000, %00000000
    ; 44 ','
    db %00000000, %00000000, %00000000, %00000000, %00000000, %00011000, %00011000, %00110000
    ; 45 '-'
    db %00000000, %00000000, %00000000, %01111110, %00000000, %00000000, %00000000, %00000000
    ; 46 '.'
    db %00000000, %00000000, %00000000, %00000000, %00000000, %00011000, %00011000, %00000000
    ; 47 '/'
    db %00000110, %00001100, %00011000, %00110000, %01100000, %11000000, %00000000, %00000000
    ; 48 '0'
    db %00111100, %01100110, %01101110, %01110110, %01100110, %01100110, %00111100, %00000000
    ; '1'
    db %00011000, %00111000, %00011000, %00011000, %00011000, %00011000, %01111110, %00000000
    ; '2'
    db %00111100, %01100110, %00000110, %00001100, %00110000, %01100000, %01111110, %00000000
    ; '3'
    db %00111100, %01100110, %00000110, %00011100, %00000110, %01100110, %00111100, %00000000
    ; '4'
    db %00001100, %00011100, %00111100, %01101100, %01111110, %00001100, %00001100, %00000000
    ; '5'
    db %01111110, %01100000, %01111100, %00000110, %00000110, %01100110, %00111100, %00000000
    ; '6'
    db %00111100, %01100000, %01111100, %01100110, %01100110, %01100110, %00111100, %00000000
    ; '7'
    db %01111110, %00000110, %00001100, %00011000, %00110000, %00110000, %00110000, %00000000
    ; '8'
    db %00111100, %01100110, %01100110, %00111100, %01100110, %01100110, %00111100, %00000000
    ; '9'
    db %00111100, %01100110, %01100110, %00111110, %00000110, %00001100, %00111000, %00000000
    ; 58 ':'
    db %00000000, %00011000, %00011000, %00000000, %00011000, %00011000, %00000000, %00000000
    ; 59..61 non usati
    ds 8 * 3, 0
    ; 62 '>'
    db %01100000, %00110000, %00011000, %00001100, %00011000, %00110000, %01100000, %00000000
    ; 63, 64 non usati
    ds 8 * 2, 0
    ; 65 'A'
    db %00011000, %00111100, %01100110, %01100110, %01111110, %01100110, %01100110, %00000000
    ; 'B'
    db %01111100, %01100110, %01100110, %01111100, %01100110, %01100110, %01111100, %00000000
    ; 'C'
    db %00111100, %01100110, %01100000, %01100000, %01100000, %01100110, %00111100, %00000000
    ; 'D'
    db %01111000, %01101100, %01100110, %01100110, %01100110, %01101100, %01111000, %00000000
    ; 'E'
    db %01111110, %01100000, %01100000, %01111100, %01100000, %01100000, %01111110, %00000000
    ; 'F'
    db %01111110, %01100000, %01100000, %01111100, %01100000, %01100000, %01100000, %00000000
    ; 'G'
    db %00111100, %01100110, %01100000, %01101110, %01100110, %01100110, %00111110, %00000000
    ; 'H'
    db %01100110, %01100110, %01100110, %01111110, %01100110, %01100110, %01100110, %00000000
    ; 'I'
    db %00111100, %00011000, %00011000, %00011000, %00011000, %00011000, %00111100, %00000000
    ; 'J'
    db %00011110, %00001100, %00001100, %00001100, %01101100, %01101100, %00111000, %00000000
    ; 'K'
    db %01100110, %01101100, %01111000, %01110000, %01111000, %01101100, %01100110, %00000000
    ; 'L'
    db %01100000, %01100000, %01100000, %01100000, %01100000, %01100000, %01111110, %00000000
    ; 'M'
    db %01100011, %01110111, %01111111, %01101011, %01100011, %01100011, %01100011, %00000000
    ; 'N'
    db %01100110, %01110110, %01111110, %01111110, %01101110, %01100110, %01100110, %00000000
    ; 'O'
    db %00111100, %01100110, %01100110, %01100110, %01100110, %01100110, %00111100, %00000000
    ; 'P'
    db %01111100, %01100110, %01100110, %01111100, %01100000, %01100000, %01100000, %00000000
    ; 'Q'
    db %00111100, %01100110, %01100110, %01100110, %01101110, %00111100, %00000110, %00000000
    ; 'R'
    db %01111100, %01100110, %01100110, %01111100, %01111000, %01101100, %01100110, %00000000
    ; 'S'
    db %00111100, %01100110, %01100000, %00111100, %00000110, %01100110, %00111100, %00000000
    ; 'T'
    db %01111110, %00011000, %00011000, %00011000, %00011000, %00011000, %00011000, %00000000
    ; 'U'
    db %01100110, %01100110, %01100110, %01100110, %01100110, %01100110, %00111100, %00000000
    ; 'V'
    db %01100110, %01100110, %01100110, %01100110, %01100110, %00111100, %00011000, %00000000
    ; 'W'
    db %01100011, %01100011, %01100011, %01101011, %01111111, %01110111, %01100011, %00000000
    ; 'X'
    db %01100110, %01100110, %00111100, %00011000, %00111100, %01100110, %01100110, %00000000
    ; 'Y'
    db %01100110, %01100110, %01100110, %00111100, %00011000, %00011000, %00011000, %00000000
    ; 'Z'
    db %01111110, %00000110, %00001100, %00011000, %00110000, %01100000, %01111110, %00000000
.end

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
    jp Memcpy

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
