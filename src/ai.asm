; =============================================================================
; ai.asm - mappa delle distanze dal giocatore (per l'inseguimento dei mostri)
; =============================================================================
;
; Una visita in ampiezza dalla tile dell'omino su tutte le tile di pavimento
; (quelle dove camminano i mostri) da' a ogni tile la distanza di cammino
; dal giocatore. Un mostro che entro il suo raggio d'aggro la "sente" sceglie
; a ogni incrocio una tile vicina con distanza minore: trova la strada nel
; labirinto invece di sbattere contro i muri.
; La visita costa qualche frame, quindi si fa a pezzi (FLOW_PER_FRAME tile
; tolte dalla coda a ogni frame) su una seconda mappa; quando e' finita le
; due mappe si scambiano. Se intanto l'omino si e' spostato, se ne comincia
; un'altra: i mostri seguono una mappa vecchia al piu' di qualche tile.
; Le mappe (passo 32, come wBGBuf) usano wNoise e wFeat, e la coda wQueue:
; servono solo mentre si genera la stanza.

DEF FLOW_PER_FRAME EQU 16
DEF FLOW_FAR       EQU $FF

SECTION "Flow vars", WRAM0
wFlowRd:    ds 2            ; mappa pronta
wFlowWr:    ds 2            ; mappa in costruzione
wFlowQH:    ds 2
wFlowQT:    ds 2
wFlowSX:    ds 1            ; origine della mappa in costruzione
wFlowSY:    ds 1
wFlowRX:    ds 1            ; origine della mappa pronta
wFlowRY:    ds 1
wFlowSt:    ds 1            ; 1 = visita in corso
wFlowOK:    ds 1            ; 1 = mappa pronta valida
wFlowD:     ds 1
wFlowN:     ds 1
wFlowAgg:   ds 1
wFlowCur:   ds 1
wFlowTry:   ds 1
wFlowNear:: ds 1            ; il mostro sente il giocatore (in linea d'aria)

SECTION "Flow code", ROMX, BANK[1]

; Stanza nuova: niente mappa
FlowReset::
    xor a
    ld [wFlowSt], a
    ld [wFlowOK], a
    ld a, LOW(wNoise)
    ld [wFlowRd], a
    ld a, HIGH(wNoise)
    ld [wFlowRd+1], a
    ld a, LOW(wFeat)
    ld [wFlowWr], a
    ld a, HIGH(wFeat)
    ld [wFlowWr+1], a
    ret

; Ogni frame
FlowTick::
    ld a, [wFlowSt]
    and a
    jr nz, .work
    call PlayerTile
    ld a, [wFlowOK]
    and a
    jr z, .start
    ld a, [wFlowRX]
    cp b
    jr nz, .start
    ld a, [wFlowRY]
    cp c
    ret z                       ; mappa gia' giusta
.start
    ld a, b
    ld [wFlowSX], a
    ld a, c
    ld [wFlowSY], a
    ld a, [wFlowWr]
    ld l, a
    ld a, [wFlowWr+1]
    ld h, a
    ld bc, MAZE_TH * 32
    ld a, FLOW_FAR
    call Memset
    ; origine: distanza 0, in coda
    ld a, [wFlowSY]
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld a, [wFlowSX]
    add l
    ld c, a
    ld b, h
    call .mapAt
    ld [hl], 0
    ld hl, wQueue
    ld [hl], c
    inc hl
    ld [hl], b
    ld a, LOW(wQueue)
    ld [wFlowQH], a
    ld a, HIGH(wQueue)
    ld [wFlowQH+1], a
    ld a, LOW(wQueue + 2)
    ld [wFlowQT], a
    ld a, HIGH(wQueue + 2)
    ld [wFlowQT+1], a
    ld a, 1
    ld [wFlowSt], a
    ret                         ; (il riempimento basta per questo frame)
.work
    ld a, FLOW_PER_FRAME
    ld [wFlowN], a
.pop
    ld a, [wFlowQH]
    ld l, a
    ld a, [wFlowQH+1]
    ld h, a
    ld a, [wFlowQT]
    cp l
    jr nz, .some
    ld a, [wFlowQT+1]
    cp h
    jr z, .done
.some
    ld e, [hl]
    inc hl
    ld d, [hl]
    inc hl
    ld a, l
    ld [wFlowQH], a
    ld a, h
    ld [wFlowQH+1], a
    ld b, d
    ld c, e
    call .mapAt
    ld a, [hl]
    inc a
    ld [wFlowD], a
    ; vicine (de = tile tolta dalla coda)
    ld a, e
    and 31                      ; x
    jr z, .noW
    ld b, d
    ld c, e
    dec bc
    call .try
.noW
    ld a, e
    and 31
    cp MAZE_TW - 1
    jr nc, .noE
    ld b, d
    ld c, e
    inc bc
    call .try
.noE
    ld a, d
    and a
    jr nz, .n
    ld a, e
    cp 32
    jr c, .noN                  ; riga 0
.n
    ld a, e
    sub 32
    ld c, a
    ld a, d
    sbc 0
    ld b, a
    call .try
.noN
    ld a, e
    sub LOW((MAZE_TH - 1) * 32)
    ld a, d
    sbc HIGH((MAZE_TH - 1) * 32)
    jr nc, .noS                 ; ultima riga
    ld a, e
    add 32
    ld c, a
    ld a, d
    adc 0
    ld b, a
    call .try
.noS
    ld hl, wFlowN
    dec [hl]
    jr nz, .pop
    ret
.done
    ; mappa finita: diventa quella pronta
    ld hl, wFlowRd
    ld de, wFlowWr
    ld a, [de]
    ld b, [hl]
    ld [hl+], a
    ld a, b
    ld [de], a
    inc de
    ld a, [de]
    ld b, [hl]
    ld [hl], a
    ld a, b
    ld [de], a
    ld a, [wFlowSX]
    ld [wFlowRX], a
    ld a, [wFlowSY]
    ld [wFlowRY], a
    ld a, 1
    ld [wFlowOK], a
    xor a
    ld [wFlowSt], a
    ret
; bc = scostamento -> hl = cella della mappa in costruzione. Preserva bc, de.
.mapAt
    ld a, [wFlowWr]
    add c
    ld l, a
    ld a, [wFlowWr+1]
    adc b
    ld h, a
    ret
; bc = tile vicina: se non vista e di pavimento, distanza e in coda
.try
    call .mapAt
    ld a, [hl]
    inc a
    ret nz                      ; gia' vista
    push hl
    ld hl, wBGBuf
    add hl, bc
    ld a, [hl]
    rst TileClass
    pop hl
    and a                       ; TC_FLOOR
    ret nz
    ld a, [wFlowD]
    ld [hl], a
    ld a, [wFlowQT]
    ld l, a
    ld a, [wFlowQT+1]
    ld h, a
    ld [hl], c
    inc hl
    ld [hl], b
    inc hl
    ld a, l
    ld [wFlowQT], a
    ld a, h
    ld [wFlowQT+1], a
    ret

; scostamenti nella mappa per N, E, S, W
FlowOfs:
    dw -32, 1, 32, -1

; Mostro corrente arrivato su una tile: se sente il giocatore scende lungo
; la mappa -> nc se ha preso una direzione. Altrimenti c, e wFlowNear = 1
; se il giocatore e' vicino in linea d'aria (entro meta' dell'aggro).
FlowDir::
    xor a
    ld [wFlowNear], a
    ldh a, [hCType]
    call MonStatPtr
    ld a, MS_AGG
    rst AddAToHL
    ld a, [hl]
    ld [wFlowAgg], a
    add a
    add a                       ; meta' dell'aggro, in pixel
    ld e, a
    ldh a, [hCX]
    ld b, a
    ldh a, [hPX]
    call DiffAbs
    cp e
    jr nc, .far
    ldh a, [hCY]
    ld b, a
    ldh a, [hPY]
    call DiffAbs
    cp e
    jr nc, .far
    ld a, 1
    ld [wFlowNear], a
.far
    ld a, [wFlowOK]
    and a
    scf
    ret z
    ; distanza della tile del mostro
    ldh a, [hCY]
    and $F8
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl                  ; (y / 8) * 32
    ldh a, [hCX]
    rrca
    rrca
    rrca
    and 31
    add l
    ld l, a
    ld a, [wFlowRd]
    add l
    ld l, a
    ld a, [wFlowRd+1]
    adc h
    ld h, a
    ld a, [hl]
    and a
    scf
    ret z                       ; sulla tile del giocatore
    cp FLOW_FAR
    scf
    ret z                       ; non raggiungibile
    ld [wFlowCur], a
    ld b, a
    ld a, [wFlowAgg]
    cp b
    ret c                       ; troppo lontano
    ; si prova ogni direzione, a partire da una a caso
    rst RstRand
    and 3
    ld [wFlowTry], a
    ld c, 4
.dir
    push hl
    push bc
    ld a, [wFlowTry]
    add a
    ld de, FlowOfs
    add e
    ld e, a
    adc d
    sub e
    ld d, a
    ld a, [de]
    ld c, a
    inc de
    ld a, [de]
    ld b, a
    add hl, bc
    ld a, [wFlowCur]
    ld b, a
    ld a, [hl]
    cp b
    jr nc, .next
    ld a, [wFlowTry]
    call TryDirAny
    jr c, .next
    pop bc
    pop hl
    and a
    ret
.next
    pop bc
    pop hl
    ld a, [wFlowTry]
    inc a
    and 3
    ld [wFlowTry], a
    dec c
    jr nz, .dir
    scf
    ret
