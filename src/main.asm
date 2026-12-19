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

DEF MAP_COL EQU 1       ; mappa dei dintorni: 18x11 stanze attorno al giocatore
DEF MAP_ROW EQU 3
DEF LMAP_W  EQU 18
DEF LMAP_H  EQU 11
DEF WMAP_COL EQU 3      ; mappa del mondo: 14x14 tile, 112 pixel per 100 stanze
DEF WMAP_ROW EQU 2
DEF WMAP_T   EQU 14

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
wMapX0:     ds 1
wMapY0:     ds 1
wMapCX:     ds 1
wMapCY:     ds 1
wCurX:      ds 1
wCurY:      ds 1
wRepeat:    ds 1
wMapBuf:    ds LMAP_W * LMAP_H
wItem:      ds 1            ; oggetto nella schermata (ITEM_*)
wHudDirty:  ds 1
wEntryPX:   ds 1            ; dove si rinasce se si perdono tutti i cuori
wEntryPY:   ds 1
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
    call StartWorld
    ld a, [wCastleG]        ; si parte nel centro del primo castello
    ld [wGX], a
    ld a, [wCastleG + 1]
    ld [wGY], a
    xor a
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
    call LoadScreen
    jr GameLoop

; Mondo dal seme: castelli, labirinto 100x100 (nella SRAM), interni dei castelli.
; Ci vuole quasi due secondi: intanto lo schermo dice che cosa succede.
StartWorld:
    call LCDOff
    call ClearBGMap
    call HideSprites
    xor a
    ldh [rSCX], a
    ldh [rSCY], a
    ld hl, strBuilding
    ld de, _SCRN0 + 8 * 32 + 3
    call PrintStr
    call LCDOn
    call PlaceCastles
    call GenWorld
    jp CarveCastles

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
    bit PADB_SELECT, a
    jp nz, ShowRegionMap
    bit PADB_START, a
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

; --- Uscite: aggiorna le coordinate e ricarica ------------------------------
ExitEast:
    ld hl, wGX
    inc [hl]
    xor a
    ld [wPX], a
    jp LoadScreen

ExitWest:
    ld hl, wGX
    dec [hl]
    ld a, (MAZE_TW - 1) * 8
    ld [wPX], a
    jp LoadScreen

ExitSouth:
    ld hl, wGY
    inc [hl]
    xor a
    ld [wPY], a
    jp LoadScreen

ExitNorth:
    ld hl, wGY
    dec [hl]
    ld a, (MAZE_TH - 1) * 8
    ld [wPY], a
    jp LoadScreen

; Genera la schermata (wGX, wGY) e la mostra.
LoadScreen:
    call LCDOff
    xor a
    ld [wBossT], a          ; (l'HUD di RenderScreen non mostra la barra)
    ld a, [wPX]
    ld [wEntryPX], a
    ld a, [wPY]
    ld [wEntryPY], a
    call GenScreen
    call RenderScreen
    call MarkSeen           ; la stanza esce dalla nebbia della mappa
    ; oggetto e mostri
    xor a
    ld [wItem], a
    call AtCastleCenter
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

; a = 1 se la schermata corrente e' una stanza di castello, altrimenti 0
CurCellMask:
    ld a, [wCurCastle]
    cp $FF
    ld a, 0
    ret z
    inc a
    ret

; z se la schermata corrente e' il centro del suo castello
AtCastleCenter:
    call CurCellMask
    and a
    jr z, .no
    ld a, [wCastleCX]
    ld b, a
    ld a, [wGX]
    cp b
    ret nz
    ld a, [wCastleCY]
    ld b, a
    ld a, [wGY]
    cp b
    ret
.no
    inc a                   ; nz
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
    ld a, [wPBits]
    ld [wGateBits], a
    bit 0, a
    jr z, .noN
    ld de, $00FF            ; d = dx 0, e = dy -1
    call GateSide
    jr z, .noN
    ld hl, wBGBuf
    ld de, 1
    ld b, MAZE_TW
    call GateOnLine
.noN
    ld a, [wGateBits]
    bit 2, a
    jr z, .noS
    ld de, $0001
    call GateSide
    jr z, .noS
    ld hl, wBGBuf + (MAZE_TH - 1) * BUF_W
    ld de, 1
    ld b, MAZE_TW
    call GateOnLine
.noS
    ld a, [wGateBits]
    bit 3, a
    jr z, .noW
    ld de, $FF00
    call GateSide
    jr z, .noW
    ld hl, wBGBuf
    ld de, BUF_W
    ld b, MAZE_TH
    call GateOnLine
.noW
    ld a, [wGateBits]
    bit 1, a
    ret z
    ld de, $0100
    call GateSide
    ret z
    ld hl, wBGBuf + MAZE_TW - 1
    ld de, BUF_W
    ld b, MAZE_TH
    jr GateOnLine

; d = dx, e = dy della stanza vicina -> z se su quel lato non c'e' cancello,
; altrimenti nz e wGateTile = cancello aperto o chiuso
GateSide:
    ld a, [wGX]
    add d
    ld b, a
    ld a, [wGY]
    add e
    ld c, a
    call CastleAt
    ld d, a
    ld a, [wCurCastle]
    cp d
    ret z                   ; stessa parte: nessun confine
    cp $FF
    jr nz, .mine
    ld a, d                 ; il cancello e' del castello vicino
.mine
    ld b, a
    ld a, [wKeys]
    cp b
    ld a, T_GATE
    jr c, .t
    ld a, T_GATE_OPEN
.t
    ld [wGateTile], a
    or 1
    ret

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

; -----------------------------------------------------------------------------
; Mappe (START): dintorni -> mondo -> gioco
; -----------------------------------------------------------------------------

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

; Fa lampeggiare il marcatore del giocatore (sprite 1, Y salvata in wMarkY)
BlinkMark:
    ld hl, wFrame
    inc [hl]
    ld a, [hl]
    and %00010000
    ld a, [wMarkY]
    jr z, .show
    xor a
.show
    ld [wShadowOAM + 4], a
    ret

; -> a = frecce da eseguire ora: appena premute, o tenute (dopo un ritardo,
; poi a ogni chiamata)
DEF REP_DELAY EQU 10
DirRepeat:
    ldh a, [hJoyPressed]
    and $F0
    jr z, .held
    ld b, a
    ld a, REP_DELAY
    ld [wRepeat], a
    ld a, b
    ret
.held
    ldh a, [hJoyHeld]
    and $F0
    ret z
    ld b, a
    ld hl, wRepeat
    dec [hl]
    ld a, 0
    ret nz
    inc [hl]
    ld a, b
    ret

; Prepara una schermata mappa: hl = titolo, de = suggerimento (riga 16)
MapScreenCommon:
    push de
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
    pop hl
    ld de, _SCRN0 + 16 * 32
    jp PrintStr

; --- Mappa dei dintorni (SELECT) ---------------------------------------------
; Le stanze mai visitate sono nella nebbia. Frecce: scorre. SELECT: mondo.
; B: torna al gioco.
ShowRegionMap:
    ld a, [wGX]
    ld [wMapCX], a
    ld a, [wGY]
    ld [wMapCY], a
LocalMapAt:
    ld hl, strMapT
    ld de, strHintL
    call MapScreenCommon
    ; finestra centrata su (wMapCX, wMapCY), dentro il mondo
    ld a, [wMapCX]
    sub LMAP_W / 2
    jr nc, .x1
    xor a
.x1
    cp WORLD_W - LMAP_W + 1
    jr c, .x2
    ld a, WORLD_W - LMAP_W
.x2
    ld [wMapX0], a
    ld a, [wMapCY]
    sub LMAP_H / 2
    jr nc, .y1
    xor a
.y1
    cp WORLD_H - LMAP_H + 1
    jr c, .y2
    ld a, WORLD_H - LMAP_H
.y2
    ld [wMapY0], a
    call BuildMapBuf
    ld hl, wMapBuf
    ld de, _SCRN0 + MAP_ROW * 32 + MAP_COL
    ld c, LMAP_H
    call CopyMapRows
    call PrintMapTitle
    ; "CASTLE nn OPEN/LOCKED" se il giocatore e' in un castello
    call CurCellMask
    and a
    jr z, .noCastle
    ld hl, strCastle
    ld de, _SCRN0 + 15 * 32 + 2
    call PrintStr
    call CastleIndex
    inc a
    call PutNum2
    call IsCastleClosed
    ld hl, strOpen
    jr nc, .st
    ld hl, strLocked
.st
    call PrintStr
.noCastle
    call LocalMarkers
    call LCDOn
.loop
    call WaitVBlank
    call ReadJoypad
    call BlinkMark
    ldh a, [hJoyPressed]
    bit PADB_B, a
    jp nz, ExitMap
    bit PADB_SELECT, a
    jr z, .dirs
    ld a, [wMapX0]
    add LMAP_W / 2
    ld [wCurX], a
    ld a, [wMapY0]
    add LMAP_H / 2
    ld [wCurY], a
    jp WorldMapAt
.dirs
    call DirRepeat
    and a
    jr z, .loop
    ld c, 0                 ; c = 1 se la finestra si sposta
    ld hl, wMapX0
    bit PADB_LEFT, a
    jr z, .nl
    inc [hl]
    dec [hl]
    jr z, .nl
    dec [hl]
    inc c
.nl
    bit PADB_RIGHT, a
    jr z, .nr
    ld b, a
    ld a, [hl]
    cp WORLD_W - LMAP_W
    ld a, b
    jr nc, .nr
    inc [hl]
    inc c
.nr
    ld hl, wMapY0
    bit PADB_UP, a
    jr z, .nu
    inc [hl]
    dec [hl]
    jr z, .nu
    dec [hl]
    inc c
.nu
    bit PADB_DOWN, a
    jr z, .nd
    ld a, [hl]
    cp WORLD_H - LMAP_H
    jr nc, .nd
    inc [hl]
    inc c
.nd
    ld a, c
    and a
    jr z, .loop
    ; ridisegna a LCD acceso: buffer in WRAM, poi due VBlank per la copia
    call BuildMapBuf
    call LocalMarkers
    call WaitVBlank
    ld hl, wMapBuf
    ld de, _SCRN0 + MAP_ROW * 32 + MAP_COL
    ld c, 4
    call CopyMapRows
    push hl
    push de
    call WaitVBlank
    pop de
    pop hl
    ld c, 4
    call CopyMapRows
    push hl
    push de
    call WaitVBlank
    pop de
    pop hl
    ld c, LMAP_H - 8
    call CopyMapRows
    call PrintMapTitle
    jp .loop

ExitMap:
    call ShowGameScreen
    jp GameLoop

; "MAP xx,yy": centro della finestra
PrintMapTitle:
    ld de, _SCRN0 + 1 * 32 + MAP_COL + 4
    ld a, [wMapX0]
    add LMAP_W / 2
    call PutNum2
    call PutComma
    ld a, [wMapY0]
    add LMAP_H / 2
    jp PutNum2

; hl = wMapBuf..., de = VRAM, c = righe da copiare -> hl, de alla riga dopo.
; Quattro righe (o tre e il titolo) stanno comode in un VBlank.
CopyMapRows:
.r
    REPT LMAP_W
    ld a, [hl+]
    ld [de], a
    inc e
    ENDR
    ld a, e
    add 32 - LMAP_W
    ld e, a
    jr nc, .nc
    inc d
.nc
    dec c
    jr nz, .r
    ret

; Tile della finestra in wMapBuf (dalla SRAM: non tocca la VRAM)
BuildMapBuf:
    ld hl, wMapBuf
    ld a, [wMapY0]
    ld c, a
.r
    ld a, [wMapX0]
    ld b, a
.c
    push hl
    call MapTile
    pop hl
    ld [hl+], a
    inc b
    ld a, [wMapX0]
    add LMAP_W
    cp b
    jr nz, .c
    inc c
    ld a, [wMapY0]
    add LMAP_H
    cp c
    jr nz, .r
    ret

; b = gx, c = gy -> a = tile della stanza sulla mappa. Preserva bc.
MapTile:
    push bc
    call RamOn
    ld de, SAVE_SEEN
    call GridBit
    and [hl]
    push af
    call RamOff
    pop af
    pop bc
    ld a, T_FOG
    ret z                   ; mai visitata
    call WorldCell
    cpl
    and $0F
    add T_MAP
    ld l, a
    call CastleAt
    inc a
    ld a, l
    ret z
    add T_MAPC - T_MAP      ; stanza di castello: in bianco
    ret

; Giocatore (lampeggia), chiave del prossimo castello, stella dell'ultimo
LocalMarkers:
    ld a, [wGX]
    ld b, a
    ld a, [wGY]
    ld c, a
    ld hl, wShadowOAM + 4
    ld a, T_MARK
    call LocalSpr
    ld a, [wShadowOAM + 4]
    ld [wMarkY], a
    xor a
    ld [wShadowOAM + 12], a
    ld a, [wKeys]
    cp LAST_CASTLE
    jr nc, .noKey
    call CastleCenterBC
    ld hl, wShadowOAM + 12
    ld a, T_KEY
    call LocalSpr
.noKey
    ld a, LAST_CASTLE
    call CastleCenterBC
    ld hl, wShadowOAM + 8
    ld a, T_STAR
    ; fall-through

; b = gx, c = gy, a = tile, hl = &OAM: sprite sulla stanza, nascosto se la
; stanza e' fuori dalla finestra
LocalSpr:
    push af
    ld a, [wMapX0]
    ld d, a
    ld a, b
    sub d
    ld d, a                 ; colonna
    ld a, [wMapY0]
    ld e, a
    ld a, c
    sub e
    ld e, a                 ; riga
    ld a, d
    cp LMAP_W
    jr nc, .hide
    ld a, e
    cp LMAP_H
    jr nc, .hide
    pop af
    ld b, e
    ld c, d
    jp PlaceMapSprite
.hide
    pop af
    xor a
    ld [hl], a
    ret

; a = castello -> b = gx, c = gy del centro. Usa hl.
CastleCenterBC:
    add a
    ld hl, wCastleG
    call AddAToHL
    ld b, [hl]
    inc hl
    ld c, [hl]
    ret

; --- Mappa del mondo ---------------------------------------------------------
; Una cornice e gli sprite di castelli, chiave, stella e giocatore, in scala
; (una stanza = 9/8 di pixel). Frecce: cursore. A: dintorni del cursore.
; SELECT: dintorni del giocatore. B: torna al gioco.
WorldMapAt:
    ld hl, strWorld
    ld de, strHintW
    call MapScreenCommon
    ld hl, _SCRN0 + WMAP_ROW * 32 + WMAP_COL
    ld c, 0
.fr
    ld b, 0
.fc
    ld e, 0
    ld a, c
    and a
    jr nz, .f1
    set 0, e
.f1
    cp WMAP_T - 1
    jr nz, .f2
    set 2, e
.f2
    ld a, b
    and a
    jr nz, .f3
    set 3, e
.f3
    cp WMAP_T - 1
    jr nz, .f4
    set 1, e
.f4
    ld a, e
    add T_MAP
    ld [hl+], a
    inc b
    ld a, b
    cp WMAP_T
    jr nz, .fc
    ld a, 32 - WMAP_T
    call AddAToHL
    inc c
    ld a, c
    cp WMAP_T
    jr nz, .fr
    ; castelli (sprite 4..12): pieni quelli conquistati; quello della chiave
    ; e l'ultimo hanno solo la chiave e la stella
    ld hl, wShadowOAM + 16
    ld de, wCastleG
.k
    ld a, [de]
    ld b, a
    inc de
    ld a, [de]
    ld c, a
    inc de
    ld a, e
    sub LOW(wCastleG) + 2
    srl a                   ; indice del castello
    push hl
    ld hl, wKeys
    cp [hl]
    pop hl
    jr z, .skip             ; (la chiave)
    ld a, T_CASTLE_S + 1
    jr c, .spr
    dec a
.spr
    call WorldSprite
.skip
    ld a, e
    cp LOW(wCastleG + LAST_CASTLE * 2)
    jr nz, .k
    ASSERT HIGH(wCastleG) == HIGH(wCastleG + NUM_CASTLES * 2)
    ld a, LAST_CASTLE
    call CastleCenterBC
    ld hl, wShadowOAM + 8
    ld a, T_STAR
    call WorldSprite
    ld a, [wKeys]
    cp LAST_CASTLE
    jr nc, .noKey
    call CastleCenterBC
    ld hl, wShadowOAM + 12
    ld a, T_KEY
    call WorldSprite
.noKey
    ld a, [wGX]
    ld b, a
    ld a, [wGY]
    ld c, a
    ld hl, wShadowOAM + 4
    ld a, T_MARK
    call WorldSprite
    ld a, [wShadowOAM + 4]
    ld [wMarkY], a
    call PlaceCursor
    call PrintCurPos
    call LCDOn
.loop
    call WaitVBlank
    call PrintCurPos        ; (subito, finche' dura il VBlank)
    call ReadJoypad
    call BlinkMark
    ldh a, [hJoyPressed]
    bit PADB_B, a
    jp nz, ExitMap
    bit PADB_SELECT, a
    jp nz, ShowRegionMap
    bit PADB_A, a
    jr z, .dirs
    ld a, [wCurX]
    ld [wMapCX], a
    ld a, [wCurY]
    ld [wMapCY], a
    jp LocalMapAt
.dirs
    call DirRepeat
    and a
    jr z, .loop
    ld hl, wCurX
    bit PADB_LEFT, a
    jr z, .nl
    inc [hl]
    dec [hl]
    jr z, .nl
    dec [hl]
.nl
    bit PADB_RIGHT, a
    jr z, .nr
    ld b, a
    ld a, [hl]
    cp WORLD_W - 1
    ld a, b
    jr nc, .nr
    inc [hl]
.nr
    ld hl, wCurY
    bit PADB_UP, a
    jr z, .nu
    inc [hl]
    dec [hl]
    jr z, .nu
    dec [hl]
.nu
    bit PADB_DOWN, a
    jr z, .nd
    ld a, [hl]
    cp WORLD_H - 1
    jr nc, .nd
    inc [hl]
.nd
    call PlaceCursor
    jr .loop

; Cursore (sprite 0) sulla stanza (wCurX, wCurY)
PlaceCursor:
    ld a, [wCurX]
    ld b, a
    ld a, [wCurY]
    ld c, a
    ld hl, wShadowOAM
    ld a, T_CURSOR
    jp WorldSprite

; "WORLD xx,yy": stanza sotto il cursore
PrintCurPos:
    ld de, _SCRN0 + 1 * 32 + MAP_COL + 6
    ld a, [wCurX]
    call PutNum2
    call PutComma
    ld a, [wCurY]
    jp PutNum2

; b = gx, c = gy, a = tile, hl = &OAM -> sprite centrato sulla stanza, hl += 4
WorldSprite:
    push af
    ld a, c
    srl a
    srl a
    srl a
    add c
    add 16 + WMAP_ROW * 8 - 3
    ld [hl+], a
    ld a, b
    srl a
    srl a
    srl a
    add b
    add 8 + WMAP_COL * 8 - 3
    ld [hl+], a
    pop af
    ld [hl+], a
    xor a
    ld [hl+], a
    ret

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
strMapT:   db "MAP", 0
strWorld:  db "WORLD", 0
strHintL:  db "SELECT:WORLD  B:BACK", 0
strHintW:  db " A:ZOOM  B:BACK", 0
strWin:    db "YOU WIN!", 0
strBuilding: db "BUILDING WORLD", 0
