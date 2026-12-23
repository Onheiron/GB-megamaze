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
