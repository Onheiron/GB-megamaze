; =============================================================================
; Giorno e notte
;
; wClock (salvato) = ora del giorno (0..255) + giorno (byte alto). Un "tic"
; ogni 120 frame (2 s): un giorno dura ~8.5 minuti, di cui ~2.7 di notte.
; Le fasi cambiano la palette del fondo (BGP); di notte la stanza e' buia
; tranne un cerchio attorno all'omino: le tile fuori dal cerchio sono
; sostituite in VRAM (nera, penombra sul bordo). wBGBuf resta quello vero.
;
; Le scritture in VRAM a LCD acceso passano da una coda svuotata nel VBlank
; (FlushVQ), al massimo VQ_PER_FRAME per frame: niente accessi alla VRAM
; fuori dal VBlank, come serve sull'hardware vero.
; =============================================================================

DEF CLOCK_FRAMES EQU 120
DEF START_HOUR   EQU 12         ; nuova partita: mattina
DEF PH_DAY    EQU 0
DEF PH_NIGHT  EQU 3
DEF VQ_PER_FRAME EQU 24
DEF VQ_LIMIT  EQU 253           ; 84 voci da 3 byte in una pagina
DEF NO_REPAINT EQU $FF

; Stagioni: l'anno dura 12 giorni, 3 per stagione. Per ogni stagione la fase
; di ogni ottavo di ora (wClock >> 3): l'alba, il giorno, due passi di
; tramonto, la notte (piu' lunga d'inverno, piu' corta d'estate), due passi
; prima dell'alba.
DEF DAYS_PER_SEASON EQU 3
MACRO SEASON                    ; \1 = ottavi di notte
    db 1
    REPT 32 - 5 - (\1)
        db 0
    ENDR
    db 1, 2
    REPT \1
        db 3
    ENDR
    db 2, 1
ENDM
PhaseTab:
    SEASON 10                   ; primavera
    SEASON 6                    ; estate
    SEASON 11                   ; autunno
    SEASON 15                   ; inverno
    ASSERT @ - PhaseTab == 128
; BG: colore 0 = prato, 1 = bianco, 2 = grigio scuro, 3 = nero
PalTab:
    db %11100001                ; giorno: 0 grigio chiaro, 1 bianco
    db %11100101                ; il bianco diventa grigio chiaro
    db %11101010                ; anche il grigio chiaro diventa grigio scuro
    db %11100101                ; notte (dentro il cerchio di luce)
SqTab:
    db 0, 1, 4, 9, 16, 25

; -> a = stagione (0 primavera .. 3 inverno). Usa b, d.
Season:
    ld a, [wClock+1]
    ld b, DAYS_PER_SEASON
    call DivB
    and 3
    ret

; -> a = hPhase = fase dell'ora corrente. Usa b, d, hl.
ComputePhase:
    call Season
    swap a
    add a                       ; * 32
    ld b, a
    ld a, [wClock]
    rrca
    rrca
    rrca
    and 31
    add b
    ld hl, PhaseTab
    rst AddAToHL
    ld a, [hl]
    ldh [hPhase], a
    ret

SetDayPalette:
    ld a, [PalTab]
    ldh [hBGP], a
    ldh [rBGP], a
    ret

; BGP secondo hPhase
SetPalette:
    call DarkFlag               ; stanza buia o cecita'
    ld a, PH_NIGHT
    jr nz, .p
    ldh a, [hPhase]
.p
    ld hl, PalTab
    rst AddAToHL
    ld a, [hl]
    ldh [hBGP], a
    ldh [rBGP], a
    ret

; Il raggio e' cambiato (lanterna): di notte si ridisegna tutta la stanza,
; perche' le tile fra il cerchio vecchio e quello nuovo vanno aggiornate
RadiusChanged:
    call SetLightRadius
    call IsDark
    ret nz
    call VQReset
    xor a
    ldh [hRepaint], a
    ret

; Raggio della luce: H = 2 + visione (+2 con la lanterna), al massimo 5.
; Dentro (H-1)^2 + 1 la luce e' piena, fino a H^2 + 1 la penombra.
SetLightRadius::
    ld a, [wStat + ST_VIS]
    add 2
    ld b, a
    ldh a, [hTools]
    bit TOOLB_LANTERN, a
    ld a, b
    jr z, .n
    add 2
.n
    cp 6
    jr c, .set
    ld a, 5
.set
    ld [wLightH], a
    ld b, a
    dec a
    ld hl, SqTab
    rst AddAToHL
    ld a, [hl+]
    inc a
    ld [wLitR2], a
    ld a, [hl]
    inc a
    ld [wPenR2], a
    ret

; -> b, c = tile dell'omino (quella di arrivo se sta camminando)
PlayerTile:
    ldh a, [hSteps]
    and a
    jr z, .still
    ldh a, [hNTX]
    ld b, a
    ldh a, [hNTY]
    ld c, a
    ret
.still
    ldh a, [hPX]
    srl a
    srl a
    srl a
    ld b, a
    ldh a, [hPY]
    srl a
    srl a
    srl a
    ld c, a
    ret

VQReset:
    xor a
    ld [wVQHead], a
    ld [wVQTail], a
    ret

; Da chiamare a LCD spento, dopo aver copiato wBGBuf in VRAM: fase,
; palette e buio immediato se e' notte.
; z se la stanza va mostrata buia (notte, o stanza sempre buia)
IsDark:
    call DarkFlag               ; stanza buia o cecita'
    jr nz, .yes
    ldh a, [hPhase]
    cp PH_NIGHT
    ret
.yes
    xor a
    ret

ApplyPhaseNow:
    xor a
    ld [wPalPend], a
    call ComputePhase
    call SetPalette
    call SetLightRadius
    call VQReset
    ld a, NO_REPAINT
    ldh [hRepaint], a
    call PlayerTile
    ld a, b
    ldh [hLCX], a
    ld a, c
    ldh [hLCY], a
    call IsDark
    ret nz
    ld c, 0
.row
    ld b, 0
.col
    call DesiredTile
    call TopXlate
    push af
    call ScrnAddr
    pop af
    ld [hl], a
    inc b
    ld a, b
    cp MAZE_TW
    jr nz, .col
    inc c
    ld a, c
    cp MAZE_TH
    jr nz, .row
    ret

; Un frame di gioco: avanza l'orologio; al cambio di fase cambia palette e,
; se si entra o si esce dalla notte, ridisegna la stanza riga per riga.
TickClock:
    ld hl, wClockF
    inc [hl]
    ld a, [hl]
    cp CLOCK_FRAMES
    ret c
    ld [hl], 0
    ld hl, wClock
    inc [hl]
    jr nz, .noDay
    inc hl
    inc [hl]
.noDay
    ldh a, [hPhase]
    ldh [hTmp], a
    call ComputePhase
    ld b, a
    ldh a, [hTmp]
    cp b
    ret z
    ; si entra nella notte: prima scende il buio con la palette della sera,
    ; poi (RepaintStep, a buio finito) la palette della notte
    call DarkFlag               ; stanza buia o cecita'
    jr nz, .pal
    ldh a, [hTmp]
    cp PH_NIGHT
    jr z, .pal
    ldh a, [hPhase]
    cp PH_NIGHT
    jr nz, .pal
    ld a, 1
    ld [wPalPend], a
    jr Relight
.pal
    call SetPalette
    call DarkFlag               ; stanza buia o cecita'
    ret nz                      ; stanza sempre buia: non cambia nulla
    ; notte <-> non notte?
    ldh a, [hTmp]
    cp PH_NIGHT
    ldh a, [hPhase]
    jr z, .wasNight
    cp PH_NIGHT
    ret nz
    jr Relight
.wasNight
    cp PH_NIGHT
    ret z
; Ridisegna la stanza (luce attorno all'omino), riga per riga
Relight::
    call SetLightRadius
    call PlayerTile
    ld a, b
    ldh [hLCX], a
    ld a, c
    ldh [hLCY], a
    call VQReset
    xor a
    ldh [hRepaint], a
    ret

; Ridisegno progressivo: una riga per frame, quando la coda e' vuota
RepaintStep:
    ldh a, [hRepaint]
    cp MAZE_TH
    jr c, .go
    ; buio finito e scritto in VRAM: ora la palette della notte
    ld a, [wPalPend]
    and a
    ret z
    ld a, [wVQTail]
    and a
    ret nz
    ld [wPalPend], a
    jp SetPalette
.go
    ld c, a
    ld a, [wVQTail]
    and a
    ret nz
    ld b, 0
.col
    call DesiredTile
    call Enqueue
    inc b
    ld a, b
    cp MAZE_TW
    jr nz, .col
    ldh a, [hRepaint]
    inc a
    cp MAZE_TH
    jr c, .ok
    ld a, NO_REPAINT
.ok
    ldh [hRepaint], a
    ret

; L'omino inizia un passo verso (hNTX, hNTY): di notte si spostano le tile
; che cambiano fra il cerchio vecchio e quello nuovo.
LightMove:
    call IsDark
    ret nz
    ldh a, [hLCX]
    ld [wOX], a
    ldh a, [hLCY]
    ld [wOY], a
    ; riquadro che contiene i due cerchi, dentro la stanza
    ldh a, [hNTX]
    ld b, a
    ld a, [wOX]
    call .lo
    ld [wBX0], a
    ldh a, [hNTX]
    ld b, a
    ld a, [wOX]
    ld c, MAZE_TW - 1
    call .hi
    ld [wBX1], a
    ldh a, [hNTY]
    ld b, a
    ld a, [wOY]
    call .lo
    ld [wBY0], a
    ldh a, [hNTY]
    ld b, a
    ld a, [wOY]
    ld c, MAZE_TH - 1
    call .hi
    ld [wBY1], a
    ld a, [wBY0]
    ld c, a
.row
    ld a, [wBX0]
    ld b, a
.col
    ld a, [wOX]
    ldh [hLCX], a
    ld a, [wOY]
    ldh [hLCY], a
    call DClass
    ldh [hTmp], a
    ldh a, [hNTX]
    ldh [hLCX], a
    ldh a, [hNTY]
    ldh [hLCY], a
    call DClass
    ld hl, hTmp
    cp [hl]
    jr z, .same
    call ClassTile
    call Enqueue
.same
    ld a, [wBX1]
    cp b
    jr z, .rowEnd
    inc b
    jr .col
.rowEnd
    ld a, [wBY1]
    cp c
    jr z, .done
    inc c
    jr .row
.done
    ldh a, [hNTX]
    ldh [hLCX], a
    ldh a, [hNTY]
    ldh [hLCY], a
    ret
; a, b -> min(a, b) - H, almeno 0
.lo
    cp b
    jr c, .lo1
    ld a, b
.lo1
    ld hl, wLightH
    sub [hl]
    ret nc
    xor a
    ret
; a, b -> max(a, b) + H, al massimo c
.hi
    cp b
    jr nc, .hi1
    ld a, b
.hi1
    ld hl, wLightH
    add [hl]
    cp c
    ret c
    ld a, c
    ret

; b = x, c = y -> a = 0 illuminata, 1 penombra, 2 buia: il minimo fra il
; cerchio dell'omino (hLCX/hLCY) e le luci fisse (wSLit). Conserva bc.
DClass:
    call DClassP
    ld e, a
    call SLitAddr
    ld a, [hl]
    cp e
    ret c
    ld a, e
    ret

; Solo il cerchio dell'omino
DClassP:
    ldh a, [hLCX]
    sub b
    jr nc, .dx
    cpl
    inc a
.dx
    cp 6
    jr nc, .dark
    ld hl, SqTab
    rst AddAToHL
    ld e, [hl]
    ldh a, [hLCY]
    sub c
    jr nc, .dy
    cpl
    inc a
.dy
    cp 6
    jr nc, .dark
    ld hl, SqTab
    rst AddAToHL
    ld a, [hl]
    add e
    ld e, a
    ld a, [wLitR2]
    cp e
    ld a, 0
    ret nc
    ld a, [wPenR2]
    cp e
    ld a, 1
    ret nc
.dark
    ld a, 2
    ret

; b, c -> a = tile da mostrare
DesiredTile:
    call IsDark
    jr nz, ClassTile.buf
    call DClass
    ; fall-through
; a = classe -> tile (0: quella del buffer in b, c)
ClassTile:
    and a
    jr z, .buf
    dec a
    ld a, T_PEN
    ret z
    ld a, T_BLACK
    ret
.buf
    ld l, c
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld a, l
    add b
    ld l, a
    ld de, wBGBuf
    add hl, de
    ld a, [hl]
    ret

; b, c -> hl = _SCRN0 + c * 32 + b. Usa a.
ScrnAddr:
    ld l, c
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld a, l
    add b
    ld l, a
    ld a, h
    add HIGH(_SCRN0)
    ld h, a
    ret

; a = tile per (b, c) -> in coda. Conserva bc. Se la coda e' piena la si
; svuota e si ridisegna tutta la stanza.
Enqueue:
    call TopXlate               ; (la cima delle piante: tops.asm)
    push af
    call ScrnAddr
    ld d, h
    ld e, l
    ld a, [wVQTail]
    cp VQ_LIMIT
    jr nc, .full
    ld l, a
    ld h, HIGH(wVQ)
    ld [hl], e
    inc l
    ld [hl], d
    inc l
    pop af
    ld [hl], a
    inc l
    ld a, l
    ld [wVQTail], a
    ret
.full
    pop af
    call VQReset
    ldh [hRepaint], a            ; a = 0: ridisegno da capo
    ret

; Nel VBlank: scrive in VRAM fino a VQ_PER_FRAME tile dalla coda
FlushVQ:
    ld a, [wVQTail]
    ld b, a
    ld a, [wVQHead]
    cp b
    ret z
    ld l, a
    ld h, HIGH(wVQ)
    ld c, VQ_PER_FRAME
.l
    ld e, [hl]
    inc l
    ld d, [hl]
    inc l
    ld a, [hl]
    inc l
    ld [de], a
    ld a, l
    cp b
    jp z, VQReset
    dec c
    jr nz, .l
    ld [wVQHead], a
    ret

SECTION "VRAM queue", WRAM0, ALIGN[8]
wVQ:      ds 256

SECTION "Day/night vars", WRAM0
wClockF:  ds 1
wPalPend: ds 1                  ; palette della notte in attesa della fine del buio
wVQHead:  ds 1
wVQTail:  ds 1
wOX:      ds 1
wOY:      ds 1
wBX0:     ds 1
wBX1:     ds 1
wBY0:     ds 1
wBY1:     ds 1
wLightH:  ds 1
wLitR2:   ds 1
wPenR2:   ds 1
