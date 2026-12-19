; =============================================================================
; MEGAMAZE - labirinto gerarchico a 3 livelli per Game Boy (DMG)
;
;   livello 0: mondo 10x10 regioni
;   livello 1: ogni regione e' un labirinto 10x10 di schermate
;   livello 2: ogni schermata e' un labirinto 9x8 (19x17 tile)
;
; Tutti i labirinti sono generati con l'algoritmo di Eller da un PRNG
; inizializzato con un hash delle coordinate: niente viene salvato,
; ogni pezzo si rigenera identico quando serve.
; =============================================================================

INCLUDE "hardware.inc"

SECTION "VBlank vector", ROM0[$40]
    jp VBlankHandler

SECTION "Header", ROM0[$100]
    nop
    jp Start
    ds $150 - @, 0          ; logo/checksum riempiti da rgbfix

INCLUDE "maze.asm"
INCLUDE "gfx.asm"

DEF BUF_W     EQU 32        ; il buffer ha la stessa larghezza della mappa BG
DEF BUF_ROWS  EQU 18
DEF MAZE_TW   EQU L2_W * 2 + 1   ; 19
DEF MAZE_TH   EQU L2_H * 2 + 1   ; 17
DEF HUD_ROW   EQU 17
DEF GAME_SCX  EQU 252       ; -4 px: centra le 19 colonne nei 160 px
DEF STEP_FRAMES EQU 4       ; 4 frame x 2 px = 1 tile

SECTION "Shadow OAM", WRAM0, ALIGN[8]
wShadowOAM: ds 160

SECTION "Game vars", WRAM0
wBGBuf:     ds BUF_W * BUF_ROWS
wPX:        ds 1            ; posizione pallina in pixel nella griglia 19x17
wPY:        ds 1
wDX:        ds 1
wDY:        ds 1
wSteps:     ds 1
wNTX:       ds 1
wNTY:       ds 1
wTmp:       ds 1
wFacing:    ds 1            ; 0 giu', 1 su, 2 destra, 3 sinistra
wWalkPhase: ds 1            ; alterna il piede a ogni passo
wFontOfs:   ds 1            ; 0 = font normale, FONT_INV = font invertito
wFrame:     ds 1
wCounter:   ds 2
wMarkY:     ds 1

SECTION "HRAM", HRAM
hOAMDMA:    ds 8                ; = DMARoutine.end - DMARoutine
hVBlank:    ds 1
hJoyHeld:   ds 1
hJoyPressed: ds 1

SECTION "Main", ROM0

DMARoutine:
    ldh [rDMA], a
    ld a, 40
.wait
    dec a
    jr nz, .wait
    ret
.end
    ASSERT DMARoutine.end - DMARoutine == 8

VBlankHandler:
    push af
    ld a, HIGH(wShadowOAM)
    call hOAMDMA
    ld a, 1
    ldh [hVBlank], a
    pop af
    reti

; -----------------------------------------------------------------------------
; Utility
; -----------------------------------------------------------------------------
Memcpy:                     ; hl = src, de = dst, bc = n
    ld a, [hl+]
    ld [de], a
    inc de
    dec bc
    ld a, b
    or c
    jr nz, Memcpy
    ret

Memset:                     ; hl = dst, a = valore, bc = n (usa d)
    ld d, a
.l
    ld a, d
    ld [hl+], a
    dec bc
    ld a, b
    or c
    jr nz, .l
    ret

Copy1bpp:                   ; hl = src, de = dst, bc = byte 1bpp
    ld a, [hl+]
    ld [de], a
    inc de
    ld [de], a
    inc de
    dec bc
    ld a, b
    or c
    jr nz, Copy1bpp
    ret

PrintStr:                   ; hl = stringa terminata da 0, de = destinazione
    ld a, [hl+]
    and a
    ret z
    call PutChar
    jr PrintStr

PutDigit:                   ; a = 0..9 -> [de++]
    add "0"
    jr PutChar

PutComma:
    ld a, ","
    ; fall-through

PutChar:                    ; a = carattere -> [de++], col font scelto da wFontOfs
    push hl
    ld hl, wFontOfs
    add [hl]
    pop hl
    ld [de], a
    inc de
    ret

WaitVBlank:
    xor a
    ldh [hVBlank], a
.l
    halt
    ldh a, [hVBlank]
    and a
    jr z, .l
    ret

LCDOff:
    ldh a, [rLCDC]
    bit 7, a
    ret z
.w
    ldh a, [rLY]
    cp 144
    jr c, .w
    xor a
    ldh [rLCDC], a
    ret

; DMA immediato e accensione LCD (da chiamare a LCD spento)
LCDOn:
    ld a, HIGH(wShadowOAM)
    call hOAMDMA
    ld a, LCDC_ON
    ldh [rLCDC], a
    ret

ReadJoypad:
    ld a, $20               ; croce direzionale
    ldh [rJOYP], a
    ldh a, [rJOYP]
    ldh a, [rJOYP]
    cpl
    and $0F
    swap a
    ld b, a
    ld a, $10               ; pulsanti
    ldh [rJOYP], a
    ldh a, [rJOYP]
    ldh a, [rJOYP]
    ldh a, [rJOYP]
    ldh a, [rJOYP]
    ldh a, [rJOYP]
    ldh a, [rJOYP]
    cpl
    and $0F
    or b
    ld b, a
    ld a, $30
    ldh [rJOYP], a
    ldh a, [hJoyHeld]
    cpl
    and b
    ldh [hJoyPressed], a
    ld a, b
    ldh [hJoyHeld], a
    ret

HideSprites:
    ld hl, wShadowOAM
    ld bc, 160
    xor a
    jp Memset

ClearBGMap:
    ld hl, _SCRN0
    ld bc, 32 * 32
    ld a, T_FLOOR
    jp Memset

; Attende la pressione di START (LCD acceso)
WaitStart:
    call WaitVBlank
    call ReadJoypad
    ldh a, [hJoyPressed]
    bit PADB_START, a
    jr z, WaitStart
    ret

; -----------------------------------------------------------------------------
; Avvio
; -----------------------------------------------------------------------------
Start:
    di
    ld sp, $E000
    call LCDOff
    xor a
    ldh [rNR52], a          ; audio spento
    ld hl, $C000
    ld bc, $1F00            ; azzera la WRAM (lasciando lo stack)
    xor a
    call Memset

    ld hl, DMARoutine
    ld de, hOAMDMA
    ld bc, DMARoutine.end - DMARoutine
    call Memcpy

    call LoadGraphics
    ; BG: colore 0 = grigio chiaro (prato), 1 = bianco, 2 = grigio scuro, 3 = nero
    ld a, %11100001
    ldh [rBGP], a
    ; OBJ: 1 = bianco, 2 = grigio scuro, 3 = nero
    ld a, %11100000
    ldh [rOBP0], a
    ldh [rOBP1], a
    xor a
    ldh [hJoyHeld], a
    ldh [hJoyPressed], a
    ld a, IEF_VBLANK
    ldh [rIE], a
    xor a
    ldh [rIF], a
    ei
    ; fall-through

; -----------------------------------------------------------------------------
; Titolo
; -----------------------------------------------------------------------------
Title:
    ld sp, $E000
    call LCDOff
    call ClearBGMap
    call HideSprites
    xor a
    ldh [rSCX], a
    ldh [rSCY], a
    ld hl, strTitle
    ld de, _SCRN0 + 5 * 32 + 6
    call PrintStr
    ld hl, strSub1
    ld de, _SCRN0 + 7 * 32 + 3
    call PrintStr
    ld hl, strStart
    ld de, _SCRN0 + 12 * 32 + 4
    call PrintStr
    call LCDOn
.wait
    call WaitVBlank
    ld hl, wCounter
    inc [hl]
    jr nz, .noCarry
    inc hl
    inc [hl]
.noCarry
    call ReadJoypad
    ldh a, [hJoyPressed]
    bit PADB_START, a
    jr z, .wait
    ; seme del mondo: tempo di attesa del giocatore + DIV
    ldh a, [rDIV]
    ld b, a
    ld a, [wCounter]
    xor b
    ld [wWorldSeed], a
    ld a, [wCounter+1]
    add b
    ld [wWorldSeed+1], a
    ; fall-through

NewGame:
    call LCDOff
    call GenWorld
    xor a
    ld [wRegX], a
    ld [wRegY], a
    ld [wScrX], a
    ld [wScrY], a
    ld [wSteps], a
    ld [wFacing], a
    ld [wWalkPhase], a
    ld a, $FF
    ld [wLoadedRegX], a
    ld [wLoadedRegY], a
    ld a, 8                 ; tile (1,1)
    ld [wPX], a
    ld [wPY], a
    call LoadScreen
    ; fall-through

; -----------------------------------------------------------------------------
; Loop di gioco
; -----------------------------------------------------------------------------
GameLoop:
    call WaitVBlank
    call ReadJoypad
    ldh a, [hJoyPressed]
    bit PADB_START, a
    jp nz, ShowRegionMap

    ld a, [wSteps]
    and a
    call z, HandleInput

    ld a, [wSteps]
    and a
    jr z, .draw
    dec a
    ld [wSteps], a
    ld a, [wDX]
    ld b, a
    ld a, [wPX]
    add b
    ld [wPX], a
    ld a, [wDY]
    ld b, a
    ld a, [wPY]
    add b
    ld [wPY], a
    ld a, [wSteps]
    and a
    call z, CheckGoal
.draw
    call UpdateBallSprite
    jr GameLoop

HandleInput:
    ldh a, [hJoyHeld]
    ld b, 1
    ld c, 0
    bit PADB_RIGHT, a
    jr nz, TryMove
    ld b, $FF
    bit PADB_LEFT, a
    jr nz, TryMove
    ld b, 0
    ld c, $FF
    bit PADB_UP, a
    jr nz, TryMove
    ld c, 1
    bit PADB_DOWN, a
    jr nz, TryMove
    ret

; b = dx, c = dy (-1/0/+1)
TryMove:
    ; orientamento dell'omino (anche se poi la mossa e' bloccata)
    ld a, b
    ld e, 2
    cp 1
    jr z, .face
    ld e, 3
    cp $FF
    jr z, .face
    ld a, c
    ld e, 1
    cp $FF
    jr z, .face
    ld e, 0
.face
    ld a, e
    ld [wFacing], a

    ld a, [wPX]
    srl a
    srl a
    srl a
    add b
    ld [wNTX], a
    ld a, [wPY]
    srl a
    srl a
    srl a
    add c
    ld [wNTY], a
    ; oltre il bordo: si passa alla schermata adiacente
    ld a, [wNTX]
    cp $FF
    jp z, ExitWest
    cp MAZE_TW
    jp z, ExitEast
    ld a, [wNTY]
    cp $FF
    jp z, ExitNorth
    cp MAZE_TH
    jp z, ExitSouth
    call TileAtNT
    cp T_TREE               ; T_TREE e successive sono solide
    ret nc
    ld a, [wWalkPhase]
    xor 1
    ld [wWalkPhase], a
    ld a, b
    add a
    ld [wDX], a
    ld a, c
    add a
    ld [wDY], a
    ld a, STEP_FRAMES
    ld [wSteps], a
    ret

; a = tile del buffer in (wNTX, wNTY). Usa de, hl.
TileAtNT:
    ld a, [wNTY]
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld a, [wNTX]
    add l
    ld l, a
    adc h
    sub l
    ld h, a
    ld de, wBGBuf
    add hl, de
    ld a, [hl]
    ret

DEF GOAL_TX EQU MAZE_TW - 2   ; ultima cella del labirinto della schermata
DEF GOAL_TY EQU MAZE_TH - 2

CheckGoal:
    call IsGoalScreen
    ret nz
    ld a, [wPX]
    cp GOAL_TX * 8
    ret nz
    ld a, [wPY]
    cp GOAL_TY * 8
    ret nz
    jp Win

; z se la schermata corrente e' l'ultima del mondo (globale 99,99)
IsGoalScreen:
    ld a, [wGX]
    cp L0_W * L1_W - 1
    ret nz
    ld a, [wGY]
    cp L0_H * L1_H - 1
    ret

; --- Uscite: aggiorna coordinate (con passaggio di regione) e ricarica -----
ExitEast:
    ld a, [wScrX]
    inc a
    cp L1_W
    jr nz, .s
    ld hl, wRegX
    inc [hl]
    xor a
.s
    ld [wScrX], a
    xor a
    ld [wPX], a
    jp LoadScreen

ExitWest:
    ld a, [wScrX]
    dec a
    cp $FF
    jr nz, .s
    ld hl, wRegX
    dec [hl]
    ld a, L1_W - 1
.s
    ld [wScrX], a
    ld a, (MAZE_TW - 1) * 8
    ld [wPX], a
    jp LoadScreen

ExitSouth:
    ld a, [wScrY]
    inc a
    cp L1_H
    jr nz, .s
    ld hl, wRegY
    inc [hl]
    xor a
.s
    ld [wScrY], a
    xor a
    ld [wPY], a
    jp LoadScreen

ExitNorth:
    ld a, [wScrY]
    dec a
    cp $FF
    jr nz, .s
    ld hl, wRegY
    dec [hl]
    ld a, L1_H - 1
.s
    ld [wScrY], a
    ld a, (MAZE_TH - 1) * 8
    ld [wPY], a
    jp LoadScreen

; Rigenera (se serve) la regione, poi la schermata, e la mostra.
LoadScreen:
    call LCDOff
    ld a, [wLoadedRegX]
    ld b, a
    ld a, [wRegX]
    cp b
    jr nz, .gen
    ld a, [wLoadedRegY]
    ld b, a
    ld a, [wRegY]
    cp b
    jr z, .skip
.gen
    call GenRegion
    ld a, [wRegX]
    ld [wLoadedRegX], a
    ld a, [wRegY]
    ld [wLoadedRegY], a
.skip
    call GenScreen
    call RenderScreen
    ; fall-through

; Copia il buffer della schermata in VRAM e riaccende l'LCD.
ShowGameScreen:
    call LCDOff
    ld hl, wBGBuf
    ld de, _SCRN0
    ld bc, BUF_W * BUF_ROWS
    call Memcpy
    ld a, GAME_SCX
    ldh [rSCX], a
    xor a
    ldh [rSCY], a
    call HideSprites
    call IsGoalScreen
    jr nz, .noGoal
    ld hl, wShadowOAM + 4
    ld a, GOAL_TY * 8 + 16
    ld [hl+], a
    ld a, GOAL_TX * 8 + 8 + 4
    ld [hl+], a
    ld a, T_STAR
    ld [hl+], a
    ld [hl], OAMF_PRI
.noGoal
    call UpdateBallSprite
    jp LCDOn

DEF OAMF_PRI   EQU $80      ; sprite dietro ai colori 1-3 dello sfondo
DEF OAMF_XFLIP EQU $20

; Sprite 0 = omino. Posa "passo" a meta' movimento, poi "fermo".
UpdateBallSprite:
    ld a, [wSteps]
    cp 2
    ld d, 0                 ; d = 0 fermo, 1 passo
    jr c, .pose
    inc d
.pose
    ld e, 0                 ; e = attributi
    ld a, [wFacing]
    cp 3
    jr nz, .notLeft
    ld e, OAMF_XFLIP        ; sinistra = destra specchiata
    ld a, 2
.notLeft
    ld b, a
    add a
    add d
    add T_MAN
    ld c, a                 ; c = tile
    ; di fronte/di spalle: il passo alterna il piede specchiando
    ld a, b
    cp 2
    jr nc, .attr
    ld a, d
    and a
    jr z, .attr
    ld a, [wWalkPhase]
    and a
    jr z, .attr
    ld e, OAMF_XFLIP
.attr
    ld hl, wShadowOAM
    ld a, [wPY]
    add 16
    ld [hl+], a
    ld a, [wPX]
    add 8 + 4
    ld [hl+], a
    ld a, c
    ld [hl+], a
    ld a, e
    or OAMF_PRI             ; le chiome degli alberi sotto coprono l'omino
    ld [hl], a
    ret

; -----------------------------------------------------------------------------
; Disegna wL2 nel buffer wBGBuf (muri a blocchi: cella (x,y) -> tile (2x+1,2y+1))
; -----------------------------------------------------------------------------
RenderScreen:
    ld hl, wBGBuf
    ld bc, BUF_W * BUF_ROWS
    ld a, T_BLACK           ; tutto cio' che sta fuori dalla stanza e' nero
    call Memset
    ; area del labirinto piena di muri
    ld hl, wBGBuf
    ld b, MAZE_TH
.wallRow
    push hl
    ld c, MAZE_TW
.wallCol
    ld [hl], T_TREE
    inc hl
    dec c
    jr nz, .wallCol
    pop hl
    ld de, BUF_W
    add hl, de
    dec b
    jr nz, .wallRow

    ; scava celle e passaggi
    ld de, wL2
    ld hl, wBGBuf + BUF_W + 1
    ld b, L2_H
.cellRow
    push hl
    ld c, L2_W
.cell
    ld a, [de]
    inc de
    ld [wTmp], a
    ld [hl], T_FLOOR
    bit 1, a
    jr z, .noE
    inc hl
    ld [hl], T_FLOOR
    dec hl
.noE
    bit 3, a
    jr z, .noW
    dec hl
    ld [hl], T_FLOOR
    inc hl
.noW
    bit 0, a
    jr z, .noN
    push hl
    ld a, l
    sub BUF_W
    ld l, a
    jr nc, .n1
    dec h
.n1
    ld [hl], T_FLOOR
    pop hl
    ld a, [wTmp]
.noN
    bit 2, a
    jr z, .noS
    push hl
    ld a, l
    add BUF_W
    ld l, a
    jr nc, .s1
    inc h
.s1
    ld [hl], T_FLOOR
    pop hl
.noS
    inc hl
    inc hl
    dec c
    jr nz, .cell
    pop hl
    push de
    ld de, BUF_W * 2
    add hl, de
    pop de
    dec b
    jr nz, .cellRow

    ; Varianti con sovrapposizione: se sotto c'e' un albero, la sua chioma
    ; sfora in questa tile (pavimento -> T_FLOOR_OV, albero -> T_TREE_OV).
    ; Si procede dall'alto, quindi la riga sotto e' ancora "grezza".
    ld hl, wBGBuf
    ld b, MAZE_TH
.ovRow
    push hl
    ld c, MAZE_TW
.ovCol
    push hl
    ld de, BUF_W
    add hl, de
    ld a, [hl]
    pop hl
    cp T_TREE
    jr nz, .ovNext
    inc [hl]                ; T_FLOOR+1 = T_FLOOR_OV, T_TREE+1 = T_TREE_OV
.ovNext
    inc hl
    dec c
    jr nz, .ovCol
    pop hl
    ld de, BUF_W
    add hl, de
    dec b
    jr nz, .ovRow

    ; HUD
    ld a, FONT_INV
    ld [wFontOfs], a
    ld de, wBGBuf + HUD_ROW * BUF_W + 1
    ld hl, strReg
    call PrintStr
    ld a, [wRegX]
    call PutDigit
    call PutComma
    ld a, [wRegY]
    call PutDigit
    ld hl, strScr
    call PrintStr
    ld a, [wScrX]
    call PutDigit
    call PutComma
    ld a, [wScrY]
    call PutDigit
    xor a
    ld [wFontOfs], a
    ret

; -----------------------------------------------------------------------------
; Mappe (START): regione -> mondo -> gioco
; -----------------------------------------------------------------------------
DEF MAP_COL EQU 5
DEF MAP_ROW EQU 4

; hl = labirinto 10x10, disegnato con tile a muri sottili
DrawMap10:
    ld de, _SCRN0 + MAP_ROW * 32 + MAP_COL
    ld b, 10
.r
    ld c, 10
.c
    ld a, [hl+]
    cpl
    and $0F
    add T_MAP
    ld [de], a
    inc de
    dec c
    jr nz, .c
    ld a, e
    add 32 - 10
    ld e, a
    jr nc, .nc
    inc d
.nc
    dec b
    jr nz, .r
    ret

; Sprite in cella mappa: hl = &OAM, b = riga, c = colonna, a = tile
PlaceMapSprite:
    push af
    ld a, b
    add a
    add a
    add a
    add MAP_ROW * 8 + 16
    ld [hl+], a
    ld a, c
    add a
    add a
    add a
    add MAP_COL * 8 + 8
    ld [hl+], a
    pop af
    ld [hl+], a
    xor a
    ld [hl], a
    ret

; Fa lampeggiare il marcatore (sprite 1)
BlinkLoop:
    call WaitVBlank
    call ReadJoypad
    ld hl, wFrame
    inc [hl]
    ld a, [hl]
    and %00010000
    ld a, [wMarkY]
    jr z, .show
    xor a
.show
    ld [wShadowOAM + 4], a
    ldh a, [hJoyPressed]
    bit PADB_START, a
    jr z, BlinkLoop
    ret

; Prepara una schermata mappa: hl = titolo
MapScreenCommon:
    push hl
    call LCDOff
    call ClearBGMap
    call HideSprites
    xor a
    ldh [rSCX], a
    ldh [rSCY], a
    pop hl
    ld de, _SCRN0 + 1 * 32 + MAP_COL
    call PrintStr
    ld hl, strHint
    ld de, _SCRN0 + 16 * 32 + 5
    jp PrintStr

ShowRegionMap:
    ld hl, strRegion
    call MapScreenCommon
    ld de, _SCRN0 + 1 * 32 + MAP_COL + 7
    ld a, [wRegX]
    call PutDigit
    call PutComma
    ld a, [wRegY]
    call PutDigit
    ld hl, wL1
    call DrawMap10
    ld hl, wShadowOAM + 4
    ld a, [wScrY]
    ld b, a
    ld a, [wScrX]
    ld c, a
    ld a, T_MARK
    call PlaceMapSprite
    ; traguardo visibile se siamo nella regione (9,9)
    ld a, [wRegX]
    cp L0_W - 1
    jr nz, .noFlag
    ld a, [wRegY]
    cp L0_H - 1
    jr nz, .noFlag
    ld hl, wShadowOAM + 8
    ld b, L1_H - 1
    ld c, L1_W - 1
    ld a, T_STAR
    call PlaceMapSprite
.noFlag
    ld a, [wShadowOAM + 4]
    ld [wMarkY], a
    call LCDOn
    call BlinkLoop
    ; fall-through

ShowWorldMap:
    ld hl, strWorld
    call MapScreenCommon
    ld hl, wL0
    call DrawMap10
    ld hl, wShadowOAM + 4
    ld a, [wRegY]
    ld b, a
    ld a, [wRegX]
    ld c, a
    ld a, T_MARK
    call PlaceMapSprite
    ld hl, wShadowOAM + 8
    ld b, L0_H - 1
    ld c, L0_W - 1
    ld a, T_STAR
    call PlaceMapSprite
    ld a, [wShadowOAM + 4]
    ld [wMarkY], a
    call LCDOn
    call BlinkLoop
    call ShowGameScreen
    jp GameLoop

; -----------------------------------------------------------------------------
; Vittoria
; -----------------------------------------------------------------------------
Win:
    call LCDOff
    call ClearBGMap
    call HideSprites
    xor a
    ldh [rSCX], a
    ldh [rSCY], a
    ld hl, strWin
    ld de, _SCRN0 + 7 * 32 + 6
    call PrintStr
    ld hl, strStart
    ld de, _SCRN0 + 11 * 32 + 4
    call PrintStr
    call LCDOn
    call WaitStart
    jp Title

; -----------------------------------------------------------------------------
strTitle:  db "MEGAMAZE", 0
strSub1:   db "100X100 SCREENS", 0
strStart:  db "PRESS START", 0
strReg:    db "REG ", 0
strScr:    db "   SCR ", 0
strRegion: db "REGION ", 0
strWorld:  db "WORLD", 0
strHint:   db "START: NEXT", 0
strWin:    db "YOU WIN!", 0
