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

; Alla riga dell'HUD la palette torna quella del giorno, cosi' cuori e
; scritte si leggono anche di notte (il VBlank rimette quella della fase).
SECTION "STAT vector", ROM0[$48]
    push af
    ld a, HUD_BGP
    ldh [rBGP], a
    pop af
    reti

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
DEF HUD_BGP   EQU %11100001 ; = palette del giorno
DEF GAME_SCX  EQU 252       ; -4 px: centra le 19 colonne nei 160 px
DEF WALK_FRAMES EQU 8       ; camminata: 8 frame x 1 px = 1 tile
DEF RUN_FRAMES  EQU 4       ; corsa (B tenuto): 4 frame x 2 px
DEF OAMF_PRI   EQU $80      ; sprite dietro ai colori 1-3 dello sfondo
DEF OAMF_XFLIP EQU $20
DEF ITEM_TX    EQU L2_W     ; oggetto (chiave/stella) nella cella centrale (4,3)
DEF ITEM_TY    EQU L2_H - 1
; sprite OAM: 0 omino, 1 spada, 2 oggetto, 3.. mostri

INCLUDE "castle.asm"
INCLUDE "level.asm"
INCLUDE "biome.asm"
INCLUDE "monsters.asm"
INCLUDE "save.asm"
INCLUDE "feature.asm"
INCLUDE "daynight.asm"
INCLUDE "items.asm"
INCLUDE "lights.asm"
INCLUDE "enemies.asm"
INCLUDE "boss.asm"
INCLUDE "tele.asm"
INCLUDE "sound.asm"

SECTION "Shadow OAM", WRAM0, ALIGN[8]
wShadowOAM: ds 160

SECTION "Game vars", WRAM0
wBGBuf:     ds BUF_W * BUF_ROWS
wPX:        ds 1            ; posizione pallina in pixel nella griglia 19x17
wPY:        ds 1
wDX:        ds 1
wDY:        ds 1
wSteps:     ds 1
wStepHalf:  ds 1
wNTX:       ds 1
wNTY:       ds 1
wTmp:       ds 1
wFacing:    ds 1            ; 0 giu', 1 su, 2 destra, 3 sinistra
wWalkPhase: ds 1            ; alterna il piede a ogni passo
wFontOfs:   ds 1            ; 0 = font normale, FONT_INV = font invertito
wFrame:     ds 1
wCounter:   ds 2
wMarkY:     ds 1
wItem:      ds 1            ; oggetto nella schermata (ITEM_*)
wHudDirty:  ds 1
wEntryPX:   ds 1            ; dove si rinasce se si perdono tutti i cuori
wEntryPY:   ds 1
wMeMask:    ds 1
wGateBits:  ds 1
wGateTile:  ds 1
wTmp2:      ds 1
wTmp3:      ds 1
wCvBelow:   ds 1
wCvB:       ds 1
wCvBB:      ds 1
wMenu:      ds 1
wNoSave:    ds 1

SECTION "HRAM", HRAM
hOAMDMA:    ds 8                ; = DMARoutine.end - DMARoutine
hVBlank:    ds 1
hBGP::      ds 1                ; palette del fondo della fase (sopra l'HUD)
hJoyHeld:   ds 1
hJoyPressed: ds 1

SECTION "Main", ROM0

; Il test tools/verify.py chiama le routine di generazione con questo
; indirizzo come ritorno, per verificare l'intero mondo.
DebugTrap::
    jr DebugTrap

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
    ldh a, [hBGP]
    ldh [rBGP], a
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
    di                      ; niente interruzioni durante la DMA (la CPU
    ld a, HIGH(wShadowOAM)  ; vede solo la HRAM)
    call hOAMDMA
    ld a, LCDC_ON
    ldh [rLCDC], a
    reti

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
    call SetDayPalette
    ; OBJ: 1 = bianco, 2 = grigio scuro, 3 = nero
    ld a, %11100000
    ldh [rOBP0], a
    ldh [rOBP1], a
    xor a
    ldh [hJoyHeld], a
    ldh [hJoyPressed], a
    ld a, HUD_ROW * 8
    ldh [rLYC], a
    ld a, STATF_LYC
    ldh [rSTAT], a
    call SoundInit
    ld a, IEF_VBLANK | IEF_STAT | IEF_TIMER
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
    call LoadTextTiles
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
    xor a
    ld [wMenu], a
    call CheckSave
    ld a, 0
    rla
    ld [wNoSave], a         ; 1 = nessun salvataggio
    and a
    jr z, .menu
    ld hl, strStart
    ld de, _SCRN0 + 12 * 32 + 4
    call PrintStr
    jr .shown
.menu
    ld hl, strContinue
    ld de, _SCRN0 + 11 * 32 + 6
    call PrintStr
    ld hl, strNewGame
    ld de, _SCRN0 + 13 * 32 + 6
    call PrintStr
    call DrawCursor
.shown
    call NeutralMood
    ld a, SONG_TITLE
    call PlayMusic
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
    and PADF_UP | PADF_DOWN | PADF_SELECT
    jr z, .noMove
    ld a, [wNoSave]
    and a
    jr nz, .noMove
    ld a, [wMenu]
    xor 1
    ld [wMenu], a
    call DrawCursor         ; siamo nel VBlank
    ld a, SFX_BLIP
    call PlaySfx
.noMove
    ldh a, [hJoyPressed]
    and PADF_START | PADF_A
    jr z, .wait
    ld a, SFX_SELECT
    call PlaySfx
    ld a, [wNoSave]
    and a
    jr nz, NewGame
    ld a, [wMenu]
    and a
    jr z, ContinueGame
    ; fall-through: nuova partita

NewGame:
    ; seme del mondo: tempo di attesa del giocatore + DIV
    ldh a, [rDIV]
    ld b, a
    ld a, [wCounter]
    xor b
    ld [wWorldSeed], a
    ld a, [wCounter+1]
    add b
    ld [wWorldSeed+1], a
    call LCDOff
    call StartWorld
    xor a
    ld [wRegX], a
    ld [wRegY], a
    ld [wScrX], a
    ld [wScrY], a
    ld [wKeys], a
    ld [wTools], a
    ld [wPotions], a
    ld [wBItem], a
    ld [wClock+1], a
    ld a, START_HOUR
    ld [wClock], a
    ld a, START_HP
    ld [wHearts], a
    ld [wMaxHP], a
    ld a, START_DMG
    ld [wSwordDmg], a
    xor a
    ld [wBosses], a
    call ClearChests
    ld a, 8                 ; tile (1,1)
    ld [wPX], a
    ld [wPY], a
    jr EnterGame

ContinueGame:
    call LCDOff
    call LoadGame
    call StartWorld
    ld a, [wEntryPX]
    ld [wPX], a
    ld a, [wEntryPY]
    ld [wPY], a
    ; fall-through

EnterGame:
    xor a
    ld [wSteps], a
    ld [wFacing], a
    ld [wWalkPhase], a
    ld [wInvuln], a
    ld [wDead], a
    ld [wSword], a
    ld [wToast], a
    ld [wTeleReq], a
    ld a, $FF
    ld [wLoadedRegX], a
    ld [wLoadedRegY], a
    call LoadScreen
    jr GameLoop

; Mondo dal seme: labirinto di livello 0, ordine e centri dei castelli
StartWorld:
    call GenWorld
    call BuildCastleOrder
    jp BuildCastleTable

; ">" davanti alla voce scelta del menu del titolo
DrawCursor:
    ld a, [wMenu]
    and a
    ld a, ">"
    ld b, " "
    jr z, .s
    ld b, a
    ld a, " "
.s
    ld [_SCRN0 + 11 * 32 + 4], a
    ld a, b
    ld [_SCRN0 + 13 * 32 + 4], a
    ret

; -----------------------------------------------------------------------------
; Loop di gioco
; -----------------------------------------------------------------------------
GameLoop:
    call WaitVBlank
    call FlushHUD           ; subito, finche' siamo nel VBlank
    call FlushVQ
    call AnimLights
    call TickClock
    call RepaintStep
    call UpdateMood
    ld hl, wFrame
    inc [hl]
    call ReadJoypad
    ldh a, [hJoyPressed]
    bit PADB_START, a
    jp nz, ShowRegionMap
    bit PADB_SELECT, a
    jp nz, ShowBackpack
    bit PADB_A, a
    call nz, PressA
    call TickToast

    ; durante il fendente l'omino non inizia nuovi passi
    ld a, [wSword]
    and a
    jr nz, .move
    ld a, [wSteps]
    and a
    call z, HandleInput
    ld a, [wTeleReq]        ; ha toccato una pietra del teletrasporto
    and a
    jp nz, ShowTeleMenu
.move
    ld a, [wSteps]
    and a
    jr z, .world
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
    call z, CheckItem
.world
    call UpdateSword
    call UpdateMonsters
    call UpdateBoss
    ld a, [wInvuln]
    and a
    jr z, .noInv
    dec a
    ld [wInvuln], a
.noInv
    ld a, [wDead]
    and a
    jr nz, .respawn
    call UpdateBallSprite
    jp GameLoop

.respawn
    ; cuori finiti: si ricomincia dall'ingresso della schermata
    xor a
    ld [wDead], a
    ld [wSteps], a
    ld [wSword], a
    ld a, [wMaxHP]
    ld [wHearts], a
    ld a, INVULN_TIME
    ld [wInvuln], a
    ld a, [wEntryPX]
    ld [wPX], a
    ld a, [wEntryPY]
    ld [wPY], a
    call LoadScreen
    jp GameLoop

; Copia la riga dell'HUD in VRAM se e' cambiata (va chiamata nel VBlank)
FlushHUD:
    ld a, [wHudDirty]
    and a
    ret z
    xor a
    ld [wHudDirty], a
    ld hl, wBGBuf + HUD_ROW * BUF_W
    ld de, _SCRN0 + HUD_ROW * 32
    ld c, 20
.c
    ld a, [hl+]
    ld [de], a
    inc de
    dec c
    jr nz, .c
    ret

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
    call TileClass
    cp TC_WALL              ; muri, cancelli chiusi e il resto sono solidi
    jr c, .free
    cp TC_WATER             ; acqua: con la zattera ci si cammina
    jr nz, .solid
    ld a, [wTools]
    bit TOOLB_RAFT, a
    jr nz, .free
.solid
    call TileAtNT
    cp T_CHEST
    jp z, OpenChest
    cp T_SHRINE
    jp z, Pray
    cp T_TELE
    jp z, TeleTouch
    cp T_TELE_ON
    jp z, TeleTouch
    ret
.free
    ld a, [wWalkPhase]
    xor 1
    ld [wWalkPhase], a
    ; B tenuto: corsa (2 px per frame), altrimenti camminata (1 px)
    ldh a, [hJoyHeld]
    bit PADB_B, a
    ld a, WALK_FRAMES
    jr z, .walk
    sla b
    sla c
    ld a, RUN_FRAMES
.walk
    ld [wSteps], a
    srl a
    ld [wStepHalf], a
    ld a, b
    ld [wDX], a
    ld a, c
    ld [wDY], a
    jp LightMove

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

; Raccoglie l'oggetto quando l'omino arriva sulla sua tile
CheckItem:
    ld a, [wItem]
    and a
    ret z
    ld a, [wPX]
    cp ITEM_TX * 8
    ret nz
    ld a, [wPY]
    cp ITEM_TY * 8
    ret nz
    ld a, [wItem]
    cp ITEM_STAR
    jp z, Win
    ; chiave: apre il castello successivo
    call CastleIndex
    push af
    inc a
    ld [wKeys], a
    ld a, SFX_KEY
    call PlaySfx
    xor a
    ld [wItem], a
    ld [wShadowOAM + 8], a
    call DrawHUD
    pop af
    jp GiveTool             ; alcuni castelli danno anche uno strumento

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
    xor a
    ld [wBossT], a          ; (l'HUD di RenderScreen non mostra la barra)
    ld a, [wPX]
    ld [wEntryPX], a
    ld a, [wPY]
    ld [wEntryPY], a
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
    ; oggetto e mostri
    xor a
    ld [wItem], a
    ld a, [wCastleCX]
    ld b, a
    ld a, [wScrX]
    cp b
    jr nz, .noItem
    ld a, [wCastleCY]
    ld b, a
    ld a, [wScrY]
    cp b
    jr nz, .noItem
    call RegionItem
    ld [wItem], a
.noItem
    call PrepareBoss
    call SelectMusic
    call ComputePhase       ; (di notte c'e' un mostro in piu')
    call SetupMonsters
    call SaveGame
    ; fall-through

; Copia il buffer della schermata in VRAM e riaccende l'LCD.
ShowGameScreen:
    call LCDOff
    call LoadGameTiles
    ld hl, wBGBuf
    ld de, _SCRN0
    ld bc, BUF_W * BUF_ROWS
    call Memcpy
    call ApplyPhaseNow
    ld a, GAME_SCX
    ldh [rSCX], a
    xor a
    ldh [rSCY], a
    call HideSprites
    call ShowItemSprite
    call UpdateBallSprite
    jp LCDOn

; a = 1 se la schermata corrente e' una stanza di castello
CurCellMask:
    call CurCellIndex
    ld hl, wCMask
    call AddAToHL
    ld a, [hl]
    ret

; a = indice della schermata corrente nella regione
CurCellIndex:
    ld a, [wScrY]
    call Mul10
    ld b, a
    ld a, [wScrX]
    add b
    ret

; Sprite 0 = omino. Posa "passo" a meta' movimento, poi "fermo".
UpdateBallSprite:
    ld a, [wStepHalf]
    ld d, a
    ld a, [wSteps]
    cp d
    ld d, 0                 ; d = 0 fermo, 1 passo (prima meta' del passo)
    jr z, .pose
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
    push bc
    push hl
    ld a, [wPX]
    ld b, a
    ld a, [wPY]
    ld c, a
    call SpritePri          ; le chiome degli alberi sotto coprono l'omino
    pop hl
    pop bc
    or e
    ld [hl], a
    ; lampeggia mentre e' invulnerabile
    ld a, [wInvuln]
    and a
    ret z
    ld a, [wFrame]
    and 4
    ret z
    xor a
    ld [wShadowOAM], a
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
    ld [hl], RAW_WALL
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

    call BossArena
    call FindFeatures
    call ApplyFeatures
    call ComputeBiomes

    ; Tile finali: muro/pavimento del bioma di ogni tile. Se sotto c'e' un
    ; muro, la sua cima sfora in questa tile (varianti _OV). Si procede
    ; dall'alto, quindi la riga sotto e' ancora "grezza".
    ld hl, wBGBuf
    ld de, wBiome
    ld b, MAZE_TH
.cvRow
    push bc
    push hl
    push de
    ld c, MAZE_TW
.cvCol
    push bc
    push hl
    ld bc, BUF_W
    add hl, bc
    ld a, [hl]
    ld [wCvBelow], a
    pop hl
    ld a, e
    add 32
    ld c, a
    ld a, d
    adc 0
    ld b, a
    ld a, [bc]
    ld [wCvBB], a
    ld a, [de]
    ld [wCvB], a
    ld a, [hl]
    cp RAW_WATER
    jr z, .cvKeep           ; acqua: la sistema AutotileWater
    cp RAW_WALL
    jr z, .cvWall
    ld a, [wCvBelow]
    cp RAW_WALL
    jr nz, .cvFloor
    ld a, [wCvBB]
    add T_BFLOOR_OV
    jr .cvPut
.cvFloor
    ld a, [wCvB]
    add T_BFLOOR
    jr .cvPut
.cvWall
    ld a, [wCvBelow]
    cp RAW_WALL
    jr nz, .cvPlainWall
    ld a, [wCvBB]
    ld c, a
    ld a, [wCvB]
    cp c
    jr nz, .cvPlainWall
    add T_BWALL_OV
    jr .cvPut
.cvPlainWall
    ld a, [wCvB]
    add T_BWALL
    jr .cvPut
.cvKeep
    ld a, RAW_WATER
.cvPut
    ld [hl+], a
    inc de
    pop bc
    dec c
    jr nz, .cvCol
    pop de
    pop hl
    ld bc, BUF_W
    add hl, bc
    ld a, e
    add 32
    ld e, a
    jr nc, .cvNc
    inc d
.cvNc
    pop bc
    dec b
    jr nz, .cvRow

    call AutotileWater
    call RepairBridges
    call PlaceGiantTrees
    call PlaceGates
    call PlaceChest
    call PlaceLights
    ; fall-through

; Riga di stato: "LV nn  Knn" e cuori
DrawHUD:
    ld hl, wBGBuf + HUD_ROW * BUF_W
    ld bc, 20
    ld a, T_BLACK
    call Memset
    ld a, FONT_INV
    ld [wFontOfs], a
    ld de, wBGBuf + HUD_ROW * BUF_W
    ld hl, strLv
    call PrintStr
    ld a, [wLevel]
    call PutNum3
    ld hl, strKeys
    call PrintStr
    ld a, [wKeys]
    call PutNum2
    xor a
    ld [wFontOfs], a
    ld de, wBGBuf + HUD_ROW * BUF_W + 12
    ld a, [wHearts]
    ld b, a
    ld a, [wMaxHP]
    inc a
    srl a
    ld c, a                 ; contenitori (l'ultimo puo' essere mezzo)
.heart
    ld a, b
    cp 2
    jr nc, .full
    and a
    ld a, T_HEART_E
    jr z, .put
    ld a, T_HEART_H
    ld b, 0
    jr .put
.full
    ld a, T_HEART
    dec b
    dec b
.put
    ld [de], a
    inc de
    dec c
    jr nz, .heart
    call DrawPotionsHUD
    call DrawBossBar
    ld a, 1
    ld [wHudDirty], a
    ret

; a = 0..255 -> tre caratteri, senza zeri iniziali
PutNum3:
    ld b, 0
.h
    cp 100
    jr c, .t
    sub 100
    inc b
    jr .h
.t
    ld c, a
    ld a, b
    and a
    jr z, .noH
    call PutDigit
    ld a, c
    jr PutNum2
.noH
    ld a, " "
    call PutChar
    ld a, c
    cp 10
    jr nc, PutNum2
    ld a, " "
    call PutChar
    ld a, c
    jp PutDigit

; a = 0..99 -> due cifre
PutNum2:
    ld b, 0
.tens
    cp 10
    jr c, .units
    sub 10
    inc b
    jr .tens
.units
    push af
    ld a, b
    call PutDigit
    pop af
    jp PutDigit

; Cancelli: sui lati aperti fra una stanza di castello e una esterna.
; Il varco sul bordo (unica tile non-albero di quel lato) diventa un cancello,
; chiuso se il giocatore non ha la chiave di quel castello.
PlaceGates:
    call CurCellIndex
    ld c, a
    ld hl, wCMask
    call AddAToHL
    ld a, [hl]
    ld [wMeMask], a
    ld hl, wL1
    ld a, c
    call AddAToHL
    ld a, [hl]
    ld [wGateBits], a
    push bc
    call IsCastleClosed
    pop bc
    ld a, T_GATE
    jr c, .closed
    ld a, T_GATE_OPEN
.closed
    ld [wGateTile], a
    ; N
    ld a, [wGateBits]
    bit 0, a
    jr z, .noN
    ld a, [wScrY]
    and a
    jr z, .noN
    ld a, c
    sub L1_W
    call MaskDiffers
    jr z, .noN
    ld hl, wBGBuf
    ld de, 1
    ld b, MAZE_TW
    call GateOnLine
.noN
    ; S
    ld a, [wGateBits]
    bit 2, a
    jr z, .noS
    ld a, [wScrY]
    cp L1_H - 1
    jr z, .noS
    ld a, c
    add L1_W
    call MaskDiffers
    jr z, .noS
    ld hl, wBGBuf + (MAZE_TH - 1) * BUF_W
    ld de, 1
    ld b, MAZE_TW
    call GateOnLine
.noS
    ; W
    ld a, [wGateBits]
    bit 3, a
    jr z, .noW
    ld a, [wScrX]
    and a
    jr z, .noW
    ld a, c
    dec a
    call MaskDiffers
    jr z, .noW
    ld hl, wBGBuf
    ld de, BUF_W
    ld b, MAZE_TH
    call GateOnLine
.noW
    ; E
    ld a, [wGateBits]
    bit 1, a
    ret z
    ld a, [wScrX]
    cp L1_W - 1
    ret z
    ld a, c
    inc a
    call MaskDiffers
    ret z
    ld hl, wBGBuf + MAZE_TW - 1
    ld de, BUF_W
    ld b, MAZE_TH
    ; fall-through

; hl = inizio del lato, de = passo, b = lunghezza
GateOnLine:
    ld a, [hl]
    call TileClass
    and a                   ; il varco e' l'unica tile di pavimento del lato
    jr nz, .next
    ld a, [wGateTile]
    ld [hl], a
    ret
.next
    add hl, de
    dec b
    jr nz, GateOnLine
    ret

; a = indice della cella vicina -> nz se la sua maschera e' diversa
MaskDiffers:
    ld hl, wCMask
    call AddAToHL
    ld a, [wMeMask]
    cp [hl]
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
    call SetDayPalette
    call LoadTextTiles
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
    ; stanze di castello in bianco
    ld hl, wCMask
    ld de, _SCRN0 + MAP_ROW * 32 + MAP_COL
    ld b, L1_H
.cr
    ld c, L1_W
.cc
    ld a, [hl+]
    and a
    jr z, .cn
    ld a, [de]
    add T_MAPC - T_MAP
    ld [de], a
.cn
    inc de
    dec c
    jr nz, .cc
    ld a, e
    add 32 - L1_W
    ld e, a
    jr nc, .cnc
    inc d
.cnc
    dec b
    jr nz, .cr
    ; "CASTLE nn OPEN/LOCKED"
    ld hl, strCastle
    ld de, _SCRN0 + 15 * 32 + 2
    call PrintStr
    call CastleIndex
    call PutNum2
    call IsCastleClosed
    ld hl, strOpen
    jr nc, .st
    ld hl, strLocked
.st
    call PrintStr
    ld hl, wShadowOAM + 4
    ld a, [wScrY]
    ld b, a
    ld a, [wScrX]
    ld c, a
    ld a, T_MARK
    call PlaceMapSprite
    ; chiave o stella ancora da prendere nel centro del castello
    call RegionItem
    and a
    jr z, .noFlag
    cp ITEM_STAR
    ld a, T_STAR
    jr z, .flag
    ld a, T_KEY
.flag
    push af
    ld a, [wCastleCY]
    ld b, a
    ld a, [wCastleCX]
    ld c, a
    pop af
    ld hl, wShadowOAM + 8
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
    ; regione del castello da aprire (chiave) e dell'ultimo (stella)
    ld a, [wKeys]
    cp LAST_CASTLE
    jr nc, .noKey
    call CastleRegion
    ld hl, wShadowOAM + 12
    ld a, T_KEY
    call PlaceMapSprite
.noKey
    ld a, LAST_CASTLE
    call CastleRegion
    ld hl, wShadowOAM + 8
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
    call SetDayPalette
    call LoadTextTiles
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
strContinue: db "CONTINUE", 0
strNewGame:  db "NEW GAME", 0
strLv:     db "LV", 0
strKeys:   db " K", 0
strCastle: db "CASTLE ", 0
strOpen:   db " OPEN", 0
strLocked: db " LOCKED", 0
strRegion: db "REGION ", 0
strWorld:  db "WORLD", 0
strHint:   db "START: NEXT", 0
strWin:    db "YOU WIN!", 0
