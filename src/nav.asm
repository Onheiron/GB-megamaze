; =============================================================================
; nav.asm - la freccia verso il bersaglio
; =============================================================================
;
; Il bersaglio e' una stanza: scelto sulla mappa del mondo (START sul cursore,
; se la stanza e' gia' stata vista) oppure, con percezione 4, il prossimo
; obiettivo (l'oggetto per il prossimo terreno, o il castello da conquistare).
; In ogni stanza una freccia lampeggia sull'uscita da prendere.
;
; Fuori dai castelli il mondo e' un albero (castle.asm), quindi la strada
; verso il bersaglio e' unica. Quando il bersaglio cambia si calcola, per ogni
; stanza, la direzione verso di esso: un giro dell'albero (si tiene il muro a
; destra) a partire dal bersaglio, senza pila: la prima volta che si entra in
; una stanza la si scrive con la direzione da cui si e' arrivati. Le direzioni
; (2 bit) stanno in due piani di bit della RAM della cartuccia (NAV_P0/P1,
; save.asm). Ci vogliono un paio di secondi.
;
; I castelli: durante il giro i loro ingressi sono chiusi (il mondo esterno
; resta un albero), poi ogni castello ha un suo piccolo giro. Se il bersaglio
; e' in un castello, fuori si va all'ingresso piu' vicino e dentro al
; bersaglio; dagli altri castelli si esce dall'ingresso piu' vicino alla
; strada (la profondita' delle stanze davanti agli ingressi si conta durante
; il giro).

DEF NAV_OFF    EQU 0
DEF NAV_MAN    EQU 1           ; scelto sulla mappa
DEF NAV_AUTO   EQU 2           ; prossimo obiettivo (percezione 4)
DEF NAV_PER    EQU 4           ; percezione che mostra l'obiettivo
DEF GATE_SIZE  EQU 12
DEF MAX_GATES  EQU NUM_CASTLES * 2
DEF NAV_OAM    EQU 14          ; sprite della freccia
DEF NO_DIR     EQU 4
DEF T_ARROW    EQU T_CURSOR + 1  ; sprite: freccia a destra, poi in su
RSRESET
DEF GT_K    RB 1               ; castello
DEF GT_DIR  RB 1               ; direzione dall'interno verso l'esterno
DEF GT_IX   RB 1
DEF GT_IY   RB 1
DEF GT_OX   RB 1
DEF GT_OY   RB 1
DEF GT_DEP  RB 2               ; profondita' della stanza esterna nel giro
DEF GT_PL   RB 1               ; stanza esterna come puntatore e maschera
DEF GT_PH   RB 1
DEF GT_PM   RB 1
DEF GT_PAD  RB 1
    ASSERT _RS == GATE_SIZE

SECTION "Nav vars", WRAMX
; salvati (save.asm)
wNavMode::  ds 1
wNavTX::    ds 1
wNavTY::    ds 1
; stato
wNavDir::   ds 1
wNavPend:   ds 1                ; direzioni da calcolare                ; direzione nella stanza corrente (NO_DIR)
wNavAX:     ds 1                ; tile della freccia
wNavAY:     ds 1
wNX:        ds 1                ; stanza del giro
wNY:        ds 1
wNLast:     ds 1                ; (NavFindGates: posizione lungo il lato)
wNRootD:    ds 1
wNDep:      ds 2
wNK:        ds 1
wNTC:       ds 1                ; castello del bersaglio ($FF fuori)
wNG:        ds 2                ; puntatore a un ingresso
wGateN:     ds 1
wGates:     ds MAX_GATES * GATE_SIZE
wNRootM:    ds 1

SECTION "Nav gate filter", WRAMX, ALIGN[8]
wGateLo:    ds 256              ; 1 dove il byte basso del puntatore e' di un
                                ; ingresso (filtro veloce durante il giro)

SECTION "Nav HRAM", HRAM
hNPar:      ds 1                ; direzione verso il genitore
hNLast:     ds 1                ; direzione da cui si e' arrivati
hNDep:      ds 2                ; profondita' nel giro

SECTION "Nav code", ROMX, BANK[1]

NavDX: db 0, 1, 0, -1
NavDY: db -1, 0, 1, 0

; -----------------------------------------------------------------------------
; Primitive sul giro: hl = MAZE_EPLANE + indice/8, c = maschera della stanza
; -----------------------------------------------------------------------------
; b = gx, c = gy -> hl, c (e wNX, wNY)
NavSeek:
    ld a, b
    ld [wNX], a
    ld a, c
    ld [wNY], a
    ld de, MAZE_EPLANE
    call GridBit
    ld c, a
    ret

; -> b = passaggi aperti della stanza (hl, c): bit 0 E, 1 N, 2 S, 3 W.
; Ai bordi del mondo i bit letti sono zero (bordo chiuso, e NavCompute azzera
; i byte prima dei piani).
NavMask:
    ld b, 0
    ; W: bit E della stanza prima
    ld a, c
    rrca
    jr nc, .ws
    dec hl
    and [hl]
    inc hl
    jr .wd
.ws
    and [hl]
.wd
    add $FF
    rl b
    ; S
    ld a, h
    add HIGH(MAZE_SPLANE - MAZE_EPLANE)
    ld h, a
    ld a, c
    and [hl]
    add $FF
    rl b
    ; N: bit S della stanza 100 prima (100 = 12 * 8 + 4)
    push hl
    ld a, l
    sub WORLD_W / 8
    ld l, a
    jr nc, .n1
    dec h
.n1
    ld a, c
    cp $10
    jr nc, .n2
    dec hl
.n2
    ld a, c
    swap a
    and [hl]
    add $FF
    rl b
    pop hl
    ld a, h
    sub HIGH(MAZE_SPLANE - MAZE_EPLANE)
    ld h, a
    ; E
    ld a, c
    and [hl]
    add $FF
    rl b
    ret
    ASSERT WORLD_W == 100
    ASSERT LOW(MAZE_SPLANE - MAZE_EPLANE) == 0

; a = direzione: sposta hl, c sulla stanza vicina. Preserva b, de.
NavMove:
    and a
    jr z, .n
    dec a
    jr z, .e
    dec a
    jr z, .s
    srl c
    ret nz
    dec hl
    ld c, $80
    ret
.e
    sla c
    ret nz
    inc hl
    ld c, 1
    ret
.s
    ld a, l
    add WORLD_W / 8
    ld l, a
    jr nc, .s1
    inc h
.s1
    ld a, c
    cp $10
    jr c, .sw
    inc hl
.sw
    swap a
    ld c, a
    ret
.n
    ld a, l
    sub WORLD_W / 8
    ld l, a
    jr nc, .n1
    dec h
.n1
    ld a, c
    cp $10
    jr nc, .sw
    dec hl
    jr .sw

DEF NAV0_OFS EQU HIGH(MAZE_EPLANE - NAV_P0)        ; NAV_P0 = h - questo
DEF NAV1_OFS EQU HIGH(NAV_P1 - MAZE_EPLANE)        ; NAV_P1 = h + questo
    ASSERT LOW(MAZE_EPLANE - NAV_P0) == 0 && LOW(NAV_P1 - MAZE_EPLANE) == 0

; a = direzione -> scritta per la stanza (hl, c). Preserva c, de, hl.
NavPut:
    ld b, a
    ld a, h
    sub NAV0_OFS
    ld h, a
    ld a, c
    cpl
    and [hl]
    bit 0, b
    jr z, .p0
    or c
.p0
    ld [hl], a
    ld a, h
    add NAV0_OFS + NAV1_OFS
    ld h, a
    ld a, c
    cpl
    and [hl]
    bit 1, b
    jr z, .p1
    or c
.p1
    ld [hl], a
    ld a, h
    sub NAV1_OFS
    ld h, a
    ret

; -> a = direzione scritta per la stanza (hl, c). Preserva c, de, hl.
NavGet:
    ld b, 0
    ld a, h
    sub NAV0_OFS
    ld h, a
    ld a, [hl]
    and c
    jr z, .g0
    inc b
.g0
    ld a, h
    add NAV0_OFS + NAV1_OFS
    ld h, a
    ld a, [hl]
    and c
    jr z, .g1
    inc b
    inc b
.g1
    ld a, h
    sub NAV1_OFS
    ld h, a
    ld a, b
    ret

; -----------------------------------------------------------------------------
; Il giro dalla radice (hl, c): scrive la direzione verso la radice in ogni
; stanza raggiungibile (non nella radice). I piani devono essere azzerati.
; -----------------------------------------------------------------------------
; (macro: il corpo di NavMask, NavMove con la direzione in e, NavGet)
MACRO NAV_MASK
    ld b, 0
    ld a, c
    rrca
    jr nc, .ws\@
    dec hl
    and [hl]
    inc hl
    jr .wd\@
.ws\@
    and [hl]
.wd\@
    add $FF
    rl b
    ld a, h
    add HIGH(MAZE_SPLANE - MAZE_EPLANE)
    ld h, a
    ld a, c
    and [hl]
    add $FF
    rl b
    ld d, h
    ld e, l
    ld a, l
    sub WORLD_W / 8
    ld l, a
    jr nc, .n1\@
    dec h
.n1\@
    ld a, c
    cp $10
    jr nc, .n2\@
    dec hl
.n2\@
    ld a, c
    swap a
    and [hl]
    add $FF
    rl b
    ld a, d
    sub HIGH(MAZE_SPLANE - MAZE_EPLANE)
    ld h, a
    ld l, e
    ld a, c
    and [hl]
    add $FF
    rl b
ENDM

MACRO NAV_MOVE_E
    ld a, e
    and a
    jr z, .mn\@
    dec a
    jr z, .me\@
    dec a
    jr z, .ms\@
    srl c
    jr nz, .md\@
    dec hl
    ld c, $80
    jr .md\@
.me\@
    sla c
    jr nz, .md\@
    inc hl
    ld c, 1
    jr .md\@
.ms\@
    ld a, l
    add WORLD_W / 8
    ld l, a
    jr nc, .ms1\@
    inc h
.ms1\@
    ld a, c
    cp $10
    jr c, .msw\@
    inc hl
    jr .msw\@
.mn\@
    ld a, l
    sub WORLD_W / 8
    ld l, a
    jr nc, .mn1\@
    dec h
.mn1\@
    ld a, c
    cp $10
    jr nc, .msw\@
    dec hl
.msw\@
    swap a
    ld c, a
.md\@
ENDM

NavTour:
    call NavMask
    ld a, b
    ld [wNRootM], a
    xor a
    ld [wNRootD], a
.root
    ld a, NO_DIR
    ldh [hNPar], a
    ld a, [wNRootD]
    add LOW(NavDirBit)
    ld e, a
    ld d, HIGH(NavDirBit)
    ld a, [de]
    ld e, a
    ld a, [wNRootM]
    and e
    jp z, .nextRoot
    xor a
    ldh [hNDep], a
    ldh [hNDep+1], a
    ld a, [wNRootD]
    ld e, a
    jr .fwd
.step
    NAV_MASK
    ldh a, [hNLast]
    swap a
    or b
    add LOW(NavNext)
    ld e, a
    ld d, HIGH(NavNext)
    ld a, [de]
    ld e, a                     ; prossima direzione
    ldh a, [hNPar]
    cp e
    jp z, .back
.fwd
    NAV_MOVE_E
    ld a, e
    xor 2
    ldh [hNPar], a
    ldh [hNLast], a
    ; (piani azzerati: si accendono solo i bit a 1)
    rra
    jr nc, .p0
    ld a, h
    sub NAV0_OFS
    ld h, a
    ld a, c
    or [hl]
    ld [hl], a
    ld a, h
    add NAV0_OFS
    ld h, a
.p0
    ldh a, [hNPar]
    bit 1, a
    jr z, .p1
    ld a, h
    add NAV1_OFS
    ld h, a
    ld a, c
    or [hl]
    ld [hl], a
    ld a, h
    sub NAV1_OFS
    ld h, a
.p1
    ld a, l
    ld e, a                     ; (per il filtro degli ingressi)
    ldh a, [hNDep]
    inc a
    ldh [hNDep], a
    jr nz, .d1
    ldh a, [hNDep+1]
    inc a
    ldh [hNDep+1], a
.d1
    ; davanti a un ingresso? (prima il byte basso del puntatore)
    ld d, HIGH(wGateLo)
    ld a, [de]
    and a
    jp z, .step
    call NavGateHit
    jp .step
.back
    NAV_MOVE_E
    ld a, e
    xor 2
    ldh [hNLast], a
    ldh a, [hNDep]
    sub 1
    ldh [hNDep], a
    jr nc, .b1
    ldh a, [hNDep+1]
    dec a
    ldh [hNDep+1], a
.b1
    ldh a, [hNDep+1]
    ld b, a
    ldh a, [hNDep]
    or b
    jr z, .nextRoot             ; di nuovo nella radice
    ; direzione verso il genitore (NavGet)
    ld b, 0
    ld a, h
    sub NAV0_OFS
    ld h, a
    ld a, [hl]
    and c
    jr z, .g0
    inc b
.g0
    ld a, h
    add NAV0_OFS + NAV1_OFS
    ld h, a
    ld a, [hl]
    and c
    jr z, .g1
    inc b
    inc b
.g1
    ld a, h
    sub NAV1_OFS
    ld h, a
    ld a, b
    ldh [hNPar], a
    jp .step
.nextRoot
    ld a, [wNRootD]
    inc a
    ld [wNRootD], a
    cp 4
    jp nz, .root
    ret

; La stanza del giro (hl, c) e' davanti a un ingresso? Allora ne segna la
; profondita'. Preserva c, hl.
NavGateHit:
    push hl
    ld d, h
    ld e, l
    ld hl, wGates + GT_PL
    ld a, [wGateN]
    ld b, a
.l
    ld a, [hl+]
    cp e
    jr nz, .n1
    ld a, [hl+]
    cp d
    jr nz, .n2
    ld a, [hl]
    cp c
    jr nz, .n2
    dec hl
    dec hl                      ; GT_PL
    ld a, GT_DEP - GT_PL
    rst AddAToHL
    ldh a, [hNDep]
    ld [hl+], a
    ldh a, [hNDep+1]
    ld [hl], a
    pop hl
    ret
.n1
    inc hl
.n2
    ld a, GATE_SIZE - 2
    rst AddAToHL
    dec b
    jr nz, .l
    pop hl
    ret

; prossima direzione: [ultima * 16 + passaggi aperti] = la prima aperta dopo
; l'ultima, in senso orario (si tiene il muro a destra)
SECTION "Nav next", ROMX, BANK[1], ALIGN[7]
NavNext:
FOR LST, 4
    FOR MSK, 16
        DEF NX = 0
        DEF FND = 0
        FOR K, 1, 5
            IF FND == 0
                DEF DD = (LST + K) & 3
                IF DD == 0
                    DEF BP = 1
                ELIF DD == 1
                    DEF BP = 0
                ELSE
                    DEF BP = DD
                ENDC
                IF (MSK >> BP) & 1
                    DEF NX = DD
                    DEF FND = 1
                ENDC
            ENDC
        ENDR
        db NX
    ENDR
ENDR
NavDirBit:                      ; bit di NavMask per N, E, S, W
    db 2, 1, 4, 8

SECTION "Nav code 3", ROMX, BANK[1]
; -----------------------------------------------------------------------------
; Ingressi dei castelli: trovati, chiusi durante il calcolo, poi riaperti
; -----------------------------------------------------------------------------
NavFindGates:
    xor a
    ld [wGateN], a
    ld hl, wGateLo
    ld bc, 256
    call Memset
    ld hl, wGates
    ld a, h
    ld [wNG+1], a
    ld a, l
    ld [wNG], a
    ld a, 1                     ; (il primo e' solo la partenza)
    ld [wNK], a
.castle
    xor a
    ld [wNRootD], a             ; lato = direzione verso l'esterno
.side
    ld a, -CASTLE_R
    ld [wNLast], a              ; (qui: posizione lungo il lato)
.pos
    ; stanza interna: centro + R * dir + pos * perpendicolare
    ld a, [wNK]
    call CastleCenterBC
    ld a, [wNRootD]
    ld hl, NavDX
    rst AddAToHL
    ld a, [hl]
    ld d, a
    ld a, [wNRootD]
    ld hl, NavDY
    rst AddAToHL
    ld e, [hl]
    ; (CASTLE_R = 2)
    ASSERT CASTLE_R == 2
    ld a, d
    add a
    add b
    ld b, a
    ld a, e
    add a
    add c
    ld c, a
    ld a, [wNLast]
    bit 0, d                    ; lati E/W: lungo y
    jr nz, .alongY
    add b
    ld b, a
    jr .in
.alongY
    add c
    ld c, a
.in
    ; b, c = interna; esterna = + dir
    ld a, b
    add d
    ld [wNX], a
    ld a, c
    add e
    ld [wNY], a
    ; bit del passaggio: nella stanza interna per S/E, in quella esterna per N/W
    push bc
    ld a, [wNRootD]
    cp 1
    jr z, .bitIn
    cp 2
    jr z, .bitIn
    ld a, [wNX]
    ld b, a
    ld a, [wNY]
    ld c, a
.bitIn
    ld a, [wNRootD]
    and 1
    ld de, MAZE_SPLANE
    jr z, .pl
    ld de, MAZE_EPLANE
.pl
    call GridBit
    ld d, a
    and [hl]
    jr z, .closed
    ld a, d
    cpl
    and [hl]
    ld [hl], a                  ; chiuso durante il calcolo
    pop bc
    ; nuova voce
    ld a, [wNG]
    ld l, a
    ld a, [wNG+1]
    ld h, a
    ld a, [wNK]
    ld [hl+], a
    ld a, [wNRootD]
    ld [hl+], a
    ld a, b
    ld [hl+], a
    ld a, c
    ld [hl+], a
    ld a, [wNX]
    ld [hl+], a
    ld a, [wNY]
    ld [hl+], a
    ld a, $FF
    ld [hl+], a
    ld [hl+], a
    push hl
    ld a, [wNX]
    ld b, a
    ld a, [wNY]
    ld c, a
    ld de, MAZE_EPLANE
    call GridBit
    ld c, a
    ld d, h
    ld e, l
    pop hl
    ld a, e
    ld [hl+], a
    ld a, d
    ld [hl+], a
    ld a, c
    ld [hl+], a
    inc hl
    ld a, l
    ld [wNG], a
    ld a, h
    ld [wNG+1], a
    ld hl, wGateN
    inc [hl]
    ld h, HIGH(wGateLo)
    ld l, e
    ld [hl], 1
    jr .nextPos
.closed
    pop bc
.nextPos
    ld a, [wNLast]
    inc a
    ld [wNLast], a
    cp CASTLE_R + 1
    jp nz, .pos
    ld a, [wNRootD]
    inc a
    ld [wNRootD], a
    cp 4
    jp nz, .side
    ld a, [wNK]
    inc a
    ld [wNK], a
    cp NUM_CASTLES
    jp nz, .castle
    ret

; riapre gli ingressi
NavRestoreGates:
    ld hl, wGates
    ld a, [wGateN]
.l
    push af
    push hl
    inc hl
    ld a, [hl+]                 ; direzione
    ld e, a
    ld b, [hl]
    inc hl
    ld c, [hl]
    inc hl
    ld a, e
    cp 1
    jr z, .in
    cp 2
    jr z, .in
    ld b, [hl]
    inc hl
    ld c, [hl]
.in
    ld a, e
    and 1
    ld de, MAZE_SPLANE
    jr z, .pl
    ld de, MAZE_EPLANE
.pl
    call SetGridBit
    pop hl
    ld a, GATE_SIZE
    rst AddAToHL
    pop af
    dec a
    jr nz, .l
    ret

; a = castello -> hl = il suo ingresso con la stanza esterna meno profonda
NavBestGate:
    ld b, a
    ld hl, wGates
.f
    ld a, [hl]
    cp b
    jr z, .found
    ld a, GATE_SIZE
    rst AddAToHL
    jr .f
.found
    ; hl = primo, hl + GATE_SIZE = secondo (in fila: stesso castello)
    push hl
    ld de, GT_DEP
    add hl, de
    ld a, [hl+]
    ld e, a
    ld d, [hl]                  ; de = profondita' del primo
    ld a, GATE_SIZE - 1
    rst AddAToHL
    ld a, [hl+]
    sub e
    ld a, [hl]
    sbc d                       ; carry se il secondo e' meno profondo
    pop hl
    ret nc
    ld a, GATE_SIZE
    rst AddAToHL
    ret

; -----------------------------------------------------------------------------
; Calcolo per il bersaglio (wNavTX, wNavTY)
; -----------------------------------------------------------------------------
NavCompute::
    call RamOn
    ld hl, NAV_P0
    ld bc, CHEST_BYTES
    xor a
    call Memset
    ld hl, NAV_P1
    ld bc, CHEST_BYTES
    xor a
    call Memset
    ; prima dei piani del labirinto (letti da NavMask ai bordi)
    ld hl, MAZE_EPLANE - 16
    ld bc, 16
    xor a
    call Memset
    ld hl, MAZE_SPLANE - 16
    ld bc, 16
    xor a
    call Memset
    call NavFindGates
    ld a, [wNavTX]
    ld b, a
    ld a, [wNavTY]
    ld c, a
    call CastleAt
    ld [wNTC], a
    inc a
    jr nz, .inCastle
    ; fuori: la radice e' il bersaglio
    ld a, [wNavTX]
    ld b, a
    ld a, [wNavTY]
    ld c, a
    call NavSeek
    call NavTour
    jp .interiors
.inCastle
    ; radice: la stanza davanti al primo ingresso del castello del bersaglio
    ld a, [wNTC]
    ld b, a
    ld hl, wGates
.f
    ld a, [hl]
    cp b
    jr z, .g0
    ld a, GATE_SIZE
    rst AddAToHL
    jr .f
.g0
    ld a, l
    ld [wNG], a
    ld a, h
    ld [wNG+1], a
    ld de, GT_DEP
    add hl, de
    xor a
    ld [hl+], a
    ld [hl], a
    ld a, [wNG]
    ld l, a
    ld a, [wNG+1]
    ld h, a
    ld de, GT_OX
    add hl, de
    ld b, [hl]
    inc hl
    ld c, [hl]
    call NavSeek
    call NavTour
    ; la radice punta dentro il castello
    call .gate
    inc hl
    ld a, [hl]
    xor 2
    push af
    call .seekOut
    pop af
    call NavPut
    ; dal secondo ingresso: la meta' della strada piu' vicina va li'
    ld a, [wNG]
    add GATE_SIZE
    ld [wNG], a
    jr nc, .g1
    ld a, [wNG+1]
    inc a
    ld [wNG+1], a
.g1
    call .gate
    ld de, GT_DEP
    add hl, de
    ld a, [hl+]
    ld e, a
    ld d, [hl]
    ld a, d
    inc a
    jr z, .interiors            ; (mai raggiunto: non succede)
    inc de
    srl d
    rr e                        ; ceil(L / 2)
    ld a, e
    ld [wNDep], a
    ld a, d
    ld [wNDep+1], a
    call .gate
    inc hl
    ld a, [hl]
    xor 2
    ld [wNLast], a              ; nuova direzione: dentro il castello
    call .seekOut
.rev
    call NavGet
    ldh [hNPar], a              ; vecchia
    ld a, [wNLast]
    call NavPut
    ldh a, [hNPar]
    xor 2
    ld [wNLast], a
    ldh a, [hNPar]
    call NavMove
    ld a, [wNDep]
    sub 1
    ld [wNDep], a
    ld a, [wNDep+1]
    sbc 0
    ld [wNDep+1], a
    ld b, a
    ld a, [wNDep]
    or b
    jr nz, .rev
.interiors
    ld a, 1                     ; (il primo e' solo la partenza)
    ld [wNK], a
.k
    ld a, [wNTC]
    ld b, a
    ld a, [wNK]
    cp b
    jr nz, .exitGate
    ; il castello del bersaglio: radice nel bersaglio
    ld a, [wNavTX]
    ld b, a
    ld a, [wNavTY]
    ld c, a
    call NavSeek
    call NavTour
    jr .nk
.exitGate
    call NavBestGate
    ld a, l
    ld [wNG], a
    ld a, h
    ld [wNG+1], a
    inc hl
    inc hl
    ld b, [hl]
    inc hl
    ld c, [hl]
    call NavSeek
    call NavTour
    call .gate
    inc hl
    ld a, [hl]                  ; dalla stanza interna: fuori
    push af
    inc hl
    ld b, [hl]
    inc hl
    ld c, [hl]
    call NavSeek
    pop af
    call NavPut
.nk
    ld a, [wNK]
    inc a
    ld [wNK], a
    cp NUM_CASTLES
    jr nz, .k
    call NavRestoreGates
    jp RamOff
; hl = ingresso wNG
.gate
    ld a, [wNG]
    ld l, a
    ld a, [wNG+1]
    ld h, a
    ret
; NavSeek sulla stanza esterna dell'ingresso wNG
.seekOut
    call .gate
    ld de, GT_OX
    add hl, de
    ld b, [hl]
    inc hl
    ld c, [hl]
    jp NavSeek

; -----------------------------------------------------------------------------
; Bersaglio e freccia
; -----------------------------------------------------------------------------
; Prossimo obiettivo, con percezione 4 (se non c'e' un bersaglio scelto)
NavObjective::
    ld a, [wNavMode]
    cp NAV_MAN
    ret z
    ld a, [wStat + ST_PER]
    cp NAV_PER
    jr nc, .on
    xor a
    ld [wNavMode], a
    ret
.on
    call ItemAvailable
    jr z, .castle
    call NextItemRoom
    jr .set
.castle
    ldh a, [hKeys]
    call CastleCenterBC
.set
    ld a, [wNavMode]
    cp NAV_AUTO
    jr nz, .new
    ld a, [wNavTX]
    cp b
    jr nz, .new
    ld a, [wNavTY]
    cp c
    ret z
.new
    ld a, NAV_AUTO
    ; fall-through

; a = modo, b, c = stanza: nuovo bersaglio. Il calcolo lo fa il loop di
; gioco (NavTick), con un messaggio.
NavSetTarget::
    ld [wNavMode], a
    ld a, b
    ld [wNavTX], a
    ld a, c
    ld [wNavTY], a
    ; fall-through

; Dopo il caricamento della partita: le direzioni non si salvano
NavLoad::
    ld a, NO_DIR
    ld [wNavDir], a
    ld a, [wNavMode]
    and a
    ret z
    ld a, 1
    ld [wNavPend], a
    ret

; Loop di gioco: calcolo in sospeso
NavTick::
    ld a, [wNavPend]
    and a
    ret z
    xor a
    ld [wNavPend], a
    ld a, [wNavMode]
    and a
    ret z
    ld hl, strRouting
    call ShowToast
    call WaitVBlank
    call FlushHUD
    call NavCompute
    call NavRoom
    ld a, 1                     ; (il messaggio sparisce subito)
    ldh [hToast], a
    ret

; Entrando in una stanza (LoadScreen, a LCD spento): direzione e posto della
; freccia. Arrivati al bersaglio scelto, si torna all'obiettivo.
NavRoom::
    ld a, NO_DIR
    ld [wNavDir], a
    ld a, [wNavMode]
    and a
    ret z
    ld a, [wNavPend]
    and a
    ret nz
    ld a, [wNavTX]
    ld b, a
    ldh a, [hGX]
    cp b
    jr nz, .go
    ld a, [wNavTY]
    ld b, a
    ldh a, [hGY]
    cp b
    jr nz, .go
    ld a, [wNavMode]
    cp NAV_MAN
    ret nz
    xor a                       ; arrivati
    ld [wNavMode], a
    ld hl, strArrived
    call ShowToast
    jp NavObjective
.go
    call RamOn
    ldh a, [hGX]
    ld b, a
    ldh a, [hGY]
    ld c, a
    call NavSeek
    call NavGet
    ld [wNavDir], a
    call RamOff
    ; il varco su quel lato: la tile calpestabile in mezzo
    ld a, [wNavDir]
    and 1
    jr nz, .vert
    ; N o S: riga 0 o MAZE_TH - 1
    ld a, [wNavDir]
    and a
    ld c, 0
    jr z, .rowc
    ld c, MAZE_TH - 1
.rowc
    ld a, c
    ld [wNavAY], a
    ld b, 1
    ld d, MAZE_TW - 2
.hs
    push bc
    push de
    call NavGap
    pop de
    pop bc
    jr nc, .hFound
    inc b
    dec d
    jr nz, .hs
    jr .none
.hFound
    ld a, b
    ld [wNavAX], a
    ret
.vert
    ld a, [wNavDir]
    cp 1
    ld b, MAZE_TW - 1
    jr z, .colc
    ld b, 0
.colc
    ld a, b
    ld [wNavAX], a
    ld c, 1
    ld d, MAZE_TH - 2
.vs
    push bc
    push de
    call NavGap
    pop de
    pop bc
    jr nc, .vFound
    inc c
    dec d
    jr nz, .vs
.none
    ld a, NO_DIR
    ld [wNavDir], a
    ret
.vFound
    ld a, c
    ld [wNavAY], a
    ret

; b, c -> nc se la tile e' un varco (non muro)
NavGap:
    call ClsAt
    cp TC_WALL
    jr z, .no
    cp TC_SOLID
    jr z, .no
    and a
    ret
.no
    scf
    ret

; Ogni frame: la freccia lampeggia (meta' del tempo accesa)
NavArrow::
    ld hl, wShadowOAM + NAV_OAM * 4
    ld a, [wNavDir]
    cp NO_DIR
    jr z, .off
    ldh a, [hFrame]
    and 16
    jr z, .off
    ld a, [wNavAY]
    add a
    add a
    add a
    add 16
    ld [hl+], a
    ld a, [wNavAX]
    add a
    add a
    add a
    add 8 + 4
    ld [hl+], a
    ld a, [wNavDir]
    ld e, a
    ld d, 0
    push hl
    ld hl, .tiles
    add hl, de
    add hl, de
    ld a, [hl+]
    ld b, [hl]
    pop hl
    ld [hl+], a
    ld [hl], b
    ret
.off
    xor a
    ld [hl], a
    ret
.tiles
    db T_ARROW + 1, 0
    db T_ARROW, 0
    db T_ARROW + 1, $40         ; (specchiata in verticale)
    db T_ARROW, OAMF_XFLIP

; Freccia: destra e su (gli altri due specchiati)
SECTION "Arrow tiles", ROM0
ArrowGfx::
    dw `00001000
    dw `00001300
    dw `11111330
    dw `13333333
    dw `13333333
    dw `11111330
    dw `00001300
    dw `00001000
    dw `00011000
    dw `00133100
    dw `01333310
    dw `13333331
    dw `00133100
    dw `00133100
    dw `00133100
    dw `00111100
.end

SECTION "Nav code 2", ROMX, BANK[1]
; b, c = stanza -> nz se gia' vista
RoomSeenBC::
    call RamOn
    ld de, SAVE_SEEN
    call GridBit
    and [hl]
    push af
    call RamOff
    pop af
    ret

; Toglie il bersaglio scelto sulla mappa (resta l'obiettivo, se c'e')
NavDrop::
    ld a, [wNavMode]
    cp NAV_MAN
    ret nz
    xor a
    ld [wNavMode], a
    ld a, NO_DIR
    ld [wNavDir], a
    jp NavObjective
