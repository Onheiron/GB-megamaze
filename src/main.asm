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
    ldh a, [hHudBGP]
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
DEF DAY_BGP   EQU %11100001 ; palette del giorno
DEF HUD_BGP   EQU %00101101 ; = quella del giorno con 1 e 3 scambiati (gfx.asm)
DEF GAME_SCX  EQU 252       ; -4 px: centra le 19 colonne nei 160 px
DEF STEP_PX   EQU 8         ; un passo = una tile; la velocita' e' in stats.asm
DEF OAMF_PRI   EQU $80      ; sprite dietro ai colori 1-3 dello sfondo
DEF OAMF_PAL1  EQU $10      ; sprite con OBP1 (solo il prossimo castello sulla mappa)
DEF OAMF_XFLIP EQU $20
DEF ITEM_TX    EQU L2_W     ; oggetto (chiave/stella) nella cella centrale (4,3)
DEF ITEM_TY    EQU L2_H - 1
; sprite OAM: 0 omino, 1 spada, 2 oggetto, 3.. mostri

INCLUDE "castle.asm"
INCLUDE "level.asm"
INCLUDE "biome.asm"
INCLUDE "monsters.asm"
INCLUDE "stats.asm"
INCLUDE "ai.asm"
INCLUDE "save.asm"
INCLUDE "feature.asm"
INCLUDE "daynight.asm"
INCLUDE "items.asm"
INCLUDE "magic.asm"
INCLUDE "weapons.asm"
INCLUDE "lights.asm"
INCLUDE "enemies.asm"
INCLUDE "creatures.asm"
INCLUDE "shop.asm"
INCLUDE "boss.asm"
INCLUDE "tele.asm"
INCLUDE "ui.asm"
INCLUDE "nav.asm"
INCLUDE "terrain.asm"
INCLUDE "plants.asm"
INCLUDE "tops.asm"
INCLUDE "heads.asm"
INCLUDE "text.asm"
INCLUDE "sound.asm"

SECTION "Shadow OAM", WRAM0, ALIGN[8]
wShadowOAM: ds 160

DEF MAP_COL EQU 1       ; mappa dei dintorni: 18x11 stanze attorno al giocatore
DEF MAP_ROW EQU 4       ; (sotto la finestra del titolo, righe 0..3)
DEF LMAP_W  EQU 18
DEF LMAP_H  EQU 11
DEF WMAP_COL EQU 3      ; mappa del mondo: 14x14 tile, 112 pixel per 100 stanze
DEF WMAP_ROW EQU 4
DEF WMAP_T   EQU 14

; Variabili piu' usate: in HRAM gli accessi (ldh) costano un byte e un ciclo
; in meno. Il mostro corrente (hCur) e' un blocco unico: si copia da/verso gli slot.
SECTION "Hot vars", HRAM
; biome.asm
hBR:        ds 1
; boss.asm
hBossT::    ds 1                ; boss in corso (0 nessuno)
hBossX:     ds 1
hBossY:     ds 1
hBossHP:    ds 1
hBossInv:   ds 1
hBossDie:   ds 1
hBossHide:  ds 1
hBossTh:    ds 1                ; tema (terreno), $FF per i mini boss
; castle.asm
hCurCastle:: ds 1               ; castello della stanza corrente ($FF = fuori)
hKeys::     ds 1                ; castelli conquistati (oggetti presi)
hPK:        ds 1
; daynight.asm
hPhase::  ds 1
hRepaint: ds 1
hLCX:      ds 1
hLCY:      ds 1
; feature.asm
hFX:        ds 1
hFY:        ds 1
; items.asm
hCnt:      ds 1
hToast:    ds 1
; level.asm
hLevel::    ds 1
; main.asm
hPX:        ds 1            ; posizione pallina in pixel nella griglia 19x17
hPY:        ds 1
hSteps:     ds 1
hNTX:       ds 1
hNTY:       ds 1
hTmp:       ds 1
hFacing:    ds 1            ; 0 giu', 1 su, 2 destra, 3 sinistra
hFontOfs:   ds 1            ; 0 = font normale, FONT_INV = font invertito
hFrame:     ds 1
hItem:      ds 1            ; oggetto nella schermata (ITEM_*)
; maze.asm
hMW:         ds 1
hMH:         ds 1
hPBits:      ds 1   ; bit della cella "genitore"
hGX::        ds 1   ; stanza nel mondo (0..99)
hGY::        ds 1
; monsters.asm
hCur:                           ; mostro corrente (copia dello slot)
hCState:    ds 1
hCX:        ds 1                ; posizione in pixel (come hPX)
hCY:        ds 1
hCTX:       ds 1                ; destinazione
hCTY:       ds 1
hCPX:       ds 1                ; ultima tile allineata
hCPY:       ds 1
hCSpd:      ds 1
hCHP:       ds 1
hCStun:     ds 1
hCTimer:    ds 1
hCDir:      ds 1
hCHit:      ds 1                ; gia' colpito dal fendente corrente
hCType:     ds 1                ; MT_*
hCAux:      ds 1                ; melma: 1 = piccola; scheletro: attesa del lancio
hCAcc:      ds 1                ; frazione di pixel del passo
hCCool:     ds 1                ; frame prima del prossimo morso
hCKnock:    ds 1                ; tile di spinta ancora da fare
hCSlow:     ds 1                ; frame di rallentamento (magic.asm)
hCZap:      ds 1                ; danno magico in sospeso (magic.asm)
    ASSERT @ - hCur == MON_SIZE
hMsx:       ds 1
hMsy:       ds 1
hMtmp:      ds 1
hHearts::   ds 1                ; salute in mezzi cuori
hMaxHP::    ds 1                ; cuori massimi del giocatore (mezzi cuori)
hInvuln::   ds 1
hSword::    ds 1
; save.asm
hTools::  ds 1      ; strumenti posseduti (bit TOOLB_*)
hPotions:: ds 1     ; pozioni nello zaino
; sound.asm
hNight:     ds 1
; tele.asm
hTeleSel:   ds 1
hDots:      ds 1            ; 1 = "BUILDING WORLD" coi puntini (VBlank)
; terrain.asm
hTSide:     ds 1
hTT:        ds 1            ; valore da segnare / dipingere
hTPX:       ds 1            ; fondo della fila nel castello
hTPY:       ds 1
hTN:        ds 1
hTChg:      ds 1
hSlideB::   ds 1            ; ultima direzione tentata (per scivolare)
hSlideC::   ds 1

SECTION "Dots", ROM0
; "BUILDING WORLD...": nel VBlank, ogni 16 frame 0, 1, 2, 3 puntini
DotsTick:
    push bc
    push hl
    ld hl, wDotsT
    inc [hl]
    ld a, [hl]
    and 15
    jr nz, .end
    ld a, [hl]
    swap a
    and 3
    ld b, a
    ld a, [wDotsAt]
    ld l, a
    ld a, [wDotsAt + 1]
    ld h, a
    ld c, 3
.l
    ld a, b
    and a
    ld a, " "
    jr z, .put
    dec b
    ld a, "."
.put
    ld [hl+], a
    dec c
    jr nz, .l
.end
    pop hl
    pop bc
    ret


SECTION "Prop print", ROM0
; --- Font proporzionale ------------------------------------------------------
; Ogni stringa si disegna pixel per pixel in tile scelte da PropRender (banco
; 2, ui.asm) fra quelle che il modo (PROP_MODE) permette; cifre, cursori e
; cornici restano tile del font. Se le tile non bastano: font normale.
PropPrint:
    push bc
    push hl
    ldh a, [hCurBank]
    push af
    call Bank3
    push de
    ld de, wPropStr
    ld b, PROP_MAX
.c
    ld a, [hl+]
    ld [de], a
    inc de
    and a
    jr z, .cd
    dec b
    jr nz, .c
    xor a
    ld [de], a
.cd
    ld a, l
    ld [wPropEnd], a
    ld a, h
    ld [wPropEnd + 1], a
    pop de
    pop af
    ldh [hCurBank], a
    ld [rROMB0], a
    ld a, e
    ld [wPropDst], a
    ld a, d
    ld [wPropDst + 1], a
    ld hl, PropRender
    call Call2                  ; carry se le tile non bastano
    pop hl
    pop bc
    jp c, PrintStr.mono
    ld a, [wPropDst]
    ld e, a
    ld a, [wPropDst + 1]
    ld d, a
    ld a, [wPropEnd]
    ld l, a
    ld a, [wPropEnd + 1]
    ld h, a
    xor a
    ret

; a = modo del font proporzionale (PM_*)
PropMode::
    ld hl, PropModeB2
    ; fall-through

; Chiama hl nel banco 2 e torna al banco di chi chiama. a passa in entrata;
; in uscita passano il carry, de e hl (bc no).
Call2::
    ld c, a
    ldh a, [hCurBank]
    push af
    ld a, 2
    ldh [hCurBank], a
    ld [rROMB0], a
    ld a, c
    call .hl
    pop bc
    ld a, b
    ldh [hCurBank], a
    ld [rROMB0], a
    ret
.hl
    jp hl

; Dopo la pausa (dal banco 2, LCD acceso): le tile dei nemici nuovi, che il
; menu ha usato per le scritte
PropUnpause::
    call Bank3
    ld hl, EnemyGfx3
    ld de, _VRAM + T_SNAIL * 16
    ld bc, EnemyGfx3.end - EnemyGfx3
.l
    ld a, [hl+]
    call PutTile
    dec bc
    ld a, b
    or c
    jr nz, .l
    ld a, 2
    ldh [hCurBank], a
    ld [rROMB0], a
    ret


SECTION "Game vars", WRAM0
wBGBuf:     ds BUF_W * BUF_ROWS
wDX:        ds 1
wDY:        ds 1
wStepHalf:  ds 1
wWalkPhase: ds 1            ; alterna il piede a ogni passo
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
wHudDirty:  ds 1
wEntryPX:   ds 1            ; dove si rinasce se si perdono tutti i cuori
wEntryPY:   ds 1
wTmp2:      ds 1
wTmp3:      ds 1
wCvBelow:   ds 1
wCvB:       ds 1
wMenu:      ds 1
wNewRun:    ds 1
wFromMenu:  ds 1            ; 1 = la pagina aperta viene dal menu di pausa
wDotsT:     ds 1            ; frame dei puntini
wDotsAt:    ds 2            ; dove vanno
DEF PROP_MAX EQU 20
wPropOn:    ds 1            ; modo del font proporzionale (PM_*, 0 = spento)
wPropEnd:   ds 2
wPropStr:   ds PROP_MAX + 1
wPropDst:   ds 2
wFarJp:     ds 3            ; "jp nn" di Call1
wNoSave:    ds 1

SECTION "HRAM", HRAM
hOAMDMA:    ds 8                ; = DMARoutine.end - DMARoutine
hVBlank:    ds 1
hBGP::      ds 1                ; palette del fondo della fase (sopra l'HUD)
hHudBGP::   ds 1                ; palette dalla riga dell'HUD (HUD_BGP in gioco)
hJoyHeld:   ds 1
hJoyPressed: ds 1
hCurBank::  ds 1                ; banco mappato in $4000 (l'audio lo rimette)
hOAMBusy:   ds 1                ; il ciclo sta scrivendo wShadowOAM: niente DMA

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
    ; se il ciclo non ha finito il fotogramma (sfora il VBlank) la OAM
    ; ombra e' a meta': si tiene quella vecchia, intera, ancora un frame
    ldh a, [hOAMBusy]
    and a
    jr nz, .skip
    ld a, HIGH(wShadowOAM)
    call hOAMDMA
.skip
    ld a, 1
    ldh [hVBlank], a
    ldh a, [hDots]
    and a
    call nz, DotsTick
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

; Come Memcpy, ma dal banco 3 (grafica letta solo a LCD spento). Si chiama
; anche da codice del banco 1: si torna sempre al banco 1.
MemcpyBank3::
    call Bank3
    call Memcpy
    ; fall-through

; Banco mappato a $4000. Prima la variabile: l'audio (interruzione del timer)
; mappa il banco 2 e poi rimette questo. Il banco 3 e' solo grafica e testi:
; chi lo mappa deve stare in ROM0 e rimettere il banco 1 prima di tornare.
Bank1::
    ld a, 1
    ldh [hCurBank], a
    ld [rROMB0], a
    ret

; Dal codice del banco 2 (macro FAR1, gfx.asm): chiama la routine in wFarJp,
; del banco 1 o della ROM0 che torna col banco 1, poi rimette il banco 2.
; a e i flag passano in entrata e in uscita, come gli altri registri.
Call1::
    push af
    ld a, 1
    ldh [hCurBank], a
    ld [rROMB0], a
    pop af
    call wFarJp
    push af
    ld a, 2
    ldh [hCurBank], a
    ld [rROMB0], a
    pop af
    ret

; Chiama hl nel banco 2 (codice usato di rado, accanto alla musica) e
; rimette il banco 1. Quel codice chiama la ROM0, e il banco 1 con FAR1
; (anche le routine che rimettono il banco 1: LoadTextTiles...).
Far2::
    ld a, 2
    ldh [hCurBank], a
    ld [rROMB0], a
    call .hl
    jr Bank1
.hl
    jp hl

Bank3::
    ld a, 3
    ldh [hCurBank], a
    ld [rROMB0], a
    ret

; Copia di tile dal banco 3 (nel VBlank o a LCD spento): hl = sorgente,
; de = destinazione allineata a 16, b = tile, c = byte da saltare dopo ogni
; tile. Torna con il banco 1.
CopyTilesB3::
    call Bank3
.t
    REPT 16
    ld a, [hl+]
    ld [de], a
    inc e                       ; dentro una tile: niente riporto
    ENDR
    ld a, e
    and a
    jr nz, .skip
    inc d                       ; fine pagina
.skip
    add c
    ld e, a
    jr nc, .nc
    inc d
.nc
    dec b
    jr nz, .t
    jr Bank1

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

; hl = stringa terminata da 0 (nel banco 3, text.asm, o in RAM), de = destinazione
PrintStr:
    ld a, [wPropOn]             ; font proporzionale (quasi sempre)
    and a
    jp nz, PropPrint
.mono
    ldh a, [hCurBank]           ; (si torna al banco di chi chiama: anche il 2)
    push af
    call Bank3
.l
    ld a, [hl+]
    and a
    jr z, .end
    call PutChar
    jr .l
.end
    pop af
    ldh [hCurBank], a
    ld [rROMB0], a
    xor a
    ret

PutDigit:                   ; a = 0..9 -> [de++]
    add "0"
    jr PutChar

PutComma:
    ld a, ","
    ; fall-through

; a = carattere -> [de++], col font scelto da hFontOfs. Si puo' scrivere in
; VRAM anche a LCD acceso: aspetta che la VRAM sia libera.
PutChar:
    push hl
    ld hl, hFontOfs
    bit 7, [hl]
    jr z, .add
    cp "X"                      ; il font del gioco arriva a 'W'
    jr c, .add
    push hl
    ld hl, XYZChars - "X"
    rst AddAToHL
    ld a, [hl]
    pop hl
.add
    add [hl]
    pop hl
    ; fall-through
; a -> [de++] anche a LCD acceso. Preserva bc, hl.
PutTile::
    push bc
    ld b, a
    di
.w
    ldh a, [rSTAT]
    and STATF_BUSY
    jr nz, .w
    ld a, b
    ld [de], a
    ei
    inc de
    pop bc
    ret
XYZChars:
    db "\"*@"

WaitVBlank:
    xor a
    ldh [hVBlank], a
    ldh [hOAMBusy], a       ; fotogramma finito: questo VBlank fa la DMA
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
    PROP_MODE PM_TEXT           ; schermata di testo: tutte le tile alte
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
    ld hl, $FF80            ; anche la HRAM: all'accensione ha valori a caso
    ld bc, $FFFF - $FF80    ; (non rIE)
    xor a
    call Memset

    ld hl, DMARoutine
    ld de, hOAMDMA
    ld bc, DMARoutine.end - DMARoutine
    call Memcpy

    ld a, DAY_BGP
    ldh [hHudBGP], a
    ld a, $C3                   ; jp (Call1)
    ld [wFarJp], a
    call LoadGraphics
    call SetDayPalette
    ; OBJ: 1 = bianco, 2 = grigio scuro, 3 = nero; OBP1 (solo il prossimo
    ; castello sulla mappa del mondo) al contrario: 1 nero, 3 bianco
    ld a, %11100000
    ldh [rOBP0], a
    ld a, %00011100
    ldh [rOBP1], a
    xor a
    ldh [hJoyHeld], a
    ldh [hJoyPressed], a
    ld a, HUD_ROW * 8
    ldh [rLYC], a
    ld a, STATF_LYC
    ldh [rSTAT], a
    ld a, 1
    ldh [hCurBank], a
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
    PROP_MODE PM_TITLE          ; (il logo occupa le tile alte)
    call HideSprites
    xor a
    ldh [rSCX], a
    ldh [rSCY], a
    call LoadTitleLogo          ; righe 0..11 (gfx.asm)
    call TitleMenu              ; a = 0 continua, 1 nuova run, 2 negozio (shop.asm)
    push af
    ld a, SFX_SELECT
    rst PlaySfx
    call LCDOff                 ; il logo copriva le tile alte
    call LoadHighTiles
    call LoadTextTiles          ; (e i segnalini delle mappe)
    pop af
    and a
    jr z, ContinueGame
    dec a
    jp nz, Shop
    ; fall-through: nuova run

NewGame:
    call ChooseRace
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
    ldh [hGX], a
    ld a, [wCastleG + 1]
    ldh [hGY], a
    xor a
    ldh [hKeys], a
    ldh [hTools], a
    ldh [hPotions], a
    ld [wBItem], a
    ld [wClock+1], a
    ld a, START_HOUR
    ld [wClock], a
    call InitStats
    call RunStart               ; artefatti del profilo (shop.asm)
    ld a, NO_POS
    ld [wSpawnX], a         ; si rinasce alla partenza
    xor a
    ld [wNavMode], a
    ld [wBosses], a
    ld [wBosses+1], a
    call ClearChests
    call MarkChestOpened    ; la pietra della partenza e' gia' attiva
    ld a, 1
    ld [wNewRun], a
    jr EnterGame

ContinueGame:
    call LoadGame
    call ApplyStats
    call StartWorld
    call NavLoad
    ld a, [wEntryPX]
    ldh [hPX], a
    ld a, [wEntryPY]
    ldh [hPY], a
    ; fall-through

EnterGame:
    xor a
    ldh [hSteps], a
    ldh [hFacing], a
    ld [wWalkPhase], a
    ldh [hInvuln], a
    ld [wDead], a
    ldh [hSword], a
    ldh [hToast], a
    ld [wTeleReq], a
    ldh [hSlideB], a
    ldh [hSlideC], a
    ld [wKnockN], a
    call FxClear
    xor a
    ld [wKnockMv], a
    ld [wSwordCool], a
    ld [wMoveAcc], a
    call UpdateTerrTools
    ld hl, wNewRun
    ld a, [hl]
    ld [hl], 0
    and a
    jr nz, .new
    call LoadScreen         ; si continua dove si era (hPX, hPY salvati)
    jr GameLoop
.new
    ldh a, [hGX]
    ld b, a
    ldh a, [hGY]
    ld c, a
    call GoToRoom           ; davanti alla pietra della partenza
    ld a, [wChestX]
    cp NO_POS
    jr z, GameLoop          ; (nessun vicolo cieco: nessuna pietra)
    call TeleAdd            ; nella lista, e ci si rinasce
    call SetSpawn
    call SaveGame
    jr GameLoop

; b = gx, c = gy -> z se e' la stanza di partenza. Preserva bc, de, hl.
IsStartRoom::
    ld a, [wCastleG]
    cp b
    ret nz
    ld a, [wCastleG + 1]
    cp c
    ret

; Mondo dal seme: castelli, labirinto 100x100 (nella SRAM), interni dei castelli.
; Ci vuole quasi due secondi: intanto lo schermo dice che cosa succede.
StartWorld:
    call LCDOff
    call ClearBGMap
    call HideSprites
    xor a
    ldh [rSCX], a
    ldh [rSCY], a
    BOX 0, 7, 20, 3
    TEXT strBuilding, 2, 8
    ld a, e                     ; i puntini subito dopo
    ld [wDotsAt], a
    ld a, d
    ld [wDotsAt + 1], a
    xor a
    ld [wDotsT], a
    inc a
    ldh [hDots], a              ; i puntini (DotsTick, nel VBlank)
    call LCDOn
    call PlaceCastles
    call GenWorld
    call CarveCastles
    call MakeTerrOrder
    call PlaceItemRooms
    xor a
    ldh [hDots], a
    ret

; -----------------------------------------------------------------------------
; Loop di gioco
; -----------------------------------------------------------------------------
GameLoop:
    call WaitVBlank
    ld a, 1                 ; da qui a WaitVBlank la OAM ombra cambia
    ldh [hOAMBusy], a
    call FlushHUD           ; subito, finche' siamo nel VBlank
    call FlushVQ
    call AnimLights
    call AnimPlants
    call TickClock
    call RepaintStep
    call UpdateMood
    ld hl, hFrame
    inc [hl]
    call ReadJoypad
    ldh a, [hJoyPressed]
    bit PADB_SELECT, a
    jp nz, ShowRegionMap
    bit PADB_START, a
    jp nz, Pause
    bit PADB_A, a
    call nz, PressA
    call TickToast
    call FxTick             ; stati alterati (creatures.asm)
    call NavTick
    call NavArrow
    call StaminaTick
    call RegenTick

    ; spinta ricevuta: prima di tutto
    ldh a, [hSteps]
    and a
    jr nz, .move
    ld a, [wKnockN]
    and a
    jr z, .noKnock
    call KnockStep
    jr .move
.noKnock
    ; durante il fendente l'omino non inizia nuovi passi
    ldh a, [hSword]
    and a
    jr nz, .move
    call HandleInput
    ld a, [wTeleReq]        ; ha toccato una pietra del teletrasporto
    and a
    jp nz, ShowTeleMenu
.move
    ldh a, [hSteps]
    and a
    jr z, .world
    call StepPixels         ; 0..2 pixel in questo frame
    and a
    jr z, .world
    ld c, a
.px
    ld a, [wDX]
    ld b, a
    ldh a, [hPX]
    add b
    ldh [hPX], a
    ld a, [wDY]
    ld b, a
    ldh a, [hPY]
    add b
    ldh [hPY], a
    ld hl, hSteps
    dec [hl]
    jr z, .landed
    dec c
    jr nz, .px
    jr .world
.landed
    xor a
    ld [wKnockMv], a
    call Landed
.world
    call UpdateSword
    call UpdateLoot
    call MagicTick
    call UpdateMonsters
    call UpdateBoss
    call FlowTick
    ldh a, [hInvuln]
    and a
    jr z, .noInv
    dec a
    ldh [hInvuln], a
.noInv
    ld a, [wDead]
    and a
    jr nz, .respawn
    call UpdateBallSprite
    call UpdateHeads
    jp GameLoop

.respawn
    ; cuori finiti: rinascere pagando (o con la piuma) o finire la run
    call DeathChoice            ; (shop.asm: torna solo se si rinasce)
    xor a
    ld [wDead], a
    call FxClear
    xor a
    ldh [hSteps], a
    ldh [hSword], a
    ldh [hSlideB], a
    ldh [hSlideC], a
    ld [wKnockN], a
    ld [wKnockMv], a
    ldh a, [hMaxHP]
    ldh [hHearts], a
    ld a, [wMaxSta]
    ld [wStamina], a
    ld a, INVULN_TIME
    ldh [hInvuln], a
    ; si rinasce all'ultima pietra del teletrasporto toccata, o alla partenza
    ld a, [wSpawnX]
    ld b, a
    ld a, [wSpawnY]
    ld c, a
    inc b
    jr nz, .stone
    ld a, [wCastleG]        ; centro del primo castello
    ld b, a
    ld a, [wCastleG + 1]
    ld c, a
    inc b
.stone
    dec b
    call GoToRoom
    jp GameLoop

; Conversione dei muri (GenScreen): hl = &wBGBuf, de = &wBiome di una tile.
; Scende finche' sotto c'e' un muro ancora grezzo -> a = bioma dell'ultimo.
; Conserva bc, de, hl.
RunBiome:
    push bc
    push de
    push hl
    ld bc, BUF_W
.l
    add hl, bc
    ld a, [hl]
    cp RAW_WALL
    jr nz, .end
    ld a, e
    add 32
    ld e, a
    jr nc, .l
    inc d
    jr .l
.end
    ld a, [de]
    pop hl
    pop de
    pop bc
    ret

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
    ; sul ghiaccio senza ramponi si continua nella stessa direzione
    ldh a, [hSlideB]
    ld b, a
    ldh a, [hSlideC]
    ld c, a
    or b
    jr z, .joy
    call OnSlipIce
    jr z, .stop
    ldh a, [hGX]
    ld hl, hGY
    add [hl]
    push af
    call TryMove
    pop bc
    ldh a, [hSteps]
    and a
    ret nz
    ldh a, [hGX]
    ld hl, hGY
    add [hl]
    cp b
    ret nz                  ; passato nella stanza accanto: si scivola ancora
.stop
    xor a
    ldh [hSlideB], a
    ldh [hSlideC], a
.joy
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
    ld a, b
    ldh [hSlideB], a
    ld a, c
    ldh [hSlideC], a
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
    ldh [hFacing], a

    ldh a, [hPX]
    srl a
    srl a
    srl a
    add b
    ldh [hNTX], a
    ldh a, [hPY]
    srl a
    srl a
    srl a
    add c
    ldh [hNTY], a
    ; oltre il bordo: si passa alla schermata adiacente
    ldh a, [hNTX]
    cp $FF
    jp z, ExitWest
    cp MAZE_TW
    jp z, ExitEast
    ldh a, [hNTY]
    cp $FF
    jp z, ExitNorth
    cp MAZE_TH
    jp z, ExitSouth
    push bc
    call SnailBlocks        ; la chiocciola sbarra la strada
    pop bc
    jr c, .solid
    call TileAtNT
    rst TileClass
    ld [wMoveCls], a
    cp TC_WALL              ; muri e il resto sono solidi
    jr c, .free
    cp TC_WATER             ; terreni: dipende dall'oggetto
    jr c, .solid
    sub TC_WATER
    call TerrPass
    jr nc, .free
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
    ; B tenuto: corsa (velocita' doppia, costa stamina)
    ldh a, [hJoyHeld]
    and PADF_B
    ld hl, wAfl + AF_HASTE   ; frenesia: si corre sempre
    or [hl]
    ld [wRun], a
    ld a, STEP_PX
    ldh [hSteps], a
    ld a, STEP_PX / 2
    ld [wStepHalf], a
    ld a, b
    ld [wDX], a
    ld a, c
    ld [wDY], a
    call LightMove
    jp StepStamina

; a = tile del buffer in (hNTX, hNTY). Usa de, hl.
TileAtNT:
    ldh a, [hNTY]
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ldh a, [hNTX]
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
    ldh a, [hItem]
    and a
    ret z
    ld a, [wItemTX]
    add a
    add a
    add a
    ld b, a
    ldh a, [hPX]
    cp b
    ret nz
    ld a, [wItemTY]
    add a
    add a
    add a
    ld b, a
    ldh a, [hPY]
    cp b
    ret nz
    ldh a, [hItem]
    cp ITEM_STAR
    jp z, Win
    ; l'oggetto per il terreno del castello hKeys + 1
    ldh a, [hKeys]
    push af
    inc a
    ldh [hKeys], a
    call UpdateTerrTools
    ld a, SFX_KEY
    rst PlaySfx
    xor a
    ldh [hItem], a
    ld [wShadowOAM + 8], a
    call DrawHUD
    pop af
    push af
    ld hl, wTerrOrd
    rst AddAToHL
    ld a, [hl]
    ld hl, strGot
    call ToastItem
    pop af
    call SaveGame
    jp NavObjective         ; nav.asm: nuovo obiettivo

; --- Uscite: aggiorna le coordinate e ricarica ------------------------------
ExitEast:
    ld hl, hGX
    inc [hl]
    xor a
    ldh [hPX], a
    jp LoadScreen

ExitWest:
    ld hl, hGX
    dec [hl]
    ld a, (MAZE_TW - 1) * 8
    ldh [hPX], a
    jp LoadScreen

ExitSouth:
    ld hl, hGY
    inc [hl]
    xor a
    ldh [hPY], a
    jp LoadScreen

ExitNorth:
    ld hl, hGY
    dec [hl]
    ld a, (MAZE_TH - 1) * 8
    ldh [hPY], a
    jp LoadScreen

; Genera la schermata (hGX, hGY) e la mostra.
LoadScreen:
    call LCDOff
    xor a
    ldh [hBossT], a          ; (nessun boss finche' PrepareBoss non lo dice)
    ldh a, [hPX]
    ld [wEntryPX], a
    ldh a, [hPY]
    ld [wEntryPY], a
    call ClearAttack        ; niente frecce ne' monete della stanza di prima
    call GenScreen
    call RenderScreen
    call MarkSeen           ; la stanza esce dalla nebbia della mappa
    call MarkNear           ; (Third Eye: anche le stanze accanto)
    ; oggetto e mostri
    xor a
    ldh [hItem], a
    call AtCastleCenter
    jr nz, .noItem
    call RegionItem             ; la stella nell'ultimo castello
    ldh [hItem], a
    ld a, ITEM_TX
    ld [wItemTX], a
    ld a, ITEM_TY
    ld [wItemTY], a
    jr .itemDone
.noItem
    call IsItemRoomHere         ; l'oggetto per il prossimo terreno
    jr nz, .itemDone
    call FindItemSpot
    jr c, .itemDone
    ld a, ITEM_KEY
    ldh [hItem], a
.itemDone
    call PlaceTome          ; forse un tomo (magic.asm)
    call PrepareBoss
    call SelectMusic
    call ComputePhase       ; (di notte c'e' un mostro in piu')
    call SetupMonsters
    call NavRoom            ; nav.asm: la freccia
    call SaveGame
    ; fall-through

; Copia il buffer della schermata in VRAM e riaccende l'LCD.
ShowGameScreen:
    call LCDOff
    ld a, HUD_BGP
    ldh [hHudBGP], a
    call LoadGameTiles
    ld hl, wBGBuf
    ld de, _SCRN0
    ld bc, BUF_W * BUF_ROWS
    call Memcpy
    call SetupTops          ; la cima delle piante davanti alle tile speciali
    call ApplyPhaseNow
    ld a, GAME_SCX
    ldh [rSCX], a
    xor a
    ldh [rSCY], a
    call HideSprites
    call ShowItemSprite
    call DrawBossBar        ; (i cuori del boss sono sprite)
    call UpdateBallSprite
    jp LCDOn

; a = 1 se la schermata corrente e' una stanza di castello, altrimenti 0
CurCellMask:
    ldh a, [hCurCastle]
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
    ldh a, [hGX]
    cp b
    ret nz
    ld a, [wCastleCY]
    ld b, a
    ldh a, [hGY]
    cp b
    ret
.no
    inc a                   ; nz
    ret

; Sprite 0 = omino. Posa "passo" a meta' movimento, poi "fermo".
; Rigenerazione: con i cuori pieni (o da morti) il conto riparte da capo,
; altrimenti ogni 8 frame scende e a zero torna mezzo cuore.
RegenTick:
    ld a, [wStat + ST_REG]
    and a
    ret z
    ldh a, [hMaxHP]
    ld b, a
    ldh a, [hHearts]
    and a
    jr z, .reset
    cp b
    jr nc, .reset
    ldh a, [hFrame]
    and 7
    ret nz
    ld hl, wRegenT
    ld a, [hl]
    and a                   ; (punto appena preso: conto da impostare)
    jr z, .reset
    dec [hl]
    ret nz
    ld hl, hHearts
    inc [hl]
    call DrawHUD
.reset
    ld a, [wStat + ST_REG]
    ld hl, RegenTab - 1
    rst AddAToHL
    ld a, [hl]
    ld [wRegenT], a
    ret

; blocchi di 8 frame fra un mezzo cuore e l'altro, per 1..5 punti:
; 30, 20, 15, 10, 6 secondi
RegenTab:
    db 225, 150, 112, 75, 45

UpdateBallSprite:
    ld a, [wStepHalf]
    ld d, a
    ldh a, [hSteps]
    cp d
    ld d, 0                 ; d = 0 fermo, 1 passo (prima meta' del passo)
    jr z, .pose
    jr c, .pose
    inc d
.pose
    ld e, 0                 ; e = attributi
    ldh a, [hFacing]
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
    ldh a, [hPY]
    add 16
    ld [hl+], a
    ldh a, [hPX]
    add 8 + 4
    ld [hl+], a
    ld a, c
    ld [hl+], a
    push bc
    push hl
    ldh a, [hPX]
    ld b, a
    ldh a, [hPY]
    ld c, a
    call SpritePri          ; le chiome degli alberi sotto coprono l'omino
    pop hl
    pop bc
    or e
    ld [hl], a
    ; lampeggia mentre e' invulnerabile
    ldh a, [hInvuln]
    and a
    ret z
    ldh a, [hFrame]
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
    ldh [hTmp], a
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
    ldh a, [hTmp]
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
    ld hl, FeaturesRaw
    call Far2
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
    call RunBiome           ; la cima e' quella del muro sotto, col suo bioma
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
    ; muro sopra un muro: tutta la colonna prende il bioma del muro piu' in
    ; basso, cosi' c'e' sempre la tile con la cima di quello sotto davanti
    call RunBiome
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

    ld hl, FeaturesLate
    call Far2
    call PlaceChest             ; prima del terreno: in un vero vicolo cieco
    call PaintTerrain
    call PlaceLights
    ; fall-through

; Riga di stato: "LV nn  Knn" e cuori
DrawHUD:
    ; L livello della stanza, P (o + con punti da spendere) livello
    ; dell'omino, barra della stamina, pozioni, cuori
    ld hl, wBGBuf + HUD_ROW * BUF_W
    ld bc, BUF_W                ; (anche le colonne che SCX mostra a meta')
    ld a, HUD_BLANK
    call Memset
    ld a, FONT_INV
    ldh [hFontOfs], a
    ld de, wBGBuf + HUD_ROW * BUF_W
    ld a, "L"
    call PutChar
    ldh a, [hLevel]
    call PutNum2S
    inc de
    ld a, [wPoints]
    and a
    ld a, "P"
    jr z, .p
    ld a, "+"
.p
    call PutChar
    ld a, [wPLevel]
    call PutNum2S
    xor a
    ldh [hFontOfs], a
    call DrawStaBar
    ld de, wBGBuf + HUD_ROW * BUF_W + 12
    ldh a, [hHearts]
    ld b, a
    ldh a, [hMaxHP]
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
    call DrawFxChar         ; l'iniziale dello stato alterato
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
    ld hl, hFrame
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

; Prepara una schermata mappa: hl = titolo (riga 1), de = tasti (riga 2),
; nella finestra in alto
MapScreenCommon:
    push de
    push hl
    call LCDOff
    call SetDayPalette
    call LoadTextTiles
    call ClearBGMap
    PROP_MODE PM_MAP            ; i segnalini restano
    call HideSprites
    xor a
    ldh [rSCX], a
    ldh [rSCY], a
    ldh [hFontOfs], a
    BOX 0, 0, 20, 4
    pop hl
    ld de, _SCRN0 + 1 * 32 + 1
    rst RstPrintStr
    pop hl
    ld de, _SCRN0 + 2 * 32 + 1
    jp PrintStr

; --- Mappa dei dintorni (SELECT) ---------------------------------------------
; Le stanze mai visitate sono nella nebbia. Frecce: scorre. SELECT: mondo.
; B: torna al gioco.
ShowRegionMap:
    ldh a, [hGX]
    ld [wMapCX], a
    ldh a, [hGY]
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
    BOX 0, 15, 20, 3
    TEXT strCastle, 1, 16
    call CastleIndex            ; (lo 0 e' la partenza: si conta da 1)
    call PutNum2
    call IsCastleClosed
    ld hl, strOpen
    jr nc, .st
    ld hl, strLocked
.st
    rst RstPrintStr
.noCastle
    call LocalMarkers
    call ConfuseHide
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
    ld a, [wMapCX]          ; il giocatore, o il centro dopo uno scorrimento
    ld [wCurX], a
    ld a, [wMapCY]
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
    ld a, [wMapX0]
    add LMAP_W / 2
    ld [wMapCX], a
    ld a, [wMapY0]
    add LMAP_H / 2
    ld [wMapCY], a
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
    ; fall-through

; Uscita da una pagina (zaino, eroe, mappe), dopo ShowGameScreen: se era
; stata aperta dal menu di pausa, B ci torna; START torna sempre al gioco
PageExit:
    ld hl, wFromMenu
    ld a, [hl]
    ld [hl], 0
    and a
    jp z, GameLoop
    ldh a, [hJoyPressed]
    bit PADB_START, a
    jp nz, GameLoop
    ; fall-through

; START nel gioco: il menu di pausa sopra la stanza (ui.asm)
Pause:
    ld hl, PauseMenu
    call Far2               ; -> b = scelta
    ld a, b
    and a
    jp z, GameLoop
    ld a, 1
    ld [wFromMenu], a
    dec b
    jp z, ShowBackpack
    dec b
    jp z, ShowStats
    dec b
    jp z, ShowRegionMap
    xor a
    ld [wFromMenu], a
    dec b
    jp nz, EndRun           ; (a = 0: la run e' abbandonata)
    ; salva ed esci: si riprende proprio qui (a meta' passo: sulla tile dove
    ; si stava andando)
    ldh a, [hSteps]
    and a
    jr z, .still
    ldh a, [hNTX]
    add a
    add a
    add a
    ldh [hPX], a
    ldh a, [hNTY]
    add a
    add a
    add a
    ldh [hPY], a
.still
    ldh a, [hPX]
    ld [wEntryPX], a
    ldh a, [hPY]
    ld [wEntryPY], a
    call SaveGame
    jp Title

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
    ld a, [wAfl + AF_CONFUSE] ; confusione: tutto nebbia
    and a
    ld a, T_FOG
    ret nz
    push bc
    call RamOn
    ld de, SAVE_SEEN
    call GridBit
    and [hl]
    push af
    call RamOff
    pop af
    pop bc
    jr nz, .seen
    call MapMarker          ; mai visitata: nebbia, forse con un segnalino
    ld a, T_FOG
    ret z
    dec e
    ld a, T_FSTONE
    ret z
    inc a
    ret
.seen
    call WorldCell
    cpl
    and $0F
    add T_MAP
    ld l, a
    call CastleAt
    inc a
    ld a, l
    jr z, .free
    add T_MAPC - T_MAP      ; stanza di castello: in bianco
    ret
.free
    push hl
    call MapMarker
    pop hl
    ld a, l
    ret z
    add T_MSTONE - T_MAP
    dec e
    ret z
    add T_MCHEST - T_MSTONE
    ret

; b = gx, c = gy (fuori dai castelli) -> e = 0 niente, 1 pietra del
; teletrasporto (percezione >= 2), 2 forziere ancora chiuso (>= 3); z se 0.
; Come in PlaceChest (compreso il forziere della fortuna). Preserva bc.
MapMarker:
    ld e, 0
    ld a, [wStat + ST_PER]
    cp 2
    jr c, .none
    ld a, b
    or c
    jr z, .none             ; stanza (0, 0)
    call IsStartRoom
    jr nz, .notStart
    inc e                   ; partenza: la pietra del teletrasporto
    jr .some
.notStart
    call CastleAt
    inc a
    jr nz, .none
    push bc
    push de
    ld d, c
    ld c, b
    ld b, TAG_CHEST
    call SeedRng
    rst RstRand
    pop de
    pop bc
    cp SHRINE_P
    jr c, .none
    inc e
    cp SHRINE_P + TELE_P
    jr c, .some
    inc e
    cp SHRINE_P + TELE_P + CHEST_P
    jr c, .chest
    call LuckRoll           ; nessuno speciale: forse quello della fortuna
    jr z, .zero
.chest
    ld a, [wStat + ST_PER]
    cp 3
    jr c, .zero
    push bc
    push de
    call RamOn
    ld de, SAVE_CHESTS
    call GridBit
    and [hl]
    push af
    call RamOff
    pop af
    pop de
    pop bc
    jr nz, .zero            ; gia' aperto
.some
    ld a, e
    and a
    ret
.zero
    ld e, 0
.none
    xor a
    ret

; Giocatore (lampeggia), chiave del prossimo castello, stella dell'ultimo
LocalMarkers:
    ldh a, [hGX]
    ld b, a
    ldh a, [hGY]
    ld c, a
    ld hl, wShadowOAM + 4
    ld a, T_MARK
    call LocalSpr
    ld a, [wShadowOAM + 4]
    ld [wMarkY], a
    xor a
    ld [wShadowOAM + 12], a
    call KeyMarker
    jr z, .noKey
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
    rst AddAToHL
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
    TEXT strAZoom, 13, 1
    ld a, $FF
    ld [wWorldInfo], a
    call DrawWorldFrame
    jr WorldMapSprites

; La cornice della mappa del mondo
DrawWorldFrame::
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
    rst AddAToHL
    inc c
    ld a, c
    cp WMAP_T
    jr nz, .fr
    ret

WorldMapSprites:
    ; castelli (sprite 4..12): pieni quelli conquistati; quello della chiave
    ; e l'ultimo hanno solo la chiave e la stella
    ld hl, wShadowOAM + 16
    ld de, wCastleG + 2         ; (il primo e' solo la partenza)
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
    push bc
    call CastleWon
    pop bc
    pop hl
    ld a, T_CASTLE_S
    jr z, .spr
    inc a
.spr
    call WorldSprite
    ld a, e
    cp LOW(wCastleG + LAST_CASTLE * 2)
    jr nz, .k
    ASSERT HIGH(wCastleG) == HIGH(wCastleG + NUM_CASTLES * 2)
    ld a, LAST_CASTLE
    call CastleCenterBC
    ld hl, wShadowOAM + 8
    ld a, T_STAR
    call WorldSprite
    xor a
    ld [wShadowOAM + 12], a
    call KeyMarker
    jr z, .noKey
    ld hl, wShadowOAM + 12
    ld a, T_KEY
    call WorldSprite
.noKey
    ldh a, [hGX]
    ld b, a
    ldh a, [hGY]
    ld c, a
    ld hl, wShadowOAM + 4
    ld a, T_MARK
    call WorldSprite
    ld a, [wShadowOAM + 4]
    ld [wMarkY], a
    ld hl, WorldNext            ; il prossimo castello, d'un altro tono
    call Call2
    call PlaceCursor
    ld hl, WorldInfo
    call Call2
    call ConfuseHide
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
    bit PADB_START, a
    jp nz, WorldPick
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
    ld hl, WorldInfo            ; sopra un castello: il suo livello
    call Call2
    jr .loop

; START sulla mappa del mondo: una stanza gia' vista diventa il bersaglio
; della freccia (nav.asm), e si torna al gioco; su una mai vista si toglie
; il bersaglio scelto.
WorldPick:
    ld a, [wCurX]
    ld b, a
    ld a, [wCurY]
    ld c, a
    push bc
    call RoomSeenBC
    pop bc
    jr z, .unseen
    ld a, SFX_SELECT
    rst PlaySfx
    ld a, NAV_MAN
    call NavSetTarget
    jp ExitMap
.unseen
    ld a, SFX_BLIP
    rst PlaySfx
    call NavDrop
    jp WorldMapSprites.loop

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
    ld a, 1
    jp EndRun                   ; relic coin e fine della run (shop.asm)

; -----------------------------------------------------------------------------
