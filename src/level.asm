; =============================================================================
; level.asm - livello di ogni stanza
; =============================================================================
;
; Il castello i ha livello i+1 (1..100), e le sue stanze hanno esattamente quel
; livello. Fuori dai castelli il livello e' una media dei castelli vicini
; pesata con l'inverso della distanza (interpolazione di Shepard).
;
; d_i = passi dalla stanza al bordo del castello i (>= 1 fuori dai castelli)
; e_i = d_i * k_i, con k_i = 128 + i*5/4: i livelli bassi pesano di piu'
;       (portata circa doppia per il castello 1 che per il castello 100)
; e1  = min e_i,   lim = 4 * e1
; w_i = (lim - e_i) / e_i  per e_i < lim, altrimenti 0
; L   = sum(w_i * L_i) / sum(w_i)
;
; Fra due castelli soli w_i e' proporzionale a 1/e_i, quindi lungo il tratto
; che li separa il livello e' una progressione lineare fra i due (sfalsata
; verso il castello piu' debole). Il taglio a 4 * e1 rende i pesi locali e
; continui: un castello entra nella media con peso zero, senza salti. Vicino a
; un castello (d = 1) gli altri contano poco, e il castello "espande" il suo
; livello.

; Le posizioni dei 100 castelli si calcolano a inizio partita (wCastleG).

DEF LCUT_SHIFT EQU 2     ; taglio: contano i castelli con e_i < 4 * e1

SECTION "Level vars", WRAM0
wCastleG::  ds NUM_CASTLES * 2  ; gx, gy del centro di ogni castello, in ordine
wLevel::    ds 1
wE1:        ds 2
wSW:        ds 3
wSWL:       ds 3
wLim:       ds 2
wDvd:       ds 3
wEBuf:      ds NUM_CASTLES * 2
wLTmp:      ds 2

SECTION "Level code", ROM0

; hl = a * b (senza segno). Usa de.
Mul8:
    ld hl, 0
    ld d, 0
    ld e, b
.l
    and a
    ret z
    srl a
    jr nc, .s
    add hl, de
.s
    sla e
    rl d
    jr .l

; c = rx, d = ry -> b = cx, c = cy del castello della regione.
; Lascia il PRNG pronto per il resto di GenCastle.
CastleCenter:
    ld b, TAG_CASTLE
    call SeedRng
    ld b, 4
    call RandMod
    add 3
    ld e, a
    ld b, 4
    call RandMod
    add 3
    ld c, a
    ld b, e
    ret

; Riempie wCastleG
BuildCastleTable:
    ld hl, wCastleG
    xor a
.l
    ld [wLTmp], a
    push hl
    call CastleRegion       ; b = ry, c = rx
    ld a, c
    ld [wLTmp+1], a
    ld d, b
    push de
    call CastleCenter       ; b = cx, c = cy
    pop de                  ; d = ry
    push bc
    ld a, [wLTmp+1]
    call Mul10
    pop bc
    add b
    pop hl
    ld [hl+], a             ; gx
    push hl
    push bc
    ld a, d
    call Mul10
    pop bc
    add c
    pop hl
    ld [hl+], a             ; gy
    ld a, [wLTmp]
    inc a
    cp NUM_CASTLES
    jr nz, .l
    ret

; Livello della stanza (wGX, wGY) -> wLevel. Richiede wCMask della regione.
ComputeLevel:
    call CurCellMask
    and a
    jr z, .field
    call CastleIndex
    inc a
    ld [wLevel], a
    ret
.field
    ; passo 1: e_i = d_i * k_i in wEBuf, con d_i = distanza (in passi) dal
    ; bordo del castello i; e1 = minimo
    ld a, $FF
    ld [wE1], a
    ld [wE1+1], a
    ld hl, wCastleG
    ld c, 0                 ; i
.loop
    ld a, [hl+]
    ld b, a
    ld a, [wGX]
    sub b
    jr nc, .dx
    cpl
    inc a
.dx
    ld d, a
    ld a, [hl+]
    ld b, a
    ld a, [wGY]
    sub b
    jr nc, .dy
    cpl
    inc a
.dy
    add d                   ; |dx| + |dy| (<= 198)
    sub 2                   ; distanza dal bordo del rombo
    jr c, .one
    jr nz, .dok
.one
    ld a, 1
.dok
    push hl
    push bc
    ld b, a
    ld a, c
    srl a
    srl a
    add c
    add 128                 ; k
    call Mul8               ; hl = e
    pop bc
    push hl
    ld hl, wEBuf
    ld a, c
    add a
    ld e, a
    ld d, 0
    add hl, de
    pop de
    ld a, e
    ld [hl+], a
    ld [hl], d
    ld a, [wE1]
    ld l, a
    ld a, [wE1+1]
    ld h, a
    ld a, e
    sub l
    ld a, d
    sbc h
    jr nc, .next
    ld a, e
    ld [wE1], a
    ld a, d
    ld [wE1+1], a
.next
    pop hl
    inc c
    ld a, c
    cp NUM_CASTLES
    jr nz, .loop

    ; limite = LCUT * e1 (saturato a $FFFF)
    ld a, [wE1]
    ld l, a
    ld a, [wE1+1]
    ld h, a
    REPT LCUT_SHIFT
    add hl, hl
    jr c, .sat
    ENDR
    jr .limok
.sat
    ld hl, $FFFF
.limok
    ld a, l
    ld [wLim], a
    ld a, h
    ld [wLim+1], a

    ; passo 2: w_i = ((lim - e_i) << 8) / e_i per e_i < lim
    xor a
    ld hl, wSW
    REPT 6
    ld [hl+], a             ; wSW (3) e wSWL (3)
    ENDR
    ld hl, wEBuf
    ld c, 0
.acc
    ld a, [hl+]
    ld e, a
    ld a, [hl+]
    ld d, a                 ; de = e_i
    push hl
    push bc
    ; lim - e_i (> 0 ?)
    ld a, [wLim]
    sub e
    ld l, a
    ld a, [wLim+1]
    sbc d
    ld h, a
    jr c, .skip
    or l
    jr z, .skip
    ; dividendo = (lim - e_i) << 8
    xor a
    ld [wDvd], a
    ld a, l
    ld [wDvd+1], a
    ld a, h
    ld [wDvd+2], a
    call DivU24             ; wDvd = w (al massimo 256 * (2^LCUT_SHIFT - 1))
    ; sw += w
    ld a, [wDvd]
    ld e, a
    ld a, [wDvd+1]
    ld d, a
    ld hl, wSW
    ld a, [hl]
    add e
    ld [hl+], a
    ld a, [hl]
    adc d
    ld [hl+], a
    jr nc, .nc1
    inc [hl]
.nc1
    ; swl += w * L_i
    pop bc
    push bc
    ld a, c
    inc a
    call Mul16x8            ; b:hl = de * a
    ld a, [wSWL]
    add l
    ld [wSWL], a
    ld a, [wSWL+1]
    adc h
    ld [wSWL+1], a
    ld a, [wSWL+2]
    adc b
    ld [wSWL+2], a
.skip
    pop bc
    pop hl
    inc c
    ld a, c
    cp NUM_CASTLES
    jr nz, .acc

    ; L = (swl + sw/2) / sw, per sottrazioni ripetute (L <= 100)
    ld hl, wSW + 2
    ld a, [hl-]
    srl a
    ld b, a
    ld a, [hl-]
    rra
    ld d, a
    ld a, [hl]
    rra
    ld e, a                 ; b:d:e = sw / 2
    ld hl, wSWL
    ld a, [hl]
    add e
    ld [hl+], a
    ld a, [hl]
    adc d
    ld [hl+], a
    ld a, [hl]
    adc b
    ld [hl], a
    ld c, 0
.div
    ld hl, wSWL
    ld de, wSW
    ld a, [de]
    ld b, a
    ld a, [hl]
    sub b
    ld [hl+], a
    inc de
    ld a, [de]
    ld b, a
    ld a, [hl]
    sbc b
    ld [hl+], a
    inc de
    ld a, [de]
    ld b, a
    ld a, [hl]
    sbc b
    ld [hl], a
    jr c, .done
    inc c
    jr .div
.done
    ld a, c
    ld [wLevel], a
    ret

; wDvd (24 bit) / de (16 bit, > 0) -> quoziente in wDvd. Usa a, bc, hl.
DivU24:
    ld bc, 0                ; resto
    ld a, 24
.l
    push af
    ld hl, wDvd
    sla [hl]
    inc hl
    rl [hl]
    inc hl
    rl [hl]
    rl c
    rl b
    jr c, .sub              ; resto oltre 16 bit: sicuramente >= de
    ld a, c
    sub e
    ld a, b
    sbc d
    jr c, .no
.sub
    ld a, c
    sub e
    ld c, a
    ld a, b
    sbc d
    ld b, a
    ld hl, wDvd
    inc [hl]
.no
    pop af
    dec a
    jr nz, .l
    ret

; b:hl = de * a (24 bit). Usa c, de.
Mul16x8:
    ld hl, 0
    ld bc, 0
.l
    and a
    ret z
    srl a
    jr nc, .s
    add hl, de
    push af
    ld a, b
    adc c
    ld b, a
    pop af
.s
    sla e
    rl d
    rl c
    jr .l
