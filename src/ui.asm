; =============================================================================
; ui.asm - menu di pausa sopra la stanza (nel banco 2, con la musica)
; =============================================================================
; START nel gioco apre una finestra sopra la stanza (Pause, main.asm, chiama
; PauseMenu con Far2): BACKPACK, HERO, MAP, SAVE+EXIT, END RUN e, sotto,
; livello, anime, giorno e stagione. Le finestre si disegnano a LCD acceso
; (PutChar aspetta la VRAM libera) col font del gioco; chiudendo, la stanza
; si ridisegna da DesiredTile, cosi' com'era (buio e cime comprese).
; Il codice del banco 2 chiama la ROM0 direttamente e il banco 1 con FAR1.

DEF PM_ITEMS EQU 5
DEF PM_SAVE  EQU 3              ; (le voci: zaino, eroe, mappa, salva, fine)
DEF PM_END   EQU 4

SECTION "UI vars", WRAM0
wPauseSel:  ds 1                ; voce scelta (resta per la prossima volta)
wPauseBGP:  ds 1                ; palette della stanza mentre e' in pausa
wConfSel:   ds 1                ; 0 = YES, 1 = NO

SECTION "UI code", ROMX, BANK[2]

; -> b = 0 si torna a giocare (stanza ridisegnata), 1 zaino, 2 eroe,
; 3 mappa, 4 salva ed esci, 5 fine della run (gia' confermati)
PauseMenu::
    ldh a, [hBGP]
    ld [wPauseBGP], a
    ld a, DAY_BGP               ; le finestre restano bianche anche di notte
    ldh [hBGP], a
    ldh a, [rLCDC]
    res LCDCB_OBJ, a            ; niente sprite sopra le finestre
    ldh [rLCDC], a
    ; un messaggio in corso lascia il posto all'HUD (le sue tile servono
    ; al menu) e finisce appena si riprende
    ldh a, [hToast]
    and a
    jr z, .nt
    ld a, 1
    ldh [hToast], a
    FAR1 DrawHUD
    call WaitVBlank
    call FlushHUD
.nt
    ld a, PM_PAUSE              ; scritte anche nelle tile dei nemici
    call PropModeB2
    ld a, FONT_INV              ; (DrawHUD lo rimette a 0)
    ldh [hFontOfs], a
    ld a, SFX_SELECT
    rst PlaySfx
.draw
    call DrawPause
.loop
    call WaitVBlank
    call ReadJoypad
    ldh a, [hJoyPressed]
    bit PADB_UP, a
    jr nz, .up
    bit PADB_DOWN, a
    jr nz, .down
    bit PADB_A, a
    jr nz, .pick
    and PADF_B | PADF_START
    jr z, .loop
    ld b, 0
    jr .resume
.up
    ld a, [wPauseSel]
    and a
    jr nz, .u
    ld a, PM_ITEMS
.u
    dec a
    jr .set
.down
    ld a, [wPauseSel]
    inc a
    cp PM_ITEMS
    jr c, .set
    xor a
.set
    push af
    ld a, " "
    call PauseCursor
    pop af
    ld [wPauseSel], a
    ld a, ">"
    call PauseCursor
    ld a, SFX_BLIP
    rst PlaySfx
    jr .loop
.pick
    ld a, SFX_SELECT
    rst PlaySfx
    ld a, [wPauseSel]
    cp PM_SAVE
    jr z, .save
    cp PM_END
    jr z, .end
    inc a
    ld b, a                     ; una pagina: la si disegna a LCD spento
    jr .out
.save
    ld hl, strSaveQ1
    ld de, strSaveQ2
    ld c, 0                     ; YES gia' scelto
    call Confirm
    jr nz, .draw
    ld b, PM_SAVE + 1
    jr .out
.end
    ld hl, strEndQ
    ld de, strEmpty
    ld c, 1                     ; NO gia' scelto
    call Confirm
    jr nz, .draw
    ld b, PM_END + 1
    jr .out
.resume
    push bc
    call RestorePause
    call PropUnpause
    ld a, PM_GAME
    call PropModeB2
    ld a, [wPauseBGP]
    ldh [hBGP], a
    ldh a, [rLCDC]
    set LCDCB_OBJ, a
    ldh [rLCDC], a
    pop bc
.out
    xor a
    ldh [hFontOfs], a
    ret

; Il menu e le informazioni
DrawPause:
    BOX 7, 0, 12, 13
    BOX 0, 13, 19, 4
    TEXT strBackpack, 9, 2
    TEXT strHero, 9, 4
    TEXT strMapT, 9, 6
    TEXT strSaveExit, 9, 8
    TEXT strEndRunM, 9, 10
    ld a, ">"
    call PauseCursor
    ; livello e anime
    TEXT strLv, 1, 14
    ld a, [wPLevel]
    call PutNum3
    TEXT strSouls, 8, 14
    ld de, _SCRN0 + 14 * 32 + 14
    ld a, [wSouls]
    ld l, a
    ld a, [wSouls+1]
    ld h, a
    FAR1 PutNum4
    ; giorno e stagione
    TEXT strDay, 1, 15
    ld a, [wClock+1]
    inc a
    call PutNum3
    FAR1 Season
    add a
    ld hl, SeasonNames
    rst AddAToHL
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    ld de, _SCRN0 + 15 * 32 + 12
    rst RstPrintStr
    ret

; a = carattere del cursore, alla voce wPauseSel
PauseCursor:
    push af
    ld a, [wPauseSel]
    add a
    add 2
    ld c, a
    ld b, 8
    call ScrnAddr
    ld d, h
    ld e, l
    pop af
    jp PutChar

; La stanza al posto del menu e delle informazioni
RestorePause:
    ld bc, 7 << 8 | 0
    ld de, 12 << 8 | 13
    call RestoreRect
    ld bc, 0 << 8 | 13
    ld de, 19 << 8 | 4
    ; fall-through

; b = colonna, c = riga, d = larghezza, e = altezza: la stanza com'era,
; tile per tile (anche a LCD acceso)
RestoreRect::
.row
    push bc
    push de
.col
    push bc
    push de
    call DesiredTile
    call TopXlate
    push af
    call ScrnAddr
    ld d, h
    ld e, l
    pop af
    call PutTile
    pop de
    pop bc
    inc b
    dec d
    jr nz, .col
    pop de
    pop bc
    inc c
    dec e
    jr nz, .row
    ret

; Domanda si'/no sopra la stanza: hl = prima riga, de = seconda, c = scelta
; iniziale (0 YES, 1 NO). Toglie il menu, chiede, poi rimette la stanza.
; -> z se si'
Confirm:
    push de
    push hl
    ld a, c
    ld [wConfSel], a
    call RestorePause
    BOX 0, 12, 19, 5
    BOX 12, 6, 7, 6
    pop hl
    ld de, _SCRN0 + 13 * 32 + 1
    rst RstPrintStr
    pop hl
    ld de, _SCRN0 + 15 * 32 + 1
    rst RstPrintStr
    TEXT strYes, 14, 7
    TEXT strNo, 14, 9
.cur
    ld a, [wConfSel]
    and a
    ld a, ">"
    ld b, " "
    jr z, .c0
    ld b, a
    ld a, " "
.c0
    ld de, _SCRN0 + 7 * 32 + 13
    call PutChar
    ld a, b
    ld de, _SCRN0 + 9 * 32 + 13
    call PutChar
.loop
    call WaitVBlank
    call ReadJoypad
    ldh a, [hJoyPressed]
    and PADF_UP | PADF_DOWN
    jr nz, .flip
    ldh a, [hJoyPressed]
    bit PADB_B, a
    jr nz, .no
    and PADF_A | PADF_START
    jr z, .loop
    ld a, SFX_SELECT
    rst PlaySfx
    jr .done
.no
    ld a, 1
    ld [wConfSel], a
.done
    ld bc, 0 << 8 | 12
    ld de, 19 << 8 | 5
    call RestoreRect
    ld bc, 12 << 8 | 6
    ld de, 7 << 8 | 6
    call RestoreRect
    ld a, [wConfSel]
    and a
    ret
.flip
    ld a, [wConfSel]
    xor 1
    ld [wConfSel], a
    ld a, SFX_BLIP
    rst PlaySfx
    jr .cur

; =============================================================================
; Teletrasporto: si sceglie la pietra sulla mappa. Frecce: la pietra piu'
; vicina in quella direzione. SELECT: dintorni <-> mondo. A: ci si va.
; =============================================================================

SECTION "Tele UI vars", WRAM0
wTeleCurY:  ds 1                ; Y del cursore (lampeggia)
wTX:        ds 1                ; pietra scelta, durante la ricerca
wTY:        ds 1
wTBest:     ds 1

SECTION "Tele UI code", ROMX, BANK[2]

; ShowTeleMenu (banco 1) ha copiato la lista in wTeleList (almeno una voce)
; -> b = indice scelto, $FF = indietro
TeleSelect::
    ; si parte dalla pietra della stanza in cui si e'
    xor a
    ldh [hTeleSel], a
    ld a, [wTeleList]
    ld c, a
    ld b, 0
    ld hl, wTeleList + 1
.find
    ldh a, [hGX]
    cp [hl]
    jr nz, .nf
    inc hl
    ldh a, [hGY]
    cp [hl]
    dec hl
    jr nz, .nf
    ld a, b
    ldh [hTeleSel], a
    jr TeleRegion
.nf
    ld a, 4
    rst AddAToHL
    inc b
    dec c
    jr nz, .find
    ; fall-through

; --- dintorni della pietra scelta --------------------------------------------
TeleRegion:
    ld hl, strTeleport
    ld de, strAGo
    FAR1 MapScreenCommon
    TEXT strBack, 13, 1
    TEXT strSelAll, 12, 2
    BOX 0, 15, 20, 3
    call TeleCenter
    FAR1 BuildMapBuf
    ld hl, wMapBuf
    ld de, _SCRN0 + MAP_ROW * 32 + MAP_COL
    ld c, LMAP_H
    call CopyMapRows
    ld de, _SCRN0 + 16 * 32 + 1
    call TeleInfo
    call TeleSprR
    call LCDOn
.loop
    call TeleKeys               ; (torna solo per le frecce, in a)
    jr z, .world
    call TeleMove
    jr z, .loop
    ld a, [wMapX0]
    ld d, a
    ld a, [wMapY0]
    ld e, a
    push de
    call TeleCenter
    pop de
    ld a, [wMapX0]
    cp d
    jr nz, .redraw
    ld a, [wMapY0]
    cp e
    jr z, .same
.redraw
    ; a LCD acceso: buffer in WRAM, poi tre VBlank per la copia
    FAR1 BuildMapBuf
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
.same
    ld de, _SCRN0 + 16 * 32 + 1
    call TeleInfo
    call TeleSprR
    jr .loop
.world
    ; fall-through

; --- tutto il mondo ----------------------------------------------------------
TeleWorld:
    ld hl, strEmpty
    ld de, strAGo
    FAR1 MapScreenCommon
    TEXT strSelZoom, 11, 2
    call DrawWorldFrame
    ; il giocatore (sprite 1), poi le pietre (4..)
    ldh a, [hGX]
    ld b, a
    ldh a, [hGY]
    ld c, a
    ld hl, wShadowOAM + 4
    ld a, T_MARK
    call WorldSprite
    ld a, [wTeleList]
    ld c, a
    ld de, wTeleList + 1
    ld hl, wShadowOAM + 16
.st
    push bc
    ld a, [de]
    ld b, a
    inc de
    ld a, [de]
    ld c, a
    inc de
    inc de
    inc de
    ld a, T_MSTONE
    call WorldSprite
    pop bc
    dec c
    jr nz, .st
    call TeleSprW
    ld de, _SCRN0 + 1 * 32 + 1
    call TeleInfo
    call LCDOn
.loop
    call TeleKeys
    jp z, TeleRegion
    call TeleMove
    jr z, .loop
    call TeleSprW
    ld de, _SCRN0 + 1 * 32 + 1
    call TeleInfo
    jr .loop

; Un fotogramma di attesa dei tasti, comune alle due viste. B, START: si
; esce (b = $FF), A: si sceglie (b = indice): in tutti e due i casi non si
; torna qui ma da TeleSelect. SELECT -> z. Frecce -> nz, a = frecce.
TeleKeys:
    call WaitVBlank
    call ReadJoypad
    ld hl, hFrame               ; il cursore lampeggia
    inc [hl]
    ld a, [hl]
    and %00010000
    ld a, [wTeleCurY]
    jr z, .show
    xor a
.show
    ld [wShadowOAM], a
    ldh a, [hJoyPressed]
    bit PADB_SELECT, a
    jr nz, .sel
    and PADF_A | PADF_B | PADF_START
    jr nz, .out
    call DirRepeat
    and a
    jr z, TeleKeys
    ret                         ; (nz)
.sel
    ld a, SFX_BLIP
    rst PlaySfx
    xor a
    ret
.out
    pop hl                      ; (via il ritorno al ciclo)
    ld b, $FF
    and PADF_A
    ret z
    ld a, SFX_SELECT
    rst PlaySfx
    ldh a, [hTeleSel]
    ld b, a
    ret

; de = riga (colonna 1): bioma e livello della pietra scelta
TeleInfo:
    push de
    call TeleEntry
    inc hl
    inc hl
    ld a, [hl+]
    push af                     ; livello
    ld a, [hl]
    cp NUM_BIOMES
    jr c, .bOk
    xor a
.bOk
    add a
    FAR1 BiomeName              ; -> hl
    rst RstPrintStr
    ld c, 14
    call PadTo
    ld hl, strLv
    rst RstPrintStr
    pop af
    call PutNum3
    pop de
    ret

; -> hl = voce della pietra scelta
TeleEntry:
    ldh a, [hTeleSel]
    add a
    add a
    ld hl, wTeleList + 1
    rst AddAToHL
    ret

; La finestra dei dintorni centrata sulla pietra scelta (dentro il mondo)
TeleCenter:
    call TeleEntry
    ld a, [hl+]
    sub LMAP_W / 2
    jr nc, .x1
    xor a
.x1
    cp WORLD_W - LMAP_W + 1
    jr c, .x2
    ld a, WORLD_W - LMAP_W
.x2
    ld [wMapX0], a
    ld a, [hl]
    sub LMAP_H / 2
    jr nc, .y1
    xor a
.y1
    cp WORLD_H - LMAP_H + 1
    jr c, .y2
    ld a, WORLD_H - LMAP_H
.y2
    ld [wMapY0], a
    ret

; Sprite dei dintorni: giocatore, stella, chiave (1..3), le pietre (4..:
; anche con poca percezione) e il cursore sulla pietra scelta
TeleSprR:
    FAR1 LocalMarkers
    ld a, [wTeleList]
    ld c, a
    ld de, wTeleList + 1
    ld hl, wShadowOAM + 16
.st
    push bc
    ld a, [de]
    ld b, a
    inc de
    ld a, [de]
    ld c, a
    inc de
    inc de
    inc de
    push de
    push hl
    ld a, T_MSTONE
    call LocalSpr
    pop hl
    ld a, 4
    rst AddAToHL
    pop de
    pop bc
    dec c
    jr nz, .st
    call TeleEntry
    ld a, [hl+]
    ld b, a
    ld c, [hl]
    ld hl, wShadowOAM
    ld a, T_CURSOR
    call LocalSpr
    jr TeleSprEnd

; Cursore sulla pietra scelta, sulla mappa del mondo
TeleSprW:
    call TeleEntry
    ld a, [hl+]
    ld b, a
    ld c, [hl]
    ld hl, wShadowOAM
    ld a, T_CURSOR
    call WorldSprite
TeleSprEnd:
    ld a, [wShadowOAM]
    ld [wTeleCurY], a
    jp ConfuseHide

; a = frecce -> sceglie la pietra piu' vicina in quella direzione (distanza
; lungo la freccia + il doppio di quella di lato); nz se la scelta cambia
TeleMove:
    ld e, a
    call TeleEntry
    ld a, [hl+]
    ld [wTX], a
    ld a, [hl]
    ld [wTY], a
    ld a, $FE                   ; (anche una lontanissima, se e' l'unica)
    ld [wTBest], a
    ld d, $FF                   ; d = migliore finora
    ld hl, wTeleList + 1
    ld c, 0
.l
    ld a, [wTeleList]
    cp c
    jr z, .end
    push hl
    ld a, [wTX]
    ld b, a
    ld a, [hl+]
    sub b
    ld b, a                     ; b = dx
    ld a, [wTY]
    push de
    ld d, a
    ld a, [hl]
    sub d
    pop de
    ld h, a                     ; h = dy
    ld l, b                     ; l = dx
    ; p = avanti, s = di lato
    bit PADB_RIGHT, e
    jr nz, .r
    bit PADB_LEFT, e
    jr nz, .lf
    bit PADB_DOWN, e
    jr nz, .dn
    ; su
    xor a
    sub h
    ld b, a
    ld a, l
    jr .ps
.dn
    ld b, h
    ld a, l
    jr .ps
.lf
    xor a
    sub l
    ld b, a
    ld a, h
    jr .ps
.r
    ld b, l
    ld a, h
.ps
    ; b = p, a = s (con segno)
    bit 7, a
    jr z, .sPos
    cpl
    inc a
.sPos
    ld l, a
    ld a, b
    dec a
    bit 7, a                    ; p <= 0: non e' in quella direzione
    jr nz, .skip
    ld a, l
    add a                       ; (|s| <= 99)
    add b
    jr nc, .sOk
    ld a, $FF
.sOk
    ld b, a
    ld a, [wTBest]
    cp b
    jr c, .skip
    jr z, .skip
    ld a, b
    ld [wTBest], a
    ld d, c
.skip
    pop hl
    inc hl
    inc hl
    inc hl
    inc hl
    inc c
    jr .l
.end
    ld a, d
    inc a
    ret z                       ; nessuna da quella parte
    ld a, d
    ldh [hTeleSel], a
    ld a, SFX_BLIP
    rst PlaySfx
    or 1
    ret

; --- mappa del mondo: il prossimo castello e il livello sotto il cursore -----
SECTION "World map extras", ROMX, BANK[2]

; Il primo castello non conquistato (o l'ultimo, la stella) lampeggia:
; qui si annota il suo sprite e la sua Y. Gli sprite sono gia' al loro
; posto: castelli 1.. da OAM 4, stella in OAM 2.
WorldNext::
    ld c, 1
.k
    ld a, c
    cp LAST_CASTLE
    jr z, .star
    push bc
    FAR1 CastleWon
    pop bc
    jr z, .got
    inc c
    jr .k
.got
    ld a, c
    add a
    add a
    add LOW(wShadowOAM + 3 * 4)     ; OAM 4 + (castello - 1)
    jr .set
.star
    ld a, LOW(wShadowOAM + 2 * 4)
.set
    ld [wNextOAM], a
    ld l, a
    ld h, HIGH(wShadowOAM)
    ld a, [hl]
    ld [wNextY], a
    ret

; A ogni frame, dopo BlinkMark: il prossimo castello lampeggia con il
; marcatore del giocatore
WorldBlink::
    ld a, [wNextOAM]
    ld l, a
    ld h, HIGH(wShadowOAM)
    ldh a, [hFrame]
    and %00010000
    ld a, [wNextY]
    jr z, .show
    xor a
.show
    ld [hl], a
    ret

; Sopra un castello, al posto di A:ZOOM il suo livello (castello k:
; livello k + 1). Si riscrive solo quando cambia.
WorldInfo::
    ld c, LAST_CASTLE
.k
    push bc
    ld a, c
    call CastleCenterBC
    ld a, [wCurX]
    sub b
    add CASTLE_R
    cp CASTLE_SIDE
    jr nc, .no
    ld a, [wCurY]
    sub c
    add CASTLE_R
    cp CASTLE_SIDE
    jr nc, .no
    pop bc
    ld a, c
    jr .got
.no
    pop bc
    ld a, c
    dec c
    and a
    jr nz, .k
    ld a, $FF                   ; nessuno
.got
    ld hl, wWorldInfo
    cp [hl]
    ret z
    ld [hl], a
    ld de, _SCRN0 + 1 * 32 + 13
    inc a
    jr z, .zoom
    push af
    ld hl, strLv
    rst RstPrintStr
    pop af
    FAR1 PutNum2S
    jr .pad
.zoom
    ld hl, strAZoom
    rst RstPrintStr
.pad
    ld c, 19
    jp PadTo

SECTION "World map vars", WRAM0
wWorldInfo:: ds 1               ; castello di cui si vede il livello ($FF: A:ZOOM)
wNextOAM:   ds 1                ; LOW dello sprite del prossimo castello
wNextY:     ds 1                ; e la sua Y

; =============================================================================
; Font proporzionale: PropPrint (main.asm) copia la stringa in wPropStr e
; chiama PropRender. Le tile si prendono fra quelle del modo (PROP_MODE) non
; ancora usate; quando non bastano si guarda quali sono ancora sullo schermo
; (PropGC) e le altre tornano libere.
; =============================================================================
SECTION "Prop font", ROMX, BANK[2]
INCLUDE "propfont.inc"

; Le lettere del font del gioco che l'HUD non scrive mai da sole (L, P e le
; iniziali degli stati alterati restano): in gioco sono tile di lavoro
DEF FI EQU FONT_INV
PoolGame:
    db "A" + FI, 1, "D" + FI, 2, "G" + FI, 1, "I" + FI, 3, "O" + FI, 1
    db "Q" + FI, 2, "T" + FI, 4, "\"" + FI, 1, "*" + FI, 1, "@" + FI, 1
    db 148, 12                  ; (dopo le tile dei nemici nuovi)
    db 0, 0
    ASSERT T_SNAIL == 128 && EnemyGfx3.end - EnemyGfx3 <= 20 * 16
PoolPause:                      ; senza sprite: anche le tile dei nemici
    db 128, 20
    db 0, 0
PoolText:
    db 128, 128
    db 0, 0
PoolMap:                        ; (128..159: i segnalini delle mappe)
    db 160, 96
    db 0, 0
PoolTitle:                      ; il font normale, meno le lettere del titolo
    db "!", 2, "(", 19, "?", 4, "D", 1, "F", 2, "J", 4, "Q", 1, "V", 1
    db "X", 3
    db 0, 0
PoolTab:
    dw PoolText, PoolMap, PoolTitle, PoolGame, PoolPause

; a = modo: le tile permesse, nessuna usata
PropModeB2::
    ld [wPropOn], a
    push af
    ld hl, wPropUsed            ; (fino a wPropPool compresa)
    ld bc, wPropPool + 32 - wPropUsed
    xor a
    call Memset
    pop af
    and a
    ret z
    cp PM_PAUSE
    jr nz, .one
    ld hl, PoolGame
    call .runs
    ld a, PM_PAUSE
.one
    dec a
    add a
    ld hl, PoolTab
    rst AddAToHL
    ld a, [hl+]
    ld h, [hl]
    ld l, a
.runs
    ld a, [hl+]
    ld c, [hl]
    inc hl
    inc c
    dec c
    ret z
.t
    push hl
    push af
    ld hl, wPropPool
    call PBit
    or [hl]
    ld [hl], a
    pop af
    pop hl
    inc a
    dec c
    jr nz, .t
    jr .runs

; Tornando al gioco (LCD spento): il font del gioco com'era, se lo si e'
; usato per le scritte, e il modo del gioco
PropGame::
    ld a, [wPropDirty]
    and a
    jr z, .m
    xor a
    ld [wPropDirty], a
    FAR1 LoadHighTiles
.m
    ld a, PM_GAME
    jr PropModeB2

; a = tile, hl = mappa di bit -> hl = il suo byte, a = il suo bit. Preserva bc.
PBit:
    push bc
    ld b, a
    rrca
    rrca
    rrca
    and $1F
    add l
    ld l, a
    adc h
    sub l
    ld h, a
    ld a, b
    and 7
    ld b, a
    ld a, 1
    jr z, .d
.s
    add a
    dec b
    jr nz, .s
.d
    pop bc
    ret

; nc se ci sono almeno wPropN tile permesse e libere
PropFree:
    ld a, [wPropN]
    ld c, a
    ld hl, wPropUsed
.b
    ld a, [hl]
    cpl
    set 6, l                    ; (wPropPool = wPropUsed + 64)
    and [hl]
    res 6, l
.p
    and a
    jr z, .nx
    dec c
    ret z                       ; (nc)
    ld b, a
    dec a
    and b                       ; un bit in meno
    jr .p
.nx
    inc l
    ld a, l
    and $1F
    jr nz, .b
    scf
    ret

; -> a = una tile libera (c'e': PropFree lo ha visto), ora usata
PropAlloc:
    ld a, [wPropHint]
    ld c, a
.b
    ld a, c
    and 31
    ld c, a
    add LOW(wPropPool)
    ld l, a
    ld h, HIGH(wPropPool)
    ld b, [hl]
    push hl
    ld de, wPropUsed - wPropPool
    add hl, de
    ld a, [hl]
    cpl
    and b
    jr nz, .got
    pop hl
    inc c
    jr .b
.got
    push af
    ld a, c
    ld [wPropHint], a
    pop af
    ld b, 0
    ld d, 1
.f
    rrca
    jr c, .fd
    inc b
    sla d
    jr .f
.fd
    ld a, [hl]
    or d
    ld [hl], a
    pop hl
    ld a, 1
    ld [wPropDirty], a
    ld a, c
    add a
    add a
    add a
    add b
    ret

; Le tile usate: quelle sullo schermo (la parte visibile della mappa, e in
; gioco anche la riga dell'HUD del buffer, che puo' essere avanti), meno
; quelle che la nuova scritta copre
PropGC:
    ld hl, wPropUsed
    ld bc, 32
    xor a
    call Memset
    ld hl, _SCRN0
    ld b, 18
.row
    ld c, 20
    call PropScan
    ld a, 32 - 21
    add l
    ld l, a
    adc h
    sub l
    ld h, a
    ld c, 1                     ; la colonna 31 (in gioco SCX = 252)
    call PropScan
    dec b
    jr nz, .row
    ld a, [wPropOn]
    cp PM_GAME
    ret c
    ld hl, wBGBuf + HUD_ROW * BUF_W
    ld c, BUF_W
    call PropScan
    ret

; c tile da hl in su (VRAM o RAM): usate. Preserva b.
PropScan:
.l
    di
.w
    ldh a, [rSTAT]
    and STATF_BUSY
    jr nz, .w
    ld a, [hl+]
    ei
    ld d, a
    and 7
    add LOW(PropMasks)
    ld e, a
    ld a, d
    ld d, HIGH(PropMasks)
    push af
    ld a, [de]
    ld d, a                     ; bit
    pop af
    rrca
    rrca
    rrca
    and $1F
    add LOW(wPropUsed)          ; (allineato: niente riporto)
    ld e, a
    push hl
    ld h, HIGH(wPropUsed)
    ld l, e
    ld a, d
    or [hl]
    ld [hl], a
    pop hl
    dec c
    jr nz, .l
    ret

; Le tile sotto le celle che la nuova scritta copre tornano libere
PropTgt:
    ld hl, wPropDst
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    ld a, [wPropN]
    ld c, a
.t
    di
.w2
    ldh a, [rSTAT]
    and STATF_BUSY
    jr nz, .w2
    ld a, [hl+]
    ei
    push hl
    ld hl, wPropUsed
    call PBit
    cpl
    and [hl]
    ld [hl], a
    pop hl
    dec c
    jr nz, .t
    ret

; a = carattere -> c = disegno (0..PROP_N-1), a = larghezza. Preserva hl.
PropGlyph:
    sub " "
    cp PROP_N
    jr c, .ok
    xor a
.ok
    ld c, a
    push hl
    ld hl, PropW
    rst AddAToHL
    ld a, [hl]
    pop hl
    ret

; wPropStr -> tile libere, e i loro numeri da wPropDst (che va avanti).
; Carry (e niente scritto) se le tile non bastano.
PropRender::
    ld hl, wPropStr
    ld b, 0
.w
    ld a, [hl+]
    and a
    jr z, .wd
    call PropGlyph
    inc a
    add b
    ld b, a
    jr .w
.wd
    ld a, b
    and a
    ret z                       ; stringa vuota (nc)
    add 6                       ; (l'ultimo distacco non conta)
    rrca
    rrca
    rrca
    and $1F
    ld [wPropN], a
    call PropTgt
    call PropFree
    jr nc, .room
    call PropGC
    call PropTgt
    call PropFree
    ret c
.room
    ld hl, wPropBuf
    ld bc, 16
    xor a
    ld [wPropX], a
    call Memset
    ld a, $C3                   ; "jp nn" della rotazione
    ld [wPropRot], a
    ld hl, wPropStr
.ch
    ld a, [hl+]
    and a
    jr z, .end
    push hl
    call PropGlyph
    ld [wPropW], a
    ld l, c
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    ld bc, PropGfx
    add hl, bc
    ld d, h
    ld e, l                     ; de = disegno
    ; rotazione a destra di wPropX: si entra in PropRotR a 7 - x
    ld a, [wPropX]
    ld b, a
    ld a, LOW(PropRotR + 7)
    sub b
    ld [wPropRot + 1], a
    ld a, HIGH(PropRotR + 7)
    sbc 0
    ld [wPropRot + 2], a
    ld a, b
    add LOW(PropHiMask)
    ld l, a
    ld h, HIGH(PropHiMask)
    ld c, [hl]                  ; i bit che restano nella tile
    ld hl, wPropBuf
.row
    ld a, [de]
    inc de
    call wPropRot
    ld b, a
    and c
    or [hl]
    ld [hl+], a                 ; questa tile
    ld a, c
    cpl
    and b
    or [hl]
    ld [hl+], a                 ; e la prossima
    ld a, l
    and $0F
    jr nz, .row
    ld a, [wPropW]
    inc a
    ld b, a
    ld a, [wPropX]
    add b
.fl
    ld [wPropX], a
    cp 8
    jr c, .nf
    call PropFlush
    ld a, [wPropX]
    sub 8
    jr .fl
.nf
    pop hl
    jr .ch
.end
    ld a, [wPropX]
    cp 2
    call nc, PropFlush
    and a                       ; (nc)
    ret

PropRotR:
    REPT 7
    rrca
    ENDR
    ret

; La tile di wPropBuf (byte pari): in VRAM e sullo schermo; poi quello che
; sbordava (byte dispari) al suo posto
PropFlush:
    call PropAlloc
    push af
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    bit 7, a
    ld a, HIGH(_VRAM)           ; 128..255: $8800..
    jr nz, .hi
    ld a, HIGH(_BGLO)           ; 0..127: $9000..
.hi
    add h
    ld d, a
    ld e, l
    ld hl, wPropBuf
.wr
    di
.ww
    ldh a, [rSTAT]
    and STATF_BUSY
    jr nz, .ww
    ld a, $FF                   ; (la VRAM resta libera per altri 20 cicli)
    ld [de], a
    inc e                       ; (dentro una tile)
    ld a, [hl+]
    ld [de], a
    ei
    inc e
    ld a, [hl]
    dec l
    ld [hl+], a                 ; lo sbordo diventa la tile...
    xor a
    ld [hl+], a                 ; ...e il suo posto si vuota
    ld a, l
    and $0F
    jr nz, .wr
    ld hl, wPropDst
    ld a, [hl+]
    ld d, [hl]
    ld e, a
    pop af
    call PutTile
    ld a, e
    ld [wPropDst], a
    ld a, d
    ld [wPropDst + 1], a
    ret

SECTION "Prop masks", ROMX, BANK[2], ALIGN[4]
PropMasks:
    db 1, 2, 4, 8, 16, 32, 64, 128
PropHiMask:                     ; i bit di sinistra dopo x di rotazione
    db $FF, $7F, $3F, $1F, $0F, $07, $03, $01

SECTION "Prop vars", WRAMX, ALIGN[7]
wPropUsed:  ds 32               ; tile in uso (un bit per tile)
wPropBuf:   ds 16               ; per riga: la tile che si sta disegnando
                                ; e quello che sborda nella prossima
wPropHint:  ds 1                ; byte di wPropPool da cui cercare
wPropRot:   ds 3                ; jp PropRotR + 7 - x
wPropN:     ds 1
wPropX:     ds 1
wPropW:     ds 1
    ds 64 - 32 - 16 - 7
wPropPool:  ds 32               ; tile permesse
wPropDirty: ds 1                ; 1 = tile alte da rimettere tornando al gioco
    ASSERT wPropPool == wPropUsed + 64
    ASSERT LOW(wPropBuf) & $0F == 0
