; =============================================================================
; level.asm - livello di ogni stanza
; =============================================================================
;
; Il castello k ha livello 10 * (k+1) (10..100), e le sue stanze hanno
; esattamente quel livello. Fuori dai castelli il livello e' una media pesata
; con l'inverso della distanza (interpolazione di Shepard) di 11 "ancore":
; la stanza di partenza (0, 0) con livello 1 e i 10 castelli.
;
; d_j = passi dalla stanza all'ancora (al bordo del castello), almeno 1
; e_j = d_j * k_j, con k_j = 128 + 12*j: le ancore basse pesano di piu'
; e1  = min e_j,   lim = 4 * e1
; w_j = (lim - e_j) / e_j  per e_j < lim, altrimenti 0
; L   = sum(w_j * L_j) / sum(w_j)
;
; Fra due ancore sole w_j e' proporzionale a 1/e_j, quindi lungo il tratto
; che le separa il livello e' una progressione lineare fra le due. Il taglio
; a 4 * e1 rende i pesi locali e continui: un'ancora entra nella media con
; peso zero, senza salti.

DEF LCUT_SHIFT EQU 2     ; taglio: contano le ancore con e_j < 4 * e1
DEF NUM_ANCH   EQU NUM_CASTLES + 1

SECTION "Level vars", WRAM0
wLevel::    ds 1
wE1:        ds 2
wSW:        ds 3
wSWL:       ds 3
wLim:       ds 2
wDvd:       ds 3
wEBuf:      ds NUM_ANCH * 2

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

; a = d_j, c = j: e_j = max(1, d_j) * k_j in wEBuf, aggiorna e1.
; Preserva bc, hl.
StoreE:
    and a
    jr nz, .d
    inc a
.d
    push hl
    push bc
    ld b, a
    ld a, c
    add a
    add a
    ld e, a                 ; 4j
    add a
    add e                   ; 12j
    add 128                 ; k
    call Mul8               ; hl = e
    pop bc
    push bc
    push hl
    ld hl, wEBuf
    ld a, c
    add a
    call AddAToHL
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
    jr nc, .keep
    ld a, e
    ld [wE1], a
    ld a, d
    ld [wE1+1], a
.keep
    pop bc
    pop hl
    ret

; Livello della stanza (wGX, wGY) -> wLevel. Richiede wCurCastle.
ComputeLevel:
    ld a, [wCurCastle]
    cp $FF
    jr z, .field
    inc a
    call Mul10
    ld [wLevel], a
    ret
.field
    ld a, $FF
    ld [wE1], a
    ld [wE1+1], a
    ; ancora 0: la partenza
    ld a, [wGX]
    ld b, a
    ld a, [wGY]
    add b                   ; <= 198
    ld c, 0
    call StoreE
    ; ancore 1..10: i castelli (distanza dal bordo del quadrato)
    ld hl, wCastleG
    ld c, 1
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
    add d
    sub CASTLE_R + 1
    jr nc, .dok
    xor a
.dok
    call StoreE
    inc c
    ld a, c
    cp NUM_ANCH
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
    ; swl += w * L_j (L_0 = 1, L_j = 10 j)
    pop bc
    push bc
    ld a, c
    and a
    jr nz, .lc
    inc a
    jr .lv
.lc
    push bc
    call Mul10
    pop bc
.lv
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
    cp NUM_ANCH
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
