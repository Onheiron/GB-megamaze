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
    ld a, FONT_INV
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

IF DEF(PROP)
; =============================================================================
; Prova del font proporzionale (make prop): PropPrint (main.asm) copia la
; stringa in wPropStr e chiama qui
; =============================================================================
SECTION "Prop font", ROMX, BANK[2]
INCLUDE "propfont.inc"

DEF PROP_TILES EQU 16           ; 20 caratteri al massimo: 120 pixel
DEF wPropBuf EQUS "wMapBuf"       ; (le mappe non usano questo font)
    ASSERT PROP_TILES * 8 <= LMAP_W * LMAP_H

; wPropStr -> tile da wPropNext in su, e i loro numeri da de. -> de dopo;
; carry (de com'era) se le tile non bastano
PropRender::
    push de
    ld hl, wPropBuf
    ld bc, PROP_TILES * 8
    xor a
    call Memset
    xor a
    ld [wPropX], a
    ld hl, wPropStr
.ch
    ld a, [hl+]
    and a
    jr z, .done
    push hl
    sub " "
    cp PROP_N
    jr c, .ok
    xor a
.ok
    ld c, a
    ld hl, PropW
    rst AddAToHL
    ld a, [hl]
    ld [wPropW], a
    ld l, c
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    ld bc, PropGfx
    add hl, bc                  ; hl = disegno
    ld a, [wPropX]
    ld b, a
    and 7
    ld [wPropS], a
    ld a, b
    and %11111000               ; (colonna di tile) * 8
    ld de, wPropBuf
    add e
    ld e, a
    adc d
    sub e
    ld d, a                     ; de = la tile nel buffer
    ld c, 8
.row
    ld a, [hl+]
    push hl
    ld h, a
    ld l, 0
    ld a, [wPropS]
    and a
    jr z, .ns
    ld b, a
.sh
    srl h
    rr l
    dec b
    jr nz, .sh
.ns
    ld a, [de]
    or h
    ld [de], a
    push de
    ld a, e
    add 8
    ld e, a
    adc d
    sub e
    ld d, a
    ld a, [de]
    or l
    ld [de], a
    pop de
    inc de
    pop hl
    dec c
    jr nz, .row
    ld a, [wPropW]
    inc a
    ld b, a
    ld a, [wPropX]
    add b
    ld [wPropX], a
    pop hl
    jr .ch
.done
    pop de
    ld a, [wPropX]
    and a
    ret z                       ; stringa vuota
    add 6                       ; (l'ultimo distacco non conta)
    rrca
    rrca
    rrca
    and $1F
    ld c, a                     ; tile da usare
    ld a, [wPropNext]
    and a
    jr z, .full
    add c
    jr c, .full0                ; oltre la 255
    jr .fits
.full0
    jr nz, .full                ; (= 256 va bene: si arriva giusti)
.fits
    ; tile in VRAM: $8000 + t * 16 (t >= 128)
    push de
    ld a, [wPropNext]
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, _VRAM
    add hl, de
    ld d, h
    ld e, l
    ld hl, wPropBuf
    ld a, c
    add a
    add a
    add a
    ld b, a                     ; righe
.wr
    ld a, $FF
    call PutTile
    ld a, [hl+]
    call PutTile
    dec b
    jr nz, .wr
    pop de
    ; i numeri delle tile sullo schermo
    ld a, [wPropNext]
    ld b, c
.map
    call PutTile
    inc a
    dec b
    jr nz, .map
    ld [wPropNext], a           ; (0 se arrivati alla 255)
    and a                       ; (nc)
    ret
.full
    scf
    ret
ENDC
