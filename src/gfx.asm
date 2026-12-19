; =============================================================================
; gfx.asm - grafica: tile 2bpp di gioco e font 1bpp (indice tile = codice ASCII)
; =============================================================================

DEF T_FLOOR     EQU 0   ; pavimento (colore 0: lascia vedere gli sprite "dietro")
DEF T_FLOOR_OV  EQU 1   ; pavimento + cima della chioma dell'albero sotto
DEF T_GATE_OPEN EQU 2   ; cancello aperto (calpestabile)
DEF T_TREE      EQU 3   ; albero. Da qui in su le tile sono solide
DEF T_TREE_OV   EQU 4   ; albero + chioma dell'albero sotto davanti al tronco
DEF T_GATE      EQU 5   ; cancello chiuso
DEF T_BLACK     EQU 6   ; sfondo fuori dalla stanza
DEF T_HEART     EQU 7   ; cuore pieno (HUD)
DEF T_HEART_E   EQU 8   ; cuore vuoto (HUD)
DEF T_MAP       EQU 16  ; 16 tile "a muri sottili" per le mappe (16 + muri)
DEF T_FONT      EQU 32  ; font da ASCII 32 (' ') a 90 ('Z')
DEF T_STAR      EQU 96  ; --- sprite ---
DEF T_MARK      EQU 97
DEF T_KEY       EQU 98
DEF T_SWORD_H   EQU 99  ; spada verso destra (specchiata: sinistra)
DEF T_SWORD_V   EQU 100 ; spada verso l'alto (capovolta: basso)
DEF T_DEVIL     EQU 101 ; diavoletto: 101, 102 = due fotogrammi
DEF T_POOF      EQU 103 ; nuvoletta quando muore
DEF T_MAN       EQU 104 ; omino: 104..109 = giu', su, lato (ognuno: fermo, passo)
DEF T_MAPC      EQU 112 ; tile mappa delle stanze di castello (112 + muri)
DEF FONT_INV    EQU 128 ; offset del font invertito (HUD): tile 160..218

; L'albero e' pensato alto 10 px: la chioma sfora di 2 px nella tile sopra.
; Le varianti _OV sono composte cosi': l'albero piu' in basso sta davanti.
; RenderScreen sceglie la variante guardando la tile sottostante.

SECTION "Graphics vars", WRAM0
wMapFill: ds 1

SECTION "Graphics", ROM0

BGTilesGfx:
    ; 0: pavimento
    ds 16, 0
    ; 1: pavimento con la cima della chioma dell'albero sotto
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00333300
    dw `03112230
    ; 2: cancello aperto (grata alzata)
    dw `33333333
    dw `32323232
    dw `03030303
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    ; 3: albero
    dw `31122223
    dw `31222223
    dw `32222223
    dw `03222330
    dw `00333300
    dw `00032000
    dw `00032000
    dw `00333300
    ; 4: albero con davanti la chioma dell'albero sotto
    dw `31122223
    dw `31222223
    dw `32222223
    dw `03222330
    dw `00333300
    dw `00032000
    dw `00333300
    dw `03112230
    ; 5: cancello chiuso
    dw `33333333
    dw `32323232
    dw `32323232
    dw `33333333
    dw `32313232
    dw `32333232
    dw `33333333
    dw `32323232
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
.end

Font:
    ; 32 ' '
    ds 8, 0
    ; 33 '!'
    db %00011000, %00011000, %00011000, %00011000, %00011000, %00000000, %00011000, %00000000
    ; 34..43 non usati
    ds 8 * 10, 0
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
    ; 59..64 non usati
    ds 8 * 6, 0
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
    ld hl, BGTilesGfx
    ld de, _VRAM
    ld bc, BGTilesGfx.end - BGTilesGfx
    call Memcpy
    ld hl, SpriteGfx
    ld de, _VRAM + T_STAR * 16
    ld bc, SpriteGfx.end - SpriteGfx
    call Memcpy
    ld de, _VRAM + T_MAP * 16
    xor a
    call GenMapTiles
    ld de, _VRAM + T_MAPC * 16
    ld a, $FF               ; stanze di castello: interno bianco
    call GenMapTiles
    ld hl, Font
    ld de, _VRAM + T_FONT * 16
    ld bc, Font.end - Font
    call Copy1bpp
    ld hl, Font
    ld de, _VRAM + (T_FONT + FONT_INV) * 16
    ld bc, Font.end - Font
    ; fall-through: font invertito (testo chiaro su nero) per l'HUD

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
